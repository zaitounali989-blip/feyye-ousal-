import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'trip.dart';

/// Ma7al aw sherke. L data men Overture Maps, ma7fouza bel app: bala key w bala internet.
class Shop {
  Shop(this.name, this.alt, this.area, this.icon, this.spot, this.flag)
      : keys = [squash(name), if (alt.isNotEmpty) squash(alt)],
        words = words_('$name $alt $area');
  final String name, alt, area, icon;
  final Spot spot;

  /// 0: bel ba7es bas (l map aslan 3enda ye, aw mesh akid). 1: 3al map kamen. 2: l mawke3 ta2ribe.
  final int flag;
  final List<String> keys;
  final String words;
  bool get rough => flag == 2;
}

const _same = {
  'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ة': 'ه', 'ى': 'ي', 'ؤ': 'و', 'ئ': 'ي', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
  'à': 'a', 'â': 'a', 'ä': 'a', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'û': 'u', 'ù': 'u', 'ü': 'u', 'ç': 'c',
};
final _odd = RegExp(r'[^a-z0-9\u0621-\u064A\u0660-\u0669]+');
final _accents = RegExp('[${_same.keys.join()}]');

/// "I.I.S E-Solutions" w "iis e solutions" lezem ysiro nafs l shi.
String words_(String s) =>
    s.toLowerCase().replaceAllMapped(_accents, (m) => _same[m[0]]!).replaceAll(_odd, ' ').trim();
String squash(String s) => words_(s).replaceAll(' ', '');

List<Shop> parseShops(String text) => [
      for (final line in text.split('\n'))
        if (line.split('\t') case [final name, final alt, final area, final icon, final lat, final lng, final flag])
          Shop(name, alt, area, icon, (lat: double.parse(lat), lng: double.parse(lng)), int.parse(flag)),
    ];

Future<List<Shop>>? _all;
Future<List<Shop>> loadShops() => _all ??= rootBundle
    .loadString('assets/places.tsv', cache: false)
    .then((text) => compute(parseShops, text))
    .catchError((Object e) {
  debugPrint('shops: $e');
  _all = null;
  return <Shop>[];
});

/// L list mrattabe men l aktar sou2a, fa l awwal bi nafs l da2a houwe l a7san.
List<Shop> findShops(List<Shop> all, String text, {Spot? near, int limit = 8}) {
  final q = squash(text);
  if (q.length < 2) return [];
  final parts = words_(text).split(' ');
  final hits = <(double, Shop)>[];
  for (final (i, s) in all.indexed) {
    double? score;
    for (final k in s.keys) {
      final at = k == q ? 0.0 : k.startsWith(q) ? 1.0 : k.contains(q) && q.length > 3 ? 2.0 : null;
      if (at != null && (score == null || at < score)) score = at;
    }
    if (score == null && parts.every(s.words.contains)) score = 3;
    if (score == null) continue;
    if (near != null) score += min(metersBetween(near.lat, near.lng, s.spot.lat, s.spot.lng) / 60000, 1.5);
    hits.add((score + i / all.length * .3 + (s.rough ? .3 : 0), s));
  }
  hits.sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final h in hits.take(limit)) h.$2];
}

/// Li lezem ybayno 3al map hala2. [span]: nos l shashe b daraje.
Map<String, dynamic> shopsAround(List<Shop> all, {required double south, required double north, required double west, required double east, int limit = 350}) => {
      'type': 'FeatureCollection',
      'features': [
        for (final (i, s) in all
            .where((s) =>
                s.flag == 1 && s.spot.lat > south && s.spot.lat < north && s.spot.lng > west && s.spot.lng < east)
            .take(limit)
            .indexed)
          {
            'type': 'Feature',
            'id': i,
            'properties': {'name': s.name, 'icon': s.icon, 'order': i},
            'geometry': {'type': 'Point', 'coordinates': [s.spot.lng, s.spot.lat]},
          },
      ],
    };
