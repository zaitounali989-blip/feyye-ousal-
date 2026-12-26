import 'package:flutter/material.dart';

/// Alwen lawhet l toro2, bel daw w bel 3atme.
abstract final class Sign {
  static bool dark = false;

  static const blue = Color(0xFF0B4EA2);
  static const red = Color(0xFFC9201C);
  static const green = Color(0xFF14753F);
  static const amber = Color(0xFFF2A900);
  static const ink = Color(0xFF1A2430);

  static Color get surface => dark ? const Color(0xFF1C252E) : Colors.white;
  static Color get text => dark ? const Color(0xFFEDF1F4) : ink;
  static Color get muted => dark ? const Color(0xFFA9B6C2) : const Color(0xFF55626F);
  static Color get line => dark ? const Color(0xFF33404C) : const Color(0xFFE1E6EB);

  /// Azra2 lal ayounet w l links.
  static Color get accent => dark ? const Color(0xFF8DB8F0) : blue;
  static Color get button => dark ? const Color(0xFF2B69BD) : blue;
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    brightness: Sign.dark ? Brightness.dark : Brightness.light,
    seedColor: Sign.blue,
    primary: Sign.accent,
    onPrimary: Sign.dark ? Sign.ink : Colors.white,
    error: Sign.red,
    surface: Sign.surface,
    onSurface: Sign.text,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  const label = TextStyle(fontFamily: 'Plex', fontSize: 16, fontWeight: FontWeight.w600);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Plex',
    scaffoldBackgroundColor: Sign.dark ? const Color(0xFF151C23) : const Color(0xFFF1F3F1),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            backgroundColor: Sign.button,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 52),
            shape: shape,
            textStyle: label)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 52),
            shape: shape,
            textStyle: label,
            foregroundColor: Sign.text,
            side: BorderSide(color: Sign.muted))),
    segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
            textStyle: const WidgetStatePropertyAll(
                TextStyle(fontFamily: 'Plex', fontSize: 15, fontWeight: FontWeight.w600)),
            minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
            shape: WidgetStatePropertyAll(shape))),
    snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Sign.dark ? const Color(0xFF33404C) : Sign.ink,
        contentTextStyle: const TextStyle(fontFamily: 'Plex', fontSize: 15, color: Colors.white),
        shape: shape),
  );
}
