import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_localizations.dart';

abstract class LocaleRepository {
  Future<Locale> loadSavedLocale();
  Future<void> saveLocale(Locale locale);
}

/// Persists user language choice (en, ta, hi, te) offline via SharedPreferences.
class LocalLocaleRepository implements LocaleRepository {
  static const String storageKey = 'agrivision_selected_locale_v1';

  @override
  Future<Locale> loadSavedLocale() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(storageKey);
      if (code != null &&
          AppLocalizations.supportedLocales
              .any((l) => l.languageCode == code)) {
        return Locale(code);
      }
    } catch (_) {
      // Fall back to English safely.
    }
    return const Locale('en');
  }

  @override
  Future<void> saveLocale(Locale locale) async {
    if (!AppLocalizations.supportedLocales
        .any((l) => l.languageCode == locale.languageCode)) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, locale.languageCode);
  }
}
