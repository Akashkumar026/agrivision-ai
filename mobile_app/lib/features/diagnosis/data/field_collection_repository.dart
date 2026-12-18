import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/crop_type.dart';

/// Offline collection log matching `documentation/field_photo_collection_register.csv`.
/// Never fabricates synthetic samples; starts at 0 / 30 required team photos.
class FieldPhotoEntry {
  const FieldPhotoEntry({
    required this.imageId,
    required this.crop,
    required this.suspectedCondition,
    required this.captureDate,
    required this.collectionMethod,
    required this.locationDistrictState,
    required this.lightingCondition,
    required this.distanceFraming,
    this.verificationStatus = 'pending_expert_review',
    this.datasetSplit = 'field_validation',
    this.consentStatus = 'team_captured_consented',
    this.notes = '',
  });

  final String imageId;
  final CropType crop;
  final String suspectedCondition;
  final DateTime captureDate;
  final String collectionMethod;
  final String locationDistrictState;
  final String lightingCondition;
  final String distanceFraming;
  final String verificationStatus;
  final String datasetSplit;
  final String consentStatus;
  final String notes;

  Map<String, dynamic> toJson() => {
        'image_id': imageId,
        'crop': crop.id,
        'suspected_condition': suspectedCondition,
        'capture_date': captureDate.toIso8601String(),
        'collection_method': collectionMethod,
        'location_district_state': locationDistrictState,
        'lighting_condition': lightingCondition,
        'distance_framing': distanceFraming,
        'verification_status': verificationStatus,
        'dataset_split': datasetSplit,
        'consent_status': consentStatus,
        'notes': notes,
      };

  factory FieldPhotoEntry.fromJson(Map<String, dynamic> json) {
    final cropId = (json['crop'] as String? ?? 'rice').toLowerCase();
    final crop = CropType.values.firstWhere(
      (c) => c.id == cropId,
      orElse: () => CropType.rice,
    );
    return FieldPhotoEntry(
      imageId: json['image_id'] as String? ?? 'fld_unknown',
      crop: crop,
      suspectedCondition: json['suspected_condition'] as String? ?? '',
      captureDate: DateTime.tryParse(json['capture_date'] as String? ?? '') ??
          DateTime(2026, 1, 1),
      collectionMethod: json['collection_method'] as String? ?? 'phone_camera',
      locationDistrictState: json['location_district_state'] as String? ?? '',
      lightingCondition: json['lighting_condition'] as String? ?? 'daylight',
      distanceFraming: json['distance_framing'] as String? ?? 'close_up',
      verificationStatus:
          json['verification_status'] as String? ?? 'pending_expert_review',
      datasetSplit: json['dataset_split'] as String? ?? 'field_validation',
      consentStatus:
          json['consent_status'] as String? ?? 'team_captured_consented',
      notes: json['notes'] as String? ?? '',
    );
  }

  static String _csvCell(String raw) {
    final escaped = raw.replaceAll('"', '""');
    return '"$escaped"';
  }

  String toCsvRow() {
    final dateStr =
        '${captureDate.year}-${captureDate.month.toString().padLeft(2, '0')}-${captureDate.day.toString().padLeft(2, '0')}';
    return [
      _csvCell(imageId),
      _csvCell(crop.id),
      _csvCell(suspectedCondition),
      _csvCell(dateStr),
      _csvCell(collectionMethod),
      _csvCell(locationDistrictState),
      _csvCell(lightingCondition),
      _csvCell(distanceFraming),
      _csvCell(verificationStatus),
      _csvCell(datasetSplit),
      _csvCell(consentStatus),
      _csvCell(notes),
    ].join(',');
  }
}

abstract class FieldCollectionRepository {
  static const int requiredTargetCount = 30;
  Future<List<FieldPhotoEntry>> loadAll();
  Future<void> addEntry(FieldPhotoEntry entry);
  Future<void> deleteById(String imageId);
  Future<String> exportCsv();
}

class LocalFieldCollectionRepository implements FieldCollectionRepository {
  static const String storageKey = 'agrivision_field_photo_register_v1';

  @override
  Future<List<FieldPhotoEntry>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      final items = decoded
          .whereType<Map<String, dynamic>>()
          .map(FieldPhotoEntry.fromJson)
          .toList()
        ..sort((a, b) => b.captureDate.compareTo(a.captureDate));
      return items;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> addEntry(FieldPhotoEntry entry) async {
    final current = await loadAll();
    final updated = [entry, ...current.where((e) => e.imageId != entry.imageId)];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      storageKey,
      jsonEncode(updated.map((e) => e.toJson()).toList()),
    );
  }

  @override
  Future<void> deleteById(String imageId) async {
    final current = await loadAll();
    final updated = current.where((e) => e.imageId != imageId).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      storageKey,
      jsonEncode(updated.map((e) => e.toJson()).toList()),
    );
  }

  @override
  Future<String> exportCsv() async {
    const header =
        'image_id,crop,suspected_condition,capture_date,collection_method,'
        'location_district_state,lighting_condition,distance_framing,'
        'verification_status,dataset_split,consent_status,notes';
    final entries = await loadAll();
    if (entries.isEmpty) return header;
    return '$header\n${entries.map((e) => e.toCsvRow()).join('\n')}';
  }
}
