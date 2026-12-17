import 'package:flutter/material.dart';

/// Bright, minimal theme using white, forest green, and muted gold accents.
abstract final class AppTheme {
  static const Color forestGreen = Color(0xFF1B5E20);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color softSurface = Color(0xFFF7F9F7);
  static const Color mutedGold = Color(0xFFC5A059);
  static const Color textPrimary = Color(0xFF1A1F1A);
  static const Color textSecondary = Color(0xFF5A655A);

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: forestGreen,
      brightness: Brightness.light,
      primary: forestGreen,
      secondary: mutedGold,
      surface: pureWhite,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: pureWhite,
      appBarTheme: const AppBarTheme(
        backgroundColor: pureWhite,
        foregroundColor: forestGreen,
        elevation: 0,
        centerTitle: false,
      ),
    );
  }
}
