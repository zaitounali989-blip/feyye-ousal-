import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'history.dart';
import 'models.dart';

// Hawde byejo men GitHub Actions (--dart-define), mesh maktoubin bel code.
const _dataUrl = String.fromEnvironment('DATA_URL');
const _supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const _supabaseKey = String.fromEnvironment('SUPABASE_KEY');

class Api {
  static bool get reportsEnabled => _supabaseUrl.isNotEmpty && _supabaseKey.isNotEmpty;

  /// Supabase awwal (kel 10 d2aye2), w iza wa2fet mnerja3 la nesekhet GitHub.
  static Future<NewsData> news() async {
    if (reportsEnabled) {
      try {
        final json = jsonDecode(await _rpc('get_news', const {}));
        if (json is Map<String, dynamic>) {
          final data = NewsData.fromJson(json);
          if (!data.isStale(DateTime.now())) {
            _keep('news_cache', jsonEncode(json));
            return data;
          }
        }
      } catch (_) {
        // Mnjarreb GitHub.
      }
    }
    if (_dataUrl.isEmpty) throw StateError('DATA_URL is missing');
    final res = await http.get(Uri.parse(_dataUrl)).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw http.ClientException('HTTP ${res.statusCode}');
    final body = utf8.decode(res.bodyBytes);
    final data = NewsData.fromJson(jsonDecode(body) as Map<String, dynamic>);
    _keep('news_cache', body);
    return data;
  }

  static Future<void> _keep(String key, String body) async =>
      (await SharedPreferences.getInstance()).setString(key, body);

  /// Ekher shi wosel, la wa2t ma fi internet.
  static Future<(NewsData?, List<UserReport>)> saved() async {
    final p = await SharedPreferences.getInstance();
    final news = p.getString('news_cache'), reports = p.getString('reports_cache');
    final now = DateTime.now();
    return (
      news == null ? null : NewsData.fromJson(jsonDecode(news) as Map<String, dynamic>),
      reports == null
          ? const <UserReport>[]
          : _reports(reports).where((r) => now.difference(r.lastAt) < const Duration(hours: 3)).toList(),
    );
  }

  static List<UserReport> _reports(String body) =>
      (jsonDecode(body) as List).cast<Map<String, dynamic>>().map(UserReport.fromJson).toList();

  static Future<History> history(int days) async => History.fromJson(
      jsonDecode(await _rpc('get_history', {'p_days': days})) as Map<String, dynamic>);

  static Future<List<UserReport>> reports() async {
    if (!reportsEnabled) return const [];
    final body = await _rpc('active_reports', const {});
    final reports = _reports(body);
    _keep('reports_cache', body);
    return reports;
  }

  static Future<void> submit(double lat, double lng, String reason, RoadLines road) async =>
      _rpc('submit_report', {
        'p_lat': lat,
        'p_lng': lng,
        'p_reason': reason,
        'p_device': await _deviceId(),
        'p_road': [
          for (final line in road)
            [
              for (final p in line) [for (final v in p) double.parse(v.toStringAsFixed(5))],
            ],
        ],
      });

  static Future<void> vote(int id, {required bool closed}) async =>
      _rpc('vote_report', {'p_report': id, 'p_device': await _deviceId(), 'p_closed': closed});

  static Future<String> _rpc(String fn, Map<String, dynamic> args) async {
    final res = await http
        .post(Uri.parse('$_supabaseUrl/rest/v1/rpc/$fn'),
            headers: {'apikey': _supabaseKey, 'Content-Type': 'application/json'},
            body: jsonEncode(args))
        .timeout(const Duration(seconds: 15));
    if (res.statusCode >= 300) throw http.ClientException('HTTP ${res.statusCode}');
    return utf8.decode(res.bodyBytes);
  }

  /// Ra2m 3ashwe2e lal jihez, la man3 l tekrar bas. Ma fi esem aw ra2m telephone.
  static Future<String> _deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('device_id');
    if (saved != null) return saved;
    final r = Random.secure();
    final b = List.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    final id = '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
    await prefs.setString('device_id', id);
    return id;
  }
}
