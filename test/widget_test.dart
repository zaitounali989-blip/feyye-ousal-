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
}
