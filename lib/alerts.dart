import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'api.dart';
import 'models.dart';
import 'settings.dart';
import 'trip.dart';

/// 2ate3 akid 3a tari2 l shakhes.
typedef RouteClosure = ({String key, String name, String from, DateTime at});

const _task = 'closures-on-my-route';

/// Android bi fayye2 hayda kel rbe3 se3a ta2riban, 7atta w l app msakkar.
@pragma('vm:entry-point')
void alertsWorker() => Workmanager().executeTask((_, _) async {
      try {
        await Alerts.check();
      } catch (e) {
        debugPrint('alerts: $e');
      }
      // Dayman true: l dawra l jeye btejarreb la7ala.
      return true;
    });

/// Tanbih lamma ten2ate3 tari2 l bayt/l shoghol. Kello 3al telephone: l tari2 ma byotla3 la barra.
abstract final class Alerts {
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static const _on = 'alerts_on', _seen = 'alerts_seen';
  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<bool> isOn() async =>
      supported && ((await SharedPreferences.getInstance()).getBool(_on) ?? false);

  static Future<void> _init() => _plugin.initialize(
      const InitializationSettings(android: AndroidInitializationSettings('ic_notify')));

  /// Kel ma yefta7 l app, la yeb2a l 3amal mazbout ba3d kel nos5a jdide.
  static Future<void> resume() async {
    if (!await isOn()) return;
    await Workmanager().initialize(alertsWorker);
    await Workmanager().registerPeriodicTask(_task, _task,
        frequency: const Duration(minutes: 15),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.connected));
  }

  /// False iza l shakhes ma sama7 bel notifications.
  static Future<bool> turnOn() async {
    await _init();
    final allowed = await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    if (allowed != true) return false;
    await (await SharedPreferences.getInstance()).setBool(_on, true);
    await resume();
    return true;
  }

  static Future<void> turnOff() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_on, false);
    await prefs.remove(_seen);
    await Workmanager().cancelByUniqueName(_task);
  }

  static List<RouteClosure> find(Trip trip, NewsData news, List<UserReport> reports) => [
        for (final p in news.points)
          if (p.isClosed &&
              hitOn(trip.route, lat: p.lat, lng: p.lng, road: p.road, isArea: p.isArea) == Hit.onRoute)
            (key: 'n${p.id}', name: p.name, from: sourceName(p.source), at: p.publishedAt),
        for (final r in reports)
          if (r.isConfirmed &&
              !r.isTest &&
              hitOn(trip.route, lat: r.lat, lng: r.lng, road: r.road) == Hit.onRoute)
            (
              key: 'r${r.id}',
              name: reasons[r.reason] ?? reasons['other']!,
              from: tr('تبليغات الناس', 'User reports', 'Signalements'),
              at: r.lastAt
            ),
      ];

  /// Ma mnfayye2 7ada bel leil: l 2ate3 li byotla3 bel leil byousal tanbiho l se3a 5.
  static bool quiet(DateTime now) => now.hour < 5 || now.hour >= 23;

  /// Li shefo l shakhes b 3ayno bel app ma mnraje3 mnnabbeh 3anno.
  static Future<void> markSeen(Trip trip, NewsData news, List<UserReport> reports) async {
    if (!await isOn()) return;
    await (await SharedPreferences.getInstance())
        .setStringList(_seen, [for (final c in find(trip, news, reports)) c.key]);
  }

  static Future<void> check() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (!await isOn() || quiet(DateTime.now())) return;
    await settings.load();
    final trip = await Trip.load();
    if (trip == null) return;
    final news = await Api.news();
    if (news.isStale(DateTime.now())) return;
    final seen = {...?prefs.getStringList(_seen)};
    var reports = const <UserReport>[];
    var kept = const <String>[];
    try {
      reports = await Api.reports();
    } catch (_) {
      // Ma mnensa l tablighat li nabbahna 3anna.
      kept = [for (final k in seen) if (k.startsWith('r')) k];
    }
    final closures = find(trip, news, reports);
    final fresh = [for (final c in closures) if (!seen.contains(c.key)) c];
    if (fresh.isNotEmpty) await _show(fresh);
    await prefs.setStringList(_seen, {...kept, for (final c in closures) c.key}.toList());
  }

  static Future<void> _show(List<RouteClosure> closures) async {
    await _init();
    final names = closures.map((c) => c.name).toSet().take(3).join(sep);
    final last = closures.first;
    final body = '${last.from}$sep${timeAgo(last.at)}. '
        '${tr('افتح التطبيق لترى طريقاً بديلة.', 'Open the app to see another way.', "Ouvrez l'application pour un autre trajet.")}';
    await _plugin.show(
        DateTime.now().millisecondsSinceEpoch ~/ 60000,
        tr('قطع على طريقك: $names', 'Closure on your route: $names', 'Coupure sur votre trajet : $names'),
        body,
        NotificationDetails(
            android: AndroidNotificationDetails('closures',
                tr('قطع على طريقك', 'Closures on your route', 'Coupures sur votre trajet'),
                importance: Importance.high,
                priority: Priority.high,
                color: const Color(0xFFC9201C),
                styleInformation: BigTextStyleInformation(body))));
  }
}
