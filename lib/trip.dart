import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'net.dart';

typedef Spot = ({double lat, double lng});

double metersBetween(double lat1, double lng1, double lat2, double lng2) {
  final x = (lng2 - lng1) * cos((lat1 + lat2) * pi / 360);
  return sqrt(x * x + (lat2 - lat1) * (lat2 - lat1)) * 111195;
}

/// Bi zid no2at la ma ykoun fi aktar men [step] metr ben no2ta w no2ta.
List<List<double>> densify(List<List<double>> line, double step) {
  final out = <List<double>>[];
  for (final p in line) {
    if (out.isNotEmpty) {
      final a = out.last;
      final n = (metersBetween(a[0], a[1], p[0], p[1]) / step).ceil();
      for (var i = 1; i < n; i++) {
        out.add([a[0] + (p[0] - a[0]) * i / n, a[1] + (p[1] - a[1]) * i / n]);
      }
    }
    out.add(p);
  }
  return out;
}

/// Bayt, shoghol, w l toro2 li mmkin yemshe 3layon. Ma7fouz 3a hal telephone bas.
class Trip {
  Trip({required this.home, required this.work, required this.routes, this.chosen = 0});

  final Spot home, work;
  final List<List<List<double>>> routes;
  final int chosen;

  List<List<double>> get route => routes[chosen];
  Trip next() =>
      Trip(home: home, work: work, routes: routes, chosen: (chosen + 1) % routes.length);

  static const _key = 'trip';

  Future<void> save() async => (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode({
        'home': [home.lat, home.lng],
        'work': [work.lat, work.lng],
        'routes': routes,
        'chosen': chosen,
      }));

  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_key);

  static Future<Trip?> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      return saved == null ? null : Trip.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  factory Trip.fromJson(Map<String, dynamic> j) {
    Spot spot(Object? v) =>
        (lat: ((v as List)[0] as num).toDouble(), lng: (v[1] as num).toDouble());
    return Trip(
      home: spot(j['home']),
      work: spot(j['work']),
      routes: [
        for (final r in j['routes'] as List)
          [
            for (final p in r as List) [for (final v in p as List) (v as num).toDouble()],
          ],
      ],
      chosen: j['chosen'] as int,
    );
  }

  /// OSRM taba3 FOSSGIS: free, la isti3mel khafif (talab wa7ad bas yet8ayyar l 3enwen).
  /// Byeb3at mawke3 m2arrab (~100 metr), mesh l bayt bel zabet.
  static Future<Trip> plan(Spot home, Spot work) async {
    String at(Spot s) => '${s.lng.toStringAsFixed(3)},${s.lat.toStringAsFixed(3)}';
    final res = await http.get(
      Uri.parse('https://routing.openstreetmap.de/routed-car/route/v1/driving/'
          '${at(home)};${at(work)}?overview=full&geometries=geojson&alternatives=true'),
      headers: agent,
    ).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw http.ClientException('HTTP ${res.statusCode}');
    final routes = parseRoutes(res.body);
    if (routes.isEmpty) throw StateError('no route');
    return Trip(home: home, work: work, routes: routes);
  }

  static List<List<List<double>>> parseRoutes(String body) => [
        for (final r in (jsonDecode(body) as Map)['routes'] as List? ?? const [])
          [
            for (final p in (r as Map)['geometry']['coordinates'] as List)
              [(p[1] as num).toDouble(), (p[0] as num).toDouble()],
          ],
      ].where((r) => r.length > 1).toList();
}

enum Hit { onRoute, near }

/// Ade l 3aleme bala rasmet tari2 fiya tkoun b3ide 3an l tari2, bel metr.
const loose = 150.0;

/// Hal hal 2ate3 3a tari2 l shakhes?
///  - [Hit.onRoute]: l tari2 l ma2tou3a btemshe ma3 tari2o, aw l 3aleme 3laya.
///  - [Hit.near]: 2aribe, aw l khabar 3an manta2a kemle.
Hit? hitOn(List<List<double>> route,
    {required double lat, required double lng, RoadLines road = const [], bool isArea = false}) {
  final path = densify(route, 25);
  double toPath(double a, double b) {
    var best = double.infinity;
    for (final p in path) {
      final d = metersBetween(a, b, p[0], p[1]);
      if (d < best) best = d;
    }
    return best;
  }

  final center = toPath(lat, lng);
  if (isArea) return center < 2000 ? Hit.near : null;
  // Bala rasme, l 3aleme ta2ribiye: 3aleme khalde b3ide ~110 metr 3an l autostrade.
  if (road.isEmpty) return center < loose ? Hit.onRoute : (center < 600 ? Hit.near : null);
  // Ta2ato3 bas (jisr fo2 l tari2) mesh kefeye: lezem yemsho sawa shi 100 metr.
  if (center > 3000) return null;
  final shared = [
    for (final line in road)
      for (final p in densify(line, 25))
        if (toPath(p[0], p[1]) < 30) p,
  ].length;
  if (shared >= 5) return Hit.onRoute;
  return center < 600 ? Hit.near : null;
}
