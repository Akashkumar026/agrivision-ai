import 'dart:convert';

import 'package:flutter/services.dart';

import '../../diagnosis/domain/crop_type.dart';
import '../domain/knowledge_models.dart';

abstract class KnowledgeBaseRepository {
  Future<KnowledgeBaseData> load();
}

/// Offline-first repository loading verified agronomic JSON assets from bundle.
class OfflineAssetKnowledgeBaseRepository implements KnowledgeBaseRepository {
  OfflineAssetKnowledgeBaseRepository({AssetBundle? bundle})
      : _bundle = bundle ?? rootBundle;

  static const String cropsAsset = 'assets/knowledge_base/crops/crops.json';
  static const String diseasesAsset =
      'assets/knowledge_base/diseases/diseases.json';
  static const String remediesAsset =
      'assets/knowledge_base/remedies/remedies.json';
  static const String proceduresAsset =
      'assets/knowledge_base/procedures/procedures.json';
  static const String sourcesAsset =
      'assets/knowledge_base/sources/sources.json';
  static const String translationsAsset =
      'assets/knowledge_base/translations/kb_translations.json';

  final AssetBundle _bundle;
  KnowledgeBaseData? _cache;

  @override
  Future<KnowledgeBaseData> load() async {
    if (_cache != null) return _cache!;

    try {
      final cropsJson = await _loadJsonMap(cropsAsset);
      final diseasesJson = await _loadJsonMap(diseasesAsset);
      final remediesJson = await _loadJsonMap(remediesAsset);
      final proceduresJson = await _loadJsonMap(proceduresAsset);
      final sourcesJson = await _loadJsonMap(sourcesAsset);
      final transJson = await _loadJsonMap(translationsAsset);

      final crops = <CropType, CropGuide>{};
      for (final raw in (cropsJson['crops'] as List<dynamic>)) {
        final guide = CropGuide.fromJson(raw as Map<String, dynamic>);
        crops[guide.crop] = guide;
      }

      final diseases = <DiseaseGuide>[];
      final seenDiseaseIds = <String>{};
      for (final raw in (diseasesJson['diseases'] as List<dynamic>)) {
        final d = DiseaseGuide.fromJson(raw as Map<String, dynamic>);
        if (!seenDiseaseIds.add(d.diseaseId)) {
          throw KnowledgeBaseException(
            'Duplicate disease_id in knowledge base: ${d.diseaseId}',
          );
        }
        diseases.add(d);
      }

      final remediesById = <String, RemedyEntry>{};
      for (final raw in (remediesJson['remedies'] as List<dynamic>)) {
        final r = RemedyEntry.fromJson(raw as Map<String, dynamic>);
        remediesById[r.remedyId] = r;
      }

      final procedures = <ProcedureGuide>[];
      for (final raw in (proceduresJson['procedures'] as List<dynamic>)) {
        procedures.add(ProcedureGuide.fromJson(raw as Map<String, dynamic>));
      }

      final sourcesById = <String, AgriculturalSource>{};
      for (final raw in (sourcesJson['sources'] as List<dynamic>)) {
        final s = AgriculturalSource.fromJson(raw as Map<String, dynamic>);
        sourcesById[s.sourceId] = s;
      }

      final cropTranslations = <CropType, Map<String, CropTranslation>>{};
      final rawCropTrans =
          (transJson['crops'] as Map<String, dynamic>?) ?? const {};
      for (final entry in rawCropTrans.entries) {
        final crop = CropType.values.firstWhere(
          (c) => c.id == entry.key,
          orElse: () => throw KnowledgeBaseException(
            'Unknown crop in translations: ${entry.key}',
          ),
        );
        final langMap = <String, CropTranslation>{};
        final rawLangs = entry.value as Map<String, dynamic>;
        for (final langEntry in rawLangs.entries) {
          langMap[langEntry.key] = CropTranslation.fromJson(
            langEntry.value as Map<String, dynamic>,
          );
        }
        cropTranslations[crop] = langMap;
      }

      if (crops.length != CropType.values.length) {
        throw KnowledgeBaseException(
          'Expected ${CropType.values.length} crops in knowledge base, found ${crops.length}.',
        );
      }

      final diseaseTranslations = _parseTranslationSection(
        transJson['diseases'],
        DiseaseTranslation.fromJson,
      );
      final remedyTranslations = _parseTranslationSection(
        transJson['remedies'],
        RemedyTranslation.fromJson,
      );
      final procedureTranslations = _parseTranslationSection(
        transJson['procedures'],
        ProcedureTranslation.fromJson,
      );

      final data = KnowledgeBaseData(
        crops: crops,
        diseases: diseases,
        remediesById: remediesById,
        procedures: procedures,
        sourcesById: sourcesById,
        cropTranslations: cropTranslations,
        diseaseTranslations: diseaseTranslations,
        remedyTranslations: remedyTranslations,
        procedureTranslations: procedureTranslations,
      );
      _cache = data;
      return data;
    } on KnowledgeBaseException {
      rethrow;
    } catch (e) {
      throw KnowledgeBaseException(
        'Failed to load offline knowledge base: $e',
      );
    }
  }

  Map<String, Map<String, T>> _parseTranslationSection<T>(
    dynamic rawSection,
    T Function(Map<String, dynamic>) builder,
  ) {
    final result = <String, Map<String, T>>{};
    final sectionMap = (rawSection as Map<String, dynamic>?) ?? const {};
    for (final entry in sectionMap.entries) {
      final langMap = <String, T>{};
      final rawLangs = entry.value as Map<String, dynamic>;
      for (final langEntry in rawLangs.entries) {
        langMap[langEntry.key] = builder(
          langEntry.value as Map<String, dynamic>,
        );
      }
      result[entry.key] = langMap;
    }
    return result;
  }

  Future<Map<String, dynamic>> _loadJsonMap(String assetPath) async {
    final raw = await _bundle.loadString(assetPath);
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw KnowledgeBaseException('Invalid JSON structure in $assetPath');
    }
    return decoded;
  }
}
