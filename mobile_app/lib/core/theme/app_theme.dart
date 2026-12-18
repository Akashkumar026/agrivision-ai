import 'package:flutter/material.dart';

/// Bright, minimal theme: white background, forest green primary,
/// pale green secondary, and muted gold accents.
abstract final class AppTheme {
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color forestGreen = Color(0xFF1B5E20);
  static const Color paleGreen = Color(0xFFE8F5E9);
  static const Color softSurface = Color(0xFFF7FBF7);
  static const Color mutedGold = Color(0xFFC5A059);
  static const Color mutedGoldBg = Color(0xFFFBF7EE);
  static const Color textPrimary = Color(0xFF1A1F1A);
  static const Color textSecondary = Color(0xFF4F5B4F);
  static const Color borderSubtle = Color(0xFFDCE6DC);
  static const Color warningAmber = Color(0xFF9A6B16);

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: forestGreen,
      brightness: Brightness.light,
      primary: forestGreen,
      onPrimary: pureWhite,
      secondary: paleGreen,
      onSecondary: forestGreen,
      tertiary: mutedGold,
      surface: pureWhite,
      onSurface: textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: pureWhite,
      appBarTheme: const AppBarTheme(
        backgroundColor: pureWhite,
        foregroundColor: forestGreen,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: pureWhite,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: borderSubtle),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: forestGreen,
          foregroundColor: pureWhite,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: forestGreen,
          side: const BorderSide(color: forestGreen),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}
