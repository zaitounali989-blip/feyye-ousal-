import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'map_style.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

TextDirection _direction(String s) =>
    RegExp(r'[\u0600-\u06FF]').hasMatch(s) ? TextDirection.rtl : TextDirection.ltr;

double _meters(double lat1, double lng1, double lat2, double lng2) {
  final x = (lng2 - lng1) * cos((lat1 + lat2) * pi / 360);
  return sqrt(x * x + (lat2 - lat1) * (lat2 - lat1)) * 111195;
}

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  NewsData? _news;
  List<UserReport> _reports = const [];
  final List<UserReport> _tests = [];
  int _testId = 0;
  bool _failed = false, _loading = false, _picking = false, _testMode = false;
  Timer? _timer;

  String? _style;
  MapLibreMapController? _map;
  bool _styleReady = false;
  List<String> _roadLayers = const [];
  Future<void> _drawing = Future.value();
  List<NewsPoint> _shownPoints = const [];
  List<UserReport> _shownReports = const [];

  @override
  void initState() {
    super.initState();
    loadStyle().then((s) {
      if (mounted) setState(() => _style = s);
    });
    _refresh();
    _timer = Timer.periodic(const Duration(minutes: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ---- Data ----

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() => _loading = true);
    NewsData? news;
    List<UserReport>? reports;
    var failed = false;
    try {
      news = await Api.news();
    } catch (e) {
      debugPrint('news: $e');
      failed = true;
    }
    try {
      reports = await Api.reports();
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    final now = DateTime.now();
    setState(() {
      _loading = false;
      _failed = failed;
      _news = news ?? _news;
      _reports = reports ??
          _reports.where((r) => now.difference(r.lastAt) < const Duration(hours: 3)).toList();
    });
    _draw();
  }

  List<NewsPoint> get _points {
    final now = DateTime.now();
    return [
      for (final p in _news?.points ?? const <NewsPoint>[])
        if (p.expiresAt.isAfter(now)) p,
    ]..sort((a, b) => a.isClosed == b.isClosed
        ? b.publishedAt.compareTo(a.publishedAt)
        : (a.isClosed ? -1 : 1));
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!ok && mounted) _say('تعذّر فتح الرابط');
  }

  // ---- Reports ----

  void _toggleTest() {
    setState(() {
      _testMode = !_testMode;
      _picking = false;
      if (!_testMode) _tests.clear();
    });
    _draw();
  }

  void _startReport() {
    setState(() {
      if (!Api.reportsEnabled) _testMode = true;
      _picking = true;
    });
    // Men 2arib la yen7att l dabbous 3al tari2 l mazbouta.
    final zoom = _map?.cameraPosition?.zoom ?? 0;
    if (zoom < 14.5) _map?.animateCamera(CameraUpdate.zoomTo(14.5));
  }

  Future<void> _submit(String reason) async {
    final target = _map?.cameraPosition?.target;
    if (target == null) return _say('انتظر حتى تظهر الخريطة');
    final (at, road) = await _snap(target);
    if (!mounted) return;
    if (_testMode) {
      setState(() {
        _picking = false;
        _tests.add(UserReport.test(
            id: --_testId, lat: at.latitude, lng: at.longitude, reason: reason, road: road));
      });
      _draw();
      _say('تجربة على هاتفك فقط. اضغط على العلامة لتأكيدها');
      return;
    }
    setState(() => _picking = false);
    await _send(() => Api.submit(at.latitude, at.longitude, reason, road), 'شكراً، وصل التبليغ');
  }

  Future<void> _send(Future<void> Function() action, String done) async {
    try {
      await action();
      if (mounted) _say(done);
      await _refresh();
    } catch (_) {
      if (mounted) _say('لم يصل التبليغ. تأكد من الإنترنت وحاول مجدداً');
    }
  }

  /// A2rab tari2 3al map la hal no2ta, w shi 300 metr menno men kel jehe.
  Future<(LatLng, RoadLines)> _snap(LatLng at) async {
    final map = _map;
    if (map == null || _roadLayers.isEmpty) return (at, const <List<List<double>>>[]);
    try {
      final p = await map.toScreenLocation(at);
      if (!mounted) return (at, const <List<List<double>>>[]);
      final side = 56 * MediaQuery.devicePixelRatioOf(context);
      final found = await map.queryRenderedFeaturesInRect(
          Rect.fromCenter(center: Offset(p.x.toDouble(), p.y.toDouble()), width: side, height: side),
          _roadLayers,
          null);
      List<List<double>>? best;
      LatLng center = at;
      var nearest = 120.0;
      for (final raw in found) {
        final feature = (raw is String ? jsonDecode(raw) : raw) as Map;
        final geometry = feature['geometry'] as Map;
        final coordinates = geometry['coordinates'] as List;
        final lines = switch (geometry['type']) {
          'LineString' => [coordinates],
          'MultiLineString' => coordinates.cast<List>(),
          _ => const <List>[],
        };
        for (final line in lines) {
          final pts = _densify(line);
          for (final q in pts) {
            final d = _meters(at.latitude, at.longitude, q[0], q[1]);
            if (d < nearest) {
              nearest = d;
              best = pts;
              center = LatLng(q[0], q[1]);
            }
          }
        }
      }
      if (best == null) return (at, const <List<List<double>>>[]);
      final near = best
          .where((q) => _meters(center.latitude, center.longitude, q[0], q[1]) < 300)
          .toList();
      return (center, near.length > 1 ? [near] : const <List<List<double>>>[]);
    } catch (e) {
      debugPrint('snap: $e');
      return (at, const <List<List<double>>>[]);
    }
  }

  static List<List<double>> _densify(List line) {
    final out = <List<double>>[];
    for (final c in line.cast<List>()) {
      final lat = (c[1] as num).toDouble(), lng = (c[0] as num).toDouble();
      if (out.isNotEmpty) {
        final [a, b] = out.last;
        final n = (_meters(a, b, lat, lng) / 15).ceil();
        for (var i = 1; i < n; i++) {
          out.add([a + (lat - a) * i / n, b + (lng - b) * i / n]);
        }
      }
      out.add([lat, lng]);
    }
    return out;
  }

  // ---- Map ----

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null) return;
    final ids = (await map.getLayerIds()).cast<String>();
    _roadLayers = [
      for (final id in ids)
        if (RegExp('^(road|bridge|tunnel)_').hasMatch(id) &&
            !RegExp('casing|rail|path|area|one_way|link').hasMatch(id))
          id,
    ];
    if (!mounted) return;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    for (final mark in Mark.values) {
      await map.addImage(mark.name, await _image(mark, ratio));
    }
    await map.setSymbolIconAllowOverlap(true);
    _styleReady = true;
    _draw();
  }

  static Future<Uint8List> _image(Mark mark, double ratio) async {
    const size = 34.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(ratio)
      ..drawCircle(const Offset(size / 2 + 2, size / 2 + 3), size / 2, Paint()..color = Colors.black26)
      ..translate(2, 2);
    MarkPainter.draw(canvas, size, mark);
    final px = ((size + 4) * ratio).ceil();
    final image = await recorder.endRecording().toImage(px, px);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  Mark _markOf(UserReport r) => r.isConfirmed ? Mark.closed : Mark.pending;

  void _draw() {
    _drawing = _drawing.then((_) => _drawNow()).catchError((Object e) => debugPrint('draw: $e'));
  }

  Future<void> _drawNow() async {
    final map = _map;
    if (map == null || !_styleReady || !mounted) return;
    _shownPoints = _points;
    _shownReports = [..._reports, ..._tests];
    final symbols = <SymbolOptions>[];
    final data = <Map<String, dynamic>>[];
    final casings = <LineOptions>[];
    final lines = <LineOptions>[];
    void add(double lat, double lng, Mark mark, RoadLines road, String kind, int index) {
      symbols.add(SymbolOptions(geometry: LatLng(lat, lng), iconImage: mark.name));
      data.add({'kind': kind, 'index': index});
      if (mark == Mark.open) return;
      for (final line in road) {
        final geometry = [for (final p in line) LatLng(p[0], p[1])];
        casings.add(LineOptions(
            geometry: geometry, lineColor: '#FFFFFF', lineWidth: 12, lineJoin: 'round'));
        lines.add(LineOptions(
            geometry: geometry,
            lineColor: mark == Mark.closed ? '#C9201C' : '#F2A900',
            lineWidth: 7,
            lineJoin: 'round'));
      }
    }

    for (final (i, p) in _shownPoints.indexed) {
      add(p.lat, p.lng, p.isClosed ? Mark.closed : Mark.open, p.road, 'news', i);
    }
    for (final (i, r) in _shownReports.indexed) {
      add(r.lat, r.lng, _markOf(r), r.road, 'report', i);
    }
    await map.clearLines();
    await map.clearSymbols();
    if (casings.isNotEmpty) await map.addLines([...casings, ...lines]);
    if (symbols.isNotEmpty) await map.addSymbols(symbols, data);
  }

  void _onSymbolTap(Symbol symbol) {
    if (_picking) return;
    final index = (symbol.data?['index'] as num?)?.toInt();
    if (index == null) return;
    if (symbol.data?['kind'] == 'news') {
      if (index < _shownPoints.length) _showPoint(_shownPoints[index]);
    } else if (index < _shownReports.length) {
      _showReport(_shownReports[index]);
    }
  }

  void _goTo(double lat, double lng, VoidCallback then) {
    _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(lat, lng), 14.5));
    then();
  }

  // ---- Details ----

  void _sheet(Mark mark, String title, String state, List<Widget> children) =>
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        barrierColor: Colors.black26,
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Row(spacing: 14, children: [
                  CustomPaint(size: const Size.square(48), painter: MarkPainter(mark)),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title,
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.35)),
                      Text(state, style: const TextStyle(fontSize: 15, color: Sign.muted)),
                    ]),
                  ),
                ]),
                ...children,
              ],
            ),
          ),
        ),
      );

  void _showPoint(NewsPoint p) {
    final live = p.expiresAt.isAfter(DateTime.now());
    _sheet(
      p.isClosed ? Mark.closed : Mark.open,
      p.name,
      !live
          ? 'انتهت صلاحية هذه المعلومة'
          : '${p.isClosed ? 'مقطوعة' : 'أعيد فتحها'} بحسب ${p.source}، ${timeAgo(p.publishedAt)}',
      [
        Text(p.title,
            textDirection: _direction(p.title), style: const TextStyle(fontSize: 16, height: 1.6)),
        Text(p.isArea ? 'الخبر يذكر المنطقة، لا طريقاً محددة.' : 'الموقع على الخريطة تقريبي.',
            style: const TextStyle(fontSize: 14, color: Sign.muted)),
        FilledButton(onPressed: () => _open(p.url), child: Text('اقرأ الخبر على ${p.source}')),
      ],
    );
  }

  void _showReport(UserReport r) {
    void vote(bool closed) {
      Navigator.pop(context);
      if (r.isTest) {
        setState(() {
          final i = _tests.indexWhere((t) => t.id == r.id);
          if (i < 0) return;
          if (closed) {
            _tests[i] = r.confirmedOnceMore();
          } else {
            _tests.removeAt(i);
          }
        });
        _draw();
        return;
      }
      _send(() => Api.vote(r.id, closed: closed), 'شكراً على التأكيد');
    }

    _sheet(
      _markOf(r),
      'طريق مقطوعة: ${reasons[r.reason] ?? ''}',
      '${_confirmations(r)}، ${timeAgo(r.lastAt)}',
      [
        if (r.isTest)
          const Text('تجربة: كل ضغطة تأكيد تُحسب كشخص جديد.',
              style: TextStyle(fontSize: 14, color: Sign.muted)),
        Row(spacing: 10, children: [
          Expanded(
              child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Sign.red),
                  onPressed: () => vote(true),
                  child: const Text('ما زالت مقطوعة'))),
          Expanded(
              child: OutlinedButton(onPressed: () => vote(false), child: const Text('فُتحت'))),
        ]),
      ],
    );
  }

  String _confirmations(UserReport r) =>
      r.isConfirmed ? 'أكّدها ${r.confirmations} أشخاص' : 'غير مؤكدة (${r.confirmations} من 3)';

  // ---- UI ----

  Widget _verdict() {
    final now = DateTime.now();
    final news = _news;
    final closed = _points.where((p) => p.isClosed).length +
        [..._reports, ..._tests].where((r) => r.isConfirmed).length;
    final checked = news?.lastSuccessAt == null ? null : 'آخر فحص ${timeAgo(news!.lastSuccessAt!, now)}';
    // Ma mn2oul "salke" abadan: 3adam wjoud khabar mesh ya3ne tari2 mafto7a.
    final (Color color, String title, String? detail) = closed > 0
        ? (Sign.red, closedCount(closed), _failed ? 'تعذّر التحديث، قد تكون المعلومات قديمة' : checked)
        : news == null
            ? _failed
                ? (Sign.ink, 'تعذّر تحميل الأخبار', 'تأكد من الإنترنت ثم حدّث')
                : (Sign.blue, 'جارٍ تحميل الأخبار', null)
            : news.isStale(now)
                ? (Sign.ink, 'الأخبار لا تصل حالياً', checked ?? 'لا نعرف حال الطرقات الآن')
                : (Sign.blue, 'لا خبر عن طرقات مقطوعة', 'هذا لا يعني أن طريقك سالكة. ${checked ?? ''}');
    return RoadSign(
      color: color,
      child: Semantics(
        liveRegion: true,
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(
                  child: Text('فيي أوصل؟', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
              IconButton(
                tooltip: 'وضع التجربة',
                color: _testMode ? Sign.amber : Colors.white,
                onPressed: _toggleTest,
                icon: Icon(_testMode ? Icons.science : Icons.science_outlined),
              ),
              IconButton(
                tooltip: 'تحديث',
                color: Colors.white,
                disabledColor: Colors.white54,
                onPressed: _loading ? null : _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ]),
            Text(title, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700, height: 1.3)),
            if (detail != null) Text(detail, style: const TextStyle(fontSize: 14, height: 1.5)),
          ]),
        ),
      ),
    );
  }

  Widget _list(ScrollController scroll) {
    final now = DateTime.now();
    final points = _points;
    final reports = [..._reports, ..._tests];
    final alerts = [
      for (final a in _news?.alerts ?? const <NewsAlert>[])
        if (a.expiresAt.isAfter(now)) a,
    ];
    return ListView(controller: scroll, padding: EdgeInsets.zero, children: [
      Center(
        child: Container(
          width: 36,
          height: 4,
          margin: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: const Color(0xFFC3CBD2), borderRadius: BorderRadius.circular(2)),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: FilledButton(onPressed: _startReport, child: const Text('بلّغ عن طريق مقطوعة')),
      ),
      if (points.isEmpty && reports.isEmpty && alerts.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Text('عند وصول خبر أو تبليغ، تظهر الطريق هنا وعلى الخريطة.',
              style: TextStyle(fontSize: 15, color: Sign.muted, height: 1.6)),
        ),
      for (final r in reports)
        RoadRow(
          mark: _markOf(r),
          title: 'طريق مقطوعة: ${reasons[r.reason] ?? ''}',
          subtitle: '${r.isTest ? 'تجربة، ' : ''}${_confirmations(r)}، ${timeAgo(r.lastAt, now)}',
          onTap: () => _goTo(r.lat, r.lng, () => _showReport(r)),
        ),
      for (final p in points)
        RoadRow(
          mark: p.isClosed ? Mark.closed : Mark.open,
          title: p.name,
          subtitle: '${p.isClosed ? 'مقطوعة' : 'أعيد فتحها'}، ${p.source}، ${timeAgo(p.publishedAt, now)}',
          onTap: () => _goTo(p.lat, p.lng, () => _showPoint(p)),
        ),
      if (alerts.isNotEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 4),
          child: Text('أخبار بلا موقع محدد', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      for (final a in alerts)
        InkWell(
          onTap: () => _open(a.url),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.title,
                  textDirection: _direction(a.title), style: const TextStyle(fontSize: 16, height: 1.5)),
              Text('${a.source}، ${timeAgo(a.publishedAt, now)}',
                  style: const TextStyle(fontSize: 14, color: Sign.muted)),
            ]),
          ),
        ),
      const Divider(height: 25, color: Sign.line, indent: 20, endIndent: 20),
      InkWell(
        onTap: () => _open('tel:1720'),
        child: const Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Text('التطبيق ليس مصدراً رسمياً. للتأكد اتصل بغرفة التحكم المروري: 1720',
              style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.6)),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final style = _style;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: PopScope(
        canPop: !_picking,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _picking = false);
        },
        child: Scaffold(
          body: Stack(children: [
            if (style != null)
              MapLibreMap(
                styleString: style,
                initialCameraPosition: const CameraPosition(target: LatLng(33.862, 35.515), zoom: 11.5),
                minMaxZoomPreference: const MinMaxZoomPreference(6, 18),
                trackCameraPosition: true,
                rotateGesturesEnabled: false,
                tiltGesturesEnabled: false,
                compassEnabled: false,
                attributionButtonMargins: Point(12, height * .24 + 8),
                onMapCreated: (map) {
                  _map = map;
                  map.onSymbolTapped.add(_onSymbolTap);
                },
                onStyleLoadedCallback: _onStyleLoaded,
                onMapClick: (_, at) {
                  if (_picking) _map?.animateCamera(CameraUpdate.newLatLng(at));
                },
              ),
            if (_picking)
              IgnorePointer(
                child: Center(
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0x33C9201C),
                      border: Border.all(color: Sign.red, width: 3),
                    ),
                    child: const Center(child: CircleAvatar(radius: 4, backgroundColor: Sign.red)),
                  ),
                ),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                  if (!_picking) _verdict(),
                  if (_testMode)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration:
                          BoxDecoration(color: Sign.amber, borderRadius: BorderRadius.circular(8)),
                      child: const Text('وضع التجربة: التبليغات على هاتفك فقط',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    ),
                ]),
              ),
            ),
            if (_picking)
              Align(
                alignment: Alignment.bottomCenter,
                child: ReportPanel(
                    onCancel: () => setState(() => _picking = false), onSend: _submit),
              )
            else
              DraggableScrollableSheet(
                initialChildSize: .24,
                minChildSize: .15,
                maxChildSize: .72,
                snap: true,
                snapSizes: const [.24, .5],
                builder: (_, scroll) => Material(
                  elevation: 12,
                  color: Colors.white,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  child: _list(scroll),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
