import '../../../core/cache/cache_models.dart';
import '../../../core/cache/controlled_cache_store.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/network/connectivity_monitor.dart';
import '../../../core/network/network_client.dart';
import '../../../core/sync/sync_coordinator.dart';
import '../domain/weather_models.dart';

/// Cache-first Open-Meteo HTTPS weather & deterministic crop-advisory repository.
class WeatherAdvisoryRepository {
  WeatherAdvisoryRepository({
    ControlledCacheStore? cacheStore,
    ConnectivityMonitor? connectivityMonitor,
    SyncCoordinator? syncCoordinator,
    HttpTransport? transport,
    DateTime Function()? clock,
  })  : _cache = cacheStore ?? ControlledCacheStore(),
        _connectivity = connectivityMonitor,
        _sync = syncCoordinator,
        _transport = transport ?? DartIoHttpTransport(),
        _clock = clock ?? DateTime.now;

  final ControlledCacheStore _cache;
  final ConnectivityMonitor? _connectivity;
  final SyncCoordinator? _sync;
  final HttpTransport _transport;
  final DateTime Function() _clock;

  String _contentId(CropRegionPreset region) => 'weather:${region.id}';

  Future<WeatherSnapshot> getWeather(
    CropRegionPreset region, {
    bool forceRefresh = false,
  }) async {
    final cacheId = _contentId(region);
    final cached = await _cache.readEntry(cacheId);

    if (!forceRefresh &&
        cached.entry != null &&
        cached.isFresh &&
        cached.entry!.validationStatus.isTrusted) {
      final parsed = _fromCacheEntry(region, cached.entry!, isExpired: false);
      if (parsed != null) return parsed;
    }

    final isOnline = _connectivity?.isOnline ?? false;
    if (!isOnline) {
      if (cached.entry != null) {
        final stale = _fromCacheEntry(region, cached.entry!, isExpired: true);
        if (stale != null) return stale;
      }
      return WeatherSnapshot(
        region: region,
        available: false,
        source: 'Open-Meteo Weather API (CC BY 4.0)',
        sourceUrl: AppConstants.openMeteoForecastEndpoint,
        retrievedAt: _clock(),
        isFromCache: false,
        isExpired: true,
        errorReason: 'offline_no_cache',
      );
    }

    final uri = Uri.parse(AppConstants.openMeteoForecastEndpoint).replace(
      queryParameters: {
        'latitude': region.latitude.toString(),
        'longitude': region.longitude.toString(),
        'current':
            'temperature_2m,relative_humidity_2m,precipitation,wind_speed_10m',
        'hourly': 'soil_temperature_0cm',
        'forecast_days': '1',
        'timezone': 'auto',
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

      final raw = resp.jsonBody;
      final current = raw['current'];
      if (current is! Map<String, dynamic>) {
        throw NetworkException(
          NetworkErrorKind.malformedPayload,
          'Missing current weather block',
        );
      }

      final now = _clock();
      final obsTime = current['time'] as String? ?? now.toIso8601String();
      await _cache.writeEntry(
        CacheEntry(
          contentId: cacheId,
          category: CacheCategory.weatherAdvisory,
          source: 'Open-Meteo Weather API (CC BY 4.0)',
          sourceUrl: AppConstants.openMeteoForecastEndpoint,
          retrievedAt: now,
          sourceUpdatedAt: obsTime,
          ttlSeconds: CacheCategory.weatherAdvisory.defaultTtl.inSeconds,
          version: '1.0.0',
          validationStatus: CacheValidationStatus.verified,
          payload: raw,
          payloadBytes: resp.rawLength,
          lastAccessedAt: now,
        ),
      );

      final parsed = _parseOpenMeteoJson(
        region,
        raw,
        retrievedAt: now,
        sourceUpdatedAt: obsTime,
        isFromCache: false,
        isExpired: false,
      );
      if (parsed != null) return parsed;
    } catch (e) {
      if (cached.entry != null) {
        final stale = _fromCacheEntry(
          region,
          cached.entry!,
          isExpired: !cached.isFresh,
        );
        if (stale != null) return stale;
      }
      return WeatherSnapshot(
        region: region,
        available: false,
        source: 'Open-Meteo Weather API (CC BY 4.0)',
        sourceUrl: AppConstants.openMeteoForecastEndpoint,
        retrievedAt: _clock(),
        isFromCache: false,
        isExpired: true,
        errorReason: e.toString(),
      );
    }

    return WeatherSnapshot(
      region: region,
      available: false,
      source: 'Open-Meteo Weather API (CC BY 4.0)',
      sourceUrl: AppConstants.openMeteoForecastEndpoint,
      retrievedAt: _clock(),
      isFromCache: false,
      isExpired: true,
      errorReason: 'malformed_weather',
    );
  }

  WeatherSnapshot? _fromCacheEntry(
    CropRegionPreset region,
    CacheEntry entry, {
    required bool isExpired,
  }) {
    return _parseOpenMeteoJson(
      region,
      entry.payload,
      retrievedAt: entry.retrievedAt,
      sourceUpdatedAt: entry.sourceUpdatedAt,
      isFromCache: true,
      isExpired: isExpired,
    );
  }

  WeatherSnapshot? _parseOpenMeteoJson(
    CropRegionPreset region,
    Map<String, dynamic> raw, {
    required DateTime retrievedAt,
    required String? sourceUpdatedAt,
    required bool isFromCache,
    required bool isExpired,
  }) {
    final current = raw['current'];
    if (current is! Map<String, dynamic>) return null;

    final temp = (current['temperature_2m'] as num?)?.toDouble();
    final humidity = (current['relative_humidity_2m'] as num?)?.toDouble();
    final precip = (current['precipitation'] as num?)?.toDouble();
    final wind = (current['wind_speed_10m'] as num?)?.toDouble();

    double? soilTemp;
    final hourly = raw['hourly'];
    if (hourly is Map<String, dynamic>) {
      final list = hourly['soil_temperature_0cm'];
      if (list is List && list.isNotEmpty && list.first is num) {
        soilTemp = (list.first as num).toDouble();
      }
    }

    final notes = _deriveAdvisories(
      tempC: temp,
      humidityPct: humidity,
      precipMm: precip,
      windKmh: wind,
    );

    return WeatherSnapshot(
      region: region,
      available: true,
      source: 'Open-Meteo Weather API (CC BY 4.0)',
      sourceUrl: AppConstants.openMeteoForecastEndpoint,
      retrievedAt: retrievedAt,
      sourceUpdatedAt: sourceUpdatedAt,
      isFromCache: isFromCache,
      isExpired: isExpired,
      temperatureC: temp,
      humidityPct: humidity,
      precipitationMm: precip,
      windSpeedKmh: wind,
      soilTemperature0cm: soilTemp,
      advisories: notes,
    );
  }

  static List<WeatherAdvisoryNote> _deriveAdvisories({
    double? tempC,
    double? humidityPct,
    double? precipMm,
    double? windKmh,
  }) {
    final notes = <WeatherAdvisoryNote>[];
    if (humidityPct != null && humidityPct >= 80.0) {
      notes.add(
        WeatherAdvisoryNote(
          code: AdvisoryCode.highHumidityScouting,
          isWarning: true,
          metricValue: humidityPct,
        ),
      );
    }
    if (precipMm != null && precipMm > 0.2) {
      notes.add(
        WeatherAdvisoryNote(
          code: AdvisoryCode.rainfallSprayDelay,
          isWarning: true,
          metricValue: precipMm,
        ),
      );
    }
    if (windKmh != null && windKmh >= 15.0) {
      notes.add(
        WeatherAdvisoryNote(
          code: AdvisoryCode.highWindCaution,
          isWarning: true,
          metricValue: windKmh,
        ),
      );
    }
    if (tempC != null && tempC >= 36.0) {
      notes.add(
        WeatherAdvisoryNote(
          code: AdvisoryCode.heatIrrigationStress,
          isWarning: true,
          metricValue: tempC,
        ),
      );
    }
    if (notes.isEmpty) {
      notes.add(
        const WeatherAdvisoryNote(
          code: AdvisoryCode.moderateConditions,
          isWarning: false,
        ),
      );
    }
    return notes;
  }
}
