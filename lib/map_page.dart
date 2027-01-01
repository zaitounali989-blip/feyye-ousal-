import 'dart:async';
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
import 'package:wakelock_plus/wakelock_plus.dart';

import 'alerts.dart';
import 'api.dart';
import 'directions.dart';
import 'drive.dart';
import 'drive_ui.dart';
import 'from_to.dart';
import 'history.dart';
import 'map_style.dart';
import 'models.dart';
import 'net.dart';
import 'places.dart';
import 'settings.dart';
import 'shops.dart';
import 'theme.dart';
import 'trip.dart';
import 'update.dart';
import 'voice.dart';
import 'widgets.dart';

TextDirection _direction(String s) =>
    RegExp(r'[\u0600-\u06FF]').hasMatch(s) ? TextDirection.rtl : TextDirection.ltr;

/// 2ate3 3a tari2 l shakhes aw 2arib menno.
typedef _Block = ({Hit hit, String name, String when, Object item, VoidCallback open});

const _apk = 'https://github.com/zaitounali989-blip/feyye-ousal-/releases/download/latest/feyye-ousal.apk';

/// 3al iPhone ma mnzakker l APK (w Apple btorfod): link l App Store, w abl ma yenzal, l site.
final _appLink = isIPhone
    ? const String.fromEnvironment('STORE_URL', defaultValue: 'https://zaitounali989-blip.github.io/feyye-ousal-/')
    : _apk;

class MapPage extends StatefulWidget {
  const MapPage({super.key, required this.dark, required this.lang});

  final bool dark;
  final AppLang lang;

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  NewsData? _news;
  bool _failed = false, _offline = false, _fresh = false, _loading = false, _planning = false;
  Timer? _timer, _retry, _historyRetry;
  AppUpdate? _update;
  bool _alerts = false;
  late final AppLifecycleListener _life;
  Set<String> _seenMarks = {};
  Saved _saved = const Saved();

  /// "Men" w "ila" li fo2 l map.
  Address? _from = Address.here, _to;

  /// L la2i7a l maftou7a, w iza 3am ykhtar b ido 3al map.
  End? _opened;
  bool _picking = false;
  int _going = 0;
  bool _planningTrips = false;
  final _noTrip = <(Spot, Spot)>{};
  DateTime? _left;
  Spot? _me;
  DateTime? _meAt;
  Directions? _dirs;
  final _panel = DraggableScrollableController();

  /// 7ajm l lawha bel awwal, men toul l shashe.
  static const _peek = .34;
  static const _warn = Color(0xFF9A5B00);

  /// L tari2 li 3am nfarjiya.
  List<List<double>>? get _active => _dirs?.route;
  bool _locating = false;

  String? _style;
  int _styleTurn = 0, _styleKey = 0;
  CameraPosition _camera = CameraPosition(target: LatLng(33.838, 35.515), zoom: 11.5);
  History? _history;
  final _tts = FlutterTts();
  bool _speaking = false;

  /// Siwe2a: null iza ma bada2.
  Drive? _drive;
  Progress? _now;
  StreamSubscription<Position>? _gps;
  bool _follow = true, _mute = false, _rerouting = false;
  int _lost = 0;
  DateTime? _rerouted, _said;
  Symbol? _meSymbol;
  MapLibreMapController? _map;
  bool _styleReady = false;
  Future<void> _drawing = Future.value();
  List<NewsPoint> _shownPoints = [];

  @override
  void initState() {
    super.initState();
    _loadStyle();
    _tts
      ..setCompletionHandler(_stoppedSpeaking)
      ..setCancelHandler(_stoppedSpeaking)
      ..setErrorHandler((_) => _stoppedSpeaking());
    _loadHistory();
    Saved.load().then((s) {
      if (!mounted) return;
      setState(() => _saved = s);
      _markSeen();
      _planTrips();
      if (s.places.any((p) => p.name.isEmpty)) {
        loadShops().then((shops) {
          if (mounted) _setSaved(_saved.named(shops));
        });
      }
    });
    if (!settings.noLocation) _openAtMe();
    // Kabset l tanbih btefta7 l app: lezem yfarje l jdid deghre.
    _life = AppLifecycleListener(
        onHide: () => _left = DateTime.now(),
        onResume: () {
          _refresh();
          final left = _left;
          _left = null;
          if (left != null && DateTime.now().difference(left).inMinutes >= 10) {
            _camera = _map?.cameraPosition ?? _camera;
            _openAtMe(ask: false);
          }
        });
    Alerts.isOn().then((on) {
      if (mounted && on) setState(() => _alerts = true);
    });
    Alerts.resume().catchError((Object e) => debugPrint('alerts: $e'));
    Alerts.onPush(_refresh).catchError((Object e) => debugPrint('push: $e'));
    if (settings.startTrip) {
      settings.startTrip = false;
      _opened = End.to;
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
      final news = await Api.saved();
      if (!mounted || _fresh) return;
      setState(() {
        _news ??= news;
      });
      _draw();
    } catch (e) {
      debugPrint('saved: $e');
    }
  }

  /// Bas lamma l app 2eddem l shakhes: li shefo hon ma mnraje3 mnnabbeh 3anno.
  void _markSeen() {
    final trips = _saved.daily, news = _news;
    final state = WidgetsBinding.instance.lifecycleState;
    if (trips.isEmpty || news == null || !_fresh || (state != null && state != AppLifecycleState.resumed)) return;
    Alerts.markSeen(trips, news).catchError((Object e) => debugPrint('alerts: $e'));
  }

  Future<bool> _alertsOn() async {
    if (_alerts) return true;
    if (!await Alerts.turnOn()) {
      if (mounted) _say(tr('اسمح بالإشعارات من إعدادات الهاتف', 'Allow notifications in your phone settings', 'Autorisez les notifications dans les réglages du téléphone'));
      return false;
    }
    Alerts.onPush(_refresh).catchError((Object e) => debugPrint('push: $e'));
    return true;
  }

