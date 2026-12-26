import 'settings.dart';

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
      : id = j['id'] as String? ?? '',
        _name = j['name'] as String,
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

  final String id, _name, source, title, url;
  String get name => placeName(id, _name);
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

Map<String, String> get reasons => {
  'protest': tr('احتجاج', 'Protest', 'Manifestation'),
  'accident': tr('حادث', 'Accident', 'Accident'),
  'snow': tr('ثلج', 'Snow', 'Neige'),
  'works': tr('أشغال', 'Road works', 'Travaux'),
  'other': tr('غير ذلك', 'Other', 'Autre'),
};

String timeAgo(DateTime t, [DateTime? now]) {
  final m = (now ?? DateTime.now()).difference(t).inMinutes;
  if (m < 1) return tr('الآن', 'just now', "à l'instant");
  if (m < 60) return tr('منذ $m د', '$m min ago', 'il y a $m min');
  if (m < 1440) return tr('منذ ${m ~/ 60} س ${m % 60} د', '${m ~/ 60} h ${m % 60} min ago', 'il y a ${m ~/ 60} h ${m % 60} min');
  return tr('منذ أكثر من يوم', 'over a day ago', "il y a plus d'un jour");
}

/// 3enwen l lawha: "3 طرقات مقطوعة".
String closedCount(int n) => switch (n) {
      1 => tr('طريق واحدة مقطوعة', '1 closed road', '1 route coupée'),
      2 => tr('طريقان مقطوعتان', '2 closed roads', '2 routes coupées'),
      >= 3 && <= 10 => tr('$n طرقات مقطوعة', '$n closed roads', '$n routes coupées'),
      _ => tr('$n طريقاً مقطوعة', '$n closed roads', '$n routes coupées'),
    };

String closedBecause(String reason) {
  final why = reasons[reason] ?? reasons['other']!;
  return tr('طريق مقطوعة: $why', 'Road closed: $why', 'Route coupée : $why');
}

String stateOf(NewsPoint p) => p.isClosed
    ? tr('مقطوعة', 'Closed', 'Coupée')
    : tr('أعيد فتحها', 'Reopened', 'Rouverte');

/// "3 طرقات"
String roads(int n) => switch (n) {
      1 => tr('طريق واحدة', '1 road', '1 route'),
      2 => tr('طريقان', '2 roads', '2 routes'),
      >= 3 && <= 10 => tr('$n طرقات', '$n roads', '$n routes'),
      _ => tr('$n طريقاً', '$n roads', '$n routes'),
    };

/// "3 مرات"
String times(int n) => switch (n) {
      1 => tr('مرة', 'once', '1 fois'),
      2 => tr('مرتان', 'twice', '2 fois'),
      >= 3 && <= 10 => tr('$n مرات', '$n times', '$n fois'),
      _ => tr('$n مرة', '$n times', '$n fois'),
    };

String duration(double seconds) {
  final m = (seconds / 60).round().clamp(1, 100000);
  if (m < 60) return tr('$m د', '$m min', '$m min');
  return tr('${m ~/ 60} س ${m % 60} د', '${m ~/ 60} h ${m % 60} min', '${m ~/ 60} h ${m % 60} min');
}

String distance(double km) {
  final n = km.toStringAsFixed(km < 10 ? 1 : 0);
  return tr('$n كلم', '$n km', '$n km');
}
