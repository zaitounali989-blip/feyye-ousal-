import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'settings.dart';
import 'trip.dart';

enum Kind { home, work }

String kindName(Kind k) =>
    k == Kind.home ? tr('البيت', 'Home', 'Maison') : tr('العمل', 'Work', 'Travail');

/// Bayt aw markaz shoghol. Esem fade ya3ne l esem l 3ade: "البيت" aw "العمل".
class SavedPlace {
  const SavedPlace({required this.id, required this.kind, required this.spot, this.name = ''});
  SavedPlace.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        kind = j['kind'] == 'home' ? Kind.home : Kind.work,
        name = j['name'] as String,
        spot = (lat: (j['lat'] as num).toDouble(), lng: (j['lng'] as num).toDouble());

  final String id, name;
  final Kind kind;
  final Spot spot;

  String get label => name.isEmpty ? kindName(kind) : name;
  SavedPlace edit({String? name, Spot? spot}) =>
      SavedPlace(id: id, kind: kind, name: name ?? this.name, spot: spot ?? this.spot);
  Map<String, dynamic> toJson() =>
      {'id': id, 'kind': kind.name, 'name': name, 'lat': spot.lat, 'lng': spot.lng};
}

/// Kel l byout w l marakez, w l toro2 baynon. Ma7fouzin 3a hal telephone bas.
class Saved {
  const Saved({this.places = const [], this.trips = const [], this.homeId, this.workId});

  final List<SavedPlace> places;
  final List<Trip> trips;

  /// L mkhtarin hala2: tari2 kel yom baynon.
  final String? homeId, workId;

  List<SavedPlace> of(Kind k) => [for (final p in places) if (p.kind == k) p];

  SavedPlace? _pick(Kind k, String? id) {
    final all = of(k);
    return all.where((p) => p.id == id).firstOrNull ?? all.firstOrNull;
  }

  SavedPlace? get home => _pick(Kind.home, homeId);
  SavedPlace? get work => _pick(Kind.work, workId);

  Trip? _between(SavedPlace? h, SavedPlace? w) => h == null || w == null
      ? null
      : trips.where((t) => t.home == h.spot && t.work == w.spot).firstOrNull;

  Trip? get trip => _between(home, work);

  /// Men l bayt l mkhtar la kel l marakez: hawde li mnnabbeh 3anon.
  List<Trip> get daily => [for (final w in of(Kind.work)) ?_between(home, w)];

  /// Toro2 lezem ten7eseb ba3d.
  List<(Spot, Spot)> get missing => [
        if (home case final h?)
          for (final w in of(Kind.work))
            if (_between(h, w) == null &&
                metersBetween(h.spot.lat, h.spot.lng, w.spot.lat, w.spot.lng) >= 300)
              (h.spot, w.spot),
      ];

  Saved _copy({List<SavedPlace>? places, List<Trip>? trips, String? homeId, String? workId}) {
    final all = places ?? this.places;
    bool has(Kind k, Spot s) => all.any((p) => p.kind == k && p.spot == s);
    return Saved(
      places: all,
      trips: [
        for (final t in trips ?? this.trips)
          if (has(Kind.home, t.home) && has(Kind.work, t.work)) t,
      ],
      homeId: homeId ?? this.homeId,
      workId: workId ?? this.workId,
    );
  }

  Saved add(SavedPlace p) => _copy(places: [...places, p]).choose(p);
  Saved replace(SavedPlace p) => _copy(places: [for (final o in places) o.id == p.id ? p : o]);
  Saved remove(SavedPlace p) => _copy(places: [for (final o in places) if (o.id != p.id) o]);
  Saved choose(SavedPlace p) =>
      p.kind == Kind.home ? _copy(homeId: p.id) : _copy(workId: p.id);
  Saved withTrip(Trip t) => _copy(trips: [
        for (final o in trips) if (o.home != t.home || o.work != t.work) o,
        t,
      ]);

  static const _key = 'places';

  Future<void> save() async => (await SharedPreferences.getInstance()).setString(_key, jsonEncode(this));

  Map<String, dynamic> toJson() => {
        'places': places,
        'trips': trips,
        'home': homeId,
        'work': workId,
      };

  factory Saved.fromJson(Map<String, dynamic> j) => Saved(
        places: [for (final p in j['places'] as List) SavedPlace.fromJson(p as Map<String, dynamic>)],
        trips: [for (final t in j['trips'] as List) Trip.fromJson(t as Map<String, dynamic>)],
        homeId: j['home'] as String?,
        workId: j['work'] as String?,
      );

  /// Abel 0.15 ken fi bayt wa7ad w shoghol wa7ad bas: mnen2olon metel ma henne.
  factory Saved.fromOldTrip(Trip t) => Saved(places: [
        SavedPlace(id: 'home', kind: Kind.home, spot: t.home),
        SavedPlace(id: 'work', kind: Kind.work, spot: t.work),
      ], trips: [t]);

  static Future<Saved> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      if (saved != null) return Saved.fromJson(jsonDecode(saved) as Map<String, dynamic>);
      final old = await Trip.loadOld();
      if (old != null) return Saved.fromOldTrip(old);
    } catch (_) {
      // Mnballesh men jdid.
    }
    return const Saved();
  }
}
