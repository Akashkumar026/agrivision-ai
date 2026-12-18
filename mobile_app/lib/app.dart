import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/cache/controlled_cache_store.dart';
import 'core/constants/app_constants.dart';
import 'core/l10n/app_localizations.dart';
import 'core/l10n/locale_repository.dart';
import 'core/network/connectivity_monitor.dart';
import 'core/sync/sync_coordinator.dart';
import 'core/theme/app_theme.dart';
import 'features/assistance/data/hybrid_knowledge_repository.dart';
import 'features/assistance/data/knowledge_base_repository.dart';
import 'features/assistance/presentation/assistance_screen.dart';
import 'features/cost_estimator/data/cost_estimate_repository.dart';
import 'features/cost_estimator/domain/cost_models.dart';
import 'features/cost_estimator/presentation/cost_estimator_screen.dart';
import 'features/diagnosis/data/disease_classifier.dart';
import 'features/diagnosis/data/screening_history_repository.dart';
import 'features/diagnosis/domain/crop_type.dart';
import 'features/diagnosis/presentation/diagnosis_screen.dart';
import 'features/home/presentation/home_screen.dart';
import 'features/market/data/market_price_repository.dart';
import 'features/records/presentation/my_records_screen.dart';
import 'features/weather/data/weather_advisory_repository.dart';
import 'features/weather/domain/weather_models.dart';

/// Root widget for the AgriVision AI v3.0.0 hybrid online/offline application.
class AgriVisionApp extends StatefulWidget {
  const AgriVisionApp({
    super.key,
    this.classifier,
    this.knowledgeRepository,
    this.costRepository,
    this.localeRepository,
    this.screeningHistoryRepository,
    this.connectivityMonitor,
    this.cacheStore,
    this.syncCoordinator,
    this.weatherRepository,
    this.marketRepository,
    this.autoCheckConnectivityOnStart = true,
    this.initialLocale,
    this.initialTabIndex = 0,
  });

  final DiseaseClassifier? classifier;
  final KnowledgeBaseRepository? knowledgeRepository;
  final CostEstimateRepository? costRepository;
  final LocaleRepository? localeRepository;
  final ScreeningHistoryRepository? screeningHistoryRepository;
  final ConnectivityMonitor? connectivityMonitor;
  final ControlledCacheStore? cacheStore;
  final SyncCoordinator? syncCoordinator;
  final WeatherAdvisoryRepository? weatherRepository;
  final MarketPriceRepository? marketRepository;
  final bool autoCheckConnectivityOnStart;
  final Locale? initialLocale;
  final int initialTabIndex;

  @override
  State<AgriVisionApp> createState() => _AgriVisionAppState();
}

class _AgriVisionAppState extends State<AgriVisionApp> {
  late final LocaleRepository _localeRepository;
  late final ConnectivityMonitor _connectivityMonitor;
  late final bool _ownsConnectivity;
  late final ControlledCacheStore _cacheStore;
  late final SyncCoordinator _syncCoordinator;
  late final bool _ownsSync;
  late final KnowledgeBaseRepository _knowledgeRepository;
  late final CostEstimateRepository _costRepository;
  late final ScreeningHistoryRepository _screeningRepository;
  late final WeatherAdvisoryRepository _weatherRepository;
  late final MarketPriceRepository _marketRepository;

  late Locale _locale;
  bool _userPickedLocale = false;
  late int _tabIndex;
  CropType _selectedCrop = CropType.tomato;
  ModelHealthState _modelHealth = ModelHealthState.loading;

