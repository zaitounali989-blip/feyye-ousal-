import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'models.dart';

// OpenFreeMap: free, bala API key.
const _style = 'https://tiles.openfreemap.org/styles/liberty';

const _red = Color(0xFFC62828);
const _orange = Color(0xFFE65100);
const _green = Color(0xFF2E7D32);

TextDirection _direction(String s) =>
    RegExp(r'[\u0600-\u06FF]').hasMatch(s) ? TextDirection.rtl : TextDirection.ltr;

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  NewsData? _news;
  List<UserReport> _reports = const [];
  bool _failed = false;
  bool _loading = false;
  bool _picking = false;
  bool _testMode = false;
  int _testId = 0;
  final List<UserReport> _tests = [];
  MapLibreMapController? _map;
  bool _styleReady = false;
  Future<void> _drawing = Future.value();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(minutes: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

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

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!ok && mounted) _say('تعذّر فتح الرابط');
  }

  void _startReport() {
    if (!_testMode && !Api.reportsEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: const Text('التبليغ للجميع غير مفعّل بعد'),
        action: SnackBarAction(label: 'وضع التجربة', onPressed: _toggleTest),
      ));
      return;
    }
    setState(() => _picking = true);
  }

  void _toggleTest() {
    setState(() {
      _testMode = !_testMode;
      _picking = false;
      if (!_testMode) _tests.clear();
    });
    _draw();
  }

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null) return;
    // Map absat: bala ma7allet w bala binayet 3D.
    for (final id in (await map.getLayerIds()).cast<String>()) {
      if (id.contains('poi') || id.contains('3d')) await map.setLayerVisibility(id, false);
    }
    if (!mounted) return;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    const icons = {
      'closed': (_red, Icons.block),
      'open': (_green, Icons.check),
      'confirmed': (_red, Icons.person),
      'pending': (_orange, Icons.person),
    };
    for (final e in icons.entries) {
      await map.addImage(e.key, await _pin(e.value.$1, e.value.$2, ratio));
    }
    await map.setSymbolIconAllowOverlap(true);
    _styleReady = true;
    _draw();
  }

  static Future<Uint8List> _pin(Color color, IconData icon, double ratio) async {
    const size = 40.0;
    const center = Offset(size / 2, size / 2);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio);
    canvas.drawCircle(center.translate(0, 1), 19, Paint()..color = Colors.black26);
    canvas.drawCircle(center, 18, Paint()..color = Colors.white);
    canvas.drawCircle(center, 15.5, Paint()..color = color);
    final glyph = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(fontFamily: icon.fontFamily, fontSize: 21, color: Colors.white),
      ),
    )..layout();
    glyph.paint(canvas, center - Offset(glyph.width / 2, glyph.height / 2));
    final px = (size * ratio).ceil();
    final image = await recorder.endRecording().toImage(px, px);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  /// Rasmet l markers wa7de wara l tenye, la ma yetkarraro.
  void _draw() {
    _drawing = _drawing.then((_) => _drawNow()).catchError((Object e) => debugPrint('draw: $e'));
  }

  Future<void> _drawNow() async {
    final map = _map;
    if (map == null || !_styleReady || !mounted) return;
    final now = DateTime.now();
    final options = <SymbolOptions>[];
    final data = <Map<String, dynamic>>[];
    void add(double lat, double lng, String icon, String kind, int index) {
      options.add(SymbolOptions(geometry: LatLng(lat, lng), iconImage: icon));
      data.add({'kind': kind, 'index': index});
    }

    _shownPoints = [
      for (final p in _news?.points ?? const <NewsPoint>[])
        if (p.expiresAt.isAfter(now)) p,
    ];
    _shownReports = [..._reports, ..._tests];
    for (final (i, p) in _shownPoints.indexed) {
      add(p.lat, p.lng, p.isClosed ? 'closed' : 'open', 'news', i);
    }
    for (final (i, r) in _shownReports.indexed) {
      add(r.lat, r.lng, r.isConfirmed ? 'confirmed' : 'pending', 'report', i);
    }
    await map.clearSymbols();
    if (options.isNotEmpty) await map.addSymbols(options, data);
  }

  List<NewsPoint> _shownPoints = const [];
  List<UserReport> _shownReports = const [];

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

  Future<void> _onMapTap(LatLng at) async {
    if (!_picking) return;
    setState(() => _picking = false);
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('لماذا الطريق مقطوعة؟', style: Theme.of(context).textTheme.titleLarge),
          for (final e in reasons.entries)
            ListTile(title: Text(e.value), onTap: () => Navigator.pop(context, e.key)),
        ]),
      ),
    );
    if (reason == null) return;
    if (_testMode) {
      setState(() => _tests.add(UserReport.test(
          id: --_testId, lat: at.latitude, lng: at.longitude, reason: reason)));
      _draw();
      _say('تجربة على هاتفك فقط. اضغط على العلامة لتأكيدها أو فتحها');
      return;
    }
    await _send(() => Api.submit(at.latitude, at.longitude, reason), 'شكراً، وصل التبليغ');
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

  void _sheet(List<Widget> children) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: children,
            ),
          ),
        ),
      );

  void _showPoint(NewsPoint p) {
    final theme = Theme.of(context).textTheme;
    final live = p.expiresAt.isAfter(DateTime.now());
    _sheet([
      Text(p.name, style: theme.titleLarge),
      Text(
        !live
            ? 'انتهت صلاحية هذه المعلومة'
            : p.isClosed
                ? 'مقطوعة بحسب ${p.source}'
                : 'أعيد فتحها بحسب ${p.source}',
        style: theme.titleMedium?.copyWith(color: p.isClosed ? _red : _green),
      ),
      if (p.isArea) const Text('الخبر يذكر المنطقة، لا طريقاً محددة'),
      Text(p.title, textDirection: _direction(p.title)),
      Text('نُشر ${timeAgo(p.publishedAt)}. الموقع على الخريطة تقريبي.'),
      FilledButton(onPressed: () => _open(p.url), child: Text('الخبر على ${p.source}')),
    ]);
  }

  void _showReport(UserReport r) {
    final theme = Theme.of(context).textTheme;
    void vote(bool closed) {
      Navigator.pop(context);
      if (r.isTest) {
        setState(() {
          final i = _tests.indexWhere((t) => t.id == r.id);
          if (i < 0) return;
          closed ? _tests[i] = r.confirmedOnceMore() : _tests.removeAt(i);
        });
        _draw();
        return;
      }
      _send(() => Api.vote(r.id, closed: closed), 'شكراً على التأكيد');
    }

    _sheet([
      Text('طريق مقطوعة: ${reasons[r.reason] ?? ''}', style: theme.titleLarge),
      Text(
        r.isConfirmed ? 'أكّدها ${r.confirmations} أشخاص' : 'غير مؤكدة بعد (${r.confirmations} من 3)',
        style: theme.titleMedium?.copyWith(color: r.isConfirmed ? _red : _orange),
      ),
      Text('آخر تأكيد ${timeAgo(r.lastAt)}'),
      if (r.isTest) const Text('تجربة: كل ضغطة تأكيد تُحسب كشخص جديد'),
      Row(spacing: 12, children: [
        Expanded(
            child: FilledButton(
                onPressed: () => vote(true), child: const Text('ما زالت مقطوعة'))),
        Expanded(
            child: OutlinedButton(onPressed: () => vote(false), child: const Text('فُتحت'))),
      ]),
    ]);
  }

  Widget _status() {
    final now = DateTime.now();
    final news = _news;
    final String text;
    var warn = false;
    if (_picking) {
      text = 'اضغط على مكان الطريق المقطوعة';
    } else if (_testMode) {
      text = 'وضع التجربة: التبليغات على هاتفك فقط، ولا يراها أحد';
      warn = true;
    } else if (news == null) {
      text = _failed ? 'تعذّر تحميل الأخبار. تأكد من الإنترنت' : 'جارٍ تحميل الأخبار...';
      warn = _failed;
    } else if (news.isStale(now)) {
      text = news.lastSuccessAt == null
          ? 'لا معلومات من الأخبار حالياً'
          : 'الأخبار قديمة: آخر تحديث ${timeAgo(news.lastSuccessAt!, now)}';
      warn = true;
    } else if (_failed) {
      text = 'تعذّر التحديث. قد تكون المعلومات قديمة';
      warn = true;
    } else {
      final n = news.points.where((p) => p.isClosed && p.expiresAt.isAfter(now)).length +
          _reports.length;
      // Ma mn2oul "salke" abadan: 3adam wjoud khabar mesh ya3ne tari2 mafto7a.
      text = n == 0
          ? 'لا معلومات عن طرقات مقطوعة. هذا لا يعني أنها سالكة'
          : 'مواقع مقطوعة أو مبلّغ عنها: $n. آخر تحديث ${timeAgo(news.lastSuccessAt!, now)}';
    }
    return Card(
      color: warn ? const Color(0xFFFFF3E0) : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(spacing: 8, children: [
          Icon(warn ? Icons.warning_amber : Icons.info_outline, color: warn ? _orange : null),
          Expanded(child: Text(text)),
          if (_picking)
            TextButton(
                onPressed: () => setState(() => _picking = false), child: const Text('إلغاء')),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final alerts =
        (_news?.alerts ?? const <NewsAlert>[]).where((a) => a.expiresAt.isAfter(now)).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('فيي أوصل؟'),
        actions: [
          IconButton(
            tooltip: 'وضع التجربة',
            isSelected: _testMode,
            onPressed: _toggleTest,
            icon: const Icon(Icons.science_outlined),
            selectedIcon: const Icon(Icons.science, color: _orange),
          ),
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Stack(children: [
        MapLibreMap(
          styleString: _style,
          initialCameraPosition:
              const CameraPosition(target: LatLng(33.872, 35.515), zoom: 11.5),
          minMaxZoomPreference: const MinMaxZoomPreference(6, 18),
          rotateGesturesEnabled: false,
          tiltGesturesEnabled: false,
          compassEnabled: false,
          onMapCreated: (map) {
            _map = map;
            map.onSymbolTapped.add(_onSymbolTap);
          },
          onStyleLoadedCallback: _onStyleLoaded,
          onMapClick: (_, at) => _onMapTap(at),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _status(),
              for (final a in alerts.take(2))
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.campaign, color: _red),
                    title: Text(a.title,
                        textDirection: _direction(a.title),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    subtitle: Text('${a.source}، ${timeAgo(a.publishedAt, now)}. المواقع في الخبر'),
                    onTap: () => _open(a.url),
                  ),
                ),
            ]),
          ),
        ),
      ]),
      floatingActionButton: _picking
          ? null
          : FloatingActionButton.extended(
              onPressed: _startReport,
              icon: const Icon(Icons.add_alert),
              label: const Text('طريق مقطوعة'),
            ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      bottomNavigationBar: const SafeArea(
        child: Padding(
          padding: EdgeInsets.all(8),
          child: Text('ليس مصدراً رسمياً. للتأكد: غرفة التحكم المروري 1720',
              textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
