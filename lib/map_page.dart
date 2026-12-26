import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'map_style.dart';
import 'models.dart';
import 'search.dart';
import 'theme.dart';
import 'trip.dart';
import 'widgets.dart';

TextDirection _direction(String s) =>
    RegExp(r'[\u0600-\u06FF]').hasMatch(s) ? TextDirection.rtl : TextDirection.ltr;

enum _Picking { none, report, home, work }

/// 2ate3 3a tari2 l shakhes aw 2arib menno.
typedef _Block = ({Hit hit, bool sure, String name, String when, Object item, VoidCallback open});

const _appLink =
    'https://github.com/zaitounali989-blip/feyye-ousal-/releases/download/latest/feyye-ousal.apk';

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
  bool _failed = false, _loading = false, _planning = false, _testMode = false;
  Timer? _timer;
  _Picking _pick = _Picking.none;
  bool get _picking => _pick != _Picking.none;
  Trip? _trip;
  Spot? _home, _me;
  bool _locating = false;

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
    Trip.load().then((t) {
      if (!mounted || t == null) return;
      setState(() => _trip = t);
      _draw();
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
      _pick = _Picking.none;
      if (!_testMode) _tests.clear();
    });
    _draw();
  }

  void _startReport() {
    setState(() {
      if (!Api.reportsEnabled) _testMode = true;
      _pick = _Picking.report;
    });
    _zoomForPicking();
  }

  /// Bas ykbos l zerr. L mawke3 byeb2a 3al telephone.
  Future<void> _locate() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return _say('الموقع مطفأ في الهاتف. شغّله ثم حاول مجدداً');
      }
      var allowed = await Geolocator.checkPermission();
      if (allowed == LocationPermission.denied) allowed = await Geolocator.requestPermission();
      if (allowed == LocationPermission.denied || allowed == LocationPermission.deniedForever) {
        return _say('اسمح للتطبيق باستعمال الموقع من إعدادات الهاتف');
      }
      final at = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      if (!mounted) return;
      setState(() => _me = (lat: at.latitude, lng: at.longitude));
      _draw();
      await _map?.animateCamera(
          CameraUpdate.newLatLngZoom(LatLng(at.latitude, at.longitude), 15.5));
      // L tashwish 3al GPS bi Lebnen momken y7ott l shakhes b matra7 tene.
      if (at.accuracy > 150) _say('الموقع تقريبي. حرّك الخريطة إذا لزم');
    } catch (e) {
      debugPrint('locate: $e');
      if (mounted) _say('تعذّر تحديد موقعك. حاول في مكان مكشوف');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  /// Men 2arib la yen7att l dabbous bel mawke3 l mazbout.
  void _zoomForPicking() {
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
        _pick = _Picking.none;
        _tests.add(UserReport.test(
            id: --_testId, lat: at.latitude, lng: at.longitude, reason: reason, road: road));
      });
      _draw();
      _say('تجربة على هاتفك فقط. اضغط على العلامة لتأكيدها');
      return;
    }
    setState(() => _pick = _Picking.none);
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

  // ---- Trip ----

  void _startTrip() {
    setState(() => _pick = _Picking.home);
    _zoomForPicking();
  }

  Future<void> _placeSpot() async {
    final at = _map?.cameraPosition?.target;
    if (at == null) return _say('انتظر حتى تظهر الخريطة');
    final spot = (lat: at.latitude, lng: at.longitude);
    if (_pick == _Picking.home) {
      setState(() {
        _home = spot;
        _pick = _Picking.work;
      });
      return;
    }
    final home = _home!;
    if (metersBetween(home.lat, home.lng, spot.lat, spot.lng) < 300) {
      return _say('العمل قريب جداً من البيت. حرّك الخريطة إلى مكان عملك');
    }
    setState(() => _planning = true);
    try {
      final trip = await Trip.plan(home, spot);
      await trip.save();
      if (!mounted) return;
      setState(() {
        _trip = trip;
        _pick = _Picking.none;
      });
      _draw();
      _showRoute(trip);
      _say(trip.routes.length > 1
          ? 'هل هذه طريقك؟ إن لم تكن، اضغط «طريق أخرى»'
          : 'حُفظت طريقك');
    } catch (e) {
      debugPrint('trip: $e');
      if (mounted) _say('تعذّر حساب الطريق. تأكد من الإنترنت وحاول مجدداً');
    } finally {
      if (mounted) setState(() => _planning = false);
    }
  }

  void _showRoute(Trip trip) {
    final lats = [for (final p in trip.route) p[0]], lngs = [for (final p in trip.route) p[1]];
    final height = MediaQuery.sizeOf(context).height;
    _map?.animateCamera(CameraUpdate.newLatLngBounds(
        LatLngBounds(
            southwest: LatLng(lats.reduce(min), lngs.reduce(min)),
            northeast: LatLng(lats.reduce(max), lngs.reduce(max))),
        left: 40,
        right: 40,
        top: height * .27,
        bottom: height * .32));
  }

  Future<void> _otherRoute() async {
    final trip = _trip!.next();
    setState(() => _trip = trip);
    _draw();
    _showRoute(trip);
    await trip.save();
  }

  Future<void> _deleteTrip() async {
    setState(() => _trip = null);
    _draw();
    await Trip.clear();
  }

  /// Kel li 3a l tari2 aw 2arib menna, l a2wa awwal.
  List<_Block> _blocks(Trip trip) {
    final out = <_Block>[];
    for (final p in _points.where((p) => p.isClosed)) {
      final hit = hitOn(trip.route, lat: p.lat, lng: p.lng, road: p.road, isArea: p.isArea);
      if (hit != null) out.add((hit: hit, sure: true, name: p.name, when: '${p.source}، ${timeAgo(p.publishedAt)}', item: p, open: () => _showPoint(p)));
    }
    for (final r in [..._reports, ..._tests]) {
      final hit = hitOn(trip.route, lat: r.lat, lng: r.lng, road: r.road);
      if (hit != null) {
        out.add((
          hit: hit,
          sure: r.isConfirmed,
          name: 'طريق مقطوعة: ${reasons[r.reason] ?? ''}',
          when: '${r.isTest ? 'تجربة، ' : ''}${_confirmations(r)}، ${timeAgo(r.lastAt)}',
          item: r,
          open: () => _showReport(r)
        ));
      }
    }
    int rank(_Block b) => (b.hit == Hit.onRoute ? 0 : 2) + (b.sure ? 0 : 1);
    return out..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  // ---- Share ----

  Future<void> _whatsApp(String title, String source, DateTime at, double lat, double lng,
      {String? url}) {
    String two(int n) => n.toString().padLeft(2, '0');
    final t = at.toLocal();
    final text = [
      title,
      '$source، ${t.day}/${t.month} الساعة ${two(t.hour)}:${two(t.minute)}',
      'المكان (تقريبي): https://maps.google.com/?q=${lat.toStringAsFixed(4)},${lng.toStringAsFixed(4)}',
      if (url != null) 'الخبر: $url',
      '',
      'تأكد قبل أن تنطلق. من تطبيق «فيي أوصل؟»: $_appLink',
    ].join('\n');
    return _open('https://wa.me/?text=${Uri.encodeComponent(text)}');
  }

  Widget _shareButton(VoidCallback onPressed) => OutlinedButton.icon(
      onPressed: onPressed, icon: const Icon(Icons.share), label: const Text('أرسل على واتساب'));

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
          final pts = densify([
            for (final c in line.cast<List>()) [(c[1] as num).toDouble(), (c[0] as num).toDouble()],
          ], 15);
          for (final q in pts) {
            final d = metersBetween(at.latitude, at.longitude, q[0], q[1]);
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
          .where((q) => metersBetween(center.latitude, center.longitude, q[0], q[1]) < 300)
          .toList();
      return (center, near.length > 1 ? [near] : const <List<List<double>>>[]);
    } catch (e) {
      debugPrint('snap: $e');
      return (at, const <List<List<double>>>[]);
    }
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
    await map.addImage('home', await _image(null, ratio, icon: Icons.home));
    await map.addImage('work', await _image(null, ratio, icon: Icons.work));
    await map.addImage('me', await _dot(ratio));
    await map.setSymbolIconAllowOverlap(true);
    _styleReady = true;
    _draw();
  }

  static Future<Uint8List> _dot(double ratio) async {
    const c = Offset(14, 14);
    final recorder = ui.PictureRecorder();
    Canvas(recorder)
      ..scale(ratio)
      ..drawCircle(c, 14, Paint()..color = const Color(0x400B84FF))
      ..drawCircle(c, 9, Paint()..color = Colors.white)
      ..drawCircle(c, 6.5, Paint()..color = const Color(0xFF0B84FF));
    final px = (28 * ratio).ceil();
    final image = await recorder.endRecording().toImage(px, px);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  static Future<Uint8List> _image(Mark? mark, double ratio, {IconData? icon}) async {
    const size = 34.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(ratio)
      ..drawCircle(const Offset(size / 2 + 2, size / 2 + 3), size / 2, Paint()..color = Colors.black26)
      ..translate(2, 2);
    if (mark != null) {
      MarkPainter.draw(canvas, size, mark);
    } else if (icon != null) {
      const c = Offset(size / 2, size / 2);
      canvas.drawCircle(c, size / 2, Paint()..color = Sign.blue);
      canvas.drawCircle(c, size / 2 - 2.5, Paint()..color = Colors.white);
      final glyph = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
            text: String.fromCharCode(icon.codePoint),
            style: TextStyle(fontFamily: icon.fontFamily, fontSize: 20, color: Sign.blue)),
      )..layout();
      glyph.paint(canvas, c - Offset(glyph.width / 2, glyph.height / 2));
    }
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
    final trip = _trip;
    final path = [
      if (trip != null)
        LineOptions(
            geometry: [for (final p in trip.route) LatLng(p[0], p[1])],
            lineColor: '#0B4EA2',
            lineWidth: 5,
            lineOpacity: .75,
            lineJoin: 'round'),
    ];
    if (trip != null) {
      for (final (spot, icon) in [(trip.home, 'home'), (trip.work, 'work')]) {
        symbols.add(SymbolOptions(geometry: LatLng(spot.lat, spot.lng), iconImage: icon));
        data.add({'kind': icon});
      }
    }
    if (_me case final me?) {
      symbols.add(SymbolOptions(geometry: LatLng(me.lat, me.lng), iconImage: 'me'));
      data.add({'kind': 'me'});
    }
    await map.clearLines();
    await map.clearSymbols();
    if (path.isNotEmpty || casings.isNotEmpty) await map.addLines([...path, ...casings, ...lines]);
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
        if (live)
          _shareButton(() => _whatsApp(
              p.isClosed ? '🔴 ${p.name}: مقطوعة' : '🟢 ${p.name}: أعيد فتحها',
              'بحسب ${p.source}',
              p.publishedAt,
              p.lat,
              p.lng,
              url: p.url)),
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
      // B wad3 l tajribe ma byetla3 shi 3al server.
      if (_testMode) {
        _say('هذا تبليغ حقيقي. أوقف وضع التجربة لتؤكده');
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
        if (!r.isTest)
          _shareButton(() => _whatsApp(
              '${r.isConfirmed ? '🔴' : '🟡'} طريق مقطوعة: ${reasons[r.reason] ?? ''}',
              r.isConfirmed ? 'أكّدها ${r.confirmations} أشخاص' : 'تبليغ غير مؤكد',
              r.lastAt,
              r.lat,
              r.lng)),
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
    final answer = news == null || news.isStale(now) ? null : _tripAnswer(closed, checked);
    return RoadSign(
      color: answer?.color ?? color,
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
            Text(answer?.title ?? title, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w700, height: 1.3)),
            if (answer?.detail ?? detail case final d?)
              Text(d, style: const TextStyle(fontSize: 14, height: 1.5)),
          ]),
        ),
      ),
    );
  }

  /// Jaweb "Feyye ousal?" bas ykoun fi bayt w shoghol.
  ({Color color, String title, String detail})? _tripAnswer(int closed, String? checked) {
    final trip = _trip;
    if (trip == null) return null;
    final blocks = _blocks(trip);
    final all = [
      if (closed > 0) 'في لبنان: ${closedCount(closed)}',
      if (_failed) 'تعذّر التحديث، قد تكون المعلومات قديمة' else if (checked != null) checked,
    ].join('. ');
    if (blocks.isEmpty) {
      return (
        color: Sign.blue,
        title: 'لا خبر عن قطع على طريقك',
        detail: 'هذا لا يعني أنها سالكة. $all'
      );
    }
    final b = blocks.first;
    final sure = b.hit == Hit.onRoute && b.sure;
    return (
      color: sure ? Sign.red : const Color(0xFF9A5B00),
      title: switch (b) {
        (hit: Hit.onRoute, sure: true, name: _, open: _, when: _, item: UserReport()) => 'طريقك مقطوعة',
        (hit: Hit.onRoute, sure: true, :final name, open: _, when: _, item: _) => 'قطع على طريقك: $name',
        (hit: Hit.onRoute, sure: false, name: _, open: _, when: _, item: _) => 'تبليغ غير مؤكد على طريقك',
        (hit: Hit.near, sure: _, name: _, open: _, when: _, item: UserReport()) => 'تبليغ عن قطع قريب من طريقك',
        (hit: Hit.near, sure: _, :final name, open: _, when: _, item: _) => 'قطع قريب من طريقك: $name',
      },
      detail: blocks.length > 1 ? 'و${blocks.length - 1} غيره على طريقك أو قربها. $all' : all
    );
  }

  Widget _tripTile() {
    final trip = _trip;
    if (trip == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: OutlinedButton.icon(
            onPressed: _startTrip,
            icon: const Icon(Icons.home_work_outlined),
            label: const Text('حدّد بيتك وعملك')),
      );
    }
    final blocks = _blocks(trip);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 8, 0),
        child: Row(children: [
          const Expanded(
              child: Text('طريقك بين البيت والعمل',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          if (trip.routes.length > 1)
            TextButton(onPressed: _otherRoute, child: const Text('طريق أخرى')),
          PopupMenuButton<VoidCallback>(
            tooltip: 'خيارات الطريق',
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(value: () => _showRoute(trip), child: const Text('أظهرها على الخريطة')),
              PopupMenuItem(value: _startTrip, child: const Text('غيّر البيت والعمل')),
              PopupMenuItem(value: _deleteTrip, child: const Text('احذفها من الهاتف')),
            ],
          ),
        ]),
      ),
      if (blocks.isEmpty)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text('لا خبر عن قطع عليها أو قربها.',
              style: TextStyle(fontSize: 14, color: Sign.muted)),
        ),
      for (final b in blocks)
        RoadRow(
          mark: b.sure ? Mark.closed : Mark.pending,
          title: b.name,
          subtitle: '${b.hit == Hit.onRoute ? 'على طريقك' : 'قرب طريقك'}، ${b.when}',
          onTap: b.open,
        ),
    ]);
  }

  Widget _list(ScrollController scroll) {
    final now = DateTime.now();
    // Li 3a tari2ak byotla3o fo2, fa ma mnkarreron hon.
    final trip = _trip;
    final mine = {if (trip != null) for (final b in _blocks(trip)) b.item};
    final points = _points.where((p) => !mine.contains(p)).toList();
    final reports = [..._reports, ..._tests].where((r) => !mine.contains(r)).toList();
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
      _tripTile(),
      if (trip == null && points.isEmpty && reports.isEmpty && alerts.isEmpty)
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
          if (!didPop) setState(() => _pick = _Picking.none);
        },
        child: Scaffold(
          // L keyboard byotla3 fo2 l map, w ma bi zi7a.
          resizeToAvoidBottomInset: false,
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
                      color: Colors.white54,
                      border: Border.all(
                          color: _pick == _Picking.report ? Sign.red : Sign.blue, width: 3),
                    ),
                    child: Center(
                        child: CircleAvatar(
                            radius: 4,
                            backgroundColor:
                                _pick == _Picking.report ? Sign.red : Sign.blue)),
                  ),
                ),
              ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Column(mainAxisSize: MainAxisSize.min, spacing: 8, children: [
                  if (!_picking) _verdict(),
                  if (_pick == _Picking.home || _pick == _Picking.work)
                    PlaceSearch(
                      key: ValueKey(_pick),
                      hint: _pick == _Picking.home ? 'ابحث عن بيتك' : 'ابحث عن مكان عملك',
                      onPick: (p) => _map?.animateCamera(CameraUpdate.newLatLngZoom(
                          LatLng(p.spot.lat, p.spot.lng), p.zoom)),
                    ),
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
            if (MediaQuery.viewInsetsOf(context).bottom == 0)
              PositionedDirectional(
                end: 12,
                bottom: height * (_picking ? .36 : .26),
                child: FloatingActionButton.small(
                  tooltip: 'موقعي',
                  backgroundColor: Colors.white,
                  foregroundColor: Sign.blue,
                  onPressed: _locate,
                  child: _locating
                      ? const SizedBox.square(
                          dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                      : const Icon(Icons.my_location),
                ),
              ),
            if (_picking && MediaQuery.viewInsetsOf(context).bottom > 0)
              const SizedBox.shrink()
            else if (_picking)
              Align(
                alignment: Alignment.bottomCenter,
                child: _pick == _Picking.report
                    ? ReportPanel(
                        onCancel: () => setState(() => _pick = _Picking.none), onSend: _submit)
                    : SpotPanel(
                        isHome: _pick == _Picking.home,
                        busy: _planning,
                        onCancel: () => setState(() => _pick = _Picking.none),
                        onPlace: _placeSpot),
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
