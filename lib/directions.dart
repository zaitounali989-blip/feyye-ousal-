import 'dart:convert';

import 'package:http/http.dart' as http;

import 'drive.dart';
import 'models.dart';
import 'net.dart';
import 'trip.dart';

typedef Closure = ({double lat, double lng, RoadLines road});

/// Tari2 wa7de men l ekhtiyarat.
class RoadOption {
  RoadOption(this.line, this.seconds, this.km, [this.steps = const []]);
  final List<List<double>> line;
  final double seconds, km;
  final List<Step> steps;

  bool sameAs(RoadOption o) =>
      line.length == o.line.length && (km - o.km).abs() < .01 && (seconds - o.seconds).abs() < 1;
}

class NoRoute implements Exception {}

typedef Ask = Future<List<RoadOption>> Function(Spot from, Spot to, List<Spot> avoid);

/// Men hon la hunik, bala l toro2 l ma2tou3a.
class Directions {
  Directions({required this.from, required this.to, required this.name, required this.options, this.chosen = 0});

  final Spot from, to;
  final String name;

  /// L salke (7asab l akhbar) awwal, w l tari2 l 3adiye bel ekher iza ma2tou3a.
  final List<RoadOption> options;
  final int chosen;

  List<List<double>> get route => options[chosen].line;
  Directions choose(int i) =>
      Directions(from: from, to: to, name: name, options: options, chosen: i);

  static bool _blocked(RoadOption o, Closure c) =>
      hitOn(o.line, lat: c.lat, lng: c.lng, road: c.road) == Hit.onRoute;

  /// Mnes2al 3an l tari2 l 3adiye. Iza ma2tou3a, mnes2al marra tenye bala l 2ate3 li 3laya,
  /// w iza l badile kamen 3laya 2ate3 (aw 3a khat mouwaze lal ma2tou3) mnzido. 4 marrat bel ktir.
  static Future<Directions> plan(Spot from, Spot to, String name, List<Closure> closures,
      {Ask ask = askValhalla, Duration pause = const Duration(milliseconds: 1100)}) async {
    final usual = await ask(from, to, const []);
    if (usual.isEmpty) throw NoRoute();
    bool clean(RoadOption o) => !closures.any((c) => _blocked(o, c));

    final good = usual.where(clean).toList();
    final known = <Closure>[];
    final avoid = <Spot>[];
    var first = usual.first;
    for (var round = 0; round < 4 && !clean(first); round++) {
      final hits = closures.where((c) => _blocked(first, c)).toList();
      final fresh = hits.where((c) => !known.contains(c)).toList();
      known.addAll(fresh);
      avoid
        ..addAll(avoidPoints(fresh))
        ..addAll(sample([for (final c in hits) ...overlap(first.line, c)]));
      // L server byesma7 bi talab wa7ad bel sene.
      await Future<void>.delayed(pause);
      final List<RoadOption> found;
      try {
        found = await ask(from, to, thin(avoid));
      } on NoRoute {
        break;
      }
      if (found.isEmpty) break;
      first = found.first;
      for (final o in found.where(clean)) {
        if (!good.any(o.sameAs)) good.add(o);
      }
    }
    good.sort((a, b) => a.seconds.compareTo(b.seconds));
    return Directions(from: from, to: to, name: name, options: [
      ...good.take(3),
      if (!clean(usual.first)) usual.first,
    ]);
  }

  /// Noqat l 2ate3 nafso.
  static List<Spot> avoidPoints(List<Closure> closures) => [
        for (final c in closures)
          if (c.road.isEmpty) (lat: c.lat, lng: c.lng) else ...sample(c.road),
      ];

  /// L 2esem men [line] li mashe ma3 l tari2 l ma2tou3a aw 3a khat mlazza2 fiya.
  static RoadLines overlap(List<List<double>> line, Closure c) {
    final closed = c.road.isEmpty
        ? [[c.lat, c.lng]]
        : [for (final l in c.road) ...densify(l, 15)];
    final reach = c.road.isEmpty ? loose : 35;
    final out = <List<List<double>>>[];
    var open = false;
    for (final p in densify(line, 10)) {
      final near = metersBetween(c.lat, c.lng, p[0], p[1]) < 3000 &&
          closed.any((q) => metersBetween(q[0], q[1], p[0], p[1]) < reach);
      if (near && !open) out.add([]);
      if (near) out.last.add(p);
      open = near;
    }
    return out;
  }

