import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'map_page.dart';
import 'theme.dart';

void main() => runApp(const FeyyeOusalApp());

class FeyyeOusalApp extends StatelessWidget {
  const FeyyeOusalApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'فيي أوصل؟',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: buildTheme(),
        home: const MapPage(),
      );
}