  List<ScreeningHistoryRecord> _screenings = const [];
  List<CostEstimateRecord> _costEstimates = const [];
  CropRegionPreset _selectedRegion = CropRegionPreset.presets.first;
  WeatherSnapshot? _weatherSnapshot;
  bool _loadingWeather = false;
  bool _syncing = false;
  bool _syncQueued = false;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTabIndex;
    _localeRepository = widget.localeRepository ?? LocalLocaleRepository();
    _cacheStore = widget.cacheStore ?? ControlledCacheStore();
    _ownsConnectivity = widget.connectivityMonitor == null;
    _connectivityMonitor = widget.connectivityMonitor ?? ConnectivityMonitor();
    _ownsSync = widget.syncCoordinator == null;
    _syncCoordinator = widget.syncCoordinator ??
        SyncCoordinator(connectivityMonitor: _connectivityMonitor);
    _knowledgeRepository = widget.knowledgeRepository ??
        HybridKnowledgeBaseRepository(
          cacheStore: _cacheStore,
          connectivityMonitor: _connectivityMonitor,
          syncCoordinator: _syncCoordinator,
          backendBaseUrl: AppConstants.defaultBackendBaseUrl,
        );
    _costRepository = widget.costRepository ?? LocalCostEstimateRepository();
    _screeningRepository =
        widget.screeningHistoryRepository ?? LocalScreeningHistoryRepository();
    _weatherRepository = widget.weatherRepository ??
        WeatherAdvisoryRepository(
          cacheStore: _cacheStore,
          connectivityMonitor: _connectivityMonitor,
          syncCoordinator: _syncCoordinator,
        );
    _marketRepository = widget.marketRepository ??
        MarketPriceRepository(
          cacheStore: _cacheStore,
          connectivityMonitor: _connectivityMonitor,
          syncCoordinator: _syncCoordinator,
          backendBaseUrl: AppConstants.defaultBackendBaseUrl,
        );

    _locale = widget.initialLocale ?? const Locale('en');
    _connectivityMonitor.addListener(_onNetworkStateChanged);
    _syncCoordinator.addListener(_onSyncChanged);

    _syncCoordinator.registerReconnectHandler(
      HybridKnowledgeBaseRepository.syncTaskId,
      () async {
        if (_knowledgeRepository is HybridKnowledgeBaseRepository) {
          await _knowledgeRepository.refresh(forceRefresh: false);
        }
        await _loadWeather(forceRefresh: false);
      },
    );