  /// No2ta kel ~80 metr.
  static List<Spot> sample(RoadLines lines) {
    final out = <Spot>[];
    for (final line in lines) {
      final pts = densify(line, 10);
      if (pts.isEmpty) continue;
      final before = out.length;
      // Mnballesh b3ad 40 metr 3an l taraf, la ma nsakker l tari2 li bto2ta3 ma3a.
      var walked = 40.0;
      for (var i = 1; i < pts.length; i++) {
        walked += metersBetween(pts[i - 1][0], pts[i - 1][1], pts[i][0], pts[i][1]);
        if (walked >= 80) {
          out.add((lat: pts[i][0], lng: pts[i][1]));
          walked = 0;
        }
      }
      if (out.length == before) {
        final m = pts[pts.length ~/ 2];
        out.add((lat: m[0], lng: m[1]));
      }
    }
    return out;
  }

  /// L server byesma7 bi 50 no2ta.
  static List<Spot> thin(List<Spot> all) => all.length <= 50
      ? all
      : [for (var i = 0; i < 50; i++) all[i * all.length ~/ 50]];

  /// Valhalla taba3 FOSSGIS: free w bala key, la isti3mel khafif.
  static Future<List<RoadOption>> askValhalla(Spot from, Spot to, List<Spot> avoid) async {
    Map<String, double> at(Spot s) => {
          'lat': double.parse(s.lat.toStringAsFixed(5)),
          'lon': double.parse(s.lng.toStringAsFixed(5)),
        };
    final res = await http.get(
      Uri.https('valhalla1.openstreetmap.de', '/route', {
        'json': jsonEncode({
          'locations': [at(from), at(to)],
          'costing': 'auto',
          'alternates': 2,
          'directions_type': 'maneuvers',
          if (avoid.isNotEmpty) 'exclude_locations': avoid.map(at).toList(),
        }),
      }),
      headers: agent,
    ).timeout(const Duration(seconds: 20));
    if (res.statusCode == 200) return parse(res.body);
    // 442: ma fi tari2 ben l no2tten.
    if (res.statusCode == 400 && res.body.contains('"error_code":442')) throw NoRoute();
    throw http.ClientException('HTTP ${res.statusCode}');
  }

  static List<RoadOption> parse(String body) {
    final j = jsonDecode(body) as Map;
    final trips = [
      j['trip'] as Map,
      for (final a in j['alternates'] as List? ?? const []) (a as Map)['trip'] as Map,
    ];
    RoadOption read(Map<dynamic, dynamic> t) {
      final line = <List<double>>[];
      final steps = <Step>[];
      for (final leg in (t['legs'] as List).cast<Map<dynamic, dynamic>>()) {
        steps.addAll(Step.parse(leg['maneuvers'] as List? ?? const [], line.length));
        line.addAll(decodeShape(leg['shape'] as String));
      }
      return RoadOption(line, ((t['summary'] as Map)['time'] as num).toDouble(), ((t['summary'] as Map)['length'] as num).toDouble(), steps);
    }

    return [for (final t in trips) read(t)].where((o) => o.line.length > 1).toList();
  }

  /// Encoded polyline, 6 arkam ba3d l fasle.
  static List<List<double>> decodeShape(String s) {
    final out = <List<double>>[];
    var i = 0, lat = 0, lng = 0;
    int next() {
      var shift = 0, value = 0, b = 0;
      do {
        b = s.codeUnitAt(i++) - 63;
        value |= (b & 31) << shift;
        shift += 5;
      } while (b >= 32);
      return value.isOdd ? -((value + 1) >> 1) : value >> 1;
    }

    while (i < s.length) {
      lat += next();
      lng += next();
      out.add([lat / 1e6, lng / 1e6]);
    }
    return out;
  }
}
