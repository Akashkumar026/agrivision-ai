import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agrivision_ai/app.dart';
import 'package:agrivision_ai/core/cache/controlled_cache_store.dart';
import 'package:agrivision_ai/core/network/connectivity_monitor.dart';
import 'package:agrivision_ai/core/network/network_client.dart';
import 'package:agrivision_ai/core/sync/sync_coordinator.dart';
import 'package:agrivision_ai/features/assistance/data/hybrid_knowledge_repository.dart';
import 'package:agrivision_ai/features/assistance/data/knowledge_base_repository.dart';
import 'package:agrivision_ai/features/assistance/domain/knowledge_models.dart';
import 'package:agrivision_ai/features/cost_estimator/data/cost_estimate_repository.dart';
import 'package:agrivision_ai/features/cost_estimator/domain/cost_calculator.dart';
import 'package:agrivision_ai/features/cost_estimator/domain/cost_models.dart';
import 'package:agrivision_ai/features/diagnosis/data/disease_classifier.dart';
import 'package:agrivision_ai/features/diagnosis/data/screening_history_repository.dart';
import 'package:agrivision_ai/features/diagnosis/domain/crop_type.dart';
import 'package:agrivision_ai/features/diagnosis/domain/prediction_result.dart';
import 'package:agrivision_ai/features/market/data/market_price_repository.dart';
import 'package:agrivision_ai/features/weather/data/weather_advisory_repository.dart';

class _SwitchableProbe implements ConnectivityProbe {
  _SwitchableProbe(this.online);
  bool online;

  @override
  Future<bool> hasInternetAccess() async => online;
}

class _MockTransport implements HttpTransport {
  @override
  Future<HttpJsonResponse> getJson(
    Uri uri, {
    Duration timeout = const Duration(seconds: 10),
    CancelToken? cancelToken,
  }) async {
    if (uri.host == 'api.open-meteo.com') {
      return const HttpJsonResponse(
        statusCode: 200,
        rawLength: 260,
        jsonBody: {
          'current': {
            'time': '2026-12-18T10:00',
            'temperature_2m': 30.2,
            'relative_humidity_2m': 85.0,
            'precipitation': 0.0,
            'wind_speed_10m': 6.0,
          },
          'hourly': {
            'soil_temperature_0cm': [27.5],
          },
        },
      );
    }
    if (uri.path.contains('/api/v1/market/prices')) {
      return const HttpJsonResponse(
        statusCode: 200,
        rawLength: 310,
        jsonBody: {
          'available': true,
          'status': 'verified',
          'source': 'AGMARKNET / DMI',
          'source_url': 'https://agmarknet.gov.in/',
          'source_updated_at': '18/12/2026',
          'items': [
            {
              'state': 'Tamil Nadu',
              'district': 'Coimbatore',
              'market': 'Coimbatore APMC',
              'commodity': 'Tomato',
              'unit': 'INR/Quintal',
              'min_price': 1000.0,
              'max_price': 1600.0,
              'modal_price': 1350.0,
              'arrival_date': '18/12/2026',
            },
          ],
        },
      );
    }
    throw NetworkException(NetworkErrorKind.httpError, 'Not mocked', statusCode: 404);
  }
}

class _ReadyClassifier implements DiseaseClassifier {
  @override
  String? get activeModelName => 'agrivision_mobilenetv3_small_fp16.tflite';

  @override
  Map<int, String> get idxToClass => const {};

  @override
  bool get isReady => true;

  @override
  Future<void> initialize() async {}

  @override
  Future<DiagnosisResult> classifyImageBytes(
    imageBytes, {
    required CropType selectedCrop,
  }) async =>
      throw UnimplementedError();

  @override
  void dispose() {}
}

class _PreloadedBundledKbRepo implements KnowledgeBaseRepository {
  _PreloadedBundledKbRepo(this.data);
  final KnowledgeBaseData data;

