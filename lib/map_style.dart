import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const styleUrl = 'https://tiles.openfreemap.org/styles/liberty';

const shopSource = 'shops';

/// Nafs map OpenFreeMap, bas ahda: asma2 b loghet l app, w alwen
/// hedye la ybayyen l khat l a7mar.
String quietStyle(String source, {bool dark = false, String lang = 'ar'}) {
  final style = jsonDecode(source) as Map<String, dynamic>;
  final layers = (style['layers'] as List).cast<Map<String, dynamic>>()
    ..removeWhere((l) {
      final id = l['id'] as String;
      return id.contains('3d') ||
          id.contains('shield') ||
          (dark && (l['type'] == 'raster' || (l['paint'] as Map?)?['fill-pattern'] != null));
    });
  for (final l in layers) {
    final id = l['id'] as String;
    final from = l['source-layer'];
    Map paint() => l.putIfAbsent('paint', () => <String, dynamic>{}) as Map;
    // L beneyet byeb2o la akher zoom, mosatta7in.
    if (id == 'building') l.remove('maxzoom');
    if (l['type'] == 'symbol') {
      final layout = l.putIfAbsent('layout', () => <String, dynamic>{}) as Map;
      if (from == 'place' || from == 'transportation_name' || from == 'poi') {
        layout['text-field'] = [
          'coalesce',
          ['get', 'name:$lang'],
          if (lang != 'ar') ['get', 'name:latin'],
          ['get', 'name'],
        ];
      }
      if (from == 'transportation_name') {
        // Asma2 l shaweri3: abkar, aghma2, w byen3ado 3a tool l tari2.
        final minor = id.contains('minor');
        if (minor) l['minzoom'] = 14;
        layout['text-size'] = ['interpolate', ['linear'], ['zoom'], 13, minor ? 10.5 : 12, 16, minor ? 13.5 : 15, 18, minor ? 16 : 18];
        layout['symbol-spacing'] = 180;
        layout['text-max-angle'] = 40;
        paint()['text-color'] = '#3F444A';
        paint()['text-halo-color'] = '#FFFFFF';
        paint()['text-halo-width'] = 1.6;
      }
      if (from == 'poi') paint()['text-color'] = '#5B5F66';
      if (dark) {
        paint()['text-color'] = '#C9D3DC';
        paint()['text-halo-color'] = '#151C23';
      }
      continue;
    }
    final road = l['type'] == 'line' &&
        RegExp('^(road|bridge|tunnel)_').hasMatch(id) &&
        !id.contains('rail') &&
        !id.contains('path');
    final green = l['type'] == 'fill' &&
        (from == 'park' || id.contains('wood') || id.contains('grass'));
    String? color;
    if (dark) {
      color = switch (id) {
        'background' => '#1E2730',
        _ when from == 'water' || from == 'waterway' => '#0E2233',
        _ when road && id.contains('casing') => '#151C23',
        _ when road && id.contains('motorway') => '#8A7443',
        _ when road && id.contains('trunk') => '#6B5D3C',
        _ when road => '#4A5866',
        _ when l['type'] == 'line' => '#2A343E',
        _ when from == 'building' => '#25303A',
        _ when from == 'park' || id.contains('wood') || id.contains('grass') => '#20352F',
        _ when l['type'] == 'fill' => '#222C35',
        _ => null,
      };
    } else {
      color = switch (id) {
        'background' => '#F4F2EC',
        'water' => '#A9D8EE',
        _ when from == 'waterway' => '#A9D8EE',
        _ when green => '#CFE6CB',
        _ when from == 'building' => '#E9E6DE',
        _ when id.contains('residential') => '#EFECE4',
        _ when !road => null,
        _ when id.contains('casing') => id.contains('motorway') ? '#DDAA3C' : '#D9D5C9',
        _ when id.contains('motorway') => '#FBDD8E',
        _ when id.contains('trunk') => '#FDEDBE',
        _ => '#FFFFFF',
      };
    }
    if (color == null) continue;
    final key = switch (l['type']) {
      'background' => 'background-color',
      'fill' => 'fill-color',
      'line' => 'line-color',
      _ => null,
    };
    if (key != null) {
      paint()[key] = color;
      if (green) paint()['fill-opacity'] = .8;
      if (dark && key == 'fill-color') paint().remove('fill-outline-color');
    }
  }
  // L ma7allet ta7et asma2 l shaweri3: l esem byerba7 iza ma fi matra7.
  final under = layers.indexWhere((l) => l['source-layer'] == 'transportation_name');
  if (style['sources'] case final Map sources? when under >= 0) {
    sources[shopSource] = {'type': 'geojson', 'attribution': '© Overture Maps Foundation', 'data': {'type': 'FeatureCollection', 'features': <Object>[]}};
    layers.insert(under, {
      'id': shopSource,
      'type': 'symbol',
      'source': shopSource,
      'minzoom': 15,
      'layout': {
        'icon-image': ['get', 'icon'],
        'symbol-sort-key': ['get', 'order'],
        'text-field': ['get', 'name'],
        'text-font': ['Noto Sans Regular'],
        'text-size': 11.5,
        'text-anchor': 'top',
        'text-offset': [0, .7],
        'text-max-width': 9,
        'text-optional': true,
      },
      'paint': {
        'text-color': dark ? '#C9D3DC' : '#5B5F66',
        'text-halo-color': dark ? '#151C23' : '#FFFFFF',
        'text-halo-width': 1.2,
      },
    });
  }
  return jsonEncode(style);
}

String? _source;

Future<String> loadStyle({required bool dark, required String lang}) async {
  try {
    if (_source == null) {
      final prefs = await SharedPreferences.getInstance();
      try {
        final res = await http.get(Uri.parse(styleUrl)).timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          _source = utf8.decode(res.bodyBytes);
          prefs.setString('style_cache', _source!);
        }
      } catch (_) {
        // Bala internet: l nos5a l ma7fouza, w l map btefta7 li chefneh abel.
      }
      _source ??= prefs.getString('style_cache');
    }
    if (_source case final s?) return quietStyle(s, dark: dark, lang: lang);
  } catch (_) {
    // Mnerja3 3al style l asle.
  }
  return styleUrl;
}
