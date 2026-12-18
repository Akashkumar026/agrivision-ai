import '../../../core/cache/cache_models.dart';
import '../../../core/cache/controlled_cache_store.dart';
import '../../../core/network/connectivity_monitor.dart';
import '../../../core/network/network_client.dart';
import '../../../core/sync/sync_coordinator.dart';
import '../../diagnosis/domain/crop_type.dart';
import '../domain/market_models.dart';

/// Cache-controlled AGMARKNET commodity reference client via AgriVision backend.
///
/// Strictly separates commodity selling references from cultivation expenses,
/// enforces the 30-minute freshness policy (never showing expired prices as live),
/// and never fabricates quotes when offline or unconfigured.
class MarketPriceRepository {
  MarketPriceRepository({
    ControlledCacheStore? cacheStore,
    ConnectivityMonitor? connectivityMonitor,
    SyncCoordinator? syncCoordinator,
    HttpTransport? transport,
    this.backendBaseUrl = '',
    DateTime Function()? clock,
  })  : _cache = cacheStore ?? ControlledCacheStore(),
        _connectivity = connectivityMonitor,
        _sync = syncCoordinator,
        _transport = transport ?? DartIoHttpTransport(),
        _clock = clock ?? DateTime.now;

  static const String defaultSource =
      'AGMARKNET / Directorate of Marketing & Inspection (data.gov.in)';
  static const String defaultSourceUrl =
      'https://api.data.gov.in/resource/9ef84268-d588-465a-a308-a864a43d0070';

  final ControlledCacheStore _cache;
  final ConnectivityMonitor? _connectivity;
  final SyncCoordinator? _sync;
  final HttpTransport _transport;
  final String backendBaseUrl;
  final DateTime Function() _clock;

  String _contentId(CropType crop, String stateFilter) =>
      'market:${crop.id}:${stateFilter.isEmpty ? "all" : stateFilter}';

  Future<MarketPriceResult> getReferencePrices(
    CropType crop, {
    String stateFilter = '',
    bool forceRefresh = false,
  }) async {
    final cacheId = _contentId(crop, stateFilter);
    final cached = await _cache.readEntry(cacheId);

    if (!forceRefresh &&
        cached.entry != null &&
        cached.isFresh &&
        cached.entry!.validationStatus.isTrusted) {
      final items = _extractQuotes(cached.entry!.payload);
      if (items.isNotEmpty) {
        return MarketPriceResult(
          crop: crop,
          status: MarketStatus.verified,
          source: cached.entry!.source,
          sourceUrl: cached.entry!.sourceUrl,
          retrievedAt: cached.entry!.retrievedAt,
          sourceUpdatedAt: cached.entry!.sourceUpdatedAt,
          isFromCache: true,
          items: items,
        );
      }
    }

    final isOnline = _connectivity?.isOnline ?? false;
    if (!isOnline) {
      if (cached.entry != null && !cached.isFresh) {
        return MarketPriceResult(
          crop: crop,
          status: MarketStatus.expiredCache,
          source: cached.entry!.source,
          sourceUrl: cached.entry!.sourceUrl,
          retrievedAt: cached.entry!.retrievedAt,
          sourceUpdatedAt: cached.entry!.sourceUpdatedAt,
          isFromCache: true,
          items: const [],
        );
      }
      return MarketPriceResult(
        crop: crop,
        status: MarketStatus.offlineUnavailable,
        source: defaultSource,
        sourceUrl: defaultSourceUrl,
      );
    }

    if (backendBaseUrl.trim().isEmpty) {
      return MarketPriceResult(
        crop: crop,
        status: MarketStatus.providerUnconfigured,
        source: defaultSource,
        sourceUrl: defaultSourceUrl,
      );
    }

    final uri = Uri.parse('${backendBaseUrl.trimRight()}/api/v1/market/prices')
        .replace(
      queryParameters: {
        'crop': crop.id,
        if (stateFilter.isNotEmpty) 'state': stateFilter,
        'limit': '10',
        'offset': '0',
      },
    );

    try {
      Future<HttpJsonResponse> call(CancelToken token) => _transport.getJson(
            uri,
            timeout: const Duration(seconds: 10),
            cancelToken: token,
          );
      final resp = _sync != null
          ? await _sync.runDeduplicated(cacheId, call)
          : await call(CancelToken());

      final body = resp.jsonBody;
      final available = body['available'] as bool? ?? false;
      final statusStr = body['status'] as String? ?? 'upstream_unavailable';
      final source = (body['source'] as String?) ?? defaultSource;
      final sourceUrl = (body['source_url'] as String?) ?? defaultSourceUrl;
      final sourceUpdated = body['source_updated_at'] as String?;

      if (!available) {
        return MarketPriceResult(
          crop: crop,
          status: statusStr == 'provider_unconfigured'
              ? MarketStatus.providerUnconfigured
              : MarketStatus.upstreamUnavailable,
          source: source,
          sourceUrl: sourceUrl,
          retrievedAt: _clock(),
        );
      }

      final items = _extractQuotes(body);
      final now = _clock();
      await _cache.writeEntry(
        CacheEntry(
          contentId: cacheId,
          category: CacheCategory.marketPrice,
          source: source,
          sourceUrl: sourceUrl,
          retrievedAt: now,
          sourceUpdatedAt: sourceUpdated,
          ttlSeconds: CacheCategory.marketPrice.defaultTtl.inSeconds,
          version: '1.0.0',
          validationStatus: CacheValidationStatus.verified,
          payload: body,
          payloadBytes: resp.rawLength,
          lastAccessedAt: now,
        ),
      );

      return MarketPriceResult(
        crop: crop,
        status: MarketStatus.verified,
        source: source,
        sourceUrl: sourceUrl,
        retrievedAt: now,
        sourceUpdatedAt: sourceUpdated,
        isFromCache: false,
        items: items,
      );
    } catch (_) {
      if (cached.entry != null && !cached.isFresh) {
        return MarketPriceResult(
          crop: crop,
          status: MarketStatus.expiredCache,
          source: cached.entry!.source,
          sourceUrl: cached.entry!.sourceUrl,
          retrievedAt: cached.entry!.retrievedAt,
          sourceUpdatedAt: cached.entry!.sourceUpdatedAt,
          isFromCache: true,
          items: const [],
        );
      }
      return MarketPriceResult(
        crop: crop,
        status: MarketStatus.upstreamUnavailable,
        source: defaultSource,
        sourceUrl: defaultSourceUrl,
        retrievedAt: _clock(),
      );
    }
  }

  List<MarketPriceQuote> _extractQuotes(Map<String, dynamic> body) {
    final rawList = body['items'];
    if (rawList is! List) return const [];
    return rawList
        .whereType<Map<String, dynamic>>()
        .map(MarketPriceQuote.tryFromJson)
        .whereType<MarketPriceQuote>()
        .toList();
  }
}
