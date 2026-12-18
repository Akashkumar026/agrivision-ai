import '../../../core/cache/cache_models.dart';
import '../../../core/cache/controlled_cache_store.dart';
import '../../../core/network/connectivity_monitor.dart';
import '../../../core/network/network_client.dart';
import '../../../core/sync/sync_coordinator.dart';
import '../../diagnosis/domain/crop_type.dart';
import '../domain/knowledge_models.dart';
import 'knowledge_base_repository.dart';

class KbSyncStatus {
  const KbSyncStatus({
    required this.data,
    required this.updatedFromNetwork,
    required this.queuedForReconnect,
    this.errorMessage,
  });

  final KnowledgeBaseData data;
  final bool updatedFromNetwork;
  final bool queuedForReconnect;
  final String? errorMessage;
}

/// Hybrid online/offline knowledge repository.
///
/// Always loads bundled assets offline immediately, overlays verified cache if
/// valid, and syncs reviewed updates when backendBaseUrl and connectivity exist.
class HybridKnowledgeBaseRepository implements KnowledgeBaseRepository {
  HybridKnowledgeBaseRepository({
    KnowledgeBaseRepository? bundledRepository,
    ControlledCacheStore? cacheStore,
    ConnectivityMonitor? connectivityMonitor,
    SyncCoordinator? syncCoordinator,
    HttpTransport? transport,
    this.backendBaseUrl = '',
    DateTime Function()? clock,
  })  : _bundled = bundledRepository ?? OfflineAssetKnowledgeBaseRepository(),
        _cache = cacheStore ?? ControlledCacheStore(),
        _connectivity = connectivityMonitor,
        _sync = syncCoordinator,
        _transport = transport ?? DartIoHttpTransport(),
        _clock = clock ?? DateTime.now;

  static const String cacheContentId = 'kb:bundle:v3';
  static const String syncTaskId = 'kb_knowledge_refresh';

  final KnowledgeBaseRepository _bundled;
  final ControlledCacheStore _cache;
  final ConnectivityMonitor? _connectivity;
  final SyncCoordinator? _sync;
  final HttpTransport _transport;
  final String backendBaseUrl;
  final DateTime Function() _clock;

  @override
  Future<KnowledgeBaseData> load() async {
    final baseline = await _bundled.load();
    final cached = await _cache.readEntry(cacheContentId);
    if (cached.entry != null && cached.entry!.validationStatus.isTrusted) {
      final overlaid = _parsePayloadOverBaseline(
        cached.entry!.payload,
        baseline,
        provenance: KbProvenance(
          mode: KbSourceMode.cachedSync,
          source: cached.entry!.source,
          sourceUrl: cached.entry!.sourceUrl,
          contentVersion: cached.entry!.version,
          sourceUpdatedAt:
              cached.entry!.sourceUpdatedAt ?? baseline.provenance.sourceUpdatedAt,
          retrievedAt: cached.entry!.retrievedAt,
        ),
      );
      if (overlaid != null) return overlaid;
    }
    return baseline;
  }

