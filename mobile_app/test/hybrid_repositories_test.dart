import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agrivision_ai/core/cache/controlled_cache_store.dart';
import 'package:agrivision_ai/core/network/connectivity_monitor.dart';
import 'package:agrivision_ai/core/network/network_client.dart';
import 'package:agrivision_ai/core/sync/sync_coordinator.dart';
import 'package:agrivision_ai/features/assistance/data/hybrid_knowledge_repository.dart';
import 'package:agrivision_ai/features/assistance/domain/knowledge_models.dart';
import 'package:agrivision_ai/features/diagnosis/domain/crop_type.dart';
import 'package:agrivision_ai/features/market/data/market_price_repository.dart';
import 'package:agrivision_ai/features/market/domain/market_models.dart';
import 'package:agrivision_ai/features/weather/data/weather_advisory_repository.dart';
import 'package:agrivision_ai/features/weather/domain/weather_models.dart';

class _StubProbe implements ConnectivityProbe {
  _StubProbe(this.online);
  bool online;

  @override
  Future<bool> hasInternetAccess() async => online;
}

class _StubHttpTransport implements HttpTransport {
  _StubHttpTransport(this.responder);
  final Future<HttpJsonResponse> Function(Uri uri) responder;
  int callCount = 0;

  @override
  Future<HttpJsonResponse> getJson(
    Uri uri, {
    Duration timeout = const Duration(seconds: 10),
    CancelToken? cancelToken,
  }) {
    callCount++;
    return responder(uri);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WeatherAdvisoryRepository Tests', () {
    test('fetches live Open-Meteo HTTPS, caches cleanly, and marks expired cache honestly when offline', () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 12, 18, 9, 0);
      final cache = ControlledCacheStore(clock: () => now);
      final probe = _StubProbe(true);
      final monitor = ConnectivityMonitor(
        probe: probe,
        initialStatus: ConnectionStatus.online,
      );
      final sync = SyncCoordinator(connectivityMonitor: monitor, clock: () => now);
      final transport = _StubHttpTransport((uri) async {
        expect(uri.scheme, 'https');
        expect(uri.host, 'api.open-meteo.com');
        return const HttpJsonResponse(
          statusCode: 200,
          rawLength: 240,
          jsonBody: {
            'current': {
              'time': '2026-12-18T09:00',
              'temperature_2m': 29.5,
              'relative_humidity_2m': 84.0,
              'precipitation': 0.0,
              'wind_speed_10m': 16.5,
            },
            'hourly': {
              'soil_temperature_0cm': [27.1],
            },
          },
        );
      });

      final repo = WeatherAdvisoryRepository(
        cacheStore: cache,
        connectivityMonitor: monitor,
        syncCoordinator: sync,
        transport: transport,
        clock: () => now,
      );

      final region = CropRegionPreset.presets.first;
      final live = await repo.getWeather(region);
      expect(live.available, isTrue);
      expect(live.isFromCache, isFalse);
      expect(live.isExpired, isFalse);
      expect(live.humidityPct, 84.0);
      expect(
        live.advisories.any((a) => a.code == AdvisoryCode.highHumidityScouting),
        isTrue,
      );
      expect(
        live.advisories.any((a) => a.code == AdvisoryCode.highWindCaution),
        isTrue,
      );

      // Within 2h TTL -> returns fresh cache without calling network again
      now = now.add(const Duration(minutes: 45));
      final cached = await repo.getWeather(region);
      expect(cached.isFromCache, isTrue);
      expect(cached.isExpired, isFalse);
      expect(transport.callCount, 1);

      // Disconnect and advance past 2h TTL -> expired snapshot flagged honestly
      probe.online = false;
      await monitor.checkConnectivity();
      now = now.add(const Duration(hours: 2));
      final expiredOffline = await repo.getWeather(region);
      expect(expiredOffline.available, isTrue);
      expect(expiredOffline.isFromCache, isTrue);
      expect(expiredOffline.isExpired, isTrue);
    });
  });

  group('MarketPriceRepository Tests', () {
    test('returns live AGMARKNET references and never serves expired prices as live offline', () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 12, 18, 9, 0);
      final cache = ControlledCacheStore(clock: () => now);
      final probe = _StubProbe(true);
      final monitor = ConnectivityMonitor(
        probe: probe,
        initialStatus: ConnectionStatus.online,
      );
      final transport = _StubHttpTransport((uri) async {
        expect(uri.path, '/api/v1/market/prices');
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
                'min_price': 1100.0,
                'max_price': 1700.0,
                'modal_price': 1400.0,
                'arrival_date': '18/12/2026',
              },
            ],
          },
        );
      });

      final repo = MarketPriceRepository(
        cacheStore: cache,
        connectivityMonitor: monitor,
        transport: transport,
        backendBaseUrl: 'https://api.agrivision.example.org',
        clock: () => now,
      );

      final live = await repo.getReferencePrices(CropType.tomato);
      expect(live.hasLivePrices, isTrue);
      expect(live.items.first.modalPrice, 1400.0);

      // Past 30-min market TTL + offline -> never display expired market price as live
      probe.online = false;
      await monitor.checkConnectivity();
      now = now.add(const Duration(minutes: 35));
      final expired = await repo.getReferencePrices(CropType.tomato);
      expect(expired.status, MarketStatus.expiredCache);
      expect(expired.hasLivePrices, isFalse);
      expect(expired.items, isEmpty);
    });
  });

  group('HybridKnowledgeBaseRepository Tests', () {
    test('falls back safely to bundled offline baseline and preserves provenance metadata', () async {
      SharedPreferences.setMockInitialValues({});
      final probe = _StubProbe(false);
      final monitor = ConnectivityMonitor(probe: probe);
      final sync = SyncCoordinator(connectivityMonitor: monitor);
      final hybrid = HybridKnowledgeBaseRepository(
        connectivityMonitor: monitor,
        syncCoordinator: sync,
        backendBaseUrl: 'https://api.agrivision.example.org',
      );

      final offlineStatus = await hybrid.refresh();
      expect(offlineStatus.updatedFromNetwork, isFalse);
      expect(offlineStatus.queuedForReconnect, isTrue);
      expect(offlineStatus.data.provenance.mode, KbSourceMode.bundledBaseline);
      expect(offlineStatus.data.crops.length, 5);
    });
  });
}
