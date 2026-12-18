import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Consistent typography scale supporting English, Tamil, Hindi, and Telugu scripts.
abstract final class AppTypography {
  static const TextStyle pageTitle = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: AppTheme.forestGreen,
    height: 1.25,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: AppTheme.textPrimary,
    height: 1.3,
  );

  static const TextStyle cardTitle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: AppTheme.textPrimary,
    height: 1.3,
  );

  static const TextStyle body = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
    color: AppTheme.textPrimary,
    height: 1.4,
  );

  static const TextStyle bodyMuted = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w400,
    color: AppTheme.textSecondary,
    height: 1.38,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w500,
    color: AppTheme.textSecondary,
    height: 1.35,
  );

  static const TextStyle heroDiagnosis = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    color: AppTheme.textPrimary,
    height: 1.25,
  );
}
