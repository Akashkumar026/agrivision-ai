import 'dart:convert';

enum CacheCategory {
  cropGuidance(id: 'crop_guidance', defaultTtl: Duration(days: 7)),
  diseaseKnowledge(id: 'disease_knowledge', defaultTtl: Duration(days: 7)),
  marketPrice(id: 'market_price', defaultTtl: Duration(minutes: 30)),
  weatherAdvisory(id: 'weather_advisory', defaultTtl: Duration(hours: 2)),
  chemicalLabel(id: 'chemical_label', defaultTtl: Duration(days: 30));

  const CacheCategory({required this.id, required this.defaultTtl});

  final String id;
  final Duration defaultTtl;

  static CacheCategory? tryParse(String? raw) {
    for (final cat in CacheCategory.values) {
      if (cat.id == raw) return cat;
    }
    return null;
  }
}

enum CacheValidationStatus {
  verified('verified'),
  verifiedLabel('verified_label'),
  pendingExpertVerification('pending_expert_verification'),
  unverified('unverified');

  const CacheValidationStatus(this.wireValue);
  final String wireValue;

  bool get isTrusted =>
      this == CacheValidationStatus.verified ||
      this == CacheValidationStatus.verifiedLabel;

  static CacheValidationStatus fromWire(String? raw) {
    for (final val in CacheValidationStatus.values) {
      if (val.wireValue == raw) return val;
    }
    return CacheValidationStatus.unverified;
  }
}

/// Validated metadata envelope required for every online cached artifact.
class CacheEntry {
  const CacheEntry({
    required this.contentId,
    required this.category,
    required this.source,
    required this.sourceUrl,
    required this.retrievedAt,
    this.sourceUpdatedAt,
    required this.ttlSeconds,
    required this.version,
    required this.validationStatus,
    required this.payload,
    required this.payloadBytes,
    required this.lastAccessedAt,
  });

  final String contentId;
  final CacheCategory category;
  final String source;
  final String sourceUrl;
  final DateTime retrievedAt;
  final String? sourceUpdatedAt;
  final int ttlSeconds;
  final String version;
  final CacheValidationStatus validationStatus;
  final Map<String, dynamic> payload;
  final int payloadBytes;
  final DateTime lastAccessedAt;

  bool isExpiredAt(DateTime now) {
    if (ttlSeconds <= 0) return true;
    return now.isAfter(retrievedAt.add(Duration(seconds: ttlSeconds)));
  }

  CacheEntry copyWithAccess(DateTime accessTime) {
    return CacheEntry(
      contentId: contentId,
      category: category,
      source: source,
      sourceUrl: sourceUrl,
      retrievedAt: retrievedAt,
      sourceUpdatedAt: sourceUpdatedAt,
      ttlSeconds: ttlSeconds,
      version: version,
      validationStatus: validationStatus,
      payload: payload,
      payloadBytes: payloadBytes,
      lastAccessedAt: accessTime,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'content_id': contentId,
      'category': category.id,
      'source': source,
      'source_url': sourceUrl,
      'retrieved_at': retrievedAt.toIso8601String(),
      'source_updated_at': sourceUpdatedAt,
      'ttl_seconds': ttlSeconds,
      'version': version,
      'validation_status': validationStatus.wireValue,
      'payload_bytes': payloadBytes,
      'last_accessed_at': lastAccessedAt.toIso8601String(),
      'payload': payload,
    };
  }

  static CacheEntry? tryFromRawJson(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final contentId = decoded['content_id'] as String?;
      final category = CacheCategory.tryParse(decoded['category'] as String?);
      final source = decoded['source'] as String?;
      final sourceUrl = decoded['source_url'] as String?;
      final retrievedRaw = decoded['retrieved_at'] as String?;
      final ttl = (decoded['ttl_seconds'] as num?)?.toInt();
      final version = decoded['version'] as String?;
      final status =
          CacheValidationStatus.fromWire(decoded['validation_status'] as String?);
      final payload = decoded['payload'];
      final accessRaw = decoded['last_accessed_at'] as String?;
      if (contentId == null ||
          contentId.isEmpty ||
          category == null ||
          source == null ||
          source.isEmpty ||
          sourceUrl == null ||
          retrievedRaw == null ||
          ttl == null ||
          version == null ||
          payload is! Map<String, dynamic>) {
        return null;
      }
      final retrievedAt = DateTime.parse(retrievedRaw);
      final accessedAt =
          accessRaw != null ? DateTime.parse(accessRaw) : retrievedAt;
      final byteLen =
          (decoded['payload_bytes'] as num?)?.toInt() ?? utf8.encode(raw).length;

      return CacheEntry(
        contentId: contentId,
        category: category,
        source: source,
        sourceUrl: sourceUrl,
        retrievedAt: retrievedAt,
        sourceUpdatedAt: decoded['source_updated_at'] as String?,
        ttlSeconds: ttl,
        version: version,
        validationStatus: status,
        payload: payload,
        payloadBytes: byteLen,
        lastAccessedAt: accessedAt,
      );
    } catch (_) {
      return null;
    }
  }
}

class CacheLookupResult {
  const CacheLookupResult({
    this.entry,
    required this.isFresh,
    this.corruptedCleared = false,
  });

  final CacheEntry? entry;
  final bool isFresh;
  final bool corruptedCleared;
}
