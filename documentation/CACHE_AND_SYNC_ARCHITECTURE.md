# AgriVision AI — Controlled Cache & Synchronization Architecture (`v3.0.0`)

---

## 1. Six Strictly Separated Storage Tiers

| Tier | Data Content | Persistence Mechanism | Cleaned During Cache Eviction? |
| :--- | :--- | :--- | :---: |
| **1. Bundled Static Baseline** | Offline crops, diseases, remedies, procedures, sources, EN/TA/HI/TE translations | APK read-only `assets/knowledge_base/*.json` | **NO (Immutable)** |
| **2. Downloaded Knowledge Cache** | Verified online KB overlay items, curated institutional updates | `ControlledCacheStore` (`cache_kb_*` namespace) | Yes (on expiry / LRU cap, falling back safely to Tier 1) |
| **3. Market Price Cache** | AGMARKNET commodity mandi rates (`₹/Quintal`) | `ControlledCacheStore` (`cache_market_*` namespace) | Yes (strictly flagged expired past `30 min` TTL) |
| **4. Weather & Advisory Cache** | Open-Meteo temperature, humidity, rain, soil telemetry + crop advisories | `ControlledCacheStore` (`cache_weather_*` namespace) | Yes (strictly flagged expired past `2 hr` TTL) |
| **5. User-Created Records** | Saved Cost Estimates, Screening History records, saved Language (`LocaleRepository`), Sync Queue | Dedicated `SharedPreferences` keys (`agrivision_cost_estimates_v1`, `agrivision_screening_history_v1`, `agrivision_selected_locale_v1`, `agrivision_sync_queue_v1`) | **NEVER** |
| **6. AI Model Assets** | `agrivision_mobilenetv3_small_fp16.tflite`, `class_to_idx.json`, `idx_to_class.json`, `preprocessing_config.json` | APK read-only `assets/models/` | **NEVER (Immutable)** |

---

## 2. Standard Online Cache Envelope Schema

Every cached online entry persisted inside `ControlledCacheStore` MUST wrap its payload in this validated envelope:

```json
{
  "content_id": "market:rice:tamil_nadu:latest",
  "category": "market_price",
  "source": "AGMARKNET / Directorate of Marketing & Inspection",
  "source_url": "https://api.data.gov.in/resource/9ef84268-d588-465a-a308-a864a43d0070",
  "retrieved_at": "2026-12-18T09:15:00.000Z",
  "source_updated_at": "2026-12-18T00:00:00.000Z",
  "ttl_seconds": 1800,
  "version": "1.0.0",
  "validation_status": "verified",
  "payload_bytes": 1420,
  "payload": { }
}
```

### Required Invariants
- Any cached item missing required metadata (`content_id`, `source`, `retrieved_at`, `ttl_seconds`, `validation_status`) or failing JSON decoding is treated as **corrupted**, purged individually, and never surfaced as valid content.
- **Unverified or downgrade-version payloads cannot overwrite verified entries**: if incoming `validation_status` is unverified while existing verified content exists, or incoming `version` / `source_updated_at` is strictly older, the incoming write is rejected.

---

## 3. Configurable Per-Category Freshness & Expiry Policies

| Category (`CacheCategory`) | Default Refresh / TTL Policy | Behaviour When Fresh | Behaviour When Expired & Online | Behaviour When Expired & Offline |
| :--- | :--- | :--- | :--- | :--- |
| **`cropGuidance`** | **7 days** (`604,800 s`) | Return cached overlay (`isFresh = true`) | Re-check in background; update if newer version exists | Serve bundled baseline (Tier 1) or clearly label cached date |
| **`diseaseKnowledge`** | **7 days** (`604,800 s`) | Return cached overlay (`isFresh = true`) | Re-check in background; enforce chemical safety validation | Serve bundled baseline (Tier 1) or clearly label cached date |
| **`marketPrice`** | **30 minutes** (`1,800 s`) | Display price with exact `arrival_date` + `retrieved_at` | Fetch fresh AGMARKNET page | **Do NOT show as live**; either hide/lock behind explicit *"Expired reference from \<date\>"* badge |
| **`weatherAdvisory`** | **2 hours** (`7,200 s`, within 1–3 hr policy) | Display forecast + timestamp + attribution | Refresh from Open-Meteo HTTPS | Clearly display *"Expired weather snapshot — reconnect for current conditions"* (never label old forecast as current) |
| **`chemicalLabel`** | **30 days** (`2,592,000 s`) | Show only if `verification_status == 'verified_label'` AND not expired | Re-check approved label status | **Never treat an expired or unverified label as current authorization**; enforce `"Chemical recommendation requires verification..."` |

---

## 4. Storage Limits, Deduplication & Resilience Rules

1. **Maximum Cache Storage Limit (`maxTotalBytes = 10 * 1024 * 1024` / 10 MB default, configurable in tests)**:
   - On write, `ControlledCacheStore` tracks aggregate encoded byte size of Tier 2–4 entries.
   - Eviction priority: **(1)** all expired `marketPrice` / `weatherAdvisory` entries first, **(2)** least-recently-used (`lastAccessedAt`) Tier 2–4 entries until below 85% high-watermark.
   - Tiers 1, 5, and 6 are outside `ControlledCacheStore` and physically unreachable by eviction.
2. **Duplicate Request Prevention**:
   - `SyncCoordinator` keys active network calls by logical operation key (`"weather:lat,lon"`, `"market:crop"`, `"kb:sync"`) and shares the in-flight `Future` so rapid button taps never spawn parallel HTTP calls.
3. **Timeout & Cancellation**:
   - Each HTTP request uses a cancellable `CancelToken` and configurable timeout (`10s`). Disposing a screen or triggering manual override cancels obsolete work cleanly without `setState()` after `dispose()`.
4. **Corrupted-Cache Recovery**:
   - Corrupt JSON index or corrupt single-entry file is isolated, deleted automatically, and rebuilt cleanly on next valid sync while keeping user records intact.
