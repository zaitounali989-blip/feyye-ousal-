import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'settings.dart';
import 'trip.dart';

enum End { from, to }

const _homes = {'البيت', 'Home', 'Maison'}, _works = {'العمل', 'Work', 'Travail'};
String get homeName => tr('البيت', 'Home', 'Maison');
String get workName => tr('العمل', 'Work', 'Travail');

/// 3enwen ma7fouz, b ayya esem: bayt, shoghol, jem3a... Byenfa3 "men" aw "ila".
class SavedPlace {
  const SavedPlace({required this.id, required this.name, required this.spot});
  factory SavedPlace.fromJson(Map<String, dynamic> j) {
    final name = j['name'] as String;
    return SavedPlace(
      id: j['id'] as String,
      // Abel 0.17 ken kel 3enwen ya bayt ya shoghol, w l awwal bala esem.
      name: name.isNotEmpty ? name : j['kind'] == 'home' ? 'البيت' : 'العمل',
      spot: (lat: (j['lat'] as num).toDouble(), lng: (j['lng'] as num).toDouble()),
    );
  }

  final String id, name;
  final Spot spot;

  bool get isHome => _homes.contains(name);
  bool get isWork => _works.contains(name);
  String get label => isHome ? homeName : isWork ? workName : name;

  SavedPlace edit({String? name, Spot? spot}) =>
      SavedPlace(id: id, name: name ?? this.name, spot: spot ?? this.spot);
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'lat': spot.lat, 'lng': spot.lng};
}

/// Men 3enwen la 3enwen.
typedef Way = ({String from, String to});

/// L 3anewin, w l toro2 baynon. Ma7fouzin 3a hal telephone bas.
class Saved {
  const Saved({this.places = const [], this.trips = const [], this.fromId, this.toId, this.watched = const []});

  final List<SavedPlace> places;
  final List<Trip> trips;

  /// L mkhtarin hala2 bel la2i7ten.
  final String? fromId, toId;

  /// L toro2 li mnnabbeh 3anon.
  final List<Way> watched;

  SavedPlace? find(String? id) => places.where((p) => p.id == id).firstOrNull;
  SavedPlace? get from => find(fromId);
  SavedPlace? get to => find(toId);
  Way? get way => from == null || to == null ? null : (from: fromId!, to: toId!);

  Trip? _tripOf(Way? w) {
    final a = find(w?.from)?.spot, b = find(w?.to)?.spot;
    return a == null || b == null ? null : trips.where((t) => t.from == a && t.to == b).firstOrNull;
  }

  Trip? get trip => _tripOf(way);
  List<Trip> get daily => [for (final w in watched) ?_tripOf(w)];
  bool get isWatched => watched.contains(way);

  static bool _tooClose(Spot a, Spot b) => metersBetween(a.lat, a.lng, b.lat, b.lng) < 300;
  bool get tooClose => way != null && _tooClose(from!.spot, to!.spot);

  /// Toro2 lezem ten7eseb ba3d.
  List<(Spot, Spot)> get missing => [
        for (final w in {?way, ...watched})
          if (_tripOf(w) == null && !_tooClose(find(w.from)!.spot, find(w.to)!.spot))
            (find(w.from)!.spot, find(w.to)!.spot),
      ];

  Saved _with({List<SavedPlace>? places, List<Trip>? trips, String? from, String? to, List<Way>? watched}) {
    final all = places ?? this.places;
    bool has(String? id) => all.any((p) => p.id == id);
    bool at(Spot s) => all.any((p) => p.spot == s);
    final a = from ?? fromId, b = to ?? toId;
    final next = Saved(
      places: all,
      trips: [for (final t in trips ?? this.trips) if (at(t.from) && at(t.to)) t],
      fromId: has(a) ? a : null,
      toId: has(b) ? b : null,
      watched: [for (final w in watched ?? this.watched) if (has(w.from) && has(w.to)) w],
    );
    // Kel tari2 fiya mi2et l no2at: mnkhalle l lezme w ekher kam we7de bas.
    final keep = {next.trip, ...next.daily, ...next.trips.reversed.take(6)};
    return Saved(places: next.places, trips: [for (final t in next.trips) if (keep.contains(t)) t],
        fromId: next.fromId, toId: next.toId, watched: next.watched);
  }

