import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'settings.dart';
import 'shops.dart';
import 'trip.dart';

enum End { from, to }

/// Abel 0.18 ken fi "bayt" w "shoghol". Hala2 kello 3anewin, fa hal asemi ma ba2a menfarjiyon.
const _old = {'البيت', 'Home', 'Maison', 'العمل', 'Work', 'Travail', ''};

/// 3enwen bel la2i7a. [here]: "mawke3e l an", byetghayyar kel marra.
class Address {
  const Address({required this.id, required this.name, required this.spot});
  factory Address.fromJson(Map<String, dynamic> j) {
    final name = j['name'] as String;
    return Address(
      id: j['id'] as String,
      name: _old.contains(name) ? '' : name,
      spot: (lat: (j['lat'] as num).toDouble(), lng: (j['lng'] as num).toDouble()),
    );
  }
  static const here = Address(id: '+here', name: '', spot: (lat: 0.0, lng: 0.0));

  final String id, name;
  final Spot spot;
  bool get isHere => id == here.id;
  String get label => isHere
      ? tr('موقعي الآن', 'My location now', 'Ma position')
      : name.isEmpty
          ? tr('نقطة على الخريطة', 'Point on the map', 'Point sur la carte')
          : name;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'lat': spot.lat, 'lng': spot.lng};
}

/// Asemi jehze la awwal marra, abel ma ykoun fi 3anewin mesta3male.
List<Address> get knownAddresses => [
      for (final (ar, en, lat, lng) in const [
        ('الحمرا', 'Hamra', 33.896, 35.482),
        ('الدورة', 'Dora', 33.894, 35.5485),
        ('خلدة', 'Khalde', 33.785, 35.476),
        ('عاليه', 'Aley', 33.8083, 35.6061),
        ('جونية', 'Jounieh', 33.9808, 35.6178),
        ('جبيل', 'Jbeil', 34.1211, 35.6481),
        ('طرابلس', 'Tripoli', 34.4374, 35.8349),
        ('صيدا', 'Saida', 33.5637, 35.369),
        ('صور', 'Tyre', 33.2733, 35.1939),
        ('النبطية', 'Nabatieh', 33.3789, 35.4839),
        ('زحلة', 'Zahle', 33.8468, 35.902),
        ('بعلبك', 'Baalbek', 34.0097, 36.2117),
      ])
        Address(id: '+$en', name: tr(ar, en, en), spot: (lat: lat, lng: lng)),
    ];

/// Esem la no2ta 3al map: a2rab ma7al ma3rouf, men l data li bel app (ma mneb3at l no2ta la 7ada).
String nameNear(List<Shop> all, Spot at) {
  Shop? best;
  var least = 150.0;
  for (final s in all) {
    if (s.rough || (s.spot.lat - at.lat).abs() > .002) continue;
    final d = metersBetween(at.lat, at.lng, s.spot.lat, s.spot.lng);
    if (d < least) {
      least = d;
      best = s;
    }
  }
  final n = best?.name;
  return n == null ? '' : tr('قرب $n', 'Near $n', 'Près de $n');
}

/// Men 3enwen la 3enwen.
typedef Way = ({String from, String to});

/// Ekher 3anewin, w l toro2 li mnnabbeh 3anon. Ma7fouzin 3a hal telephone bas.
class Saved {
  const Saved({this.places = const [], this.trips = const [], this.watched = const []});

  /// L ajdad awwal.
  final List<Address> places;
  final List<Trip> trips;
  final List<Way> watched;

  static const most = 12;

  Address? find(String? id) => places.where((p) => p.id == id).firstOrNull;
  Trip? tripOf(Way w) {
    final a = find(w.from)?.spot, b = find(w.to)?.spot;
    return a == null || b == null ? null : trips.where((t) => t.from == a && t.to == b).firstOrNull;
  }

  List<Trip> get daily => [for (final w in watched) ?tripOf(w)];
  bool inUse(Address p) => watched.any((w) => w.from == p.id || w.to == p.id);

