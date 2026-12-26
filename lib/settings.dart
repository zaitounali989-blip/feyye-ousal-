import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'place_names.dart';

enum AppLang { ar, en, fr }

/// L logha w l mazhar. Ma7fouzin 3al telephone.
class Settings extends ChangeNotifier {
  AppLang lang = AppLang.ar;
  ThemeMode theme = ThemeMode.system;

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      lang = AppLang.values.asNameMap()[p.getString('lang')] ?? lang;
      theme = ThemeMode.values.asNameMap()[p.getString('theme')] ?? theme;
      notifyListeners();
    } catch (_) {
      // Mnkammel bel default.
    }
  }

  Future<void> setLang(AppLang v) async {
    lang = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('lang', v.name);
  }

  Future<void> setTheme(ThemeMode v) async {
    theme = v;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString('theme', v.name);
  }
}

final settings = Settings();

String tr(String ar, String en, String fr) =>
    switch (settings.lang) { AppLang.ar => ar, AppLang.en => en, AppLang.fr => fr };

/// Fasle ben ma3loumten.
String get sep => tr('، ', ', ', ', ');

String placeName(String id, String arabic) =>
    settings.lang == AppLang.ar ? arabic : latinNames[id] ?? arabic;

String sourceName(String arabic) => settings.lang == AppLang.ar
    ? arabic
    : const {'لبنان24': 'Lebanon24', 'جنوبية': 'Janoubia', 'بنت جبيل': 'Bint Jbeil'}[arabic] ?? arabic;
