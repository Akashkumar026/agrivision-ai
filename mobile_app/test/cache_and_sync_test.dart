import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:agrivision_ai/core/cache/cache_models.dart';
import 'package:agrivision_ai/core/cache/controlled_cache_store.dart';
import 'package:agrivision_ai/core/network/connectivity_monitor.dart';
import 'package:agrivision_ai/core/network/network_client.dart';
import 'package:agrivision_ai/core/sync/sync_coordinator.dart';
import 'package:agrivision_ai/features/cost_estimator/data/cost_estimate_repository.dart';
import 'package:agrivision_ai/features/cost_estimator/domain/cost_models.dart';
import 'package:agrivision_ai/features/diagnosis/data/screening_history_repository.dart';
import 'package:agrivision_ai/features/diagnosis/domain/crop_type.dart';

class _ToggleProbe implements ConnectivityProbe {
  _ToggleProbe(this.online);
  bool online;

  @override
  Future<bool> hasInternetAccess() async => online;
}

CacheEntry _makeEntry({
  required String id,
  CacheCategory category = CacheCategory.weatherAdvisory,
  required DateTime retrievedAt,
  int ttlSeconds = 3600,
  String? sourceUpdatedAt = '2026-12-18T00:00:00Z',
  CacheValidationStatus status = CacheValidationStatus.verified,
  String payloadText = 'ok',
}) {
  return CacheEntry(
    contentId: id,
    category: category,
    source: 'Open-Meteo',
    sourceUrl: 'https://api.open-meteo.com/v1/forecast',
    retrievedAt: retrievedAt,
    sourceUpdatedAt: sourceUpdatedAt,
    ttlSeconds: ttlSeconds,
    version: '1.0.0',
    validationStatus: status,
    payload: {'data': payloadText},
    payloadBytes: 0,
    lastAccessedAt: retrievedAt,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ControlledCacheStore Tests', () {
    test('tracks fresh vs expired content and recovers corrupted cache entries safely', () async {
      SharedPreferences.setMockInitialValues({
        '${ControlledCacheStore.entryPrefix}corrupt_item': '{broken json!!',
        ControlledCacheStore.indexKey: '["corrupt_item"]',
      });

      var now = DateTime(2026, 12, 18, 10, 0);
      final store = ControlledCacheStore(clock: () => now);

      // Corrupt entry is automatically isolated and cleared
      final corruptRes = await store.readEntry('corrupt_item');
      expect(corruptRes.entry, isNull);
      expect(corruptRes.corruptedCleared, isTrue);

      // Write fresh entry with 30-min TTL
      final written = await store.writeEntry(
        _makeEntry(id: 'wx_1', retrievedAt: now, ttlSeconds: 1800),
      );
      expect(written, isTrue);
      expect((await store.readEntry('wx_1')).isFresh, isTrue);

      // Advance clock 31 minutes -> expired
      now = now.add(const Duration(minutes: 31));
      final expiredRes = await store.readEntry('wx_1');
      expect(expiredRes.entry, isNotNull);
      expect(expiredRes.isFresh, isFalse);

      final purged = await store.purgeExpired();
      expect(purged, 1);
    });

    test('enforces max storage limit and never overwrites verified newer records with older/unverified', () async {
      SharedPreferences.setMockInitialValues({});
      var now = DateTime(2026, 12, 18, 10, 0);
      final store = ControlledCacheStore(maxTotalBytes: 900, clock: () => now);

      expect(
        await store.writeEntry(
          _makeEntry(
            id: 'item_a',
            retrievedAt: now,
            payloadText: 'A' * 120,
            sourceUpdatedAt: '2026-12-18T10:00:00Z',
          ),
        ),
        isTrue,
      );
      now = now.add(const Duration(seconds: 5));
      expect(
        await store.writeEntry(
          _makeEntry(
            id: 'item_b',
            retrievedAt: now,
            payloadText: 'B' * 120,
          ),
        ),
        isTrue,
      );
      expect(await store.totalCachedBytes(), lessThanOrEqualTo(900));

      // Writing a 3rd large item evicts oldest/LRU item_a
      now = now.add(const Duration(seconds: 5));
      await store.writeEntry(
        _makeEntry(id: 'item_c', retrievedAt: now, payloadText: 'C' * 150),
      );
      expect(await store.totalCachedBytes(), lessThanOrEqualTo(900));
      expect((await store.readEntry('item_a')).entry, isNull);

      // Reject unverified downgrade or older source_updated_at overwrite
      await store.writeEntry(
        _makeEntry(
          id: 'kb_1',
          category: CacheCategory.cropGuidance,
          retrievedAt: now,
          sourceUpdatedAt: '2026-12-18T12:00:00Z',
        ),
      );
      expect(
        await store.writeEntry(
          _makeEntry(
            id: 'kb_1',
            category: CacheCategory.cropGuidance,
            retrievedAt: now,
            status: CacheValidationStatus.unverified,
          ),
        ),
        isFalse,
      );
      expect(
        await store.writeEntry(
          _makeEntry(
            id: 'kb_1',
            category: CacheCategory.cropGuidance,
            retrievedAt: now,
            sourceUpdatedAt: '2026-12-17T00:00:00Z',
          ),
        ),
        isFalse,
      );
    });

    test('clearCacheOnly never deletes user cost estimates or screening history', () async {
      SharedPreferences.setMockInitialValues({});
      final costRepo = LocalCostEstimateRepository();
      final histRepo = LocalScreeningHistoryRepository();
      final store = ControlledCacheStore();

      await costRepo.save(
        CostEstimateRecord(
          id: 'c1',
          createdAt: DateTime(2026, 12, 18),
          crop: CropType.rice,
          mode: EstimationMode.perAcre,
          quantity: 1,
          expenses: const {ExpenseCategory.seeds: 500},
          totalCost: 500,
          costPerAcre: 500,
          costPerPlant: null,
          highestCategory: ExpenseCategory.seeds,
          breakdown: const [
            ExpenseBreakdownItem(
              category: ExpenseCategory.seeds,
              enteredAmount: 500,
              totalAmount: 500,
              shareRatio: 1.0,
            ),
          ],
        ),
      );
      await histRepo.save(
        ScreeningHistoryRecord(
          id: 'h1',
          createdAt: DateTime(2026, 12, 18),
          selectedCrop: CropType.rice,
          topWithinLabel: 'rice/healthy',
          topSoftmaxScore: 0.9,
          withinCropMargin: 0.8,
          isReliable: true,
          inferenceMs: 25,
        ),
      );
      await store.writeEntry(_makeEntry(id: 'wx', retrievedAt: DateTime(2026, 12, 18)));

      await store.clearCacheOnly();

      expect((await store.readEntry('wx')).entry, isNull);
      expect(await costRepo.loadAll(), hasLength(1));
      expect(await histRepo.loadAll(), hasLength(1));
    });
  });

  group('ConnectivityMonitor, SyncCoordinator & HTTPS Security Tests', () {
    test('rejects insecure non-local HTTP URLs', () async {
      final transport = DartIoHttpTransport();
      await expectLater(
        transport.getJson(Uri.parse('http://example.com/api/data')),
        throwsA(
          predicate<NetworkException>(
            (e) => e.kind == NetworkErrorKind.insecureProtocol,
          ),
        ),
      );
    });

    test('deduplicates concurrent requests, retries timeouts, supports cancellation, and drains queue on reconnect', () async {
      SharedPreferences.setMockInitialValues({});
      final probe = _ToggleProbe(false);
      final monitor = ConnectivityMonitor(probe: probe);
      final sync = SyncCoordinator(
        connectivityMonitor: monitor,
        maxAttempts: 3,
        backoffBuilder: (_) => const Duration(milliseconds: 1),
      );
      await sync.initialize();

      // Deduplicate 2 concurrent identical calls
      var executions = 0;
      Future<String> work(CancelToken _) async {
        executions++;
        await Future<void>.delayed(const Duration(milliseconds: 15));
        return 'synced';
      }

      final results = await Future.wait([
        sync.runDeduplicated('kb_sync', work),
        sync.runDeduplicated('kb_sync', work),
      ]);
      expect(results, ['synced', 'synced']);
      expect(executions, 1);
      expect(sync.lastSuccessfulSyncAt, isNotNull);

      // Exponential backoff retries retryable timeout error and succeeds on 3rd attempt
      var attempt = 0;
      final retryResult = await sync.runDeduplicated('wx_retry', (_) async {
        attempt++;
        if (attempt < 3) {
          throw NetworkException(NetworkErrorKind.timeout, 'Timed out');
        }
        return 'recovered';
      });
      expect(retryResult, 'recovered');
      expect(attempt, 3);

      // Cancelled token stops execution immediately
      final cancelToken = CancelToken()..cancel();
      await expectLater(
        sync.runDeduplicated('cancelled_op', (_) async => 'nope', cancelToken: cancelToken),
        throwsA(
          predicate<NetworkException>(
            (e) => e.kind == NetworkErrorKind.cancelled,
          ),
        ),
      );

      // Offline enqueue + automatic drain on offline -> online transition
      var drainedCount = 0;
      sync.registerReconnectHandler('kb_refresh', () async {
        drainedCount++;
      });
      await sync.enqueueOfflineSync('kb_refresh');
      expect(await sync.getQueuedTasks(), hasLength(1));

      probe.online = true;
      await monitor.checkConnectivity();
      expect(drainedCount, 1);
      expect(await sync.getQueuedTasks(), isEmpty);
    });
  });
}
