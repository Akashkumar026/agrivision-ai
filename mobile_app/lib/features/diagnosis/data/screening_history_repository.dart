import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/crop_type.dart';
import '../domain/prediction_result.dart';

class ScreeningHistoryRecord {
  const ScreeningHistoryRecord({
    required this.id,
    required this.createdAt,
    required this.selectedCrop,
    required this.topWithinLabel,
    required this.topSoftmaxScore,
    required this.withinCropMargin,
    required this.isReliable,
    required this.inferenceMs,
  });

  final String id;
  final DateTime createdAt;
  final CropType selectedCrop;
  final String topWithinLabel;
  final double topSoftmaxScore;
  final double withinCropMargin;
  final bool isReliable;
  final int inferenceMs;

  factory ScreeningHistoryRecord.fromDiagnosis(
    DiagnosisResult r, {
    String? id,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    return ScreeningHistoryRecord(
      id: id ?? 'scr_${ts.microsecondsSinceEpoch}',
      createdAt: ts,
      selectedCrop: r.selectedCrop,
      topWithinLabel: r.topWithinCrop.rawLabel,
      topSoftmaxScore: r.topWithinCrop.softmaxScore,
      withinCropMargin: r.withinCropMargin,
      isReliable: r.isReliable,
      inferenceMs: r.inferenceMs,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'created_at': createdAt.toIso8601String(),
      'selected_crop': selectedCrop.id,
      'top_within_label': topWithinLabel,
      'top_softmax_score': topSoftmaxScore,
      'within_crop_margin': withinCropMargin,
      'is_reliable': isReliable,
      'inference_ms': inferenceMs,
    };
  }

  static ScreeningHistoryRecord? tryFromJson(Map<String, dynamic> json) {
    try {
      final id = json['id'] as String?;
      final createdStr = json['created_at'] as String?;
      final cropId = json['selected_crop'] as String?;
      final topLabel = json['top_within_label'] as String?;
      final score = (json['top_softmax_score'] as num?)?.toDouble();
      final margin = (json['within_crop_margin'] as num?)?.toDouble();
      final reliable = json['is_reliable'] as bool?;
      final ms = (json['inference_ms'] as num?)?.toInt();
      if (id == null ||
          id.isEmpty ||
          createdStr == null ||
          cropId == null ||
          topLabel == null ||
          score == null ||
          margin == null ||
          reliable == null ||
          ms == null) {
        return null;
      }
      final crop = CropType.values.firstWhere((c) => c.id == cropId);
      return ScreeningHistoryRecord(
        id: id,
        createdAt: DateTime.parse(createdStr),
        selectedCrop: crop,
        topWithinLabel: topLabel,
        topSoftmaxScore: score,
        withinCropMargin: margin,
        isReliable: reliable,
        inferenceMs: ms,
      );
    } catch (_) {
      return null;
    }
  }
}

abstract class ScreeningHistoryRepository {
  Future<List<ScreeningHistoryRecord>> loadAll();
  Future<void> save(ScreeningHistoryRecord record);
  Future<void> deleteById(String id);
}

/// Offline local screening history store (educational record only; no remedies).
class LocalScreeningHistoryRepository implements ScreeningHistoryRepository {
  static const String storageKey = 'agrivision_screening_history_v1';
  static const int maxRecords = 25;

  @override
  Future<List<ScreeningHistoryRecord>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return const [];
      final records = <ScreeningHistoryRecord>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final parsed = ScreeningHistoryRecord.tryFromJson(item);
          if (parsed != null) records.add(parsed);
        }
      }
      records.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return records;
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<void> save(ScreeningHistoryRecord record) async {
    final existing = await loadAll();
    final updated = [
      record,
      ...existing.where((r) => r.id != record.id),
    ].take(maxRecords).toList();
    await _persist(updated);
  }

  @override
  Future<void> deleteById(String id) async {
    final existing = await loadAll();
    final updated = existing.where((r) => r.id != id).toList();
    await _persist(updated);
  }

  Future<void> _persist(List<ScreeningHistoryRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      storageKey,
      jsonEncode(records.map((r) => r.toJson()).toList()),
    );
  }
}
