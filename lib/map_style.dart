import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const styleUrl = 'https://tiles.openfreemap.org/styles/liberty';

/// Nafs map OpenFreeMap, bas ahda: bala ma7allet, asma2 b loghet l app, w alwen
/// hedye la ybayyen l khat l a7mar.
String quietStyle(String source, {bool dark = false, String lang = 'ar'}) {
  final style = jsonDecode(source) as Map<String, dynamic>;
  final layers = (style['layers'] as List).cast<Map<String, dynamic>>()
    ..removeWhere((l) {
      final id = l['id'] as String;
      return id.contains('poi') ||
          id.contains('3d') ||
          id.contains('shield') ||
          (dark && (l['type'] == 'raster' || (l['paint'] as Map?)?['fill-pattern'] != null));
    });
  for (final l in layers) {
    final id = l['id'] as String;
    final from = l['source-layer'];
    Map paint() => l.putIfAbsent('paint', () => <String, dynamic>{}) as Map;
    if (l['type'] == 'symbol') {
      if (from == 'place' || from == 'transportation_name') {
        (l['layout'] as Map<String, dynamic>)['text-field'] = [
          'coalesce',
          ['get', 'name:$lang'],
          if (lang != 'ar') ['get', 'name:latin'],
          ['get', 'name'],
        ];
      }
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
    String? color;
    if (dark) {
      color = switch (id) {
        'background' => '#1A222A',
        _ when from == 'water' || from == 'waterway' => '#10283D',
        _ when road && id.contains('casing') => '#11171D',
        _ when road && id.contains('motorway') => '#7A6630',
        _ when road && id.contains('trunk') => '#5E522F',
        _ when road => '#3B4752',
        _ when l['type'] == 'line' => '#2A343E',
        _ when from == 'building' => '#222C35',
        _ when from == 'park' || id.contains('wood') || id.contains('grass') => '#1B2E28',
        _ when l['type'] == 'fill' => '#1E2730',
        _ => null,
      };
    } else {
      color = switch (id) {
        'background' => '#F1F3F1',
        'water' => '#BCD7EC',
        _ when !road => null,
        _ when id.contains('casing') => id.contains('motorway') ? '#D9BE74' : '#D3D9DD',
        _ when id.contains('motorway') => '#F9E2A0',
        _ when id.contains('trunk') => '#FDF1CC',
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
      if (dark && key == 'fill-color') paint().remove('fill-outline-color');
    }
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