  Saved add(SavedPlace p, [End? end]) {
    final next = _with(places: [...places, p]);
    return end == null ? next : next.choose(end, p.id);
  }

  Saved replace(SavedPlace p) => _with(places: [for (final o in places) o.id == p.id ? p : o]);
  Saved remove(SavedPlace p) => _with(places: [for (final o in places) if (o.id != p.id) o]);

  /// Iza khtar nafs l 3enwen li bel jiha l tenye, byetbeddalo.
  Saved choose(End end, String id) => switch (end) {
        End.from => id == toId ? swap(from: id) : _with(from: id),
        End.to => id == fromId ? swap(to: id) : _with(to: id),
      };

  Saved swap({String? from, String? to}) =>
      Saved(places: places, trips: trips, fromId: from ?? toId, toId: to ?? fromId, watched: watched)._with();
  Saved show(Way w) => _with(from: w.from, to: w.to);
  Saved watch(Way w, bool on) => _with(watched: [for (final o in watched) if (o != w) o, if (on) w]);
  Saved withTrip(Trip t) => _with(trips: [
        for (final o in trips) if (o.from != t.from || o.to != t.to) o,
        t,
      ]);

  static const _key = 'places';

  Future<void> save() async => (await SharedPreferences.getInstance()).setString(_key, jsonEncode(this));

  Map<String, dynamic> toJson() => {
        'places': places,
        'trips': trips,
        'from': fromId,
        'to': toId,
        'watched': [for (final w in watched) [w.from, w.to]],
      };

  /// [alerts]: ken l tanbih sha8al abel ma ysir la kel tari2 la7ala.
  factory Saved.fromJson(Map<String, dynamic> j, {bool alerts = false}) {
    final places = [for (final p in j['places'] as List) p as Map<String, dynamic>];
    var from = j['from'] as String?, to = j['to'] as String?;
    var watched = [for (final w in j['watched'] as List? ?? const []) (from: (w as List)[0] as String, to: w[1] as String)];
    if (!j.containsKey('watched')) {
      List<String> ids(String kind) => [for (final p in places) if (p['kind'] == kind) p['id'] as String];
      final homes = ids('home'), works = ids('work');
      String? pick(Object? id, List<String> all) => all.contains(id) ? id as String : all.firstOrNull;
      from = pick(j['home'], homes);
      to = pick(j['work'], works);
      if (alerts && from != null) watched = [for (final w in works) (from: from, to: w)];
    }
    return Saved(
      places: [for (final p in places) SavedPlace.fromJson(p)],
      trips: [for (final t in j['trips'] as List) Trip.fromJson(t as Map<String, dynamic>)],
      fromId: from,
      toId: to,
      watched: watched,
    )._with();
  }

  /// Abel 0.15 ken fi bayt wa7ad w shoghol wa7ad bas: mnen2olon metel ma henne.
  factory Saved.fromOldTrip(Trip t, {bool alerts = false}) => Saved(
        places: [
          SavedPlace(id: 'home', name: 'البيت', spot: t.from),
          SavedPlace(id: 'work', name: 'العمل', spot: t.to),
        ],
        trips: [t],
        fromId: 'home',
        toId: 'work',
        watched: [if (alerts) (from: 'home', to: 'work')],
      );

  static Future<Saved> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final alerts = prefs.getBool('alerts_on') ?? false;
      final saved = prefs.getString(_key);
      if (saved != null) return Saved.fromJson(jsonDecode(saved) as Map<String, dynamic>, alerts: alerts);
      final old = await Trip.loadOld();
      if (old != null) return Saved.fromOldTrip(old, alerts: alerts);
    } catch (_) {
      // Mnballesh men jdid.
    }
    return const Saved();
  }
}
