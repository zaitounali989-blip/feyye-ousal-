import 'dart:convert';

import 'package:http/http.dart' as http;

const styleUrl = 'https://tiles.openfreemap.org/styles/liberty';

/// Nafs map OpenFreeMap, bas ahda: bala ma7allet, asma2 bel 3arabe, w alwen
/// fet7a la ybayyen l khat l a7mar.
String quietStyle(String source) {
  final style = jsonDecode(source) as Map<String, dynamic>;
  final layers = (style['layers'] as List).cast<Map<String, dynamic>>()
    ..removeWhere((l) {
      final id = l['id'] as String;
      return id.contains('poi') || id.contains('3d') || id.contains('shield');
    });
  for (final l in layers) {
    final id = l['id'] as String;
    final from = l['source-layer'];
    if (l['type'] == 'symbol' && (from == 'place' || from == 'transportation_name')) {
      (l['layout'] as Map<String, dynamic>)['text-field'] = [
        'coalesce',
        ['get', 'name:ar'],
        ['get', 'name'],
      ];
    }
    final color = switch (id) {
      'background' => '#F1F3F1',
      'water' => '#BCD7EC',
      _ when l['type'] != 'line' || !RegExp('^(road|bridge|tunnel)_').hasMatch(id) => null,
      _ when id.contains('rail') || id.contains('path') => null,
      _ when id.contains('casing') => id.contains('motorway') ? '#D9BE74' : '#D3D9DD',
      _ when id.contains('motorway') => '#F9E2A0',
      _ when id.contains('trunk') => '#FDF1CC',
      _ => '#FFFFFF',
    };
    if (color == null) continue;
    final key = switch (l['type']) {
      'background' => 'background-color',
      'fill' => 'fill-color',
      'line' => 'line-color',
      _ => null,
    };
    if (key != null) (l.putIfAbsent('paint', () => <String, dynamic>{}) as Map)[key] = color;
  }
  return jsonEncode(style);
}

Future<String> loadStyle() async {
  try {
    final res = await http.get(Uri.parse(styleUrl)).timeout(const Duration(seconds: 6));
    if (res.statusCode == 200) return quietStyle(utf8.decode(res.bodyBytes));
  } catch (_) {
    // Mnerja3 3al style l asle.
  }
  return styleUrl;
}