  /// Mnnabbeh 3an l tari2 l 3adiye (l asra3), mesh 3an l badile.
  Future<void> _watch(Directions dirs) async {
    try {
      if (!await _alertsOn() || !mounted) return;
      var from = _from!;
      // "Mawke3e l an" byetghayyar: la ndall nnabbeh, mnthabbet l matra7.
      if (from.isHere) {
        from = Address(id: '${DateTime.now().microsecondsSinceEpoch}', name: nameNear(await loadShops(), dirs.from), spot: dirs.from);
      }
      if (!mounted) return;
      final (a, start) = _saved.use(from);
      final (b, end) = a.use(_to!);
      final usual = dirs.options.reduce((a, b) => a.seconds <= b.seconds ? a : b);
      _alerts = true;
      _from = start;
      _to = end;
      _setSaved(b.watch((from: start.id, to: end.id), true, Trip(from: start.spot, to: end.spot, routes: [usual.line])));
    } catch (e) {
      debugPrint('alerts: $e');
      if (mounted) _say(tr('تعذّر تشغيل التنبيه', 'Could not turn on alerts', "Impossible d'activer les alertes"));
    }
  }

  Future<void> _unwatch(Way way) async {
    final next = _saved.watch(way, false);
    if (next.watched.isEmpty) {
      _alerts = false;
      Alerts.turnOff().catchError((Object e) => debugPrint('alerts: $e'));
    }
    _setSaved(next);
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
      if (_history == null) {
        final saved = await Api.savedHistory();
        if (mounted && saved != null) setState(() => _history ??= saved);
      }
      final h = await Api.history(31);
      if (mounted) setState(() => _history = h);
    } catch (e) {
      debugPrint('history: $e');
      // Iza 3alla2 l ittisal marra, ma mnontor 10 d2aye2.
      _historyRetry?.cancel();
      if (mounted) _historyRetry = Timer(const Duration(seconds: 30), _loadHistory);
    }
  }

  void _stoppedSpeaking() {
    if (mounted) setState(() => _speaking = false);
  }

  Future<String?> _voice() async {
    final codes = switch (settings.lang) {
      AppLang.ar => ['ar-LB', 'ar', 'ar-SA', 'ar-001', 'ar-EG', 'ar-XA'],
      AppLang.en => ['en-US', 'en-GB'],
      AppLang.fr => ['fr-FR', 'fr-CA'],
    };
    for (final c in codes) {
      if (await _tts.isLanguageAvailable(c) == true) return c;
    }
    return null;
  }

  /// By2oul l wad3 bel sawt: bel 3arabe lebnene (voice.dart), ghayr hek metel l lawha.
  Future<void> _speak() async {
    if (_speaking) {
      await _tts.stop();
      return _stoppedSpeaking();
    }
    final code = await _voice();
    if (code == null) {
      return _say(tr('لا صوت عربي على هذا الهاتف. نزّله من إعدادات تحويل النص إلى كلام',
          'This phone has no English voice. Add one in the text-to-speech settings',
          'Pas de voix française sur ce téléphone. Ajoutez-la dans les réglages de synthèse vocale'));
    }
    final answer = _answer();
    final route = _active;
    final blocks = route == null ? const <_Block>[] : _blocks(route);
    final shut = [for (final p in _points.where((p) => p.isClosed)) p.name];
    final news = _news, now = DateTime.now(), dirs = _dirs;
    final at = news?.lastSuccessAt;
    final text = settings.lang == AppLang.ar
        ? lebanese(
            state: _offline
                ? NewsState.offline
                : _failed
                    ? NewsState.failed
                    : news == null || (!_fresh && shut.isEmpty)
                        ? NewsState.loading
                        : news.isStale(now)
                            ? NewsState.stale
                            : NewsState.fresh,
            closed: shut,
            route: route != null,
            on: [for (final b in blocks) if (b.hit == Hit.onRoute) b.name],
            near: [for (final b in blocks) if (b.hit != Hit.onRoute) b.name],
            checked: at == null ? null : now.difference(at),
            arrive: dirs == null ? null : Duration(seconds: dirs.options[dirs.chosen].seconds.round()),
          )
        : [answer.title, ...{if (route != null) for (final b in blocks) b.name else ...shut}.take(6), ?answer.detail].join('. ');
    // 3al iPhone: yensama3 7atta w l telephone 3al silent, w ywatte sawt l mousi2a.
    if (isIPhone) {
      await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback, [IosTextToSpeechAudioCategoryOptions.duckOthers]);
    }
    await _tts.setLanguage(code);
    if (!mounted) return;
    setState(() => _speaking = true);
    await _tts.speak(text);
  }

  @override
  void dispose() {
    _life.dispose();
    _timer?.cancel();
    _retry?.cancel();
    _historyRetry?.cancel();
    _tts.stop();
    _gps?.cancel();
    if (_drive != null) WakelockPlus.disable().catchError((_) {});
    _panel.dispose();
    super.dispose();
  }

  // ---- Data ----

  Future<void> _refresh() async {
    if (_loading) return;
    setState(() => _loading = true);
    NewsData? news;
    var failed = false, offline = false;
    try {
      news = await Api.news();
    } catch (e) {
      debugPrint('news: $e');
      failed = true;
      offline = isOffline(e);
    }
    if (!mounted) return;
    final back = _offline && !offline;
    setState(() {
      _loading = false;
      _failed = failed;
      _offline = offline;
      _fresh = _fresh || news != null;
      _news = news ?? _news;
    });
    _draw();
    if (news != null) {
      _markSeen();
      _planTrips();
      _checkAhead();
    }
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

  // ---- Location ----

  /// Bas ykbos l zerr. L mawke3 byeb2a 3al telephone.
  Future<void> _locate() async {
    final me = await _position();
    if (me != null) {
      await _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(me.lat, me.lng), 15.5));
    }
  }

  void _center(Spot at) {
    if (_picking || _to != null) return;
    // L shakhes 7arrak l map b ido: ma mnerja3 mnshida.
    final now = _map?.cameraPosition;
    if (now != null &&
        (metersBetween(now.target.latitude, now.target.longitude, _camera.target.latitude, _camera.target.longitude) > 100 ||
            (now.zoom - _camera.zoom).abs() > .1)) {
      return;
    }
    // L map ma tolo3 ba3d: hek btefta7 deghre bel matra7 l sa7.
    _camera = CameraPosition(target: LatLng(at.lat, at.lng), zoom: 14);
    _map?.moveCamera(CameraUpdate.newCameraPosition(_camera));
  }

  /// Bas yefta7 l app: l map 3ande deghre. Bala rase2el iza ma zabat.
  Future<void> _openAtMe({bool ask = true}) async {
    if (_locating) return;
    try {
      var allowed = await Geolocator.checkPermission();
      if (allowed == LocationPermission.denied && ask) allowed = await Geolocator.requestPermission();
      if (allowed == LocationPermission.denied || allowed == LocationPermission.deniedForever || !mounted) return;
      if (!kIsWeb) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null && DateTime.now().difference(last.timestamp).inHours < 12) _gotMe(last);
      }
      if (!ask && !await Geolocator.isLocationServiceEnabled()) return;
      // Iza l mawke3 matfe, Android byes2al deghre "sha8lo?".
      _gotMe(await Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 40))));
      _meAt = DateTime.now();
    } catch (e) {
      debugPrint('open at me: $e');
    }
  }

  void _gotMe(Position at) {
    final me = (lat: at.latitude, lng: at.longitude);
    if (!mounted || !inLebanon(me)) return;
    setState(() => _me = me);
    _draw();
    _center(me);
  }

  Null _tell(String text) {
    _say(text);
    return null;
  }

  Future<Spot?>? _finding;
  Future<Spot?> _position() => _finding ??= _find().whenComplete(() => _finding = null);

  Future<Spot?> _find() async {
    setState(() => _locating = true);
    try {
      // 3al Android, getCurrentPosition bi farje "sha8el l mawke3?" la7alo.
      if (kIsWeb && !await Geolocator.isLocationServiceEnabled()) {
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
      _meAt = DateTime.now();
      _draw();
      // L tashwish 3al GPS bi Lebnen momken y7ott l shakhes b matra7 tene.
      if (at.accuracy > 150) _say(tr('موقعك تقريبي الآن', 'Your location is approximate right now', 'Votre position est approximative'));
      return me;
    } on LocationServiceDisabledException {
      if (!mounted) return null;
      return _tell(tr('الموقع مطفأ في الهاتف. شغّله ثم حاول مجدداً', 'Location is off on this phone. Turn it on and try again', 'La localisation est désactivée. Activez-la puis réessayez'));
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

  // ---- Trip ----

  void _setSaved(Saved s) {
    if (mounted) setState(() => _saved = s);
    s.save().catchError((Object e) => debugPrint('save: $e'));
    _draw();
    _markSeen();
  }

  /// Kabse 3a "men" aw "ila": btefta7 aw bet sakker la2i7ta.
  void _toggle(End end) {
    HapticFeedback.selectionClick();
    setState(() {
      _opened = _opened == end && !_picking ? null : end;
      _picking = false;
    });
  }

  void _closeList() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _opened = null;
      _picking = false;
    });
  }

  void _pickOnMap() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _picking = true);
    _zoomForPicking();
  }

  Future<void> _placeSpot() async {
    final at = _map?.cameraPosition?.target;
    if (at == null) return _say(tr('انتظر حتى تظهر الخريطة', 'Wait for the map to appear', "Attendez l'affichage de la carte"));
    final spot = (lat: at.latitude, lng: at.longitude);
    final name = nameNear(await loadShops(), spot);
    if (!mounted || !_picking) return;
    _choose(Address(id: '${DateTime.now().microsecondsSinceEpoch}', name: name, spot: spot));
  }

  /// Khtar 3enwen: byen7at deghre, w iza sar fi "men" w "ila", l tari2 btotla3 la7ala.
  void _choose(Address p) {
    final end = _opened;
    if (end == null) return;
    HapticFeedback.lightImpact();
    var picked = p;
    if (!p.isHere) {
      final (next, same) = _saved.use(p);
      picked = same;
      _setSaved(next);
    }
    final was = end == End.from ? _from : _to, other = end == End.from ? _to : _from;
    setState(() {
      // Nafs l 3enwen bel jihten: mnbaddelon.
      final swapped = other?.id == picked.id ? was : other;
      _from = end == End.from ? picked : swapped;
      _to = end == End.to ? picked : swapped;
    });
    _closeList();
    _go();
  }

  void _swap() {
    HapticFeedback.selectionClick();
    setState(() {
      final was = _from;
      _from = _to;
      _to = was;
      _opened = null;
    });
    _go();
  }

  void _show(Way way) {
    setState(() {
      _from = _saved.find(way.from);
      _to = _saved.find(way.to);
    });
    _go();
  }

  void _clear() {
    _going++;
    setState(() {
      _from = Address.here;
      _to = null;
      _dirs = null;
      _planning = false;
    });
    _closeList();
    _draw();
  }

  void _forget(Address p) {
    final before = _saved;
    _setSaved(before.remove(p));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false,
        duration: const Duration(seconds: 6),
        content: Text(tr('حُذف «${p.label}»', '“${p.label}” deleted', '« ${p.label} » supprimé')),
        action: SnackBarAction(label: tr('تراجع', 'Undo', 'Annuler'), onPressed: () => _setSaved(before)),
      ));
  }

  /// Bye7sob l toro2 l ne2sa ben l 3anewin. Bala internet, bi jarreb ma3 l akhbar l jeye.
  Future<void> _planTrips() async {
    if (_planningTrips) return;
    _planningTrips = true;
    try {
      while (mounted) {
        final next = _saved.missing.where((m) => !_noTrip.contains(m)).firstOrNull;
        if (next == null) break;
        try {
          final trip = await Trip.plan(next.$1, next.$2);
          if (mounted) _setSaved(_saved.withTrip(trip));
        } on StateError {
          _noTrip.add(next);
        }
      }
    } catch (e) {
      debugPrint('trip: $e');
    } finally {
      _planningTrips = false;
    }
  }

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

  // ---- Directions ----

  List<Closure> get _closures => [
        for (final p in _points)
          if (p.isClosed && !p.isArea) (lat: p.lat, lng: p.lng, road: p.road),
      ];

  /// Mawke3 l shakhes, aw null iza lezem ykhtar b ido.
  Future<Spot?> _startSpot() async {
    // 3refna wein houwe men shway: ma mnontor l GPS marra tenye.
    final known = _me, at = _meAt;
    if (known != null && at != null && DateTime.now().difference(at).inSeconds < 90 && inLebanon(known)) return known;
    final me = await _position();
    if (!mounted || me == null) return null;
    if (!inLebanon(me)) {
      return _tell(tr('الهاتف يحدد موقعك خارج لبنان. اختر عنواناً من اللائحة', 'Your phone places you outside Lebanon. Choose an address from the list', 'Le téléphone vous situe hors du Liban. Choisissez une adresse dans la liste'));
    }
    return me;
  }

  /// Bi jib l tari2 ben "men" w "ila". Iza ghayyar ra2yo bel nos, l jaweb l 2adim byenkabb.
  Future<void> _go() async {
    final turn = ++_going;
    final from = _from, to = _to;
    setState(() {
      _dirs = null;
      _planning = from != null && to != null;
    });
    _draw();
    if (from == null || to == null) return;
    bool old() => !mounted || turn != _going;
    try {
      Spot? me;
      if (from.isHere || to.isHere) {
        me = await _startSpot();
        if (old() || me == null) return;
      }
      final a = from.isHere ? me! : from.spot, b = to.isHere ? me! : to.spot;
      if (metersBetween(a.lat, a.lng, b.lat, b.lng) < 200) {
        return _say(tr('العنوانان قريبان جداً', 'The two addresses are too close', 'Les deux adresses sont trop proches'));
      }
      final dirs = await Directions.plan(a, b, to.label, _closures);
      if (old()) return;
      setState(() => _dirs = dirs);
      _draw();
      HapticFeedback.lightImpact();
      _fit(dirs.route, bottom: .54);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_panel.isAttached) {
          _panel.animateTo(.5, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });
    } on NoRoute {
      if (!old()) _say(tr('لا طريق للسيارة بين العنوانين', 'No road by car between these addresses', 'Aucune route en voiture entre ces adresses'));
    } catch (e) {
      debugPrint('directions: $e');
      if (!old()) _say(tr('تعذّر حساب الطريق. تأكد من الإنترنت وحاول مجدداً', 'Could not work out the route. Check your internet and try again', 'Trajet introuvable. Vérifiez internet et réessayez'));
    } finally {
      if (!old()) setState(() => _planning = false);
    }
  }

  // ---- Drive ----

  Future<void> _startDrive() async {
    final dirs = _dirs;
    if (dirs == null || _planning || _drive != null) return;
    setState(() => _planning = true);
    final me = await _startSpot();
    if (!mounted) return;
    setState(() => _planning = false);
    if (me == null || _dirs != dirs) return;
    // Li ken ma3rouf abel ma yballesh, mbayyan aslan bel lawha.
    _warned.addAll([for (final b in _blocks(dirs.route)) b.name]);
    _begin(dirs);
    // B3id 3an l khat: mnballesh men wein ma houwe.
    if (_drive!.update(me).off > 150) {
      await _reroute(me);
    } else {
      _begin(dirs);
      _moved(me, 0);
    }
    if (!mounted || _drive == null) return;
    WakelockPlus.enable().catchError((Object e) => debugPrint('awake: $e'));
    _gps = Geolocator.getPositionStream(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 4))
        .listen((p) {
      if (p.accuracy > 80) return;
      _moved((lat: p.latitude, lng: p.longitude), p.speed.isFinite ? max(0, p.speed) : 0);
    }, onError: (Object e) {
      debugPrint('drive: $e');
      if (mounted) _say(tr('ضاع موقعك. تأكد أن الموقع شغّال', 'Lost your location. Check that it is on', 'Position perdue. Vérifiez la localisation'));
    });
  }

  void _begin(Directions dirs) {
    final o = dirs.options[dirs.chosen];
    setState(() {
      _dirs = dirs;
      _drive = Drive(o.line, o.steps, seconds: o.seconds);
      _now = null;
      _follow = true;
      _lost = 0;
    });
    _draw();
  }

  void _moved(Spot me, double speed) {
    final drive = _drive;
    if (!mounted || drive == null) return;
    final now = drive.update(me, speed: speed);
    _lost = now.off > 50 ? _lost + 1 : 0;
    _meAt = DateTime.now();
    setState(() {
      _me = now.off > 50 ? me : now.at;
      _now = now;
    });
    _moveMe();
    if (now.say case final text?) _tell2(text);
    if (now.arrived) {
      _endDrive(arrived: true);
    } else if (_lost >= 3) {
      _reroute(me);
    }
  }

  void _moveMe() {
    final me = _me, now = _now, map = _map, symbol = _meSymbol;
    if (me == null || map == null) return;
    if (symbol != null) {
      _drawing = _drawing.then((_) async {
        if (_meSymbol == symbol) await map.updateSymbol(symbol, SymbolOptions(geometry: LatLng(me.lat, me.lng)));
      }).catchError((Object e) => debugPrint('me: $e'));
    }
    if (!_follow || now == null) return;
    // L siyara ta7et shway, la ybayyen li eddemna.
    final at = forward(me, now.bearing, 45);
    map.animateCamera(
        CameraUpdate.newCameraPosition(CameraPosition(target: LatLng(at.lat, at.lng), zoom: 17, bearing: now.bearing, tilt: 40)),
        duration: const Duration(milliseconds: 900));
  }

  /// Sawt l tari2. Bala rase2el iza ma fi sawt: l kteebe mbayyne.
  Future<void> _tell2(String text) async {
    if (_mute) return;
    try {
      final code = await _voice();
      if (code == null) {
        if (_said == null && mounted) _say(tr('لا صوت عربي على هذا الهاتف. التعليمات مكتوبة فوق', 'No voice on this phone. Follow the text above', 'Pas de voix sur ce téléphone. Suivez le texte en haut'));
        _said = DateTime.now();
        return;
      }
      _said = DateTime.now();
      if (isIPhone) {
        await _tts.setIosAudioCategory(
            IosTextToSpeechAudioCategory.playback, [IosTextToSpeechAudioCategoryOptions.duckOthers]);
      }
      await _tts.setLanguage(code);
      await _tts.speak(text);
    } catch (e) {
      debugPrint('voice: $e');
    }
  }

  /// Ghalat bel tari2, aw n2ata3 eddemo: mn7sob men jdid men wein ma houwe.
  Future<void> _reroute(Spot me, {String? closed}) async {
    final last = _rerouted, dirs = _dirs;
    if (_rerouting || dirs == null || (last != null && DateTime.now().difference(last).inSeconds < 12)) return;
    _rerouted = DateTime.now();
    setState(() => _rerouting = true);
    final turn = _going;
    try {
      final next = await Directions.plan(me, dirs.to, dirs.name, _closures);
      if (!mounted || _drive == null || turn != _going) return;
      final still = closed != null && _blocks(next.route).any((b) => b.hit == Hit.onRoute);
      _begin(next);
      _rerouted = DateTime.now();
      if (closed != null) {
        _tell2(still
            ? tr('انتبه، الطريق مقطوعة قدّامك عند $closed، وما لقينا طريق غيرها', 'Careful, the road ahead is closed at $closed, and we found no other way', 'Attention, la route est coupée à $closed, et nous ne trouvons pas d’autre trajet')
            : tr('انقطعت الطريق قدّامك عند $closed. غيّرتلك الطريق', 'The road ahead closed at $closed. Here is another way', 'Route coupée devant vous à $closed. Voici un autre trajet'));
      }
      _moved(_me ?? me, 0);
    } catch (e) {
      debugPrint('reroute: $e');
    } finally {
      if (mounted) setState(() => _rerouting = false);
    }
  }

  final _warned = <String>{};

  /// Kel ma yousal khabar: fi shi n2ata3 eddemna?
  void _checkAhead() {
    final drive = _drive, me = _me;
    if (drive == null || me == null) return;
    final b = _blocks(drive.ahead).where((b) => b.hit == Hit.onRoute).firstOrNull;
    if (b == null || !_warned.add(b.name)) return;
    _rerouted = null;
    _reroute(me, closed: b.name);
  }

  void _endDrive({bool arrived = false}) {
    _gps?.cancel();
    _gps = null;
    if (!arrived) _tts.stop();
    WakelockPlus.disable().catchError((Object e) => debugPrint('awake: $e'));
    final map = _map, me = _me;
    setState(() {
      _drive = null;
      _now = null;
      _rerouting = false;
    });
    _warned.clear();
    if (map != null && me != null) {
      map.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(target: LatLng(me.lat, me.lng), zoom: 15.5)));
    }
    if (arrived) {
      _say(tr('وصلت', 'You have arrived', 'Vous êtes arrivé'));
      _clear();
    } else {
      _draw();
    }
  }

  void _option(int i) {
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
      if (hit != null) out.add((hit: hit, name: p.name, when: timeAgo(p.publishedAt), item: p, open: () => _showPoint(p)));
    }
    int rank(_Block b) => b.hit == Hit.onRoute ? 0 : 1;
    return out..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  // ---- Share ----

  Future<void> _whatsApp(String title, DateTime at, double lat, double lng) {
    String two(int n) => n.toString().padLeft(2, '0');
    final t = at.toLocal();
    final text = [
      title,
      '${t.day}/${t.month} ${two(t.hour)}:${two(t.minute)}',
      '${tr('المكان (تقريبي)', 'Place (approximate)', 'Lieu (approximatif)')}: https://maps.google.com/?q=${lat.toStringAsFixed(4)},${lng.toStringAsFixed(4)}',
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

  // ---- Map ----

  Future<void> _onStyleLoaded() async {
    final map = _map;
    if (map == null) return;
    if (!mounted) return;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    for (final mark in Mark.values) {
      await map.addImage(mark.name, await _image(mark, ratio));
    }
    await map.addImage('to', await _image(null, ratio, icon: Icons.flag));
    await map.addImage('from', await _image(null, ratio, icon: Icons.directions_car));
    await map.addImage('me', await _dot(ratio));
    await map.addImage('car', await _arrow(ratio));
    await map.setSymbolIconAllowOverlap(true);
    // L mawke3 momken yousal abel ma tejhaz l map.
    if (!_picking && _dirs == null) await map.moveCamera(CameraUpdate.newCameraPosition(_camera));
    _styleReady = true;
    _seenMarks = {};
    _draw();
    _shopsFor = null;
    _drawShops();
  }

  LatLngBounds? _shopsFor;

  /// Bas li b shashtak (w shway 7awleha), men zoom 15 w tlou3.
  Future<void> _drawShops() async {
    final map = _map;
    if (map == null || !_styleReady || (map.cameraPosition?.zoom ?? 0) < 14.7) return;
    try {
      final v = await map.getVisibleRegion();
      final had = _shopsFor;
      if (had != null &&
          had.southwest.latitude <= v.southwest.latitude &&
          had.southwest.longitude <= v.southwest.longitude &&
          had.northeast.latitude >= v.northeast.latitude &&
          had.northeast.longitude >= v.northeast.longitude &&
          // Ba3d ma n2arreb ktir, l limit bi khalle ma7allet ne2sa.
          had.northeast.latitude - had.southwest.latitude < 3 * (v.northeast.latitude - v.southwest.latitude)) {
        return;
      }
      final dy = (v.northeast.latitude - v.southwest.latitude) * .3, dx = (v.northeast.longitude - v.southwest.longitude) * .3;
      final area = LatLngBounds(
          southwest: LatLng(v.southwest.latitude - dy, v.southwest.longitude - dx),
          northeast: LatLng(v.northeast.latitude + dy, v.northeast.longitude + dx));
      final all = await loadShops();
      if (!mounted || _map != map || !_styleReady) return;
      await map.setGeoJsonSource(shopSource, shopsAround(all,
          south: area.southwest.latitude, north: area.northeast.latitude,
          west: area.southwest.longitude, east: area.northeast.longitude));
      _shopsFor = area;
    } catch (e) {
      debugPrint('shops: $e');
    }
  }

  static Future<Uint8List> _arrow(double ratio) async {
    const size = 52.0, c = Offset(size / 2, size / 2);
    final recorder = ui.PictureRecorder();
    final shape = Path()
      ..moveTo(26, 10)
      ..lineTo(38, 38)
      ..lineTo(26, 32)
      ..lineTo(14, 38)
      ..close();
    Canvas(recorder)
      ..scale(ratio)
      ..drawCircle(c, 25, Paint()..color = Colors.black26)
      ..drawCircle(c, 23, Paint()..color = Colors.white)
      ..drawPath(shape, Paint()..color = Sign.blue);
    final px = (size * ratio).ceil();
    final image = await recorder.endRecording().toImage(px, px);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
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

  void _draw() {
    _drawing = _drawing.then((_) => _drawNow()).catchError((Object e) => debugPrint('draw: $e'));
  }

  Future<void> _drawNow() async {
    final map = _map;
    if (map == null || !_styleReady || !mounted) return;
    _shownPoints = _points;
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
            lineColor: '#C9201C',
            lineWidth: 7,
            lineJoin: 'round'));
      }
    }

    for (final (i, p) in _shownPoints.indexed) {
      add(p.lat, p.lng, p.isClosed ? Mark.closed : Mark.open, p.road, 'news', i);
    }
    final dirs = _dirs;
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
    final me = _me;
    if (me != null) {
      symbols.add(SymbolOptions(geometry: LatLng(me.lat, me.lng), iconImage: _drive == null ? 'me' : 'car', iconSize: iconSize));
      data.add({'kind': 'me'});
    }
    _meSymbol = null;
    await map.clearLines();
    await map.clearSymbols();
    if (path.isNotEmpty || casings.isNotEmpty) await map.addLines([...path, ...casings, ...lines]);
    if (symbols.isEmpty) return;
    final drawn = await map.addSymbols(symbols, data);
    if (me != null) _meSymbol = drawn.last;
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
    if (_opened != null || ModalRoute.of(context)?.isCurrent == false) return;
    final index = (symbol.data?['index'] as num?)?.toInt();
    if (index == null) return;
    if (index < _shownPoints.length) _showPoint(_shownPoints[index]);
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
          : '${stateOf(p)}$sep${timeAgo(p.publishedAt)}',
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
        if (live)
          _shareButton(() => _whatsApp(
              '${p.isClosed ? '🔴' : '🟢'} ${p.name}: ${stateOf(p)}',
              p.publishedAt,
              p.lat,
              p.lng)),
      ],
    );
  }

  // ---- UI ----

  /// Li mbayyan 3al lawha w li byen2al bel sawt.
  ({Color color, String title, String? detail}) _answer() {
    final now = DateTime.now();
    final news = _news;
    final closed = _points.where((p) => p.isClosed).length;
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
          CustomPaint(size: Size.square(30), painter: MarkPainter(Mark.near)),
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

  Widget _tools() {
    Widget round(String tip, IconData icon, VoidCallback onTap) => Material(
          elevation: 3,
          color: Sign.surface,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: IconButton(tooltip: tip, color: Sign.text, onPressed: onTap, icon: Icon(icon)),
        );
    return Row(spacing: 8, children: [
      MapChip(icon: Icons.today_outlined, label: tr('ملخص اليوم', 'Today', "Aujourd'hui"), onTap: _openHistory),
      Spacer(),
      round(widget.dark ? tr('فاتح', 'Light', 'Clair') : tr('داكن', 'Dark', 'Sombre'),
          widget.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          () => settings.setTheme(widget.dark ? ThemeMode.light : ThemeMode.dark)),
      round(tr('الإعدادات', 'Settings', 'Réglages'), Icons.tune, _openSettings),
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
                try {
                  final h = await Api.history(31);
                  _history = h;
                  return h;
                } catch (_) {
                  // Bala internet: ekher nos5a ma7fouza.
                  final saved = _history ?? await Api.savedHistory();
                  if (saved != null) return saved;
                  rethrow;
                }
              })));

  Widget _summaryTile() {
    final h = _history;
    return ListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Icon(Icons.today_outlined, color: Sign.accent),
      title: Text(tr('ملخص اليوم', 'Today in short', "Résumé d'aujourd'hui"),
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Sign.text)),
      subtitle: Text(
          h == null
              ? tr('اليوم، آخر 7 أيام، وآخر 30 يوماً', 'Today, the last 7 days and the last 30 days', "Aujourd'hui, 7 jours et 30 jours")
              : todaySummary(h.today(DateTime.now())),
          style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
      onTap: _openHistory,
    );
  }

  /// Jaweb "Feyye ousal?" bas ykoun fi tari2 mkhtara.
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
    final sure = b.hit == Hit.onRoute;
    return (
      color: sure ? Sign.red : _warn,
      title: sure
          ? tr('قطع على طريقك: ${b.name}', 'Closure on your route: ${b.name}', 'Coupure sur votre trajet : ${b.name}')
          : tr('قطع قريب من طريقك: ${b.name}', 'Closure near your route: ${b.name}', 'Coupure près de votre trajet : ${b.name}'),
      detail: blocks.length > 1 ? '${tr('و${blocks.length - 1} غيره على طريقك أو قربها.', '${blocks.length - 1} more on or near your route.', '${blocks.length - 1} de plus sur le trajet ou à côté.')} $all' : all
    );
  }

  Widget _directionsTile(Directions dirs) {
    final news = _news;
    final blind = news == null || _failed || news.isStale(DateTime.now());
    final rows = [
      for (final o in dirs.options) (option: o, blocks: _blocks(o.line)),
    ];
    bool closed(_Block b) => b.hit == Hit.onRoute;
    final stuck = rows.every((r) => r.blocks.any(closed));
    String state(List<_Block> blocks) {
      if (blocks.isEmpty) return tr('لا خبر عن قطع عليها', 'No news of closures on it', 'Aucune coupure signalée');
      final b = blocks.first;
      if (closed(b)) return tr('مقطوعة: ${b.name}', 'Closed: ${b.name}', 'Coupée : ${b.name}');
      return tr('قطع قريب منها: ${b.name}', 'Closure nearby: ${b.name}', 'Coupure à proximité : ${b.name}');
    }

    final now = rows[dirs.chosen];
    String at(_Block b) => b.name;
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
            tooltip: tr('اسمع الوضع', 'Listen', 'Écouter'),
            onPressed: _speak,
            icon: Icon(_speaking ? Icons.stop_circle_outlined : Icons.volume_up_outlined),
          ),
          IconButton(
            tooltip: tr('احسب من جديد', 'Work out again', 'Recalculer'),
            onPressed: _planning ? null : _go,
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
            onTap: () => _option(i),
          ),
      if (!(_to?.isHere ?? true))
        Padding(
          padding: EdgeInsets.fromLTRB(20, 10, 20, 2),
          child: FilledButton.icon(
              onPressed: _planning ? null : _startDrive,
              icon: Icon(Icons.navigation),
              label: Text(tr('ابدأ', 'Start', 'Démarrer'))),
        ),
      if (Alerts.supported) _alertSwitch(dirs),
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

  Widget _alertSwitch(Directions dirs) {
    final way = (from: _from?.id ?? '', to: _to?.id ?? '');
    return SwitchListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: 20),
      title: Text(tr('نبّهني إذا انقطعت هذه الطريق', 'Alert me if this route closes', 'M’alerter si ce trajet est coupé'),
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Sign.text)),
      subtitle: Text(
          tr('حتى لو كان التطبيق مغلقاً، من 5 صباحاً حتى 11 ليلاً.', 'Even when the app is closed, 5 am to 11 pm.', 'Même application fermée, de 5 h à 23 h.'),
          style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
      value: _alerts && _saved.watched.contains(way),
      onChanged: _to!.isHere ? null : (on) => on ? _watch(dirs) : _unwatch(way),
    );
  }

  /// L toro2 li 3am nnabbeh 3anon, w shu wad3on hala2.
  List<Widget> _watchedTiles() => [
        if (_alerts && _saved.watched.isNotEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 2),
            child: Text(tr('ننبّهك عن هذه الطرقات', 'We alert you about these routes', 'Nous vous alertons pour ces trajets'),
                style: TextStyle(fontSize: 14, color: Sign.muted)),
          ),
        if (_alerts)
          for (final w in _saved.watched)
            if (_saved.tripOf(w) case final trip?) _watchedTile(w, _blocks(trip.route).firstOrNull),
      ];

  Widget _watchedTile(Way w, _Block? b) => ListTile(
        contentPadding: EdgeInsetsDirectional.fromSTEB(20, 0, 8, 0),
        leading: b == null
            ? Icon(Icons.notifications_active_outlined, color: Sign.accent, size: 28)
            : CustomPaint(size: Size.square(30), painter: MarkPainter(b.hit == Hit.onRoute ? Mark.closed : Mark.near)),
        title: Text(
            tr('من ${_saved.find(w.from)!.label} إلى ${_saved.find(w.to)!.label}', '${_saved.find(w.from)!.label} to ${_saved.find(w.to)!.label}', '${_saved.find(w.from)!.label} à ${_saved.find(w.to)!.label}'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Sign.text)),
        subtitle: Text(
            b == null
                ? tr('لا خبر عن قطع عليها', 'No news of closures on it', 'Aucune coupure signalée')
                : b.hit == Hit.onRoute
                    ? tr('مقطوعة: ${b.name}', 'Closed: ${b.name}', 'Coupée : ${b.name}')
                    : tr('قطع قريب منها: ${b.name}', 'Closure nearby: ${b.name}', 'Coupure à proximité : ${b.name}'),
            style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
        onTap: () => _show(w),
        trailing: IconButton(
            tooltip: tr('أوقف التنبيه', 'Stop the alert', "Arrêter l'alerte"),
            color: Sign.muted,
            onPressed: () => _unwatch(w),
            icon: Icon(Icons.close)),
      );

  /// Khtar l tnen bas l tari2 ma 7adret.
  Widget _retryTile() => Padding(
        padding: EdgeInsets.fromLTRB(20, 2, 20, 10),
        child: _planning
            ? Text(tr('جارٍ حساب الطريق', 'Working out the route', 'Calcul du trajet'), style: TextStyle(fontSize: 16, color: Sign.muted))
            : OutlinedButton.icon(
                onPressed: _go,
                icon: Icon(Icons.refresh),
                label: Text(tr('احسب الطريق من جديد', 'Work out the route again', 'Recalculer le trajet'))),
      );

  Widget _list(ScrollController? scroll) {
    final now = DateTime.now();
    // Li 3a tari2ak byotla3o fo2, fa ma mnkarreron hon.
    final route = _active;
    final mine = {if (route != null) for (final b in _blocks(route)) b.item};
    final points = _points.where((p) => !mine.contains(p)).toList();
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
      if (_dirs == null && _from != null && _to != null) _retryTile(),
      if (_dirs == null) ..._watchedTiles(),
      if (_dirs == null) _summaryTile(),
      if (_news == null && !_failed)
        const LoadingRows()
      else if (!_offline && route == null && points.isEmpty && alerts.isEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Text(tr('عند وصول خبر، تظهر الطريق هنا وعلى الخريطة.', 'When news comes in, the road shows here and on the map.', 'Dès une info, la route apparaît ici et sur la carte.'),
              style: TextStyle(fontSize: 15, color: Sign.muted, height: 1.6)),
        ),
      for (final p in points)
        RoadRow(
          mark: p.isClosed ? Mark.closed : Mark.open,
          title: p.name,
          subtitle: '${stateOf(p)}$sep${timeAgo(p.publishedAt, now)}',
          onTap: () => _goTo(p.lat, p.lng, () => _showPoint(p)),
        ),
      if (_dirs != null) _summaryTile(),
      if (alerts.isNotEmpty)
        Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 4),
          child: Text(tr('أخبار بلا موقع محدد', 'News without an exact place', 'Infos sans lieu précis'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
      for (final a in alerts)
        Padding(
            padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a.title,
                  textDirection: _direction(a.title), style: TextStyle(fontSize: 16, height: 1.5)),
              Text(timeAgo(a.publishedAt, now),
                  style: TextStyle(fontSize: 14, color: Sign.muted)),
            ]),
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
                  if (_drive != null)
                    TurnCard(now: _now, rerouting: _rerouting)
                  else FromToBar(
                    from: _from,
                    to: _to,
                    open: _opened,
                    busy: _planning || _locating,
                    onOpen: _toggle,
                    onSwap: _swap,
                    onClear: _to == null && _from != null ? null : _clear,
                  ),
                  if (_opened case final end? when !_picking)
                      AddressList(
                        key: ValueKey('list $end'),
                        end: end,
                        saved: _saved,
                        near: () => _me ?? switch (_map?.cameraPosition?.target) {
                          final at? => (lat: at.latitude, lng: at.longitude),
                          _ => null,
                        },
                        onPick: _choose,
                        onMap: _pickOnMap,
                        onRemove: _forget,
                      ),
                  if (_opened == null && _dirs == null) ...[
                    _tools(),
                    if (_update case final u?) _updateBar(u),
                  ],
                ])),
              ),
            );
    final drive = _drive;
    final left = _now?.left ?? drive?.length ?? 0;
    final panel = PointerInterceptor(child: drive != null ? DrivePanel(
        seconds: drive.secondsLeft(left),
        meters: left,
        mute: _mute,
        onMute: () {
          if (!_mute) _tts.stop();
          setState(() => _mute = !_mute);
        },
        onEnd: _endDrive) : MapPickPanel(end: _opened ?? End.to, onCancel: () => setState(() => _picking = false), onPlace: _placeSpot));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (widget.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent),
      child: PopScope(
        canPop: _opened == null && _to == null && _drive == null,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_drive != null) {
            _endDrive();
          } else if (_picking) {
            setState(() => _picking = false);
          } else if (_opened != null) {
            _closeList();
          } else {
            _clear();
          }
        },
        child: Scaffold(
          // L keyboard byotla3 fo2 l map, w ma bi zi7a.
          resizeToAvoidBottomInset: false,
          body: Stack(children: [
            if (style != null)
              Positioned(left: 0, top: 0, bottom: 0, right: mapRight, child: Listener(
                // 7arrak l map b ido: mnwa22ef l la7a2 la yekbos zerr l mawke3.
                onPointerMove: (e) {
                  if (_drive != null && _follow && e.delta.distance > 2) setState(() => _follow = false);
                },
                child: MapLibreMap(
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
                onCameraIdle: _drawShops,
                onMapClick: (_, at) {
                  if (_picking) {
                    _map?.animateCamera(CameraUpdate.newLatLng(at));
                  } else if (_opened != null) {
                    _closeList();
                  }
                },
              ))),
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
                          color: Sign.blue, width: 3),
                    ),
                    child: Center(
                        child: CircleAvatar(
                            radius: 4,
                            backgroundColor:
                                Sign.blue)),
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
                        child: _picking || _drive != null
                            ? SingleChildScrollView(child: panel)
                            : _list(null)),
                  ]),
                ),
              )
            else
              top,
            if (_opened == null || _picking)
              Positioned(
                // Shmel dayman: zerr ma3loumet l map 3al yamin.
                left: 12,
                bottom: wide ? 48 : height * (_picking || _drive != null ? (kIsWeb ? .3 : .25) : kIsWeb ? _peek + .06 : _peek + .02),
                child: PointerInterceptor(child: SizedBox.square(dimension: 50, child: FloatingActionButton(
                  shape: const CircleBorder(),
                  tooltip: tr('موقعي', 'My location', 'Ma position'),
                  backgroundColor: Sign.surface,
                  foregroundColor: Sign.accent,
                  onPressed: _drive == null
                      ? _locate
                      : () {
                          setState(() => _follow = true);
                          _moveMe();
                        },
                  child: _locating
                      ? SizedBox.square(
                          dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                      : Icon(_drive != null && !_follow ? Icons.navigation : Icons.my_location),
                ))),
              ),
            if (wide || (_opened != null && !_picking))
              // Bala hayda, l Stack byesghar la sefer.
              SizedBox.expand()
            else if (_picking || _drive != null)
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
