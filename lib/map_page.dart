import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'models.dart';

const _red = Color(0xFFC62828);
const _orange = Color(0xFFE65100);
const _green = Color(0xFF2E7D32);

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
    } catch (_) {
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
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open(String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)
        .catchError((_) => false);
    if (!ok && mounted) _say('تعذّر فتح الرابط');
  }

  void _startReport() {
    if (!Api.reportsEnabled) {
      _say('التبليغ غير مفعّل بعد');
      return;
    }
    setState(() => _picking = true);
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
      Directionality(textDirection: TextDirection.ltr, child: Text(p.title)),
      Text('نُشر ${timeAgo(p.publishedAt)}. الموقع على الخريطة تقريبي.'),
      FilledButton(onPressed: () => _open(p.url), child: Text('الخبر على ${p.source}')),
    ]);
  }

  void _showReport(UserReport r) {
    final theme = Theme.of(context).textTheme;
    void vote(bool closed) {
      Navigator.pop(context);
      _send(() => Api.vote(r.id, closed: closed), 'شكراً على التأكيد');
    }

    _sheet([
      Text('طريق مقطوعة: ${reasons[r.reason] ?? ''}', style: theme.titleLarge),
      Text(
        r.isConfirmed ? 'أكّدها ${r.confirmations} أشخاص' : 'غير مؤكدة بعد (${r.confirmations} من 3)',
        style: theme.titleMedium?.copyWith(color: r.isConfirmed ? _red : _orange),
      ),
      Text('آخر تأكيد ${timeAgo(r.lastAt)}'),
      Row(spacing: 12, children: [
        Expanded(
            child: FilledButton(
                onPressed: () => vote(true), child: const Text('ما زالت مقطوعة'))),
        Expanded(
            child: OutlinedButton(onPressed: () => vote(false), child: const Text('فُتحت'))),
      ]),
    ]);
  }

  Marker _marker(double lat, double lng, Color color, IconData icon, String label, VoidCallback onTap) =>
      Marker(
        point: LatLng(lat, lng),
        width: 48,
        height: 48,
        child: Semantics(
          button: true,
          label: label,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Center(
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black38)],
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
            ),
          ),
        ),
      );

  Widget _status() {
    final now = DateTime.now();
    final news = _news;
    final String text;
    var warn = false;
    if (_picking) {
      text = 'اضغط على مكان الطريق المقطوعة';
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
    final points = (_news?.points ?? const <NewsPoint>[]).where((p) => p.expiresAt.isAfter(now));
    final alerts =
        (_news?.alerts ?? const <NewsAlert>[]).where((a) => a.expiresAt.isAfter(now)).toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('فيي أوصل؟'),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Stack(children: [
        FlutterMap(
          options: MapOptions(
            initialCenter: const LatLng(33.872, 35.515),
            initialZoom: 12,
            minZoom: 7,
            maxZoom: 18,
            onTap: (_, at) => _onMapTap(at),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.feyyeousal.feyye_ousal',
            ),
            MarkerLayer(markers: [
              for (final p in points)
                _marker(p.lat, p.lng, p.isClosed ? _red : _green,
                    p.isClosed ? Icons.block : Icons.check, p.name, () => _showPoint(p)),
              for (final r in _reports)
                _marker(r.lat, r.lng, r.isConfirmed ? _red : _orange, Icons.person,
                    'تبليغ من مستخدم', () => _showReport(r)),
            ]),
            SimpleAttributionWidget(
              source: const Text('OpenStreetMap contributors'),
              onTap: () => _open('https://www.openstreetmap.org/copyright'),
            ),
          ],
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
                        textDirection: TextDirection.ltr,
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
