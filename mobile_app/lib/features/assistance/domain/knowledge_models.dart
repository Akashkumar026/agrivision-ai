import '../../diagnosis/domain/crop_type.dart';

enum RemedyCategory {
  natural,
  biological,
  chemical;

  static RemedyCategory fromString(String raw) {
    switch (raw.trim().toLowerCase()) {
      case 'natural':
        return RemedyCategory.natural;
      case 'biological':
        return RemedyCategory.biological;
      case 'chemical':
        return RemedyCategory.chemical;
      default:
        throw FormatException('Unsupported remedy category: $raw');
    }
  }
}

class AgriculturalSource {
  const AgriculturalSource({
    required this.sourceId,
    required this.name,
    required this.url,
    required this.publisher,
    required this.scope,
    required this.verificationStatus,
  });

  final String sourceId;
  final String name;
  final String url;
  final String publisher;
  final String scope;
  final String verificationStatus;

  factory AgriculturalSource.fromJson(Map<String, dynamic> json) {
    return AgriculturalSource(
      sourceId: json['source_id'] as String,
      name: json['name'] as String,
      url: json['url'] as String,
      publisher: json['publisher'] as String,
      scope: json['scope'] as String,
      verificationStatus: json['verification_status'] as String,
    );
  }
}

class CropGuide {
  const CropGuide({
    required this.crop,
    required this.name,
    required this.botanicalName,
    required this.overview,
    required this.generalPrevention,
    required this.farmingTips,
    required this.sourceIds,
    required this.verificationStatus,
    required this.lastReviewed,
  });

  final CropType crop;
  final String name;
  final String botanicalName;
  final String overview;
  final List<String> generalPrevention;
  final List<String> farmingTips;
  final List<String> sourceIds;
  final String verificationStatus;
  final String lastReviewed;

  factory CropGuide.fromJson(Map<String, dynamic> json) {
    final id = (json['crop_id'] as String).trim().toLowerCase();
    final crop = CropType.values.firstWhere(
      (c) => c.id == id,
      orElse: () => throw FormatException('Unknown crop_id in knowledge base: $id'),
    );
    return CropGuide(
      crop: crop,
      name: json['name'] as String,
      botanicalName: json['botanical_name'] as String,
      overview: json['overview'] as String,
      generalPrevention:
          (json['general_prevention'] as List<dynamic>).cast<String>(),
      farmingTips: (json['farming_tips'] as List<dynamic>).cast<String>(),
      sourceIds: (json['source_ids'] as List<dynamic>).cast<String>(),
      verificationStatus: json['verification_status'] as String,
      lastReviewed: json['last_reviewed'] as String,
    );
  }
}

class RemedyEntry {
  const RemedyEntry({
    required this.remedyId,
    required this.category,
    required this.title,
    required this.guidance,
    required this.sourceIds,
    required this.verificationStatus,
    this.dose,
    this.ppe,
    this.phi,
    this.rei,
  });

  static const String unverifiedChemicalFallback =
      'Chemical recommendation requires verification from an agricultural expert or approved product label.';

  final String remedyId;
  final RemedyCategory category;
  final String title;
  final String guidance;
  final List<String> sourceIds;
  final String verificationStatus;
  final String? dose;
  final String? ppe;
  final String? phi;
  final String? rei;

  bool get isVerified => verificationStatus == 'verified';

  /// Enforces safety rules: unverified chemical guidance never exposes
  /// unverified product names, doses, or waiting periods.
  String get safeGuidance {
    if (category == RemedyCategory.chemical &&
        verificationStatus != 'verified_label') {
      return unverifiedChemicalFallback;
    }
    return guidance;
  }

  factory RemedyEntry.fromJson(Map<String, dynamic> json) {
    return RemedyEntry(
      remedyId: json['remedy_id'] as String,
      category: RemedyCategory.fromString(json['category'] as String),
      title: json['title'] as String,
      guidance: json['guidance'] as String,
      sourceIds: (json['source_ids'] as List<dynamic>).cast<String>(),
      verificationStatus: json['verification_status'] as String,
      dose: json['dose'] as String?,
      ppe: json['ppe'] as String?,
      phi: json['phi'] as String?,
      rei: json['rei'] as String?,
    );
  }
}

class DiseaseGuide {
  const DiseaseGuide({
    required this.diseaseId,
    required this.crop,
    required this.diseaseName,
    required this.pathogenOrCause,
    required this.symptoms,
    required this.description,
    required this.prevention,
    required this.remedyIds,
    required this.sourceIds,
    required this.verificationStatus,
    required this.lastReviewed,
  });

