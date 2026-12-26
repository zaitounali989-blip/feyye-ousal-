import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'intro.dart';
import 'map_page.dart';
import 'settings.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await settings.load();
  runApp(const FeyyeOusalApp());
}

class FeyyeOusalApp extends StatelessWidget {
  const FeyyeOusalApp({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: settings,
        builder: (context, _) {
          final dark = switch (settings.theme) {
            ThemeMode.dark => true,
            ThemeMode.light => false,
            ThemeMode.system => MediaQuery.platformBrightnessOf(context) == Brightness.dark,
          };
          Sign.dark = dark;
          return MaterialApp(
            title: tr('فيي أوصل؟', 'Feyye Ousal?', 'Feyye Ousal ?'),
            debugShowCheckedModeBanner: false,
            locale: Locale(settings.lang.name),
            supportedLocales: const [Locale('ar'), Locale('en'), Locale('fr')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: buildTheme(),
            home: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: settings.introDone
                  ? MapPage(dark: dark, lang: settings.lang)
                  : const IntroPage(),
            ),
          );
        },
      );
}
