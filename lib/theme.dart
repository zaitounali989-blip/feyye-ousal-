import 'package:flutter/material.dart';

/// Alwen lawhet l toro2.
abstract final class Sign {
  static const blue = Color(0xFF0B4EA2);
  static const red = Color(0xFFC9201C);
  static const green = Color(0xFF14753F);
  static const amber = Color(0xFFF2A900);
  static const ink = Color(0xFF1A2430);
  static const muted = Color(0xFF55626F);
  static const line = Color(0xFFE1E6EB);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Sign.blue,
    primary: Sign.blue,
    error: Sign.red,
    surface: Colors.white,
    onSurface: Sign.ink,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
  const label = TextStyle(fontFamily: 'Plex', fontSize: 16, fontWeight: FontWeight.w600);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Plex',
    scaffoldBackgroundColor: const Color(0xFFF1F3F1),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            minimumSize: const Size(0, 52), shape: shape, textStyle: label)),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 52),
            shape: shape,
            textStyle: label,
            foregroundColor: Sign.ink,
            side: const BorderSide(color: Sign.muted))),
    snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Sign.ink,
        contentTextStyle: const TextStyle(fontFamily: 'Plex', fontSize: 15, color: Colors.white),
        shape: shape),
  );
}