  /// Toro2 lezem ten7eseb ba3d.
  List<(Spot, Spot)> get missing => [
        for (final w in watched)
          if (tripOf(w) == null) (find(w.from)!.spot, find(w.to)!.spot),
      ];

  /// Byem7e li ma ba2a elo lzoum.
  Saved _with({List<Address>? places, List<Trip>? trips, List<Way>? watched}) {
    final all = places ?? this.places;
    bool has(String id) => all.any((p) => p.id == id);
    final keep = [for (final w in watched ?? this.watched) if (has(w.from) && has(w.to)) w];
    bool used(Address p) => keep.any((w) => w.from == p.id || w.to == p.id);
    final next = Saved(
        places: [for (final (i, p) in all.indexed) if (i < most || used(p)) p],
        trips: trips ?? this.trips,
        watched: keep);
    final daily = next.daily;
    return Saved(places: next.places, trips: daily, watched: keep);
  }

  /// Ekher 3enwen esta3malo byotla3 fo2. Nafs l matra7 ma byetkarrar.
  (Saved, Address) use(Address p) {
    final same = places
        .where((o) => o.id == p.id || (o.label == p.label && metersBetween(o.spot.lat, o.spot.lng, p.spot.lat, p.spot.lng) < 60))
        .firstOrNull;
    final it = same ?? p;
    return (_with(places: [it, for (final o in places) if (o.id != it.id) o]), it);
  }

  Saved remove(Address p) => _with(places: [for (final o in places) if (o.id != p.id) o]);
  Saved watch(Way w, bool on, [Trip? trip]) => _with(
      watched: [for (final o in watched) if (o != w) o, if (on) w],
      trips: [if (on) ?trip, ...trips]);
  Saved withTrip(Trip t) => _with(trips: [
        for (final o in trips) if (o.from != t.from || o.to != t.to) o,
        t,
      ]);

  /// L 3anewin l 2adime bala esem btekhod esem a2rab ma7al.
  Saved named(List<Shop> shops) => Saved(
      places: [for (final p in places) p.name.isNotEmpty ? p : Address(id: p.id, name: nameNear(shops, p.spot), spot: p.spot)],
      trips: trips,
      watched: watched);

  static const _key = 'places';

  Future<void> save() async => (await SharedPreferences.getInstance()).setString(_key, jsonEncode(this));

  Map<String, dynamic> toJson() => {
        'places': places,
        'trips': trips,
        'watched': [for (final w in watched) [w.from, w.to]],
      };

  /// [alerts]: ken l tanbih sha8al abel ma ysir la kel tari2 la7ala (0.16 w abel).
  factory Saved.fromJson(Map<String, dynamic> j, {bool alerts = false}) {
    final places = [for (final p in j['places'] as List) p as Map<String, dynamic>];
    var watched = [for (final w in j['watched'] as List? ?? const []) (from: (w as List)[0] as String, to: w[1] as String)];
    if (!j.containsKey('watched') && alerts) {
      List<String> ids(String kind) => [for (final p in places) if (p['kind'] == kind) p['id'] as String];
      final homes = ids('home');
      final from = homes.contains(j['home']) ? j['home'] as String : homes.firstOrNull;
      if (from != null) watched = [for (final w in ids('work')) (from: from, to: w)];
    }
    return Saved(
      places: [for (final p in places) Address.fromJson(p)],
      trips: [for (final t in j['trips'] as List) Trip.fromJson(t as Map<String, dynamic>)],
      watched: watched,
    )._with();
  }

  /// Abel 0.15 ken fi bayt wa7ad w shoghol wa7ad bas.
  factory Saved.fromOldTrip(Trip t, {bool alerts = false}) => Saved(
        places: [Address(id: 'home', name: '', spot: t.from), Address(id: 'work', name: '', spot: t.to)],
        trips: [t],
        watched: [if (alerts) (from: 'home', to: 'work')],
      )._with();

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