  @override
  Future<KnowledgeBaseData> load() async => data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Online/Offline transitions, Home Weather, AGMARKNET Market Reference, and My Records work end-to-end without losing user data', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final kbData = await tester.runAsync(
      () => OfflineAssetKnowledgeBaseRepository().load(),
    );
    final now = DateTime(2026, 12, 18, 10, 0);
    final probe = _SwitchableProbe(true);
    final monitor = ConnectivityMonitor(probe: probe);
    final cache = ControlledCacheStore(clock: () => now);
    final sync = SyncCoordinator(connectivityMonitor: monitor, clock: () => now);
    final transport = _MockTransport();

    final histRepo = LocalScreeningHistoryRepository();
    final costRepo = LocalCostEstimateRepository();

    await histRepo.save(
      ScreeningHistoryRecord(
        id: 'scr_seed',
        createdAt: now,
        selectedCrop: CropType.tomato,
        topWithinLabel: 'tomato/early_blight',
        topSoftmaxScore: 0.88,
        withinCropMargin: 0.72,
        isReliable: true,
        inferenceMs: 29,
      ),
    );
    await costRepo.save(
      CostCalculator.calculate(
        crop: CropType.rice,
        mode: EstimationMode.perAcre,
        quantityInput: '1',
        rawExpenses: const {ExpenseCategory.seeds: '900'},
      ),
    );

    final hybridKb = HybridKnowledgeBaseRepository(
      bundledRepository: _PreloadedBundledKbRepo(kbData!),
      cacheStore: cache,
      connectivityMonitor: monitor,
      syncCoordinator: sync,
      transport: transport,
    );
    final wxRepo = WeatherAdvisoryRepository(
      cacheStore: cache,
      connectivityMonitor: monitor,
      syncCoordinator: sync,
      transport: transport,
      clock: () => now,
    );
    final mktRepo = MarketPriceRepository(
      cacheStore: cache,
      connectivityMonitor: monitor,
      syncCoordinator: sync,
      transport: transport,
      backendBaseUrl: 'https://api.agrivision.example.org',
      clock: () => now,
    );

    await tester.pumpWidget(
      AgriVisionApp(
        classifier: _ReadyClassifier(),
        connectivityMonitor: monitor,
        cacheStore: cache,
        syncCoordinator: sync,
        knowledgeRepository: hybridKb,
        weatherRepository: wxRepo,
        marketRepository: mktRepo,
        screeningHistoryRepository: histRepo,
        costRepository: costRepo,
      ),
    );
    await tester.pumpAndSettle();

    // Online Home Dashboard shows live ONLINE status, Open-Meteo advisory, and My Records count (2)
    expect(find.text('ONLINE'), findsWidgets);
    expect(find.textContaining('30.2 °C'), findsOneWidget);
    expect(find.textContaining('High Humidity'), findsOneWidget);
    expect(find.text('My Records (2)'), findsOneWidget);

    // Fetch live AGMARKNET market reference on Cost Estimator
    await tester.tap(find.text('Cost Estimator'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('mkt_refresh_button')));
    await tester.tap(find.byKey(const Key('mkt_refresh_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Coimbatore APMC'), findsOneWidget);
    expect(find.textContaining('₹1350'), findsOneWidget);

    // Disconnect internet -> verify app updates cleanly to OFFLINE while keeping user records intact
    probe.online = false;
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home_sync_button')));
    await tester.pumpAndSettle();
    expect(find.text('OFFLINE'), findsWidgets);
    expect(find.textContaining('Offline sync queued'), findsOneWidget);

    // Verify Farmer Guide Clear Cache does NOT erase user records in My Records
    await tester.tap(find.text('Farmer Guide'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('kb_clear_cache_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('My Records'));
    await tester.pumpAndSettle();
    expect(find.text('Tomato: Early Blight'), findsOneWidget);
    expect(find.textContaining('Rice — ₹900.00'), findsOneWidget);

    // Test filter chips and delete confirmation in My Records
    await tester.tap(find.text('Cost Estimates (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Tomato: Early Blight'), findsNothing);
    expect(find.textContaining('Rice — ₹900.00'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('Delete Saved Record?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rice — ₹900.00'), findsNothing);

    // Reconnect online -> transition sync restores ONLINE badge cleanly
    probe.online = true;
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home_sync_button')));
    await tester.pumpAndSettle();
    expect(find.text('ONLINE'), findsWidgets);
    expect(find.text('My Records (1)'), findsOneWidget);
  });
}
