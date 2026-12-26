typedef RoadLines = List<List<List<double>>>;

RoadLines _road(Object? j) => [
      for (final line in (j as List? ?? const []))
        [
          for (final p in line as List) [for (final v in p as List) (v as num).toDouble()],
        ],
    ];

/// Mawke3 jeye men l akhbar (LBCI halla2, TMC ba3den).
class NewsPoint {
  NewsPoint.fromJson(Map<String, dynamic> j)
      : name = j['name'] as String,
        lat = (j['lat'] as num).toDouble(),
        lng = (j['lng'] as num).toDouble(),
        isArea = j['area'] as bool? ?? false,
        isClosed = j['status'] == 'closed',
        road = _road(j['road']),
        source = j['source'] as String,
        title = j['title'] as String,
        url = j['url'] as String,
        publishedAt = DateTime.parse(j['publishedAt'] as String),
        expiresAt = DateTime.parse(j['expiresAt'] as String);

  final String name, source, title, url;
  final double lat, lng;
  final bool isArea, isClosed;
  final RoadLines road;
  final DateTime publishedAt, expiresAt;
}

/// Khabar 3an 2ate3 toro2 bas bala mawke3 wade7.
class NewsAlert {
  NewsAlert.fromJson(Map<String, dynamic> j)
      : source = j['source'] as String,
        title = j['title'] as String,
        url = j['url'] as String,
        publishedAt = DateTime.parse(j['publishedAt'] as String),
        expiresAt = DateTime.parse(j['expiresAt'] as String);

  final String source, title, url;
  final DateTime publishedAt, expiresAt;
}

class NewsData {
  NewsData(this.points, this.alerts, this.lastSuccessAt);

  factory NewsData.fromJson(Map<String, dynamic> j, {DateTime? now}) {
    final t = now ?? DateTime.now();
    List<Map<String, dynamic>> list(String key) =>
        (j[key] as List? ?? const []).cast<Map<String, dynamic>>();
    final times = (j['sources'] as Map<String, dynamic>? ?? const {})
        .values
        .map((s) => (s as Map<String, dynamic>)['lastSuccessAt'] as String?)
        .whereType<String>()
        .map(DateTime.parse)
        .toList()
      ..sort();
    return NewsData(
      list('points').map(NewsPoint.fromJson).where((p) => p.expiresAt.isAfter(t)).toList(),
      list('alerts').map(NewsAlert.fromJson).where((a) => a.expiresAt.isAfter(t)).toList(),
      times.isEmpty ? null : times.last,
    );
  }

  final List<NewsPoint> points;
  final List<NewsAlert> alerts;
  final DateTime? lastSuccessAt;

  bool isStale(DateTime now) =>
      lastSuccessAt == null || now.difference(lastSuccessAt!) > const Duration(hours: 1);
}

class UserReport {
  /// Report lal tajribe: byeb2a 3a hal telephone bas.
  UserReport.test({required this.id, required this.lat, required this.lng, required this.reason,
      this.confirmations = 1, this.road = const []})
      : lastAt = DateTime.now(),
        isTest = true;

  UserReport.fromJson(Map<String, dynamic> j)
      : id = (j['id'] as num).toInt(),
        lat = (j['lat'] as num).toDouble(),
        lng = (j['lng'] as num).toDouble(),
        reason = j['reason'] as String,
        confirmations = (j['confirmations'] as num).toInt(),
        lastAt = DateTime.parse(j['last_at'] as String),
        road = _road(j['road']),
        isTest = false;

  final int id, confirmations;
  final double lat, lng;
  final String reason;
  final DateTime lastAt;
  final bool isTest;
  final RoadLines road;

  UserReport confirmedOnceMore() => UserReport.test(
      id: id, lat: lat, lng: lng, reason: reason, confirmations: confirmations + 1, road: road);

  bool get isConfirmed => confirmations >= 3;
}

const reasons = {
  'protest': 'احتجاج',
  'accident': 'حادث',
  'snow': 'ثلج',
  'works': 'أشغال',
  'other': 'غير ذلك',
};

String timeAgo(DateTime t, [DateTime? now]) {
  final m = (now ?? DateTime.now()).difference(t).inMinutes;
  if (m < 1) return 'الآن';
  if (m < 60) return 'منذ $m د';
  if (m < 1440) return 'منذ ${m ~/ 60} س ${m % 60} د';
  return 'منذ أكثر من يوم';
}

/// 3enwen l lawha: "3 طرقات مقطوعة".
String closedCount(int n) => switch (n) {
      1 => 'طريق واحدة مقطوعة',
      2 => 'طريقان مقطوعتان',
      >= 3 && <= 10 => '$n طرقات مقطوعة',
      _ => '$n طريقاً مقطوعة',
    };
