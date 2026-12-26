import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:geolocator/geolocator.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:url_launcher/url_launcher.dart';

import 'alerts.dart';
import 'api.dart';
import 'directions.dart';
import 'history.dart';
import 'map_style.dart';
import 'models.dart';
import 'net.dart';
import 'search.dart';
import 'settings.dart';
import 'theme.dart';
import 'trip.dart';
import 'update.dart';
import 'widgets.dart';

TextDirection _direction(String s) =>
    RegExp(r'[\u0600-\u06FF]').hasMatch(s) ? TextDirection.rtl : TextDirection.ltr;

enum _Picking { none, report, home, work, to, from }

/// 2ate3 3a tari2 l shakhes aw 2arib menno.
typedef _Block = ({Hit hit, bool sure, String name, String when, Object item, VoidCallback open});

const _appLink =
    'https://github.com/zaitounali989-blip/feyye-ousal-/releases/download/latest/feyye-ousal.apk';

class MapPage extends StatefulWidget {
  const MapPage({super.key, required this.dark, required this.lang});

  final bool dark;
  final AppLang lang;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  NewsData? _news;
  List<UserReport> _reports = [];
  final List<UserReport> _tests = [];
  int _testId = 0;
  bool _failed = false, _offline = false, _fresh = false, _loading = false, _planning = false, _testMode = false;
  Timer? _timer, _retry;
  AppUpdate? _update;
  bool _alerts = false;
  late final AppLifecycleListener _life;
  Set<String> _seenMarks = {};
  _Picking _pick = _Picking.none;
  bool get _picking => _pick != _Picking.none;
  Trip? _trip;
  Spot? _home, _me, _to;
  Directions? _dirs;
  Place? _found;
  final _panel = DraggableScrollableController();

  /// 7ajm l lawha bel awwal, men toul l shashe.
  static const _peek = .34;
  static const _warn = Color(0xFF9A5B00);

  /// L tari2 li 3am nfarjiya: l directions awwal, w iza ma fi, l bayt w l shoghol.
  List<List<double>>? get _active => _dirs?.route ?? _trip?.route;
  bool _locating = false;

  String? _style;
  int _styleTurn = 0, _styleKey = 0;
  CameraPosition _camera = CameraPosition(target: LatLng(33.838, 35.515), zoom: 11.5);
  History? _history;
  final _tts = FlutterTts();
  bool _speaking = false;
  MapLibreMapController? _map;
  bool _styleReady = false;
  List<String> _roadLayers = [];
  Future<void> _drawing = Future.value();
  List<NewsPoint> _shownPoints = [];
  List<UserReport> _shownReports = [];

  @override
  void initState() {
    super.initState();
    _loadStyle();
    _tts
      ..setCompletionHandler(_stoppedSpeaking)
      ..setCancelHandler(_stoppedSpeaking)
      ..setErrorHandler((_) => _stoppedSpeaking());
    _loadHistory();
    Trip.load().then((t) {
      if (!mounted || t == null) return;
      setState(() => _trip = t);
      _draw();
      _markSeen();
    });
    // Kabset l tanbih btefta7 l app: lezem yfarje l jdid deghre.
    _life = AppLifecycleListener(onResume: _refresh);
    Alerts.isOn().then((on) {
      if (mounted && on) setState(() => _alerts = true);
    });
    Alerts.resume().catchError((Object e) => debugPrint('alerts: $e'));
    if (settings.startTrip) {
      settings.startTrip = false;
      _pick = _Picking.home;
    }
    _showSaved();
    _refresh();
    _checkUpdate();
    _timer = Timer.periodic(const Duration(minutes: 2), (t) {
      _refresh();
      if (t.tick % 180 == 0) _checkUpdate();
      if (t.tick % 5 == 0) _loadHistory();
    });
  }

  /// Awwal shi l akhbar l ma7fouza, w ba3da l jdide bas tousal.
  Future<void> _showSaved() async {
    try {
      final (news, reports) = await Api.saved();
      if (!mounted || _fresh) return;
      setState(() {
        _news ??= news;
        if (_reports.isEmpty) _reports = reports;
      });
      _draw();
    } catch (e) {
      debugPrint('saved: $e');
    }
  }

  /// Bas lamma l app 2eddem l shakhes: li shefo hon ma mnraje3 mnnabbeh 3anno.
  void _markSeen() {
    final trip = _trip, news = _news;
    final state = WidgetsBinding.instance.lifecycleState;
    if (trip == null || news == null || !_fresh || (state != null && state != AppLifecycleState.resumed)) return;
    Alerts.markSeen(trip, news, _reports).catchError((Object e) => debugPrint('alerts: $e'));
  }

  Future<void> _setAlerts(bool on) async {
    try {
      if (on && !await Alerts.turnOn()) {
        if (mounted) _say(tr('اسمح بالإشعارات من إعدادات الهاتف', 'Allow notifications in your phone settings', 'Autorisez les notifications dans les réglages du téléphone'));
        return;
      }
      if (!on) await Alerts.turnOff();
      if (!mounted) return;
      setState(() => _alerts = on);
      _markSeen();
    } catch (e) {
      debugPrint('alerts: $e');
      if (mounted) _say(tr('تعذّر تشغيل التنبيه', 'Could not turn on alerts', "Impossible d'activer les alertes"));
    }
  }

  Future<void> _checkUpdate() async {
    final update = await AppUpdate.check();
    if (mounted && update != null) setState(() => _update = update);
  }

  @override
  void didUpdateWidget(MapPage old) {
    super.didUpdateWidget(old);
    if (old.dark == widget.dark && old.lang == widget.lang) return;
    // Map jdide bi lawn aw logha jdide, w bi nafs l matra7.
    _camera = _map?.cameraPosition ?? _camera;
    _styleReady = false;
    _map = null;
    _style = null;
    _loadStyle();
    if (_speaking) _tts.stop();
  }

  Future<void> _loadStyle() async {
    final turn = ++_styleTurn;
    final style = await loadStyle(dark: widget.dark, lang: widget.lang.name);
    if (mounted && turn == _styleTurn) {
      setState(() {
        _style = style;
        _styleKey = turn;
      });
    }
  }

  Future<void> _loadHistory() async {
    try {
      final h = await Api.history(31);
      if (mounted) setState(() => _history = h);
    } catch (e) {
      debugPrint('history: $e');
    }
  }

  void _stoppedSpeaking() {
    if (mounted) setState(() => _speaking = false);
  }

  /// By2oul l wad3 bel sawt, metel l lawha bel zabet.
  Future<void> _speak() async {
    if (_speaking) {
      await _tts.stop();
      return _stoppedSpeaking();
    }
    final codes = switch (settings.lang) {
      AppLang.ar => ['ar', 'ar-SA', 'ar-EG', 'ar-XA'],
      AppLang.en => ['en-US', 'en-GB'],
      AppLang.fr => ['fr-FR', 'fr-CA'],
    };
    String? code;
    for (final c in codes) {
      if (await _tts.isLanguageAvailable(c) == true) {
        code = c;
        break;
      }
    }
    if (code == null) {
      return _say(tr('لا صوت عربي على هذا الهاتف. نزّله من إعدادات تحويل النص إلى كلام',
          'This phone has no English voice. Add one in the text-to-speech settings',
          'Pas de voix française sur ce téléphone. Ajoutez-la dans les réglages de synthèse vocale'));
    }
    final answer = _answer();
    final route = _active;
    final names = [
      if (route != null) for (final b in _blocks(route)) b.name,
      if (route == null) for (final p in _points.where((p) => p.isClosed)) p.name,
    ].toSet().take(6);
    await _tts.setLanguage(code);
    if (!mounted) return;
    setState(() => _speaking = true);
    await _tts.speak([answer.title, ...names, ?answer.detail].join('. '));
  }

