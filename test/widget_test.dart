import 'dart:convert';

import 'package:feyye_ousal/map_style.dart';
import 'package:feyye_ousal/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 25, 12);
  Map<String, dynamic> point(DateTime expires) => {
        'name': 'خلدة', 'lat': 33.785, 'lng': 35.476, 'status': 'closed', 'source': 'LBCI',
        'title': 't', 'url': 'u', 'publishedAt': now.toIso8601String(),
        'expiresAt': expires.toIso8601String(),
      };

  test('expired points are hidden and staleness is detected', () {
    final data = NewsData.fromJson({
      'points': [
        point(now.add(const Duration(hours: 1))),
        point(now.subtract(const Duration(minutes: 1))),
      ],
      'sources': {
        'LBCI': {'ok': true, 'lastSuccessAt': now.toIso8601String()},
      },
    }, now: now);
    expect(data.points.length, 1);
    expect(data.points.first.isClosed, isTrue);
    expect(data.isStale(now.add(const Duration(minutes: 30))), isFalse);
    expect(data.isStale(now.add(const Duration(hours: 2))), isTrue);
  });

  test('a test report turns red after three confirmations', () {
    var r = UserReport.test(id: -1, lat: 33.8, lng: 35.5, reason: 'protest');
    expect(r.isConfirmed, isFalse);
    r = r.confirmedOnceMore().confirmedOnceMore();
    expect(r.isConfirmed, isTrue);
    expect(r.isTest, isTrue);
  });

  test('road lines and counts', () {
    final p = NewsPoint.fromJson({...point(now), 'road': [[[33.1, 35], [33.2, 35.1]]]});
    expect(p.road.first.last, [33.2, 35.1]);
    expect(closedCount(2), 'طريقان مقطوعتان');
    expect(closedCount(3), '3 طرقات مقطوعة');
  });

  test('quiet style: Arabic names, no shops, roads recoloured', () {
    final out = jsonDecode(quietStyle(jsonEncode({
      'layers': [
        {'id': 'background', 'type': 'background', 'paint': {'background-color': '#000'}},
        {'id': 'poi_r1', 'type': 'symbol'},
        {'id': 'road_motorway', 'type': 'line', 'source-layer': 'transportation', 'paint': <String, dynamic>{}},
        {'id': 'label_city', 'type': 'symbol', 'source-layer': 'place', 'layout': {'text-field': 'x'}},
      ],
    }))) as Map<String, dynamic>;
    final layers = out['layers'] as List;
    expect(layers.length, 3);
    expect(layers[1]['paint']['line-color'], '#F9E2A0');
    expect(layers[2]['layout']['text-field'][0], 'coalesce');
  });
}
