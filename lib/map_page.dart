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

import 'alerts.dart';
import 'api.dart';
import 'directions.dart';
import 'history.dart';
import 'map_style.dart';
import 'models.dart';
import 'net.dart';
import 'places.dart';
import 'places_page.dart';
import 'search.dart';
import 'settings.dart';
import 'shops.dart';
import 'theme.dart';
import 'trip.dart';
import 'update.dart';
import 'voice.dart';
import 'widgets.dart';

TextDirection _direction(String s) =>
    RegExp(r'[\u0600-\u06FF]').hasMatch(s) ? TextDirection.rtl : TextDirection.ltr;

enum _Picking { none, home, work, to, from }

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
  _Picking _pick = _Picking.none;
  bool get _picking => _pick != _Picking.none;
  final _book = ValueNotifier(const Saved());
  Saved get _saved => _book.value;
  Trip? get _trip => _saved.trip;

  /// L matra7 li 3am nghayyer mawke3o. Null: 3am nzid wa7ad jdid.
  SavedPlace? _moving;
  Place? _spotFound;

  /// Ba3d l bayt mnes2al 3al shoghol (awwal marra bas).
  bool _chain = false;
  bool _planningTrips = false;
  final _noTrip = <(Spot, Spot)>{};
  DateTime? _left;
  Spot? _me, _to;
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
      _book.value = s;
      setState(() {});
      // Abel ma yousal l GPS: l bayt, mesh nos beirut.
      if (s.home case final h? when _me == null) _center(h.spot);
      _draw();
      _markSeen();
      _planTrips();
    });
    if (!settings.noLocation && !settings.startTrip) _openAtMe();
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
      _pick = _Picking.home;
      _chain = true;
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

  Future<void> _setAlerts(bool on) async {
    try {
      if (on && !await Alerts.turnOn()) {
        if (mounted) _say(tr('اسمح بالإشعارات من إعدادات الهاتف', 'Allow notifications in your phone settings', 'Autorisez les notifications dans les réglages du téléphone'));
        return;
      }
      if (!on) await Alerts.turnOff();
      if (!mounted) return;
      setState(() => _alerts = on);
      if (on) Alerts.onPush(_refresh).catchError((Object e) => debugPrint('push: $e'));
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

  /// By2oul l wad3 bel sawt: bel 3arabe lebnene (voice.dart), ghayr hek metel l lawha.
  Future<void> _speak() async {
    if (_speaking) {
      await _tts.stop();
      return _stoppedSpeaking();
    }
    final codes = switch (settings.lang) {
      AppLang.ar => ['ar-LB', 'ar', 'ar-SA', 'ar-001', 'ar-EG', 'ar-XA'],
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
    _panel.dispose();
    _book.dispose();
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
    if (_picking || _dirs != null) return;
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

  Future<Spot?> _position() async {
    if (_locating) return null;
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
      _draw();
      // L tashwish 3al GPS bi Lebnen momken y7ott l shakhes b matra7 tene.
      if (at.accuracy > 150) _say(tr('الموقع تقريبي. حرّك الخريطة إذا لزم', 'This location is approximate. Move the map if needed', 'Position approximative. Déplacez la carte si besoin'));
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
    _book.value = s;
    if (mounted) setState(() {});
    s.save().catchError((Object e) => debugPrint('save: $e'));
    _draw();
    _markSeen();
  }

  /// Bi zid bayt/shoghol, aw bi ghayyer mawke3 [moving].
  void _pickSpot(Kind kind, {SavedPlace? moving, bool chain = false}) {
    setState(() {
      _moving = moving;
      _spotFound = null;
      _chain = chain;
      _pick = kind == Kind.home ? _Picking.home : _Picking.work;
    });
    final at = moving?.spot;
    at == null
        ? _zoomForPicking()
        : _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(at.lat, at.lng), 16));
  }

  void _stopPicking() => setState(() {
        _pick = _Picking.none;
        _moving = null;
        _chain = false;
      });

  Future<void> _spotHere() async {
    final me = await _startSpot();
    if (me != null && _picking) {
      await _map?.animateCamera(CameraUpdate.newLatLngZoom(LatLng(me.lat, me.lng), 17));
    }
  }

  Future<void> _placeSpot() async {
    final at = _map?.cameraPosition?.target;
    if (at == null) return _say(tr('انتظر حتى تظهر الخريطة', 'Wait for the map to appear', "Attendez l'affichage de la carte"));
    final spot = (lat: at.latitude, lng: at.longitude);
    final kind = _pick == _Picking.home ? Kind.home : Kind.work;
    final moving = _moving;
    final SavedPlace place;
    if (moving != null) {
      place = moving.edit(spot: spot);
      _setSaved(_saved.replace(place));
    } else {
      // Awwal wa7ad esmo "البيت"/"العمل" bala so2al. Ba3do lezem esem la nfarre2.
      final others = _saved.of(kind).length;
      var name = '';
      if (others > 0) {
        final found = _spotFound;
        final near = found != null &&
            metersBetween(found.spot.lat, found.spot.lng, spot.lat, spot.lng) < 300;
        final answer = await showModalBottomSheet<Object>(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          backgroundColor: Sign.surface,
          builder: (_) => PointerInterceptor(
              child: NameForm(
                  title: tr('ماذا نسمّيه؟', 'What should we call it?', 'Quel nom lui donner ?'),
                  name: near ? found.name.characters.take(30).toString() : '${kindName(kind)} ${others + 1}')),
        );
        if (answer is! String || !mounted) return;
        name = answer;
      }
      place = SavedPlace(id: '${DateTime.now().microsecondsSinceEpoch}', kind: kind, spot: spot, name: name);
      _setSaved(_saved.add(place));
    }
    HapticFeedback.lightImpact();
    final next = _chain && kind == Kind.home && _saved.of(Kind.work).isEmpty;
    if (next) {
      _pickSpot(Kind.work);
    } else {
      setState(() {
        _pick = _Picking.none;
        _moving = null;
      });
    }
    _say(tr('حُفظ «${place.label}»', '“${place.label}” saved', '« ${place.label} » enregistré'));
    await _planTrips();
    final trip = _trip;
    if (!next && mounted && !_picking && _dirs == null && trip != null && (trip.home == spot || trip.work == spot)) {
      _showRoute(trip);
    }
  }

  /// Bye7sob l toro2 l ne2sa ben l bayt w l marakez. Bala internet, bi jarreb ma3 l akhbar l jeye.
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

  void _openPlaces() {
    void back(VoidCallback then) {
      Navigator.pop(context);
      then();
    }

    Navigator.push(
        context,
        MaterialPageRoute<void>(
            builder: (_) => PlacesPage(
                  saved: _book,
                  onAdd: (k) => back(() => _pickSpot(k)),
                  onMove: (p) => back(() => _pickSpot(p.kind, moving: p)),
                  onChange: (s) {
                    _setSaved(s);
                    _planTrips();
                  },
                )));
  }

  /// Wa7ad: deghre. Aktar: aya wa7ad? Wala wa7ad: zido.
  void _goKind(Kind kind) {
    final all = _saved.of(kind);
    if (all.isEmpty) return _pickSpot(kind);
    if (all.length == 1) {
      _goSaved(all.first);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: Sign.surface,
      builder: (sheet) => PointerInterceptor(
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Text(tr('إلى أين؟', 'Where to?', 'Où allez-vous ?'),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Sign.text)),
              ),
              for (final p in all)
                ListTile(
                  contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                  leading: Icon(kindIcon(kind), color: Sign.accent, size: 28),
                  title: Text(p.label, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Sign.text)),
                  onTap: () {
                    Navigator.pop(sheet);
                    _goSaved(p);
                  },
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 6, 20, 14),
                child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheet);
                      _openPlaces();
                    },
                    icon: Icon(Icons.edit_outlined),
                    label: Text(tr('أضف أو عدّل أو احذف', 'Add, edit or delete', 'Ajouter, modifier ou supprimer'))),
              ),
            ]),
          ),
        ),
      ),
    );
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

  void _otherRoute() {
    final trip = _trip!.next();
    _setSaved(_saved.withTrip(trip));
    _showRoute(trip);
  }

  void _chooseDaily(SavedPlace p) {
    HapticFeedback.selectionClick();
    _setSaved(_saved.choose(p));
    if (_trip case final t?) _showRoute(t);
    _planTrips().then((_) {
      if (_trip case final t? when mounted && !_picking && _dirs == null) _showRoute(t);
    });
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

  List<Closure> get _closures => [
        for (final p in _points)
          if (p.isClosed && !p.isArea) (lat: p.lat, lng: p.lng, road: p.road),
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
    if (!inLebanon(me)) {
      return _tell(tr('الهاتف يحدد موقعك خارج لبنان. اختر نقطة الانطلاق بيدك', 'Your phone places you outside Lebanon. Choose your start by hand', 'Le téléphone vous situe hors du Liban. Choisissez le départ à la main'));
    }
    return me;
  }

  /// Kabse we7de: men hon 3al bayt aw 3al shoghol.
  Future<void> _goSaved(SavedPlace p) async {
    if (_planning || _locating) return;
    final spot = p.spot;
    _to = spot;
    _found = Place(p.label, '', spot, 16);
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
    for (final p in _saved.places) {
      if (at(p.spot)) return p.label;
    }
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
    await map.addImage('home', await _image(null, ratio, icon: Icons.home));
    await map.addImage('work', await _image(null, ratio, icon: Icons.work));
    await map.addImage('to', await _image(null, ratio, icon: Icons.flag));
    await map.addImage('from', await _image(null, ratio, icon: Icons.directions_car));
    await map.addImage('me', await _dot(ratio));
    await map.setSymbolIconAllowOverlap(true);
    // L mawke3 momken yousal abel ma tejhaz l map.
    if (!_picking && _dirs == null) await map.moveCamera(CameraUpdate.newCameraPosition(_camera));
    _styleReady = true;
    _seenMarks = {};
    _draw();
    if (_picking) _zoomForPicking();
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
    if (dirs == null) {
      for (final p in _saved.places) {
        symbols.add(SymbolOptions(
            geometry: LatLng(p.spot.lat, p.spot.lng), iconImage: p.kind.name, iconSize: iconSize));
        data.add({'kind': p.kind.name});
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

  Widget _chips() {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final k in Kind.values)
        MapChip(icon: kindIcon(k), label: kindName(k), onTap: () => _goKind(k)),
      MapChip(
          icon: Icons.today_outlined,
          label: tr('ملخص اليوم', 'Today', "Aujourd'hui"),
          onTap: _openHistory),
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

  /// Dayman mbayyan: hon l shakhes bi zid, bi 3addel w bye7zof.
  Widget _placesTile() {
    final all = _saved.places;
    return ListTile(
      contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Icon(Icons.bookmark_outline, color: Sign.accent),
      title: Text(all.isEmpty ? tr('أضف بيتك وعملك', 'Add your home and work', 'Ajouter maison et travail') : tr('أماكني', 'My places', 'Mes lieux'),
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Sign.text)),
      subtitle: Text(
          all.isEmpty
              ? tr('لتعرف إن كان على طريقك قطع', 'To know if your route has a closure', 'Pour savoir si votre trajet est coupé')
              : [for (final p in all) p.label].join(sep),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 14, color: Sign.muted, height: 1.5)),
      trailing: all.isEmpty
          ? Icon(Icons.add, color: Sign.accent)
          : Text(tr('أضف أو عدّل', 'Add or edit', 'Ajouter ou modifier'),
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Sign.accent)),
      onTap: all.isEmpty ? () => _pickSpot(Kind.home, chain: true) : _openPlaces,
    );
  }

  Widget _dailyChoice(String label, Kind kind, SavedPlace now) => Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 4),
        child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(label, style: TextStyle(fontSize: 14, color: Sign.muted)),
          for (final p in _saved.of(kind))
            ChoiceChip(
                label: Text(p.label), selected: p.id == now.id, onSelected: (_) => _chooseDaily(p)),
        ]),
      );

  Widget _tripTile(Trip trip) {
    final home = _saved.home!, work = _saved.work!;
    final blocks = _blocks(trip.route);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: EdgeInsetsDirectional.fromSTEB(20, 8, 8, 0),
        child: Row(children: [
          Expanded(
              child: InkWell(
            onTap: () => _showRoute(trip),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(tr('طريقك بين ${home.label} و${work.label}', 'Your route: ${home.label} to ${work.label}', 'Votre trajet : ${home.label} à ${work.label}'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          )),
          if (trip.routes.length > 1)
            TextButton(onPressed: _otherRoute, child: Text(tr('طريق أخرى', 'Other route', 'Autre trajet'))),
        ]),
      ),
      if (_saved.of(Kind.home).length > 1) _dailyChoice(tr('من', 'From', 'De'), Kind.home, home),
      if (_saved.of(Kind.work).length > 1) _dailyChoice(tr('إلى', 'To', 'À'), Kind.work, work),
      if (Alerts.supported)
        SwitchListTile(
          contentPadding: EdgeInsets.symmetric(horizontal: 20),
          title: Text(tr('نبّهني إذا انقطعت', 'Alert me if it closes', 'M’alerter si elle est coupée'),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Sign.text)),
          subtitle: Text(
              _saved.of(Kind.work).length > 1
                  ? tr('عن طرقات كل أماكن عملك من «${home.label}»، حتى لو كان التطبيق مغلقاً، من 5 صباحاً حتى 11 ليلاً.',
                      'For the routes from “${home.label}” to all your workplaces, even when the app is closed, 5 am to 11 pm.',
                      'Pour les trajets de « ${home.label} » vers tous vos lieux de travail, même application fermée, de 5 h à 23 h.')
                  : tr('حتى لو كان التطبيق مغلقاً. يصلك عادة خلال دقائق من نشر الخبر، من 5 صباحاً حتى 11 ليلاً.',
                  'Even when the app is closed. Usually within minutes of the news, 5 am to 11 pm.',
                  "Même application fermée. En général quelques minutes après l'info, de 5 h à 23 h."),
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
          mark: b.hit == Hit.onRoute ? Mark.closed : Mark.near,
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
      if (_dirs == null) _placesTile(),
      if (_dirs == null && _trip != null) _tripTile(_trip!),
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
                  if (!_picking) _whereBar(),
                  if (!_picking && _dirs == null) _chips(),
                  if (!_picking && _dirs == null)
                    if (_update case final u?) _updateBar(u),
                  if (_picking)
                    PlaceSearch(
                      key: ValueKey(_pick),
                      hint: switch (_pick) {
                        _Picking.home => tr('ابحث عن بيتك', 'Search for your home', 'Cherchez votre maison'),
                        _Picking.work => tr('ابحث عن مكان عملك', 'Search for your workplace', 'Cherchez votre lieu de travail'),
                        _Picking.from => tr('ابحث عن نقطة الانطلاق', 'Search for your start', 'Cherchez votre départ'),
                        _ => tr('ابحث عن وجهتك', 'Search for your destination', 'Cherchez votre destination'),
                      },
                      near: () => _me ?? switch (_map?.cameraPosition?.target) {
                        final at? => (lat: at.latitude, lng: at.longitude),
                        _ => null,
                      },
                      onPick: (p) {
                        if (_pick == _Picking.to) _found = p;
                        _spotFound = p;
                        _map?.animateCamera(CameraUpdate.newLatLngZoom(
                            LatLng(p.spot.lat, p.spot.lng), p.zoom));
                      },
                    ),
                ])),
              ),
            );
    final panel = PointerInterceptor(child: switch (_pick) {
                  _Picking.to || _Picking.from => EndPanel(
                      isStart: _pick == _Picking.from,
                      busy: _planning || _locating,
                      onCancel: () => setState(() => _pick = _Picking.none),
                      onPlace: (fromMe) => _placeEnd(fromMe: fromMe)),
                  _ => SpotPanel(
                      isHome: _pick == _Picking.home,
                      busy: _locating,
                      name: _moving?.label,
                      onCancel: _stopPicking,
                      onHere: _spotHere,
                      onPlace: _placeSpot),
                });
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (widget.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(statusBarColor: Colors.transparent),
      child: PopScope(
        canPop: !_picking && _dirs == null,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_picking) {
            _stopPicking();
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
                onCameraIdle: _drawShops,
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
