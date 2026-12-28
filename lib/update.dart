import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// App 3al iPhone, mesh l site.
bool get isIPhone => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// Nos5a ajdad men li 3al telephone. L APK mesh men Play Store, fa mn2ellon ne7na.
class AppUpdate {
  const AppUpdate(this.build, this.version);
  final int build;
  final String version;

  static const _build = int.fromEnvironment('BUILD');
  static const _url = String.fromEnvironment('UPDATE_URL');

  static AppUpdate? parse(String body, {required int current, int skipped = 0}) {
    final j = jsonDecode(body) as Map<String, dynamic>;
    final build = (j['build'] as num).toInt();
    return build > current && build != skipped ? AppUpdate(build, j['version'] as String) : null;
  }

  static Future<AppUpdate?> check() async {
    // L web dayman jdid, w 3al iPhone l App Store by3ml l update.
    if (kIsWeb || isIPhone || _build == 0 || _url.isEmpty) return null;
    try {
      final res = await http.get(Uri.parse(_url)).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final prefs = await SharedPreferences.getInstance();
      return parse(utf8.decode(res.bodyBytes),
          current: _build, skipped: prefs.getInt('skipped_build') ?? 0);
    } catch (e) {
      debugPrint('update: $e');
      return null;
    }
  }

  Future<void> skip() async =>
      (await SharedPreferences.getInstance()).setInt('skipped_build', build);
}