    unawaited(_nonBlockingStartup());
  }

  void _onNetworkStateChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _onSyncChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _nonBlockingStartup() async {
    if (widget.initialLocale == null) {
      final saved = await _localeRepository.loadSavedLocale();
      if (mounted && !_userPickedLocale && saved.languageCode != _locale.languageCode) {
        setState(() => _locale = saved);
      }
    }
    await _syncCoordinator.initialize();
    await _reloadUserRecords();

    if (widget.autoCheckConnectivityOnStart) {
      await _connectivityMonitor.checkConnectivity();
    }
    await _loadWeather(forceRefresh: false);
  }

  Future<void> _reloadUserRecords() async {
    try {
      final scr = await _screeningRepository.loadAll();
      final costs = await _costRepository.loadAll();
      if (!mounted) return;
      setState(() {
        _screenings = scr;
        _costEstimates = costs;
      });
    } catch (_) {}
  }

  Future<void> _loadWeather({bool forceRefresh = false}) async {
    if (!mounted) return;
    setState(() => _loadingWeather = true);
    try {
      final snap = await _weatherRepository.getWeather(
        _selectedRegion,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _weatherSnapshot = snap;
        _loadingWeather = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingWeather = false);
    }
  }

  Future<void> _refreshAllOnline() async {
    if (_syncing) return;
    setState(() {
      _syncing = true;
      _syncQueued = false;
    });
    try {
      final online = await _connectivityMonitor.checkConnectivity(
        silentChecking: false,
      );
      await _loadWeather(forceRefresh: online);
      if (_knowledgeRepository is HybridKnowledgeBaseRepository) {
        final kbRes = await _knowledgeRepository.refresh(forceRefresh: online);
        if (mounted) {
          setState(() => _syncQueued = kbRes.queuedForReconnect);
        }
      }
      if (online) {
        await _cacheStore.purgeExpired();
      } else {
        await _syncCoordinator.enqueueOfflineSync(
          HybridKnowledgeBaseRepository.syncTaskId,
        );
        if (mounted) setState(() => _syncQueued = true);
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  void dispose() {
    _connectivityMonitor.removeListener(_onNetworkStateChanged);
    _syncCoordinator.removeListener(_onSyncChanged);
    if (_ownsSync) {
      _syncCoordinator.dispose();
    }
    if (_ownsConnectivity) {
      _connectivityMonitor.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isOnline = _connectivityMonitor.status == ConnectionStatus.online;
    final isChecking = _connectivityMonitor.status == ConnectionStatus.checking;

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
        builder: (context) {
          final l10n = AppLocalizations.of(context);
          final statusLabel = isChecking
              ? l10n.t('status_checking')
              : (isOnline ? l10n.t('status_online') : l10n.t('offline_badge'));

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
                      backgroundColor:
                          isOnline ? AppTheme.forestGreen : AppTheme.paleGreen,
                      side: BorderSide.none,
                      label: Text(
                        statusLabel,
                        style: TextStyle(
                          color: isOnline
                              ? AppTheme.pureWhite
                              : AppTheme.forestGreen,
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
                    HomeDashboardScreen(
                      connectionStatus: _connectivityMonitor.status,
                      lastSuccessfulSyncAt:
                          _syncCoordinator.lastSuccessfulSyncAt,
                      modelHealthState: _modelHealth,
                      syncing: _syncing,
                      syncQueued: _syncQueued,
                      screeningCount: _screenings.length,
                      costEstimateCount: _costEstimates.length,
                      selectedRegion: _selectedRegion,
                      regions: CropRegionPreset.presets,
                      weatherSnapshot: _weatherSnapshot,
                      loadingWeather: _loadingWeather,
                      onRegionChanged: (region) {
                        setState(() => _selectedRegion = region);
                        _loadWeather(forceRefresh: false);
                      },
                      onRefreshAll: _refreshAllOnline,
                      onOpenDetect: () => setState(() => _tabIndex = 1),
                      onOpenGuide: () => setState(() => _tabIndex = 2),
                      onOpenCost: () => setState(() => _tabIndex = 3),
                      onOpenRecords: () => setState(() => _tabIndex = 4),
                    ),
                    DiagnosisScreen(
                      classifier: widget.classifier,
                      historyRepository: _screeningRepository,
                      selectedCrop: _selectedCrop,
                      onCropChanged: (c) => setState(() => _selectedCrop = c),
                      onOpenGeneralCropGuide: (c) => setState(() {
                        _selectedCrop = c;
                        _tabIndex = 2;
                      }),
                      onOpenMyRecords: () => setState(() => _tabIndex = 4),
                      onRecordsChanged: _reloadUserRecords,
                      onModelStatusChanged: (st) {
                        if (!mounted) return;
                        setState(() => _modelHealth = st);
                      },
                    ),
                    FarmerAssistanceScreen(
                      selectedCrop: _selectedCrop,
                      onCropChanged: (c) => setState(() => _selectedCrop = c),
                      repository: _knowledgeRepository,
                      cacheStore: _cacheStore,
                    ),
                    CostEstimatorScreen(
                      selectedCrop: _selectedCrop,
                      onCropChanged: (c) => setState(() => _selectedCrop = c),
                      repository: _costRepository,
                      marketRepository: _marketRepository,
                      onRecordsChanged: _reloadUserRecords,
                    ),
                    MyRecordsScreen(
                      screenings: _screenings,
                      costEstimates: _costEstimates,
                      screeningRepository: _screeningRepository,
                      costRepository: _costRepository,
                      onRecordsChanged: _reloadUserRecords,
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
                    icon: const Icon(Icons.home_outlined),
                    selectedIcon:
                        const Icon(Icons.home, color: AppTheme.forestGreen),
                    label: l10n.t('nav_home'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.camera_alt_outlined),
                    selectedIcon: const Icon(Icons.camera_alt,
                        color: AppTheme.forestGreen),
                    label: l10n.t('nav_screening'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.menu_book_outlined),
                    selectedIcon: const Icon(Icons.menu_book,
                        color: AppTheme.forestGreen),
                    label: l10n.t('nav_assistance'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.calculate_outlined),
                    selectedIcon: const Icon(Icons.calculate,
                        color: AppTheme.forestGreen),
                    label: l10n.t('nav_cost'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.folder_copy_outlined),
                    selectedIcon: const Icon(Icons.folder_copy,
                        color: AppTheme.forestGreen),
                    label: l10n.t('nav_records'),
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
