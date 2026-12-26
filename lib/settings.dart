import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'place_names.dart';

enum AppLang { ar, en, fr }

/// L logha w l mazhar. Ma7fouzin 3al telephone.
class Settings extends ChangeNotifier {
  AppLang lang = AppLang.ar;
  ThemeMode theme = ThemeMode.system;
  bool introDone = false;

  /// Men l ta3rif: l shakhes baddo y7added l bayt w l shoghol deghre.
  bool startTrip = false;

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      lang = AppLang.values.asNameMap()[p.getString('lang')] ?? lang;
      theme = ThemeMode.values.asNameMap()[p.getString('theme')] ?? theme;
      introDone = p.getBool('intro_done') ?? false;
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

  Future<void> finishIntro({bool trip = false}) async {
    introDone = true;
    startTrip = trip;
    notifyListeners();
    (await SharedPreferences.getInstance()).setBool('intro_done', true);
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
    : const {'لبنان24': 'Lebanon24', 'جنوبية': 'Janoubia', 'بنت جبيل': 'Bint Jbeil',
        'مركز بيروت للأخبار': 'Beirut News Center', 'القناة 23': 'Channel 23', 'بيروت 24': 'Beirut 24',
        'الجديد': 'Al Jadeed', 'النهار': 'An-Nahar', 'المدن': 'Al Modon', 'ليبانون فايلز': 'Lebanon Files'}[arabic] ?? arabic;