  final String diseaseId;
  final CropType crop;
  final String diseaseName;
  final String pathogenOrCause;
  final String symptoms;
  final String description;
  final List<String> prevention;
  final List<String> remedyIds;
  final List<String> sourceIds;
  final String verificationStatus;
  final String lastReviewed;

  bool get isVerified => verificationStatus == 'verified';

  factory DiseaseGuide.fromJson(Map<String, dynamic> json) {
    final cropId = (json['crop'] as String).trim().toLowerCase();
    final crop = CropType.values.firstWhere(
      (c) => c.id == cropId,
      orElse: () =>
          throw FormatException('Unknown crop in disease record: $cropId'),
    );
    return DiseaseGuide(
      diseaseId: json['disease_id'] as String,
      crop: crop,
      diseaseName: json['disease_name'] as String,
      pathogenOrCause: json['pathogen_or_cause'] as String,
      symptoms: json['symptoms'] as String,
      description: json['description'] as String,
      prevention: (json['prevention'] as List<dynamic>).cast<String>(),
      remedyIds: (json['remedy_ids'] as List<dynamic>).cast<String>(),
      sourceIds: (json['source_ids'] as List<dynamic>).cast<String>(),
      verificationStatus: json['verification_status'] as String,
      lastReviewed: json['last_reviewed'] as String,
    );
  }
}

class ProcedureGuide {
  const ProcedureGuide({
    required this.procedureId,
    required this.title,
    required this.steps,
    required this.verificationStatus,
  });

  final String procedureId;
  final String title;
  final List<String> steps;
  final String verificationStatus;

  factory ProcedureGuide.fromJson(Map<String, dynamic> json) {
    return ProcedureGuide(
      procedureId: json['procedure_id'] as String,
      title: json['title'] as String,
      steps: (json['steps'] as List<dynamic>).cast<String>(),
      verificationStatus: json['verification_status'] as String,
    );
  }
}

class CropTranslation {
  const CropTranslation({
    required this.name,
    required this.overview,
    required this.tip,
  });

  final String name;
  final String overview;
  final String tip;

  factory CropTranslation.fromJson(Map<String, dynamic> json) {
    return CropTranslation(
      name: json['name'] as String,
      overview: json['overview'] as String,
      tip: json['tip'] as String,
    );
  }
}

class KnowledgeBaseData {
  const KnowledgeBaseData({
    required this.crops,
    required this.diseases,
    required this.remediesById,
    required this.procedures,
    required this.sourcesById,
    required this.cropTranslations,
  });

  final Map<CropType, CropGuide> crops;
  final List<DiseaseGuide> diseases;
  final Map<String, RemedyEntry> remediesById;
  final List<ProcedureGuide> procedures;
  final Map<String, AgriculturalSource> sourcesById;
  final Map<CropType, Map<String, CropTranslation>> cropTranslations;

  CropGuide? getCrop(CropType crop) => crops[crop];

  List<DiseaseGuide> diseasesForCrop(CropType crop) =>
      diseases.where((d) => d.crop == crop).toList();

  DiseaseGuide? diseaseById(String id) {
    for (final d in diseases) {
      if (d.diseaseId == id) return d;
    }
    return null;
  }

  List<RemedyEntry> remediesForDisease(DiseaseGuide disease) {
    return [
      for (final id in disease.remedyIds)
        if (remediesById.containsKey(id)) remediesById[id]!,
    ];
  }

  List<AgriculturalSource> sourcesForIds(List<String> ids) {
    return [
      for (final id in ids)
        if (sourcesById.containsKey(id)) sourcesById[id]!,
    ];
  }

  String localizedOverview(CropType crop, String langCode) {
    if (langCode != 'en') {
      final tr = cropTranslations[crop]?[langCode];
      if (tr != null) return tr.overview;
    }
    return crops[crop]?.overview ?? '';
  }

  String localizedTip(CropType crop, String langCode) {
    if (langCode != 'en') {
      final tr = cropTranslations[crop]?[langCode];
      if (tr != null) return tr.tip;
    }
    final tips = crops[crop]?.farmingTips;
    return (tips != null && tips.isNotEmpty) ? tips.first : '';
  }
}

class KnowledgeBaseException implements Exception {
  KnowledgeBaseException(this.message);
  final String message;

  @override
  String toString() => message;
}