  Future<KbSyncStatus> refresh({bool forceRefresh = false}) async {
    final baseline = await _bundled.load();

    // Check fresh cache unless forced.
    if (!forceRefresh) {
      final cached = await _cache.readEntry(cacheContentId);
      if (cached.entry != null &&
          cached.isFresh &&
          cached.entry!.validationStatus.isTrusted) {
        final data = _parsePayloadOverBaseline(
              cached.entry!.payload,
              baseline,
              provenance: KbProvenance(
                mode: KbSourceMode.cachedSync,
                source: cached.entry!.source,
                sourceUrl: cached.entry!.sourceUrl,
                contentVersion: cached.entry!.version,
                sourceUpdatedAt: cached.entry!.sourceUpdatedAt ??
                    baseline.provenance.sourceUpdatedAt,
                retrievedAt: cached.entry!.retrievedAt,
              ),
            ) ??
            baseline;
        return KbSyncStatus(
          data: data,
          updatedFromNetwork: false,
          queuedForReconnect: false,
        );
      }
    }

    final isOnline = _connectivity?.isOnline ?? false;
    if (!isOnline) {
      if (_sync != null && backendBaseUrl.isNotEmpty) {
        await _sync.enqueueOfflineSync(syncTaskId);
      }
      final current = await load();
      return KbSyncStatus(
        data: current,
        updatedFromNetwork: false,
        queuedForReconnect: backendBaseUrl.isNotEmpty,
      );
    }

    if (backendBaseUrl.trim().isEmpty) {
      final current = await load();
      return KbSyncStatus(
        data: current,
        updatedFromNetwork: false,
        queuedForReconnect: false,
      );
    }

    final uri = Uri.parse('${backendBaseUrl.trimRight()}/api/v1/knowledge/sync');
    try {
      Future<HttpJsonResponse> call(CancelToken token) => _transport.getJson(
            uri,
            timeout: const Duration(seconds: 10),
            cancelToken: token,
          );
      final resp = _sync != null
          ? await _sync.runDeduplicated('kb_sync', call)
          : await call(CancelToken());

      final body = resp.jsonBody;
      final valStatus = CacheValidationStatus.fromWire(
        body['validation_status'] as String?,
      );
      if (!valStatus.isTrusted) {
        final current = await load();
        return KbSyncStatus(
          data: current,
          updatedFromNetwork: false,
          queuedForReconnect: false,
          errorMessage: 'Rejected unverified online knowledge payload.',
        );
      }

      final now = _clock();
      final source = (body['source'] as String?) ?? baseline.provenance.source;
      final sourceUrl =
          (body['source_url'] as String?) ?? baseline.provenance.sourceUrl;
      final version = (body['content_version'] as String?) ?? '3.0.0';
      final sourceUpdatedAt =
          (body['source_updated_at'] as String?) ?? '2026-12-18';

      final parsed = _parsePayloadOverBaseline(
        body,
        baseline,
        provenance: KbProvenance(
          mode: KbSourceMode.onlineSynced,
          source: source,
          sourceUrl: sourceUrl,
          contentVersion: version,
          sourceUpdatedAt: sourceUpdatedAt,
          retrievedAt: now,
        ),
      );
      if (parsed == null) {
        final current = await load();
        return KbSyncStatus(
          data: current,
          updatedFromNetwork: false,
          queuedForReconnect: false,
          errorMessage: 'Online knowledge schema validation failed.',
        );
      }

      await _cache.writeEntry(
        CacheEntry(
          contentId: cacheContentId,
          category: CacheCategory.diseaseKnowledge,
          source: source,
          sourceUrl: sourceUrl,
          retrievedAt: now,
          sourceUpdatedAt: sourceUpdatedAt,
          ttlSeconds: CacheCategory.diseaseKnowledge.defaultTtl.inSeconds,
          version: version,
          validationStatus: valStatus,
          payload: body,
          payloadBytes: resp.rawLength,
          lastAccessedAt: now,
        ),
      );

      return KbSyncStatus(
        data: parsed,
        updatedFromNetwork: true,
        queuedForReconnect: false,
      );
    } catch (e) {
      final current = await load();
      return KbSyncStatus(
        data: current,
        updatedFromNetwork: false,
        queuedForReconnect: false,
        errorMessage: e.toString(),
      );
    }
  }

  KnowledgeBaseData? _parsePayloadOverBaseline(
    Map<String, dynamic> body,
    KnowledgeBaseData baseline, {
    required KbProvenance provenance,
  }) {
    try {
      final rawCrops = body['crops'];
      final rawDiseases = body['diseases'];
      final rawRemedies = body['remedies'];
      if (rawCrops is! List || rawDiseases is! List || rawRemedies is! List) {
        return null;
      }

      final crops = Map<CropType, CropGuide>.from(baseline.crops);
      for (final raw in rawCrops.whereType<Map<String, dynamic>>()) {
        final g = CropGuide.fromJson(raw);
        crops[g.crop] = g;
      }

      final diseases = <DiseaseGuide>[];
      for (final raw in rawDiseases.whereType<Map<String, dynamic>>()) {
        diseases.add(DiseaseGuide.fromJson(raw));
      }
      if (diseases.isEmpty) return null;

      final remediesById = Map<String, RemedyEntry>.from(baseline.remediesById);
      for (final raw in rawRemedies.whereType<Map<String, dynamic>>()) {
        final r = RemedyEntry.fromJson(raw);
        remediesById[r.remedyId] = r;
      }

      final rawProcs = body['procedures'];
      final procedures = rawProcs is List
          ? rawProcs
              .whereType<Map<String, dynamic>>()
              .map(ProcedureGuide.fromJson)
              .toList()
          : baseline.procedures;

      final rawSources = body['sources'];
      final sourcesById = Map<String, AgriculturalSource>.from(baseline.sourcesById);
      if (rawSources is List) {
        for (final raw in rawSources.whereType<Map<String, dynamic>>()) {
          final s = AgriculturalSource.fromJson(raw);
          sourcesById[s.sourceId] = s;
        }
      }

      return KnowledgeBaseData(
        crops: crops,
        diseases: diseases,
        remediesById: remediesById,
        procedures: procedures.isEmpty ? baseline.procedures : procedures,
        sourcesById: sourcesById,
        cropTranslations: baseline.cropTranslations,
        diseaseTranslations: baseline.diseaseTranslations,
        remedyTranslations: baseline.remedyTranslations,
        procedureTranslations: baseline.procedureTranslations,
        provenance: provenance,
      );
    } catch (_) {
      return null;
    }
  }
}
