import '../../diagnosis/data/screening_history_repository.dart';
import '../../diagnosis/domain/crop_type.dart';
import '../../diagnosis/domain/prediction_result.dart';
import '../../diagnosis/domain/severity_estimate.dart';

/// User-created agricultural field/plot profile for offline screening history.
class FieldProfile {
  const FieldProfile({
    required this.fieldId,
    required this.fieldName,
    required this.primaryCrop,
    required this.createdAt,
    this.notes = '',
  });

  final String fieldId;
  final String fieldName;
  final CropType primaryCrop;
  final DateTime createdAt;
  final String notes;

  Map<String, dynamic> toJson() => {
        'field_id': fieldId,
        'field_name': fieldName,
        'primary_crop': primaryCrop.id,
        'created_at': createdAt.toIso8601String(),
        'notes': notes,
      };

  static FieldProfile? tryFromJson(Map<String, dynamic> json) {
    try {
      final fieldId = json['field_id'] as String?;
      final fieldName = json['field_name'] as String?;
      final cropId = (json['primary_crop'] as String?)?.toLowerCase();
      final createdStr = json['created_at'] as String?;
      if (fieldId == null ||
          fieldId.isEmpty ||
          fieldName == null ||
          fieldName.isEmpty ||
          cropId == null ||
          createdStr == null) {
        return null;
      }
      final crop = CropType.values.firstWhere((c) => c.id == cropId);
      return FieldProfile(
        fieldId: fieldId,
        fieldName: fieldName,
        primaryCrop: crop,
        createdAt: DateTime.parse(createdStr),
        notes: json['notes'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

/// Complete field-scoped screening record satisfying Requirement 10.
class FieldScreeningRecord {
  const FieldScreeningRecord({
    required this.recordId,
    required this.fieldId,
    required this.fieldName,
    required this.crop,
    required this.predictedLabel,
    required this.confidence,
    this.calibratedConfidence,
    required this.isUncertain,
    this.severityStatus = SeverityEstimateStatus.pendingValidation,
    required this.createdAt,
    this.imageRefPath,
    this.notes = '',
    this.modelVersion = 'v2_domain_generalized_3.0.0',
  });

  final String recordId;
  final String fieldId;
  final String fieldName;
  final CropType crop;
  final String? imageRefPath;
  final String predictedLabel;
  final double confidence;
  final double? calibratedConfidence;
  final bool isUncertain;
  final SeverityEstimateStatus severityStatus;
  final DateTime createdAt;
  final String notes;
  final String modelVersion;

  factory FieldScreeningRecord.fromDiagnosis({
    required FieldProfile field,
    required DiagnosisResult result,
    String? imageRefPath,
    String notes = '',
    String modelVersion = 'v2_domain_generalized_3.0.0',
    String? recordId,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    return FieldScreeningRecord(
      recordId: recordId ?? 'frec_${ts.microsecondsSinceEpoch}',
      fieldId: field.fieldId,
      fieldName: field.fieldName,
      crop: result.selectedCrop,
      imageRefPath: imageRefPath,
      predictedLabel: result.topWithinCrop.rawLabel,
      confidence: result.topWithinCrop.softmaxScore,
      calibratedConfidence: result.calibratedConfidence,
      isUncertain: !result.isReliable,
      severityStatus: result.severityEstimate.status,
      createdAt: ts,
      notes: notes,
      modelVersion: modelVersion,
    );
  }

  factory FieldScreeningRecord.fromLegacy(
    ScreeningHistoryRecord legacy, {
    required FieldProfile defaultField,
  }) {
    return FieldScreeningRecord(
      recordId: 'mig_${legacy.id}',
      fieldId: defaultField.fieldId,
      fieldName: defaultField.fieldName,
      crop: legacy.selectedCrop,
      predictedLabel: legacy.topWithinLabel,
      confidence: legacy.topSoftmaxScore,
      calibratedConfidence: null,
      isUncertain: !legacy.isReliable,
      severityStatus: SeverityEstimateStatus.pendingValidation,
      createdAt: legacy.createdAt,
      notes: 'Migrated from v1-v3 screening history',
      modelVersion: 'v1_legacy_migrated',
    );
  }

  Map<String, dynamic> toJson() => {
        'record_id': recordId,
        'field_id': fieldId,
        'field_name': fieldName,
        'crop': crop.id,
        'image_ref_path': imageRefPath,
        'predicted_label': predictedLabel,
        'confidence': confidence,
        'calibrated_confidence': calibratedConfidence,
        'is_uncertain': isUncertain,
        'severity_status': severityStatus.name,
        'created_at': createdAt.toIso8601String(),
        'notes': notes,
        'model_version': modelVersion,
      };

  static FieldScreeningRecord? tryFromJson(Map<String, dynamic> json) {
    try {
      final recordId = json['record_id'] as String?;
      final fieldId = json['field_id'] as String?;
      final fieldName = json['field_name'] as String?;
      final cropId = (json['crop'] as String?)?.toLowerCase();
      final predictedLabel = json['predicted_label'] as String?;
      final confidence = (json['confidence'] as num?)?.toDouble();
      final isUncertain = json['is_uncertain'] as bool?;
      final createdStr = json['created_at'] as String?;
      if (recordId == null ||
          fieldId == null ||
          fieldName == null ||
          cropId == null ||
          predictedLabel == null ||
          confidence == null ||
          isUncertain == null ||
          createdStr == null) {
        return null;
      }
      final crop = CropType.values.firstWhere((c) => c.id == cropId);
      final sevName = json['severity_status'] as String? ?? 'pendingValidation';
      final severityStatus = SeverityEstimateStatus.values.firstWhere(
        (s) => s.name == sevName,
        orElse: () => SeverityEstimateStatus.pendingValidation,
      );
      return FieldScreeningRecord(
        recordId: recordId,
        fieldId: fieldId,
        fieldName: fieldName,
        crop: crop,
        imageRefPath: json['image_ref_path'] as String?,
        predictedLabel: predictedLabel,
        confidence: confidence,
        calibratedConfidence:
            (json['calibrated_confidence'] as num?)?.toDouble(),
        isUncertain: isUncertain,
        severityStatus: severityStatus,
        createdAt: DateTime.parse(createdStr),
        notes: json['notes'] as String? ?? '',
        modelVersion: json['model_version'] as String? ?? 'v2_domain_generalized_3.0.0',
      );
    } catch (_) {
      return null;
    }
  }
}
