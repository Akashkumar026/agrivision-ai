import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../diagnosis/data/screening_history_repository.dart';
import '../../diagnosis/domain/crop_type.dart';
import '../domain/field_record_models.dart';

enum FieldRecordDateFilter {
  all,
  last7Days,
  last30Days,
}

enum FieldRecordStatusFilter {
  all,
  supportedOnly,
  uncertainOnly,
}

abstract class FieldHistoryRepository {
  Future<List<FieldProfile>> loadFields();
  Future<void> saveField(FieldProfile field);
  Future<List<FieldScreeningRecord>> loadRecords({
    String? fieldId,
    CropType? crop,
    FieldRecordDateFilter dateFilter = FieldRecordDateFilter.all,
    FieldRecordStatusFilter statusFilter = FieldRecordStatusFilter.all,
  });
  Future<void> saveRecord(FieldScreeningRecord record);
  Future<void> deleteRecord(String recordId);
}

/// Offline field-wise screening persistence with safe one-time migration
/// from legacy `agrivision_screening_history_v1` records.
class LocalFieldHistoryRepository implements FieldHistoryRepository {
  static const String fieldsKey = 'agrivision_fields_v1';
  static const String recordsKey = 'agrivision_field_records_v1';
  static const String migrationDoneKey = 'agrivision_field_migration_v1_done';
  static const String defaultLegacyFieldId = 'fld_general_default';

  Future<void> _ensureInitializedAndMigrated(SharedPreferences prefs) async {
    final fields = _readFieldsSync(prefs);
    final migrated = prefs.getBool(migrationDoneKey) ?? false;
    if (migrated && fields.isNotEmpty) return;

    var workingFields = List<FieldProfile>.from(fields);
    FieldProfile defaultField;
    if (workingFields.isEmpty) {
      defaultField = FieldProfile(
        fieldId: defaultLegacyFieldId,
        fieldName: 'General Farm Plot',
        primaryCrop: CropType.tomato,
        createdAt: DateTime(2026, 1, 1),
        notes: 'Default offline plot',
      );
      workingFields = [defaultField];
      await _persistFields(prefs, workingFields);
    } else {
      defaultField = workingFields.firstWhere(
        (f) => f.fieldId == defaultLegacyFieldId,
        orElse: () => workingFields.first,
      );
    }

    if (!migrated) {
      final legacyRaw = prefs.getString(LocalScreeningHistoryRepository.storageKey);
      if (legacyRaw != null && legacyRaw.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(legacyRaw);
          if (decoded is List<dynamic>) {
            final existingRecords = _readRecordsSync(prefs);
            final existingIds = existingRecords.map((e) => e.recordId).toSet();
            final migratedRecords = <FieldScreeningRecord>[];
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                final legacy = ScreeningHistoryRecord.tryFromJson(item);
                if (legacy != null) {
                  final rec = FieldScreeningRecord.fromLegacy(
                    legacy,
                    defaultField: defaultField,
                  );
                  if (!existingIds.contains(rec.recordId)) {
                    migratedRecords.add(rec);
                  }
                }
              }
            }
            if (migratedRecords.isNotEmpty) {
              final combined = [...existingRecords, ...migratedRecords]
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
              await _persistRecords(prefs, combined);
            }
          }
        } catch (_) {
          // Never crash on malformed legacy data.
        }
      }
      await prefs.setBool(migrationDoneKey, true);
    }
  }

  List<FieldProfile> _readFieldsSync(SharedPreferences prefs) {
    final raw = prefs.getString(fieldsKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(FieldProfile.tryFromJson)
          .whereType<FieldProfile>()
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (_) {
      return const [];
    }
  }

  List<FieldScreeningRecord> _readRecordsSync(SharedPreferences prefs) {
    final raw = prefs.getString(recordsKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(FieldScreeningRecord.tryFromJson)
          .whereType<FieldScreeningRecord>()
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (_) {
      return const [];
    }
  }

  Future<void> _persistFields(
    SharedPreferences prefs,
    List<FieldProfile> fields,
  ) async {
    await prefs.setString(
      fieldsKey,
      jsonEncode(fields.map((f) => f.toJson()).toList()),
    );
  }

  Future<void> _persistRecords(
    SharedPreferences prefs,
    List<FieldScreeningRecord> records,
  ) async {
    await prefs.setString(
      recordsKey,
      jsonEncode(records.map((r) => r.toJson()).toList()),
    );
  }

  @override
  Future<List<FieldProfile>> loadFields() async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureInitializedAndMigrated(prefs);
    return _readFieldsSync(prefs);
  }

  @override
  Future<void> saveField(FieldProfile field) async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureInitializedAndMigrated(prefs);
    final existing = _readFieldsSync(prefs);
    final updated = [
      field,
      ...existing.where((f) => f.fieldId != field.fieldId),
    ];
    await _persistFields(prefs, updated);
  }

  @override
  Future<List<FieldScreeningRecord>> loadRecords({
    String? fieldId,
    CropType? crop,
    FieldRecordDateFilter dateFilter = FieldRecordDateFilter.all,
    FieldRecordStatusFilter statusFilter = FieldRecordStatusFilter.all,
    DateTime? nowOverride,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureInitializedAndMigrated(prefs);
    final all = _readRecordsSync(prefs);
    final now = nowOverride ?? DateTime.now();

    return all.where((r) {
      if (fieldId != null && fieldId.isNotEmpty && r.fieldId != fieldId) {
        return false;
      }
      if (crop != null && r.crop != crop) return false;
      if (statusFilter == FieldRecordStatusFilter.supportedOnly &&
          r.isUncertain) {
        return false;
      }
      if (statusFilter == FieldRecordStatusFilter.uncertainOnly &&
          !r.isUncertain) {
        return false;
      }
      if (dateFilter == FieldRecordDateFilter.last7Days &&
          r.createdAt.isBefore(now.subtract(const Duration(days: 7)))) {
        return false;
      }
      if (dateFilter == FieldRecordDateFilter.last30Days &&
          r.createdAt.isBefore(now.subtract(const Duration(days: 30)))) {
        return false;
      }
      return true;
    }).toList();
  }

  @override
  Future<void> saveRecord(FieldScreeningRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureInitializedAndMigrated(prefs);
    final existing = _readRecordsSync(prefs);
    final updated = [
      record,
      ...existing.where((r) => r.recordId != record.recordId),
    ];
    await _persistRecords(prefs, updated);
  }

  @override
  Future<void> deleteRecord(String recordId) async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureInitializedAndMigrated(prefs);
    final existing = _readRecordsSync(prefs);
    final updated = existing.where((r) => r.recordId != recordId).toList();
    await _persistRecords(prefs, updated);
  }
}
