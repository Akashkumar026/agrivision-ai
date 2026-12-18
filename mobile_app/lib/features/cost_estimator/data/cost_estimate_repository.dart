import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/cost_models.dart';

abstract class CostEstimateRepository {
  Future<List<CostEstimateRecord>> loadAll();
  Future<void> save(CostEstimateRecord record);
  Future<void> deleteById(String id);
}

/// Offline local persistence backed by SharedPreferences JSON storage.
class LocalCostEstimateRepository implements CostEstimateRepository {
  static const String storageKey = 'agrivision_saved_cost_estimates_v1';

  @override
  Future<List<CostEstimateRecord>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.trim().isEmpty) return const [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return const [];
      final records = <CostEstimateRecord>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final parsed = CostEstimateRecord.tryFromJson(item);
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
  Future<void> save(CostEstimateRecord record) async {
    final existing = await loadAll();
    final updated = [
      record,
      ...existing.where((r) => r.id != record.id),
    ];
    await _persist(updated);
  }

  @override
  Future<void> deleteById(String id) async {
    final existing = await loadAll();
    final updated = existing.where((r) => r.id != id).toList();
    await _persist(updated);
  }

  Future<void> _persist(List<CostEstimateRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(records.map((r) => r.toJson()).toList());
    await prefs.setString(storageKey, encoded);
  }
}
