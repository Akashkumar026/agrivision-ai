import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/constants/app_constants.dart';
import 'core/l10n/app_localizations.dart';
import 'core/l10n/locale_repository.dart';
import 'core/theme/app_theme.dart';
import 'features/assistance/data/knowledge_base_repository.dart';
import 'features/assistance/presentation/assistance_screen.dart';
import 'features/cost_estimator/data/cost_estimate_repository.dart';
import 'features/cost_estimator/presentation/cost_estimator_screen.dart';
import 'features/diagnosis/data/disease_classifier.dart';
import 'features/diagnosis/data/screening_history_repository.dart';
import 'features/diagnosis/domain/crop_type.dart';
import 'features/diagnosis/presentation/diagnosis_screen.dart';

/// Root widget for the AgriVision AI mobile application.
class AgriVisionApp extends StatefulWidget {
  const AgriVisionApp({
    super.key,
    this.classifier,
    this.knowledgeRepository,
    this.costRepository,
    this.localeRepository,
    this.screeningHistoryRepository,
    this.initialLocale,
  });

  final DiseaseClassifier? classifier;
  final KnowledgeBaseRepository? knowledgeRepository;
  final CostEstimateRepository? costRepository;
  final LocaleRepository? localeRepository;
  final ScreeningHistoryRepository? screeningHistoryRepository;
  final Locale? initialLocale;

  @override
  State<AgriVisionApp> createState() => _AgriVisionAppState();
}

class _AgriVisionAppState extends State<AgriVisionApp> {
  late final LocaleRepository _localeRepository;
  late Locale _locale;
  bool _userPickedLocale = false;
  int _tabIndex = 0;
  CropType _selectedCrop = CropType.tomato;

  @override
  void initState() {
    super.initState();
    _localeRepository = widget.localeRepository ?? LocalLocaleRepository();
    _locale = widget.initialLocale ?? const Locale('en');
    if (widget.initialLocale == null) {
      _restoreSavedLocale();
    }
  }

  Future<void> _restoreSavedLocale() async {
    final saved = await _localeRepository.loadSavedLocale();
    if (!mounted || _userPickedLocale) return;
    if (saved.languageCode != _locale.languageCode) {
      setState(() => _locale = saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      locale: _locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(
        builder: (ctx) {
          final l10n = AppLocalizations.of(ctx);
          return PopScope(
            canPop: _tabIndex == 0,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && _tabIndex != 0) {
                setState(() => _tabIndex = 0);
              }
            },
            child: Scaffold(
              appBar: AppBar(
                title: Text(
                  l10n.t('app_name'),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              actions: [
                PopupMenuButton<Locale>(
                  tooltip: l10n.t('language_label'),
                  icon: const Icon(Icons.translate),
                  onSelected: (loc) {
                    _userPickedLocale = true;
                    setState(() => _locale = loc);
                    _localeRepository.saveLocale(loc);
                  },
                  itemBuilder: (_) => AppLocalizations.supportedLocales
                      .map(
                        (loc) => PopupMenuItem<Locale>(
                          value: loc,
                          child: Row(
                            children: [
                              if (loc.languageCode == _locale.languageCode)
                                const Icon(Icons.check,
                                    size: 16, color: AppTheme.forestGreen)
                              else
                                const SizedBox(width: 16),
                              const SizedBox(width: 8),
                              Text(AppLocalizations.languageDisplayName(
                                  loc.languageCode)),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Chip(
                    backgroundColor: AppTheme.paleGreen,
                    side: BorderSide.none,
                    label: Text(
                      l10n.t('offline_badge'),
                      style: const TextStyle(
                        color: AppTheme.forestGreen,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            body: SafeArea(
              child: IndexedStack(
                index: _tabIndex,
                children: [
                  DiagnosisScreen(
                    classifier: widget.classifier,
                    historyRepository: widget.screeningHistoryRepository,
                    selectedCrop: _selectedCrop,
                    onCropChanged: (c) => setState(() => _selectedCrop = c),
                    onOpenGeneralCropGuide: (c) => setState(() {
                      _selectedCrop = c;
                      _tabIndex = 1;
                    }),
                  ),
                  FarmerAssistanceScreen(
                    selectedCrop: _selectedCrop,
                    onCropChanged: (c) => setState(() => _selectedCrop = c),
                    repository: widget.knowledgeRepository,
                  ),
                  CostEstimatorScreen(
                    selectedCrop: _selectedCrop,
                    onCropChanged: (c) => setState(() => _selectedCrop = c),
                    repository: widget.costRepository,
                  ),
                ],
              ),
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tabIndex,
              backgroundColor: AppTheme.pureWhite,
              indicatorColor: AppTheme.paleGreen,
              onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
              destinations: [
                NavigationDestination(
                  icon: const Icon(Icons.camera_alt_outlined),
                  selectedIcon: const Icon(Icons.camera_alt, color: AppTheme.forestGreen),
                  label: l10n.t('nav_screening'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.menu_book_outlined),
                  selectedIcon: const Icon(Icons.menu_book, color: AppTheme.forestGreen),
                  label: l10n.t('nav_assistance'),
                ),
                NavigationDestination(
                  icon: const Icon(Icons.calculate_outlined),
                  selectedIcon: const Icon(Icons.calculate, color: AppTheme.forestGreen),
                  label: l10n.t('nav_cost'),
                ),
              ],
            ),
          ),
          );
        },
      ),
    );
  }
}
