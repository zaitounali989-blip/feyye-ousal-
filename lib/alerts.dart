import 'dart:ui' show Color;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'api.dart';
import 'models.dart';
import 'places.dart';
import 'settings.dart';
import 'trip.dart';

/// 2ate3 akid 3a tari2 l shakhes.
typedef RouteClosure = ({String key, String name, DateTime at});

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

/// Eshara men l server enno fi 2ate3 jdid, 7atta w l app msakkar. Ma bte7ke 3a wen: l telephone bi shuf la7alo.
@pragma('vm:entry-point')
Future<void> alertsPush(RemoteMessage _) async {
  try {
    await Alerts.check();
  } catch (e) {
    debugPrint('alerts push: $e');
  }
}

/// Tanbih lamma ten2ate3 tari2 l bayt/l shoghol. Kello 3al telephone: l tari2 ma byotla3 la barra.
abstract final class Alerts {
  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static const _on = 'alerts_on', _seen = 'alerts_seen';
  static const _topic = String.fromEnvironment('TOPIC', defaultValue: 'closures');
  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<bool> isOn() async =>
      supported && ((await SharedPreferences.getInstance()).getBool(_on) ?? false);

  static Future<void> _init() => _plugin.initialize(
      const InitializationSettings(android: AndroidInitializationSettings('ic_notify')));

  /// L eshara l sari3a. Bala Google Play services ma btemshe, w byeb2a l fa7es kel rbe3 se3a.
  static Future<void> _listen() async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(alertsPush);
      await FirebaseMessaging.instance.subscribeToTopic(_topic).timeout(const Duration(seconds: 30));
      debugPrint('push: listening to $_topic');
    } catch (e) {
      debugPrint('push: $e');
    }
  }

  /// L app maftou7: bi 7addes l map deghre badal ma yontor.
  static Future<void> onPush(VoidCallback refresh) async {
    if (!await isOn()) return;
    await _listen();
    FirebaseMessaging.onMessage.listen((_) => refresh());
  }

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
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      await FirebaseMessaging.instance.unsubscribeFromTopic(_topic).timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('push off: $e');
    }
    await Workmanager().cancelByUniqueName(_task);
  }

  static List<RouteClosure> find(Trip trip, NewsData news) => [
        for (final p in news.points)
          if (p.isClosed &&
              hitOn(trip.route, lat: p.lat, lng: p.lng, road: p.road, isArea: p.isArea) == Hit.onRoute)
            (key: 'n${p.id}', name: p.name, at: p.publishedAt),
      ];

  /// 3a kel toro2 l shakhes, kel 2ate3 marra we7de.
  static List<RouteClosure> findAll(List<Trip> trips, NewsData news) =>
      {for (final t in trips) for (final c in find(t, news)) c.key: c}.values.toList();

  /// Ma mnfayye2 7ada bel leil: l 2ate3 li byotla3 bel leil byousal tanbiho l se3a 5.
  static bool quiet(DateTime now) => now.hour < 5 || now.hour >= 23;

  /// Li shefo l shakhes b 3ayno bel app ma mnraje3 mnnabbeh 3anno.
  static Future<void> markSeen(List<Trip> trips, NewsData news) async {
    if (!await isOn()) return;
    await (await SharedPreferences.getInstance())
        .setStringList(_seen, [for (final c in findAll(trips, news)) c.key]);
  }

  static Future<void> check() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (!await isOn() || quiet(DateTime.now())) return;
    await settings.load();
    final trips = (await Saved.load()).daily;
    if (trips.isEmpty) return;
    final news = await Api.news();
    if (news.isStale(DateTime.now())) return;
    final seen = {...?prefs.getStringList(_seen)};
    final closures = findAll(trips, news);
    final fresh = [for (final c in closures) if (!seen.contains(c.key)) c];
    if (fresh.isNotEmpty) await _show(fresh);
    await prefs.setStringList(_seen, [for (final c in closures) c.key]);
  }

  static Future<void> _show(List<RouteClosure> closures) async {
    await _init();
    final names = closures.map((c) => c.name).toSet().take(3).join(sep);
    final last = closures.first;
    final body = '${timeAgo(last.at)}. '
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
