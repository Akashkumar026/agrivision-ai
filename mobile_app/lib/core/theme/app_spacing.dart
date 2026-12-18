import 'package:flutter/material.dart';

/// Shared spacing and layout constants enforcing visual consistency across screens.
abstract final class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;

  static const double cardRadius = 14.0;
  static const double chipRadius = 8.0;
  static const double inputRadius = 10.0;
  static const double buttonHeight = 46.0;

  static const EdgeInsets pagePadding = EdgeInsets.all(lg);
  static const EdgeInsets cardPadding = EdgeInsets.all(14.0);
  static const EdgeInsets noticePadding = EdgeInsets.all(10.0);
}
