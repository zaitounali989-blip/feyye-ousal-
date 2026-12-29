// Lal tajribe bas (.github/try-ios.sh): bi sha88el l app l 7a2i2e w byekbos metel shakhes. Ma byenzal bel store.
// ignore_for_file: avoid_print, depend_on_referenced_packages
import 'dart:async';

import 'package:feyye_ousal/main.dart' as app;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tell(String what) async {
  try {
    await http.get(Uri.http('127.0.0.1:8000', '/$what')).timeout(const Duration(seconds: 90));
  } catch (_) {}
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final log = debugPrint;
  debugPrint = (String? m, {int? wrapWidth}) {
    log(m, wrapWidth: wrapWidth);
    unawaited(tell('log/${Uri.encodeComponent(m ?? '')}'));
  };
  final old = FlutterError.onError;
  FlutterError.onError = (d) {
    old?.call(d);
    unawaited(tell('log/${Uri.encodeComponent('ERROR ${d.exceptionAsString()}')}'));
  };
  await (await SharedPreferences.getInstance()).setBool('intro_done', true);
  await app.main();
  unawaited(_tour());
}

Future<void> _tour() async {
  final t = LiveWidgetController(WidgetsBinding.instance);
  Future<void> wait(int s) => Future.delayed(Duration(seconds: s));
  Future<void> step(String name, int seconds, FutureOr<void> Function() act) async {
    try {
      await act();
      await tell('log/ok%20$name');
    } catch (e) {
      await tell('log/${Uri.encodeComponent('FAIL $name: $e')}');
    }
    await wait(seconds);
    await tell('shot/$name');
  }

  Future<void> type(String text) async =>
      t.state<EditableTextState>(find.byType(EditableText).first).userUpdateTextEditingValue(
          TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length)),
          SelectionChangedCause.keyboard);

  await step('01-map', 45, () {});
  await step('02-list', 4, () => t.drag(find.byType(ListView).last, const Offset(0, -420)));
  await step('03-list-down', 4, () => t.drag(find.byType(ListView).last, const Offset(0, 900)));
  await step('04-settings', 4, () => t.tap(find.byIcon(Icons.tune)));
  await step('05-english', 4, () => t.tap(find.text('English')));
  await step('06-arabic', 4, () async {
    await t.tap(find.text('العربية'));
    await wait(2);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
  });
  await step('07-search', 9, () async {
    await t.tap(find.text('إلى أين؟'));
    await wait(3);
    await type('خلدة');
  });
  await step('08-picked', 12, () => t.tap(find.byIcon(Icons.place_outlined).first));
  await step('09-route', 35, () => t.tap(find.text('خذني من موقعي')));
  await step('10-listen', 3, () => t.tap(find.byTooltip('اسمع الوضع').first));
  await step('11-dark', 12, () async {
    await t.tap(find.byTooltip('أغلق الطرقات'));
    await wait(3);
    await t.tap(find.byTooltip('داكن'));
  });
  await step('12-my-location', 15, () => t.tap(find.byTooltip('موقعي')));
  await step('13-today', 8, () => t.tap(find.text('ملخص اليوم')));
  await tell('done');
}
