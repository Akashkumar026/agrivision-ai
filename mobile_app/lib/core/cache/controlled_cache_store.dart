import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'cache_models.dart';

/// Isolated, bounded, self-healing online cache store.
///
/// Storage key namespace (`agrivision_cache_v3_*`) is strictly separated from
/// user-created records (`agrivision_cost_estimates_v1`,
/// `agrivision_screening_history_v1`, `agrivision_selected_locale_v1`,
/// `agrivision_sync_queue_v1`) and immutable bundled assets.
class ControlledCacheStore {
  ControlledCacheStore({
    this.maxTotalBytes = 10 * 1024 * 1024,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String entryPrefix = 'agrivision_cache_v3_entry_';
  static const String indexKey = 'agrivision_cache_v3_index';

  final int maxTotalBytes;
  final DateTime Function() _clock;

  String _prefKey(String contentId) => '$entryPrefix$contentId';

  Future<List<String>> _readIndex(SharedPreferences prefs) async {
    final raw = prefs.getString(indexKey);
    if (raw == null || raw.isEmpty) return <String>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) {
        await prefs.remove(indexKey);
        return <String>[];
      }
      return decoded.whereType<String>().toList();
    } catch (_) {
      await prefs.remove(indexKey);
      return <String>[];
    }
  }

  Future<void> _writeIndex(SharedPreferences prefs, List<String> ids) async {
    await prefs.setString(indexKey, jsonEncode(ids.toSet().toList()));
  }

  Future<CacheLookupResult> readEntry(String contentId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefKey(contentId));
    if (raw == null) {
      return const CacheLookupResult(isFresh: false);
    }
    final entry = CacheEntry.tryFromRawJson(raw);
    if (entry == null) {
      await _removeEntry(prefs, contentId);
      return const CacheLookupResult(isFresh: false, corruptedCleared: true);
    }

    final now = _clock();
    final fresh = !entry.isExpiredAt(now);
    final updated = entry.copyWithAccess(now);
    await prefs.setString(_prefKey(contentId), jsonEncode(updated.toJson()));
    return CacheLookupResult(entry: updated, isFresh: fresh);
  }

  /// Stores or updates a validated cache entry. Returns false if rejected
  /// by upgrade safety or size limits.
  Future<bool> writeEntry(CacheEntry incoming) async {
    if (incoming.contentId.isEmpty || incoming.source.isEmpty) {
      return false;
    }

    final prefs = await SharedPreferences.getInstance();
    final existingRaw = prefs.getString(_prefKey(incoming.contentId));
    if (existingRaw != null) {
      final existing = CacheEntry.tryFromRawJson(existingRaw);
      if (existing != null) {
        // Never overwrite verified entries with unverified data.
        if (existing.validationStatus.isTrusted &&
            !incoming.validationStatus.isTrusted) {
          return false;
        }
        // Never overwrite newer verified source data with strictly older data.
        if (existing.validationStatus.isTrusted &&
            existing.sourceUpdatedAt != null &&
            incoming.sourceUpdatedAt != null &&
            incoming.sourceUpdatedAt!.compareTo(existing.sourceUpdatedAt!) < 0) {
          return false;
        }
      }
    }

    final encoded = jsonEncode(incoming.toJson());
    final itemBytes = utf8.encode(encoded).length;
    if (itemBytes > maxTotalBytes) {
      return false;
    }

    final sizedEntry = CacheEntry(
      contentId: incoming.contentId,
      category: incoming.category,
      source: incoming.source,
      sourceUrl: incoming.sourceUrl,
      retrievedAt: incoming.retrievedAt,
      sourceUpdatedAt: incoming.sourceUpdatedAt,
      ttlSeconds: incoming.ttlSeconds,
      version: incoming.version,
      validationStatus: incoming.validationStatus,
      payload: incoming.payload,
      payloadBytes: itemBytes,
      lastAccessedAt: _clock(),
    );

    final serialized = jsonEncode(sizedEntry.toJson());
    await _evictIfNeeded(prefs, itemBytes, excludeId: sizedEntry.contentId);

    final idx = await _readIndex(prefs);
    if (!idx.contains(sizedEntry.contentId)) {
      idx.add(sizedEntry.contentId);
    }
    await prefs.setString(_prefKey(sizedEntry.contentId), serialized);
    await _writeIndex(prefs, idx);
    return true;
  }

  Future<int> purgeExpired() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = await _readIndex(prefs);
    final now = _clock();
    var removed = 0;

    for (final id in List<String>.from(ids)) {
      final raw = prefs.getString(_prefKey(id));
      final entry = raw == null ? null : CacheEntry.tryFromRawJson(raw);
      if (entry == null || entry.isExpiredAt(now)) {
        await _removeEntry(prefs, id);
        removed++;
      }
    }
    return removed;
  }

  /// Clears ONLY online cached items under `agrivision_cache_v3_*`.
  /// User records (`cost_estimates`, `screening_history`, `locale`) are untouched.
  Future<void> clearCacheOnly() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = await _readIndex(prefs);
    for (final id in ids) {
      await prefs.remove(_prefKey(id));
    }
    await prefs.remove(indexKey);
  }

  Future<int> totalCachedBytes() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = await _readIndex(prefs);
    var total = 0;
    for (final id in ids) {
      final raw = prefs.getString(_prefKey(id));
      if (raw == null) continue;
      final entry = CacheEntry.tryFromRawJson(raw);
      if (entry != null) {
        total += entry.payloadBytes;
      }
    }
    return total;
  }

  Future<void> _removeEntry(SharedPreferences prefs, String contentId) async {
    await prefs.remove(_prefKey(contentId));
    final idx = await _readIndex(prefs);
    idx.remove(contentId);
    await _writeIndex(prefs, idx);
  }

  Future<void> _evictIfNeeded(
    SharedPreferences prefs,
    int incomingBytes, {
    required String excludeId,
  }) async {
    final ids = await _readIndex(prefs);
    final now = _clock();
    final entries = <CacheEntry>[];

    for (final id in ids) {
      if (id == excludeId) continue;
      final raw = prefs.getString(_prefKey(id));
      final entry = raw == null ? null : CacheEntry.tryFromRawJson(raw);
      if (entry == null) {
        await _removeEntry(prefs, id);
      } else {
        entries.add(entry);
      }
    }

    var currentBytes =
        entries.fold<int>(0, (sum, e) => sum + e.payloadBytes);
    if (currentBytes + incomingBytes <= maxTotalBytes) return;

    // 1. Evict expired entries first.
    for (final e in List<CacheEntry>.from(entries)) {
      if (currentBytes + incomingBytes <= maxTotalBytes) break;
      if (e.isExpiredAt(now)) {
        await _removeEntry(prefs, e.contentId);
        entries.remove(e);
        currentBytes -= e.payloadBytes;
      }
    }

    // 2. Evict least recently accessed entries until within limit.
    entries.sort((a, b) => a.lastAccessedAt.compareTo(b.lastAccessedAt));
    for (final e in entries) {
      if (currentBytes + incomingBytes <= maxTotalBytes) break;
      await _removeEntry(prefs, e.contentId);
      currentBytes -= e.payloadBytes;
    }
  }
}