  @override
  void dispose() {
    _life.dispose();
    _timer?.cancel();
    _retry?.cancel();
    _tts.stop();
    _panel.dispose();
    super.dispose();
  }

  // ---- Data ----

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() => _loading = true);
    NewsData? news;
    List<UserReport>? reports;
    var failed = false, offline = 0;
    try {
      news = await Api.news();
    } catch (e) {
      debugPrint('news: $e');
      failed = true;
      if (isOffline(e)) offline++;
    }
    try {
      reports = await Api.reports();
    } catch (e) {
      failed = true;
      if (isOffline(e)) offline++;
    }
    if (!mounted) return;
    final back = _offline && offline < 2;
    final now = DateTime.now();
    setState(() {
      _loading = false;
      _failed = failed;
      _offline = offline == 2;
      _fresh = _fresh || news != null;
      _news = news ?? _news;
      _reports = reports ??
          _reports.where((r) => now.difference(r.lastAt) < const Duration(hours: 3)).toList();
    });
    _draw();
    if (news != null) _markSeen();
    _retry?.cancel();
    if (_offline) _retry = Timer(const Duration(seconds: 20), _refresh);
    if (back) {
      _loadHistory();
      // L map ma l72et te7mal abel ma yerja3 l internet.
      if (!_styleReady) {
        _map = null;
        _loadStyle();
      }
    }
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
    if (!ok && mounted) _say(tr('تعذّر فتح الرابط', 'Could not open the link', "Impossible d'ouvrir le lien"));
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
    final me = await _position();
    if (me != null) {
      await _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(me.lat, me.lng), 15.5));
    }
  }

  Null _tell(String text) {
    _say(text);
    return null;
  }

  Future<Spot?> _position() async {
    if (_locating) return null;
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return _tell(tr('الموقع مطفأ في الهاتف. شغّله ثم حاول مجدداً', 'Location is off on this phone. Turn it on and try again', 'La localisation est désactivée. Activez-la puis réessayez'));
      }
      var allowed = await Geolocator.checkPermission();
      if (allowed == LocationPermission.denied) allowed = await Geolocator.requestPermission();
      if (allowed == LocationPermission.denied || allowed == LocationPermission.deniedForever) {
        return _tell(tr('اسمح للتطبيق باستعمال الموقع من إعدادات الهاتف', 'Allow location for this app in your phone settings', "Autorisez la localisation pour l'application dans les réglages"));
      }
      final at = await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(
              accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      if (!mounted) return null;
      final me = (lat: at.latitude, lng: at.longitude);
      setState(() => _me = me);
      _draw();
      // L tashwish 3al GPS bi Lebnen momken y7ott l shakhes b matra7 tene.
      if (at.accuracy > 150) _say(tr('الموقع تقريبي. حرّك الخريطة إذا لزم', 'This location is approximate. Move the map if needed', 'Position approximative. Déplacez la carte si besoin'));
      return me;
    } catch (e) {
      debugPrint('locate: $e');
      if (mounted) _say(tr('تعذّر تحديد موقعك. حاول في مكان مكشوف', 'Could not find your location. Try in the open', 'Position introuvable. Essayez à ciel ouvert'));
      return null;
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
    if (target == null) return _say(tr('انتظر حتى تظهر الخريطة', 'Wait for the map to appear', "Attendez l'affichage de la carte"));
    final (at, road) = await _snap(target);
    if (!mounted) return;
    if (_testMode) {
      setState(() {
        _pick = _Picking.none;
        _tests.add(UserReport.test(
            id: --_testId, lat: at.latitude, lng: at.longitude, reason: reason, road: road));
      });
      _draw();
      HapticFeedback.mediumImpact();
      _say(tr('تجربة على هاتفك فقط. اضغط على العلامة لتأكيدها', 'A test on your phone only. Tap the sign to confirm it', 'Un essai sur votre téléphone. Touchez le panneau pour confirmer'));
      return;
    }
    setState(() => _pick = _Picking.none);
    await _send(() => Api.submit(at.latitude, at.longitude, reason, road), tr('شكراً، وصل التبليغ', 'Thank you, report sent', 'Merci, signalement envoyé'));
  }

  Future<void> _send(Future<void> Function() action, String done) async {
    try {
      await action();
      HapticFeedback.mediumImpact();
      if (mounted) _say(done);
      await _refresh();
    } catch (_) {
      if (mounted) _say(tr('لم يصل التبليغ. تأكد من الإنترنت وحاول مجدداً', 'The report was not sent. Check your internet and try again', "Le signalement n'est pas parti. Vérifiez internet et réessayez"));
    }
  }

  // ---- Trip ----

  void _startTrip() {
    setState(() => _pick = _Picking.home);
    _zoomForPicking();
  }

  Future<void> _placeSpot() async {
    final at = _map?.cameraPosition?.target;
    if (at == null) return _say(tr('انتظر حتى تظهر الخريطة', 'Wait for the map to appear', "Attendez l'affichage de la carte"));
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
      return _say(tr('العمل قريب جداً من البيت. حرّك الخريطة إلى مكان عملك', 'Work is too close to home. Move the map to your workplace', 'Le travail est trop près de la maison. Déplacez la carte'));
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
      _markSeen();
      _say(trip.routes.length > 1
          ? tr('هل هذه طريقك؟ إن لم تكن، اضغط «طريق أخرى»', 'Is this your route? If not, tap “Other route”', 'Est-ce votre trajet ? Sinon, touchez « Autre trajet »')
          : tr('حُفظت طريقك', 'Route saved', 'Trajet enregistré'));
    } catch (e) {
      debugPrint('trip: $e');
      if (mounted) _say(tr('تعذّر حساب الطريق. تأكد من الإنترنت وحاول مجدداً', 'Could not work out the route. Check your internet and try again', 'Trajet introuvable. Vérifiez internet et réessayez'));
    } finally {
      if (mounted) setState(() => _planning = false);
    }
  }

  void _showRoute(Trip trip) => _fit(trip.route, bottom: _peek + .06);

  /// Computer aw tablet: l lawha 3al yamin, w l map 7adda.
  bool get _wide => MediaQuery.sizeOf(context).width >= 760;

  void _fit(List<List<double>> route, {required double bottom}) {
    final wide = _wide;
    final lats = [for (final p in route) p[0]], lngs = [for (final p in route) p[1]];
    final height = MediaQuery.sizeOf(context).height;
    _map?.animateCamera(CameraUpdate.newLatLngBounds(
        LatLngBounds(
            southwest: LatLng(lats.reduce(min), lngs.reduce(min)),
            northeast: LatLng(lats.reduce(max), lngs.reduce(max))),
        left: 40,
        right: 40,
        top: wide ? 60 : height * .22,
        bottom: wide ? 60 : height * bottom));
  }

  Future<void> _otherRoute() async {
    final trip = _trip!.next();
    setState(() => _trip = trip);
    _draw();
    _showRoute(trip);
    await trip.save();
    _markSeen();
  }

  Future<void> _deleteTrip() async {
    setState(() => _trip = null);
    _draw();
    await Trip.clear();
    if (_alerts) await _setAlerts(false);
  }

  // ---- Directions ----

  void _startDirections() {
    setState(() {
      _pick = _Picking.to;
      _found = null;
    });
    _zoomForPicking();
  }

  void _closeDirections() {
    setState(() => _dirs = null);
    _draw();
  }

  /// L 2ate3 l akid bas. L tabligh gher l m2akkad mnenabbeh 3anno, w ma mnghayyer l tari2 la ajlo.
  List<Closure> get _closures => [
        for (final p in _points)
          if (p.isClosed && !p.isArea) (lat: p.lat, lng: p.lng, road: p.road),
        for (final r in [..._reports, ..._tests])
          if (r.isConfirmed) (lat: r.lat, lng: r.lng, road: r.road),
      ];

  Future<void> _placeEnd({required bool fromMe}) async {
    final at = _map?.cameraPosition?.target;
    if (at == null) return _say(tr('انتظر حتى تظهر الخريطة', 'Wait for the map to appear', "Attendez l'affichage de la carte"));
    final spot = (lat: at.latitude, lng: at.longitude);
    if (_pick == _Picking.from) return _planDirections(spot, _to!);
    setState(() => _to = spot);
    if (!fromMe) {
      setState(() => _pick = _Picking.from);
      return;
    }
    final me = await _startSpot();
    if (!mounted || _pick != _Picking.to) return;
    if (me == null) return setState(() => _pick = _Picking.from);
    await _planDirections(me, spot);
  }

  /// Mawke3 l shakhes, aw null iza lezem ykhtar b ido.
  Future<Spot?> _startSpot() async {
    final me = await _position();
    if (!mounted || me == null) return null;
    // L tashwish 3al GPS bi 7ott l telephone barrat Lebnen.
    if (me.lat < 33.04 || me.lat > 34.70 || me.lng < 35.05 || me.lng > 36.65) {
      return _tell(tr('الهاتف يحدد موقعك خارج لبنان. اختر نقطة الانطلاق بيدك', 'Your phone places you outside Lebanon. Choose your start by hand', 'Le téléphone vous situe hors du Liban. Choisissez le départ à la main'));
    }
    return me;
  }

  /// Kabse we7de: men hon 3al bayt aw 3al shoghol.
  Future<void> _goSaved(Spot spot, String name) async {
    if (_planning || _locating) return;
    _to = spot;
    _found = Place(name, '', spot, 16);
    final me = await _startSpot();
    if (!mounted || _picking) return;
    if (me == null) return setState(() => _pick = _Picking.from);
    await _planDirections(me, spot);
  }

  void _changeStart(Directions dirs) {
    setState(() {
      _to = dirs.to;
      _found = Place(dirs.name, '', dirs.to, 16);
      _pick = _Picking.from;
    });
    _zoomForPicking();
  }

  String _startName(Spot from) {
    bool at(Spot? s) => s != null && metersBetween(s.lat, s.lng, from.lat, from.lng) < 50;
    if (at(_me)) return tr('موقعي', 'My location', 'Ma position');
    if (at(_trip?.home)) return tr('البيت', 'Home', 'Maison');
    if (at(_trip?.work)) return tr('العمل', 'Work', 'Travail');
    return tr('المكان على الخريطة', 'Place on the map', 'Lieu sur la carte');
  }

  Future<void> _planDirections(Spot from, Spot to) async {
    if (_planning) return;
    if (metersBetween(from.lat, from.lng, to.lat, to.lng) < 200) {
      return _say(tr('نقطة الانطلاق والوجهة قريبتان جداً', 'The start and destination are too close', 'Le départ et la destination sont trop proches'));
    }
    final found = _found?.spot;
    final name = found != null && metersBetween(found.lat, found.lng, to.lat, to.lng) < 300
        ? _found!.name
        : _dirs?.to == to
            ? _dirs!.name
            : tr('المكان على الخريطة', 'Place on the map', 'Lieu sur la carte');
    setState(() => _planning = true);
    try {
      final dirs = await Directions.plan(from, to, name, _closures);
      if (!mounted) return;
      setState(() {
        _dirs = dirs;
        _pick = _Picking.none;
      });
      _draw();
      HapticFeedback.lightImpact();
      _fit(dirs.route, bottom: .54);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_panel.isAttached) {
          _panel.animateTo(.5, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });
    } on NoRoute {
      if (mounted) _say(tr('لا طريق للسيارة بين النقطتين. حرّك الخريطة قليلاً', 'No road by car between these points. Move the map a little', 'Aucune route en voiture entre ces points. Déplacez un peu la carte'));
    } catch (e) {
      debugPrint('directions: $e');
      if (mounted) _say(tr('تعذّر حساب الطريق. تأكد من الإنترنت وحاول مجدداً', 'Could not work out the route. Check your internet and try again', 'Trajet introuvable. Vérifiez internet et réessayez'));
    } finally {
      if (mounted) setState(() => _planning = false);
    }
  }

  void _choose(int i) {
    final dirs = _dirs!.choose(i);
    HapticFeedback.selectionClick();
    setState(() => _dirs = dirs);
    _draw();
    _fit(dirs.route, bottom: .54);
  }

  /// Kel li 3a l tari2 aw 2arib menna, l a2wa awwal.
  List<_Block> _blocks(List<List<double>> route) {
    final out = <_Block>[];
    for (final p in _points.where((p) => p.isClosed)) {
      final hit = hitOn(route, lat: p.lat, lng: p.lng, road: p.road, isArea: p.isArea);
      if (hit != null) out.add((hit: hit, sure: true, name: p.name, when: '${sourceName(p.source)}$sep${timeAgo(p.publishedAt)}', item: p, open: () => _showPoint(p)));
    }
    for (final r in [..._reports, ..._tests]) {
      final hit = hitOn(route, lat: r.lat, lng: r.lng, road: r.road);
      if (hit != null) {
        out.add((
          hit: hit,
          sure: r.isConfirmed,
          name: closedBecause(r.reason),
          when: '${r.isTest ? '${tr('تجربة', 'Test', 'Essai')}$sep' : ''}${_confirmations(r)}$sep${timeAgo(r.lastAt)}',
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
      '$source$sep${t.day}/${t.month} ${two(t.hour)}:${two(t.minute)}',
      '${tr('المكان (تقريبي)', 'Place (approximate)', 'Lieu (approximatif)')}: https://maps.google.com/?q=${lat.toStringAsFixed(4)},${lng.toStringAsFixed(4)}',
      if (url != null) '${tr('الخبر', 'News', 'Info')}: $url',
      '',
      '${tr('تأكد قبل أن تنطلق. من تطبيق «فيي أوصل؟»', 'Check before you go. From the app “Feyye Ousal?”', 'Vérifiez avant de partir. Via l’application « Feyye Ousal ? »')}: $_appLink',
    ].join('\n');
    return _open('https://wa.me/?text=${Uri.encodeComponent(text)}');
  }

  Future<void> _shareRoute(Directions dirs, String? closed) {
    final o = dirs.options[dirs.chosen];
    return _open('https://wa.me/?text=${Uri.encodeComponent([
      '${tr('طريقي إلى ${dirs.name}', 'My route to ${dirs.name}', 'Mon trajet vers ${dirs.name}')}: ${duration(o.seconds)}$sep${distance(o.km)}',
      ?closed,
      '',
      '${tr('تأكد قبل أن تنطلق. من تطبيق «فيي أوصل؟»', 'Check before you go. From the app “Feyye Ousal?”', 'Vérifiez avant de partir. Via l’application « Feyye Ousal ? »')}: $_appLink',
    ].join('\n'))}');
  }

  Widget _shareButton(VoidCallback onPressed) => OutlinedButton.icon(
      onPressed: onPressed, icon: Icon(Icons.share), label: Text(tr('أرسل على واتساب', 'Send on WhatsApp', 'Envoyer sur WhatsApp')));

  /// A2rab tari2 3al map la hal no2ta, w shi 300 metr menno men kel jehe.
  Future<(LatLng, RoadLines)> _snap(LatLng at) async {
    final map = _map;
    if (map == null || _roadLayers.isEmpty) return (at, const <List<List<double>>>[]);
    try {
      final p = await map.toScreenLocation(at);
      if (!mounted) return (at, const <List<List<double>>>[]);
      // L browser bye7seb bel CSS pixels.
      final side = 56 * (kIsWeb ? 1.0 : MediaQuery.devicePixelRatioOf(context));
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
    await map.addImage('to', await _image(null, ratio, icon: Icons.flag));
    await map.addImage('from', await _image(null, ratio, icon: Icons.directions_car));
    await map.addImage('me', await _dot(ratio));
    await map.setSymbolIconAllowOverlap(true);
    _styleReady = true;
    _seenMarks = {};
    _draw();
    if (_picking) _zoomForPicking();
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
    // 3al web, l soura btotla3 b 7ajma l kemil iza ma sagharneha.
    final iconSize = kIsWeb ? 1 / MediaQuery.devicePixelRatioOf(context) : 1.0;
    final symbols = <SymbolOptions>[];
    final data = <Map<String, dynamic>>[];
    final casings = <LineOptions>[];
    final lines = <LineOptions>[];
    final calm = MediaQuery.disableAnimationsOf(context);
    final marks = <String>{};
    final fresh = <int>[];
    void add(double lat, double lng, Mark mark, RoadLines road, String kind, int index) {
      final id = '$lat,$lng,${mark.name}';
      marks.add(id);
      final pop = !calm && !_seenMarks.contains(id);
      if (pop) fresh.add(symbols.length);
      symbols.add(SymbolOptions(
          geometry: LatLng(lat, lng), iconImage: mark.name, iconSize: pop ? iconSize * .4 : iconSize));
      data.add({'kind': kind, 'index': index});
      if (mark == Mark.open) return;
      for (final line in road) {
        final geometry = [for (final p in line) LatLng(p[0], p[1])];
        casings.add(LineOptions(
            geometry: geometry, lineColor: widget.dark ? '#151C23' : '#FFFFFF', lineWidth: 12, lineJoin: 'round'));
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
    final dirs = _dirs;
    final trip = dirs == null ? _trip : null;
    final active = _active;
    final path = [
      if (dirs != null)
        for (final (i, o) in dirs.options.indexed)
          if (i != dirs.chosen)
            LineOptions(
                geometry: [for (final p in o.line) LatLng(p[0], p[1])],
                lineColor: widget.dark ? '#8593A0' : '#7D8A96',
                lineWidth: 4,
                lineOpacity: .7,
                lineJoin: 'round'),
      // Khat azra2 3arid b 7deid ghame2.
      if (active != null)
        for (final (color, width) in [('#0F429A', 10.0), ('#2F7BF0', 6.5)])
          LineOptions(
              geometry: [for (final p in active) LatLng(p[0], p[1])],
              lineColor: color,
              lineWidth: dirs == null ? width - 2 : width,
              lineJoin: 'round'),
    ];
    if (dirs != null) {
      for (final (spot, icon) in [(dirs.from, 'from'), (dirs.to, 'to')]) {
        symbols.add(SymbolOptions(geometry: LatLng(spot.lat, spot.lng), iconImage: icon, iconSize: iconSize));
        data.add({'kind': icon});
      }
    }
    if (trip != null) {
      for (final (spot, icon) in [(trip.home, 'home'), (trip.work, 'work')]) {
        symbols.add(SymbolOptions(geometry: LatLng(spot.lat, spot.lng), iconImage: icon, iconSize: iconSize));
        data.add({'kind': icon});
      }
    }
    if (_me case final me?) {
      symbols.add(SymbolOptions(geometry: LatLng(me.lat, me.lng), iconImage: 'me', iconSize: iconSize));
      data.add({'kind': 'me'});
    }
    await map.clearLines();
    await map.clearSymbols();
    if (path.isNotEmpty || casings.isNotEmpty) await map.addLines([...path, ...casings, ...lines]);
    if (symbols.isEmpty) return;
    final drawn = await map.addSymbols(symbols, data);
    _seenMarks = marks;
    // L 3aleme l jdide btekbar b na3oume.
    for (final f in const [.7, .95, 1.15, 1.06, 1.0]) {
      if (fresh.isEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 35));
      if (!mounted || _map != map) return;
      await Future.wait([
        for (final i in fresh) map.updateSymbol(drawn[i], SymbolOptions(iconSize: iconSize * f)),
      ]);
    }
  }

  void _onSymbolTap(Symbol symbol) {
    // Kabse 3a lawha maftou7a mesh lal map.
    if (_picking || ModalRoute.of(context)?.isCurrent == false) return;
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
        backgroundColor: Sign.surface,
        barrierColor: Colors.black26,
        builder: (_) => PointerInterceptor(
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Row(spacing: 14, children: [
                    CustomPaint(size: Size.square(48), painter: MarkPainter(mark)),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title,
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.35)),
                        Text(state, style: TextStyle(fontSize: 15, color: Sign.muted)),
                      ]),
                    ),
                  ]),
                  ...children,
                ],
              ),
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
          ? tr('انتهت صلاحية هذه المعلومة', 'This information has expired', 'Cette information a expiré')
          : '${stateOf(p)}$sep${sourceName(p.source)}$sep${timeAgo(p.publishedAt)}',
      [
        Text(p.title,
            textDirection: _direction(p.title), style: TextStyle(fontSize: 16, height: 1.6)),
        Text(p.isArea ? tr('الخبر يذكر المنطقة، لا طريقاً محددة.', 'The news names the area, not a specific road.', 'La presse cite la zone, pas une route précise.') : tr('الموقع على الخريطة تقريبي.', 'The place on the map is approximate.', 'La position sur la carte est approximative.'),
            style: TextStyle(fontSize: 14, color: Sign.muted)),
        if (_history?.times(p.id, 7, DateTime.now()) case final n? when n > 1)
          Text(
              tr('انقطعت ${times(n)} في آخر 7 أيام، بحسب الأخبار.',
                  'Closed ${times(n)} in the last 7 days, according to the news.',
                  'Coupée ${times(n)} ces 7 derniers jours, selon la presse.'),
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        FilledButton(onPressed: () => _open(p.url), child: Text(tr('اقرأ الخبر على ${p.source}', 'Read it on ${sourceName(p.source)}', 'Lire sur ${sourceName(p.source)}'))),
        if (live)
          _shareButton(() => _whatsApp(
              '${p.isClosed ? '🔴' : '🟢'} ${p.name}: ${stateOf(p)}',
              sourceName(p.source),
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
        _say(tr('هذا تبليغ حقيقي. أوقف وضع التجربة لتؤكده', 'This is a real report. Turn off test mode to confirm it', 'Signalement réel. Désactivez le mode test pour le confirmer'));
        return;
      }
      _send(() => Api.vote(r.id, closed: closed), tr('شكراً على التأكيد', 'Thank you for confirming', 'Merci pour la confirmation'));
    }

    _sheet(
      _markOf(r),
      closedBecause(r.reason),
      '${_confirmations(r)}$sep${timeAgo(r.lastAt)}',
      [
        if (r.isTest)
          Text(tr('تجربة: كل ضغطة تأكيد تُحسب كشخص جديد.', 'Test: each tap counts as a new person.', 'Essai : chaque appui compte comme une nouvelle personne.'),
              style: TextStyle(fontSize: 14, color: Sign.muted)),
        Row(spacing: 10, children: [
          Expanded(
              child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Sign.red),
                  onPressed: () => vote(true),
                  child: Text(tr('ما زالت مقطوعة', 'Still closed', 'Toujours coupée')))),
          Expanded(
              child: OutlinedButton(onPressed: () => vote(false), child: Text(tr('فُتحت', 'Reopened', 'Rouverte')))),
        ]),
        if (!r.isTest)
          _shareButton(() => _whatsApp(
              '${r.isConfirmed ? '🔴' : '🟡'} ${closedBecause(r.reason)}',
              _confirmations(r),
              r.lastAt,
              r.lat,
              r.lng)),
      ],
    );
  }

  String _confirmations(UserReport r) =>
      r.isConfirmed
          ? tr('أكّدها ${r.confirmations} أشخاص', 'Confirmed by ${r.confirmations} people', 'Confirmée par ${r.confirmations} personnes')
          : tr('غير مؤكدة (${r.confirmations} من 3)', 'Unconfirmed (${r.confirmations} of 3)', 'Non confirmée (${r.confirmations} sur 3)');

  // ---- UI ----

  /// Li mbayyan 3al lawha w li byen2al bel sawt.
  ({Color color, String title, String? detail}) _answer() {
    final now = DateTime.now();
    final news = _news;
    final closed = _points.where((p) => p.isClosed).length +
        [..._reports, ..._tests].where((r) => r.isConfirmed).length;
    final checked = news?.lastSuccessAt == null ? null : tr('آخر فحص ${timeAgo(news!.lastSuccessAt!, now)}', 'Checked ${timeAgo(news.lastSuccessAt!, now)}', 'Vérifié ${timeAgo(news.lastSuccessAt!, now)}');
    // Ma mn2oul "salke" abadan: 3adam wjoud khabar mesh ya3ne tari2 mafto7a.
    final (Color color, String title, String? detail) = closed > 0
        ? (Sign.red, closedCount(closed), _offline ? tr('لا إنترنت. ${checked ?? ''}', 'No internet. ${checked ?? ''}', 'Pas d’internet. ${checked ?? ''}') : _failed ? tr('تعذّر التحديث، قد تكون المعلومات قديمة', 'Could not update, this may be old', 'Mise à jour impossible, infos peut-être anciennes') : checked)
        : _offline
            ? (Sign.ink, tr('لا إنترنت', 'No internet', 'Pas d’internet'), checked ?? tr('تظهر الأخبار عند عودة الاتصال', 'News will show once you are back online', 'Les infos reviendront avec la connexion'))
            : news == null || (!_fresh && !_failed)
            ? _failed
                ? (Sign.ink, tr('تعذّر تحميل الأخبار', 'Could not load the news', 'Impossible de charger les infos'), tr('تأكد من الإنترنت ثم حدّث', 'Check your internet, then refresh', 'Vérifiez internet puis actualisez'))
                : (Sign.blue, tr('جارٍ تحميل الأخبار', 'Loading news', 'Chargement des infos'), null)
            : news.isStale(now)
                ? (Sign.ink, tr('الأخبار لا تصل حالياً', 'News is not coming in', 'Les infos n’arrivent pas'), checked ?? tr('لا نعرف حال الطرقات الآن', 'We do not know the state of the roads now', 'État des routes inconnu pour le moment'))
                : (Sign.blue, tr('لا خبر عن طرقات مقطوعة', 'No news of closed roads', 'Aucune coupure signalée'), '${tr('هذا لا يعني أن طريقك سالكة.', 'That does not mean your road is clear.', 'Cela ne veut pas dire que la route est libre.')} ${checked ?? ''}');
    final answer = news == null || news.isStale(now) || (closed == 0 && (_offline || !_fresh)) ? null : _tripAnswer(closed, checked);
    return (color: answer?.color ?? color, title: answer?.title ?? title, detail: answer?.detail ?? detail);
  }

  /// Ras l lawha: l jaweb, w ta7to emta fa7asna.
  Widget _verdict() {
    final (:color, :title, :detail) = _answer();
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(20, 0, 8, 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (color == _warn) ...[
          CustomPaint(size: Size.square(30), painter: MarkPainter(Mark.pending)),
          SizedBox(width: 12),
        ],
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.4, color: Sign.text)),
              if (detail case final d?)
                Text(d, style: TextStyle(fontSize: 14, height: 1.5, color: Sign.muted)),
            ]),
          ),
        ),
        IconButton(
          tooltip: tr('اسمع الوضع', 'Listen', 'Écouter'),
          color: Sign.muted,
          onPressed: _speak,
          icon: Icon(_speaking ? Icons.stop_circle_outlined : Icons.volume_up_outlined),
        ),
        IconButton(
          tooltip: tr('تحديث', 'Refresh', 'Actualiser'),
          color: Sign.muted,
          onPressed: _loading ? null : _refresh,
          icon: Icon(Icons.refresh),
        ),
      ]),
    );
  }

  Widget _chips() {
    final trip = _trip;
    final home = tr('البيت', 'Home', 'Maison'), work = tr('العمل', 'Work', 'Travail');
    return Wrap(spacing: 8, runSpacing: 8, children: [
      MapChip(
          icon: Icons.home_outlined,
          label: home,
          onTap: trip == null ? _startTrip : () => _goSaved(trip.home, home)),
      MapChip(
          icon: Icons.work_outline,
          label: work,
          onTap: trip == null ? _startTrip : () => _goSaved(trip.work, work)),
      MapChip(
          icon: Icons.report_outlined,
          color: Sign.dark ? const Color(0xFFFF8A80) : Sign.red,
          label: tr('بلّغ عن قطع', 'Report', 'Signaler'),
          onTap: _startReport),
    ]);
  }

  void _openSettings() => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheet) => ListenableBuilder(
          listenable: settings,
          builder: (_, _) => PointerInterceptor(child: ColoredBox(
            color: Sign.surface,
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(tr('اللغة', 'Language', 'Langue'),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Sign.text)),
                    SizedBox(height: 8),
                    SegmentedButton<AppLang>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: AppLang.ar, label: Text('العربية')),
                        ButtonSegment(value: AppLang.en, label: Text('English')),
                        ButtonSegment(value: AppLang.fr, label: Text('Français')),
                      ],
                      selected: {settings.lang},
                      onSelectionChanged: (v) => settings.setLang(v.first),
                    ),
                    SizedBox(height: 20),
                    Text(tr('المظهر', 'Appearance', 'Apparence'),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Sign.text)),
                    SizedBox(height: 8),
                    SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                            value: ThemeMode.system,
                            label: Text(tr('حسب الهاتف', 'Phone', 'Téléphone'))),
                        ButtonSegment(
                            value: ThemeMode.light, label: Text(tr('فاتح', 'Light', 'Clair'))),
                        ButtonSegment(
                            value: ThemeMode.dark, label: Text(tr('داكن', 'Dark', 'Sombre'))),
                      ],
                      selected: {settings.theme},
                      onSelectionChanged: (v) => settings.setTheme(v.first),
                    ),
                    SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr('وضع التجربة', 'Test mode', 'Mode test'),
                          style: TextStyle(color: Sign.text)),
                      subtitle: Text(
                          tr('جرّب التبليغ على هاتفك فقط، من دون أن يراه أحد',
                              'Try reporting on your phone only, nobody else sees it',
                              "Essayez un signalement sur votre téléphone, sans que personne ne le voie"),
                          style: TextStyle(fontSize: 14, color: Sign.muted)),
                      value: _testMode,
                      onChanged: (_) {
                        Navigator.pop(sheet);
                        _toggleTest();
                      },
                    ),
                  ],
                ),
              ),
            ),
          )),
        ),
      );

  void _openHistory() => Navigator.push(
      context,
      MaterialPageRoute<void>(
          builder: (_) => HistoryPage(
              load: () async {
                final h = await Api.history(31);
                _history = h;
                return h;
              },
              onOpen: _open)));

  Widget _summaryTile() {
    final h = _history;
    if (h == null) return SizedBox.shrink();
    return ListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Icon(Icons.today_outlined, color: Sign.accent),
      title: Text(tr('ملخص اليوم', 'Today in short', "Résumé d'aujourd'hui"),
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Sign.text)),
      subtitle: Text(todaySummary(h.today(DateTime.now())),
          style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
      onTap: _openHistory,
    );
  }

  /// Jaweb "Feyye ousal?" bas ykoun fi bayt w shoghol.
  ({Color color, String title, String detail})? _tripAnswer(int closed, String? checked) {
    final route = _active;
    if (route == null) return null;
    final blocks = _blocks(route);
    final all = [
      if (closed > 0) '${tr('في لبنان', 'In Lebanon', 'Au Liban')}: ${closedCount(closed)}',
      if (_failed) tr('تعذّر التحديث، قد تكون المعلومات قديمة', 'Could not update, this may be old', 'Mise à jour impossible, infos peut-être anciennes') else if (checked != null) checked,
    ].join('. ');
    if (blocks.isEmpty) {
      return (
        color: Sign.blue,
        title: tr('لا خبر عن قطع على طريقك', 'No news of closures on your route', 'Aucune coupure signalée sur votre trajet'),
        detail: '${tr('هذا لا يعني أنها سالكة.', 'That does not mean it is clear.', 'Cela ne veut pas dire qu’il est libre.')} $all'
      );
    }
    final b = blocks.first;
    final sure = b.hit == Hit.onRoute && b.sure;
    return (
      color: sure ? Sign.red : _warn,
      title: switch (b) {
        (hit: Hit.onRoute, sure: true, name: _, open: _, when: _, item: UserReport()) => tr('طريقك مقطوعة', 'Your route is closed', 'Votre trajet est coupé'),
        (hit: Hit.onRoute, sure: true, :final name, open: _, when: _, item: _) => tr('قطع على طريقك: $name', 'Closure on your route: $name', 'Coupure sur votre trajet : $name'),
        (hit: Hit.onRoute, sure: false, name: _, open: _, when: _, item: _) => tr('تبليغ غير مؤكد على طريقك', 'Unconfirmed report on your route', 'Signalement non confirmé sur votre trajet'),
        (hit: Hit.near, sure: _, name: _, open: _, when: _, item: UserReport()) => tr('تبليغ عن قطع قريب من طريقك', 'Closure reported near your route', 'Coupure signalée près de votre trajet'),
        (hit: Hit.near, sure: _, :final name, open: _, when: _, item: _) => tr('قطع قريب من طريقك: $name', 'Closure near your route: $name', 'Coupure près de votre trajet : $name'),
      },
      detail: blocks.length > 1 ? '${tr('و${blocks.length - 1} غيره على طريقك أو قربها.', '${blocks.length - 1} more on or near your route.', '${blocks.length - 1} de plus sur le trajet ou à côté.')} $all' : all
    );
  }

  Widget _directionsTile(Directions dirs) {
    final news = _news;
    final blind = news == null || _failed || news.isStale(DateTime.now());
    final rows = [
      for (final o in dirs.options) (option: o, blocks: _blocks(o.line)),
    ];
    bool closed(_Block b) => b.hit == Hit.onRoute && b.sure;
    final stuck = rows.every((r) => r.blocks.any(closed));
    String state(List<_Block> blocks) {
      if (blocks.isEmpty) return tr('لا خبر عن قطع عليها', 'No news of closures on it', 'Aucune coupure signalée');
      final b = blocks.first;
      if (closed(b)) return b.item is UserReport ? b.name : tr('مقطوعة: ${b.name}', 'Closed: ${b.name}', 'Coupée : ${b.name}');
      if (b.hit == Hit.onRoute) return tr('عليها تبليغ غير مؤكد', 'Unconfirmed report on it', 'Signalement non confirmé dessus');
      return tr('قطع قريب منها: ${b.name}', 'Closure nearby: ${b.name}', 'Coupure à proximité : ${b.name}');
    }

    final now = rows[dirs.chosen];
    String at(_Block b) => b.item is UserReport ? tr('بحسب تبليغات الناس', 'according to reports', 'selon des signalements') : b.name;
    final here = now.blocks.where(closed).firstOrNull;
    final usual = rows.expand((r) => r.blocks.where(closed)).firstOrNull;
    final note = stuck
        ? tr('لم نجد طريقاً يتجنب القطع: ${at(here ?? usual!)}', 'We found no way around the closure: ${at(here ?? usual!)}', 'Aucun trajet ne contourne la coupure : ${at(here ?? usual!)}')
        : here != null
            ? tr('هذه الطريق مقطوعة: ${at(here)}', 'This route is closed: ${at(here)}', 'Ce trajet est coupé : ${at(here)}')
            : usual != null
                ? tr('الطريق المعتادة مقطوعة: ${at(usual)}', 'The usual route is closed: ${at(usual)}', 'Le trajet habituel est coupé : ${at(usual)}')
                : null;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsetsDirectional.fromSTEB(20, 0, 8, 0),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('تصل في ${duration(now.option.seconds)}', '${duration(now.option.seconds)} drive', '${duration(now.option.seconds)} de route'),
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, height: 1.4, color: Sign.text)),
              Text('${distance(now.option.km)}$sep${state(now.blocks)}',
                  style: TextStyle(fontSize: 15, height: 1.5, color: Sign.muted)),
            ]),
          ),
          IconButton(
            tooltip: tr('احسب من جديد', 'Work out again', 'Recalculer'),
            onPressed: _planning ? null : () => _planDirections(dirs.from, dirs.to),
            icon: _planning
                ? SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Icon(Icons.refresh),
          ),
        ]),
      ),
      if (note != null)
        Padding(padding: EdgeInsets.fromLTRB(20, 10, 20, 4), child: ClosedNote(note)),
      if (rows.length > 1)
        for (final (i, r) in rows.indexed)
          OptionRow(
            title: tr('الخيار ${i + 1}', 'Option ${i + 1}', 'Option ${i + 1}'),
            length: '${duration(r.option.seconds)}$sep${distance(r.option.km)}',
            state: state(r.blocks),
            closed: r.blocks.any(closed),
            chosen: i == dirs.chosen,
            onTap: () => _choose(i),
          ),
      Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 4),
        child: _shareButton(() => _shareRoute(dirs, note)),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 14),
        child: Text(
            blind
                ? tr('الأخبار لا تصل حالياً، فلا نعرف ما المقطوع الآن.', 'News is not coming in, so we do not know what is closed now.', 'Les infos n’arrivent pas : nous ne savons pas ce qui est coupé.')
                : tr('الوقت تقديري ولا يحسب الزحمة. غياب الخبر لا يعني أن الطريق سالكة.', 'Times are estimates and ignore traffic. No news does not mean the road is clear.', 'Durées estimées, hors embouteillages. Sans info ne veut pas dire route libre.'),
            style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
      ),
    ]);
  }

  Widget _offlineTile() {
    final at = _news?.lastSuccessAt;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(20, 0, 8, 10),
      child: Row(spacing: 14, children: [
        Icon(Icons.wifi_off, color: Sign.muted, size: 28),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('أنت بلا إنترنت', 'You are offline', 'Vous êtes hors ligne'),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            Text(
                at == null
                    ? tr('نحاول من جديد تلقائياً.', 'We keep trying automatically.', 'Nouvel essai automatique.')
                    : tr('هذه آخر أخبار محفوظة، ${timeAgo(at, DateTime.now())}. قد تكون الطرقات تغيّرت.', 'These are the last saved news, ${timeAgo(at, DateTime.now())}. Roads may have changed.', 'Dernières infos enregistrées, ${timeAgo(at, DateTime.now())}. Les routes ont pu changer.'),
                style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
          ]),
        ),
        TextButton(
            onPressed: _loading ? null : _refresh,
            child: Text(tr('حاول الآن', 'Try now', 'Réessayer'))),
      ]),
    );
  }

  Widget _updateBar(AppUpdate update) => Material(
        elevation: 6,
        color: Sign.surface,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(14, 4, 0, 4),
          child: Row(children: [
            Icon(Icons.system_update, color: Sign.accent),
            SizedBox(width: 12),
            Expanded(
                child: Text(tr('نسخة جديدة ${update.version}', 'New version ${update.version}', 'Nouvelle version ${update.version}'),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
            TextButton(
                onPressed: () => _open(_appLink),
                child: Text(tr('نزّلها', 'Download', 'Télécharger'),
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            IconButton(
                tooltip: tr('ليس الآن', 'Not now', 'Pas maintenant'),
                onPressed: () {
                  update.skip();
                  setState(() => _update = null);
                },
                icon: Icon(Icons.close)),
          ]),
        ),
      );

  /// Metel Google Maps: "ila ayn?", w ba3da men wein la wein.
  Widget _whereBar() {
    final dirs = _dirs;
    return Material(
      elevation: 6,
      color: Sign.surface,
      borderRadius: BorderRadius.circular(dirs == null ? 27 : 20),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (dirs == null)
          InkWell(
            onTap: _startDirections,
            child: SizedBox(
              height: 54,
              child: Row(children: [
                SizedBox(width: 18),
                Icon(Icons.search, color: Sign.accent),
                SizedBox(width: 12),
                Expanded(
                  child: Text(tr('إلى أين؟', 'Where to?', 'Où allez-vous ?'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 17, color: Sign.muted)),
                ),
                IconButton(
                  tooltip: widget.dark ? tr('فاتح', 'Light', 'Clair') : tr('داكن', 'Dark', 'Sombre'),
                  color: Sign.text,
                  onPressed: () => settings.setTheme(widget.dark ? ThemeMode.light : ThemeMode.dark),
                  icon: Icon(widget.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                ),
                IconButton(
                  tooltip: tr('الإعدادات', 'Settings', 'Réglages'),
                  color: Sign.text,
                  onPressed: _openSettings,
                  icon: Icon(Icons.tune),
                ),
                SizedBox(width: 5),
              ]),
            ),
          )
        else
          Row(children: [
            Expanded(
              child: Column(children: [
                _endRow(tr('من', 'From', 'De'), _startName(dirs.from), () => _changeStart(dirs)),
                Divider(height: 1, color: Sign.line, indent: 18),
                _endRow(tr('إلى', 'To', 'À'), dirs.name, _startDirections),
              ]),
            ),
            IconButton(
                tooltip: tr('أغلق الطرقات', 'Close directions', "Fermer l'itinéraire"),
                onPressed: _closeDirections,
                icon: Icon(Icons.close)),
            SizedBox(width: 5),
          ]),
        if (_planning || _locating) LinearProgressIndicator(minHeight: 3),
      ]),
    );
  }

  Widget _endRow(String label, String name, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Row(children: [
            SizedBox(width: 18),
            SizedBox(width: 44, child: Text(label, style: TextStyle(fontSize: 14, color: Sign.muted))),
            Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Sign.text)),
            ),
          ]),
        ),
      );

  Widget _tripTile() {
    final trip = _trip;
    if (trip == null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
        child: OutlinedButton.icon(
            onPressed: _startTrip,
            icon: Icon(Icons.home_work_outlined),
            label: Text(tr('حدّد بيتك وعملك', 'Set home and work', 'Définir maison et travail'))),
      );
    }
    final blocks = _blocks(trip.route);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsetsDirectional.fromSTEB(20, 8, 8, 0),
        child: Row(children: [
          Expanded(
              child: Text(tr('طريقك بين البيت والعمل', 'Your home-work route', 'Votre trajet maison-travail'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          if (trip.routes.length > 1)
            TextButton(onPressed: _otherRoute, child: Text(tr('طريق أخرى', 'Other route', 'Autre trajet'))),
          PopupMenuButton<VoidCallback>(
            tooltip: tr('خيارات الطريق', 'Route options', 'Options du trajet'),
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              PopupMenuItem(value: () => _showRoute(trip), child: Text(tr('أظهرها على الخريطة', 'Show on the map', 'Voir sur la carte'))),
              PopupMenuItem(value: _startTrip, child: Text(tr('غيّر البيت والعمل', 'Change home and work', 'Changer maison et travail'))),
              PopupMenuItem(value: _deleteTrip, child: Text(tr('احذفها من الهاتف', 'Delete from this phone', 'Supprimer du téléphone'))),
            ],
          ),
        ]),
      ),
      if (Alerts.supported)
        SwitchListTile(
          contentPadding: EdgeInsets.symmetric(horizontal: 20),
          title: Text(tr('نبّهني إذا انقطعت', 'Alert me if it closes', 'M’alerter si elle est coupée'),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Sign.text)),
          subtitle: Text(
              tr('حتى لو كان التطبيق مغلقاً. نفحص كل ربع ساعة تقريباً، من 5 صباحاً حتى 11 ليلاً.',
                  'Even when the app is closed. We check about every 15 minutes, 5 am to 11 pm.',
                  "Même application fermée. Vérification environ toutes les 15 minutes, de 5 h à 23 h."),
              style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
          value: _alerts,
          onChanged: _setAlerts,
        ),
      if (blocks.isEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Text(tr('لا خبر عن قطع عليها أو قربها.', 'No news of closures on it or near it.', 'Aucune coupure signalée dessus ou à proximité.'),
              style: TextStyle(fontSize: 14, color: Sign.muted)),
        ),
      for (final b in blocks)
        RoadRow(
          mark: b.sure ? Mark.closed : Mark.pending,
          title: b.name,
          subtitle: '${b.hit == Hit.onRoute ? tr('على طريقك', 'On your route', 'Sur votre trajet') : tr('قرب طريقك', 'Near your route', 'Près de votre trajet')}$sep${b.when}',
          onTap: b.open,
        ),
    ]);
  }

  Widget _list(ScrollController? scroll) {
    final now = DateTime.now();
    // Li 3a tari2ak byotla3o fo2, fa ma mnkarreron hon.
    final route = _active;
    final mine = {if (route != null) for (final b in _blocks(route)) b.item};
    final points = _points.where((p) => !mine.contains(p)).toList();
    final reports = [..._reports, ..._tests].where((r) => !mine.contains(r)).toList();
    final alerts = [
      for (final a in _news?.alerts ?? const <NewsAlert>[])
        if (a.expiresAt.isAfter(now)) a,
    ];
    return ListView(controller: scroll, padding: EdgeInsets.zero, children: [
      if (scroll == null) SizedBox(height: 8) else Center(
        child: Container(
          width: 36,
          height: 4,
          margin: EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(color: const Color(0xFFC3CBD2), borderRadius: BorderRadius.circular(2)),
        ),
      ),
      if (_offline) _offlineTile(),
      if (_dirs case final d?) _directionsTile(d) else _verdict(),
      if (_dirs == null && _trip != null) _tripTile(),
      if (_news == null && !_failed)
        const LoadingRows()
      else if (!_offline && route == null && points.isEmpty && reports.isEmpty && alerts.isEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Text(tr('عند وصول خبر أو تبليغ، تظهر الطريق هنا وعلى الخريطة.', 'When news or a report comes in, the road shows here and on the map.', 'Dès une info ou un signalement, la route apparaît ici et sur la carte.'),
              style: TextStyle(fontSize: 15, color: Sign.muted, height: 1.6)),
        ),
      for (final r in reports)
        RoadRow(
          mark: _markOf(r),
          title: closedBecause(r.reason),
          subtitle: '${r.isTest ? '${tr('تجربة', 'Test', 'Essai')}$sep' : ''}${_confirmations(r)}$sep${timeAgo(r.lastAt, now)}',
          onTap: () => _goTo(r.lat, r.lng, () => _showReport(r)),
        ),
      for (final p in points)
        RoadRow(
          mark: p.isClosed ? Mark.closed : Mark.open,
          title: p.name,
          subtitle: '${stateOf(p)}$sep${sourceName(p.source)}$sep${timeAgo(p.publishedAt, now)}',
          onTap: () => _goTo(p.lat, p.lng, () => _showPoint(p)),
        ),
      if (_dirs != null)
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: OutlinedButton(onPressed: _startReport, child: Text(tr('بلّغ عن طريق مقطوعة', 'Report a closed road', 'Signaler une route coupée'))),
        ),
      _summaryTile(),
      if (_dirs == null && _trip == null) _tripTile(),
      if (alerts.isNotEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 4),
          child: Text(tr('أخبار بلا موقع محدد', 'News without an exact place', 'Infos sans lieu précis'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      for (final a in alerts)
        InkWell(
          onTap: () => _open(a.url),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.title,
                  textDirection: _direction(a.title), style: TextStyle(fontSize: 16, height: 1.5)),
              Text('${sourceName(a.source)}$sep${timeAgo(a.publishedAt, now)}',
                  style: TextStyle(fontSize: 14, color: Sign.muted)),
            ]),
          ),
        ),
      Divider(height: 25, color: Sign.line, indent: 20, endIndent: 20),
      InkWell(
        onTap: () => _open('tel:1720'),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Text(tr('التطبيق ليس مصدراً رسمياً. للتأكد اتصل بغرفة التحكم المروري: 1720', 'This app is not an official source. To be sure, call the Traffic Management Center: 1720', 'Application non officielle. Pour vérifier, appelez le centre de gestion du trafic : 1720'),
              style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.6)),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    final style = _style;
    final wide = _wide;
    // 3al kbir, l lawha janb l map, mesh fo2a.
    const side = 464.0;
    final mapRight = wide ? side : 0.0;
    final top = SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: PointerInterceptor(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, spacing: 10, children: [
                  if (!_picking) _whereBar(),
                  if (!_picking && _dirs == null) _chips(),
                  if (!_picking && _dirs == null)
                    if (_update case final u?) _updateBar(u),
                  if (_picking && _pick != _Picking.report)
                    PlaceSearch(
                      key: ValueKey(_pick),
                      hint: switch (_pick) {
                        _Picking.home => tr('ابحث عن بيتك', 'Search for your home', 'Cherchez votre maison'),
                        _Picking.work => tr('ابحث عن مكان عملك', 'Search for your workplace', 'Cherchez votre lieu de travail'),
                        _Picking.from => tr('ابحث عن نقطة الانطلاق', 'Search for your start', 'Cherchez votre départ'),
                        _ => tr('ابحث عن وجهتك', 'Search for your destination', 'Cherchez votre destination'),
                      },
                      onPick: (p) {
                        if (_pick == _Picking.to) _found = p;
                        _map?.animateCamera(CameraUpdate.newLatLngZoom(
                            LatLng(p.spot.lat, p.spot.lng), p.zoom));
                      },
                    ),
                  if (_testMode)
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration:
                          BoxDecoration(color: Sign.amber, borderRadius: BorderRadius.circular(8)),
                      child: Text(tr('وضع التجربة: التبليغات على هاتفك فقط', 'Test mode: reports stay on your phone', 'Mode test : signalements sur votre téléphone seulement'),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Sign.ink)),
                    ),
                ])),
              ),
            );
    final panel = PointerInterceptor(child: switch (_pick) {
                  _Picking.report => ReportPanel(
                      onCancel: () => setState(() => _pick = _Picking.none), onSend: _submit),
                  _Picking.to || _Picking.from => EndPanel(
                      isStart: _pick == _Picking.from,
                      busy: _planning || _locating,
                      onCancel: () => setState(() => _pick = _Picking.none),
                      onPlace: (fromMe) => _placeEnd(fromMe: fromMe)),
                  _ => SpotPanel(
                      isHome: _pick == _Picking.home,
                      busy: _planning,
                      onCancel: () => setState(() => _pick = _Picking.none),
                      onPlace: _placeSpot),
                });
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (widget.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent),
      child: PopScope(
        canPop: !_picking && _dirs == null,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_picking) {
            setState(() => _pick = _Picking.none);
          } else {
            _closeDirections();
          }
        },
        child: Scaffold(
          // L keyboard byotla3 fo2 l map, w ma bi zi7a.
          resizeToAvoidBottomInset: false,
          body: Stack(children: [
            if (style != null)
              Positioned(left: 0, top: 0, bottom: 0, right: mapRight, child: MapLibreMap(
                key: ValueKey(_styleKey),
                styleString: style,
                initialCameraPosition: _camera,
                minMaxZoomPreference: const MinMaxZoomPreference(6, 18),
                trackCameraPosition: true,
                rotateGesturesEnabled: false,
                tiltGesturesEnabled: false,
                compassEnabled: false,
                attributionButtonMargins: Point(12, height * _peek + 8),
                onMapCreated: (map) {
                  _map = map;
                  map.onSymbolTapped.add(_onSymbolTap);
                },
                onStyleLoadedCallback: _onStyleLoaded,
                onMapClick: (_, at) {
                  if (_picking) _map?.animateCamera(CameraUpdate.newLatLng(at));
                },
              )),
            if (_picking)
              Positioned(left: 0, top: 0, bottom: 0, right: mapRight, child: IgnorePointer(
                child: Center(
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.dark ? Colors.black38 : Colors.white54,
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
              )),
            if (wide)
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: side,
                child: Material(
                  elevation: 8,
                  color: Sign.surface,
                  child: Column(children: [
                    top,
                    SizedBox(height: 8),
                    Expanded(
                        child: _picking
                            ? SingleChildScrollView(child: panel)
                            : _list(null)),
                  ]),
                ),
              )
            else
              top,
            if (MediaQuery.viewInsetsOf(context).bottom == 0)
              Positioned(
                // Shmel dayman: zerr ma3loumet l map 3al yamin.
                left: 12,
                bottom: wide ? 48 : height * (_picking ? (kIsWeb ? .42 : .36) : kIsWeb ? _peek + .06 : _peek + .02),
                child: PointerInterceptor(child: SizedBox.square(dimension: 50, child: FloatingActionButton(
                  shape: const CircleBorder(),
                  tooltip: tr('موقعي', 'My location', 'Ma position'),
                  backgroundColor: Sign.surface,
                  foregroundColor: Sign.accent,
                  onPressed: _locate,
                  child: _locating
                      ? SizedBox.square(
                          dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                      : Icon(Icons.my_location),
                ))),
              ),
            if (wide || (_picking && MediaQuery.viewInsetsOf(context).bottom > 0))
              // Bala hayda, l Stack byesghar la sefer.
              SizedBox.expand()
            else if (_picking)
              Align(
                alignment: Alignment.bottomCenter,
                child: SlideUp(child: panel),
              )
            else
              DraggableScrollableSheet(
                controller: _panel,
                initialChildSize: _peek,
                minChildSize: .15,
                maxChildSize: .72,
                snap: true,
                snapSizes: [_peek, .5],
                builder: (_, scroll) => PointerInterceptor(child: Material(
                  elevation: 12,
                  color: Sign.surface,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  child: _list(scroll),
                )),
              ),
          ]),
        ),
      ),
    );
  }
}
