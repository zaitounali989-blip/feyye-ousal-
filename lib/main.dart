import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'map_page.dart';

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
        theme: ThemeData(colorSchemeSeed: const Color(0xFF14532D), useMaterial3: true),
        home: const MapPage(),
      );
}
