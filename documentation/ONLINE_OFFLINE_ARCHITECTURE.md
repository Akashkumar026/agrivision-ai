# AgriVision AI — Hybrid Online / Offline & Backend Architecture (`v3.0.0`)

---

## 1. System Topology

```text
+-----------------------------------------------------------------------+
| Android Flutter Client (com.agrivision.agrivision_ai)                 |
|                                                                       |
|  [UI Screens: Home, Screening, Guide, Cost Estimator, My Records]     |
|        │                  │                      │                    |
|        ▼                  ▼                      ▼                    |
|  [On-Device ML]    [Hybrid Repositories]   [User Record Stores]       |
|  LiteRT FP16       ├─ Knowledge (KB+Cache) ├─ ScreeningHistoryRepo    |
|  Isolate Preproc   ├─ Weather & Advisory   ├─ CostEstimateRepo        |
|                    └─ Market Reference     └─ LocaleRepository        |
|                          │                                            |
|                   [SyncCoordinator]                                   |
|             (Queue, Retry/Backoff, In-Flight Dedup)                   |
|                    │               │                                  |
|         [ConnectivityMonitor]  [ControlledCacheStore]                 |
+--------------------│--------------------------------------------------+
                     │ HTTPS JSON (timeouts, cancellation, validation)
        ┌────────────┴────────────────────┐
        ▼                                 ▼
+----------------------------------+  +----------------------------------+
| Open-Meteo HTTPS API             |  | AgriVision Backend API           |
| https://api.open-meteo.com/v1/   |  | backend/app/ (Python FastAPI)    |
| (Keyless CC BY 4.0 Weather)      |  | - /api/v1/health                 |
|                                  |  | - /api/v1/knowledge/sync         |
|                                  |  | - /api/v1/advisories             |
|                                  |  | - /api/v1/market/prices          |
|                                  |  | - /api/v1/weather                |
|                                  |  |   (Reads DATA_GOV_API_KEY env,   |
|                                  |  |    never embedded in Flutter APK)|
+----------------------------------+  +----------------------------------+
```

---

## 2. Online, Offline & Connection Recovery Behaviour

### Online Mode
1. `ConnectivityMonitor` checks Android connectivity (`ConnectivityResult` / lightweight HTTPS reachability check when needed).
2. `SyncCoordinator` checks cache freshness per category:
   - Never fires duplicate concurrent requests for the same key (`_inFlightFutures` map).
   - Uses explicit per-request timeouts (`10s`), cancellable tokens, and exponential backoff (`1s`, `2s`, `4s`, max 3 attempts) on transient network/5xx errors (never retries `4xx` validation/config errors).
   - Validates JSON structure & required fields (`source`, `source_url`, `validation_status`, numeric sanity) before accepting into cache.
   - Records `lastSuccessfulSyncAt` only after at least one valid payload succeeds.
3. Manual **Refresh** button allows immediate re-check (`forceRefresh: true`), respecting backend rate limits and displaying loading, updated, or error status banners.

### Offline Mode
1. Core features operate **with zero network requirement**:
   - On-device Leaf Screening (`LiteRtDiseaseClassifier`)
   - Bundled 5-crop, 20-disease Farmer Assistance (`OfflineAssetKnowledgeBaseRepository`) + any previously cached valid updates
   - Crop Cost Estimator calculations and local storage
   - Saved `My Records` viewing and deletion
   - Persistent `en/ta/hi/te` language switching
2. Non-critical sync operations triggered while offline (such as user-requested catalog check or telemetry-free sync intent) are queued safely in `SyncQueue` (`max 10` deduplicated intents in `SharedPreferences`) and **never hold up UI screens**.

### Connection Recovery
When `ConnectivityMonitor` transitions from **Offline -> Online**:
1. `SyncCoordinator` drains queued sync intents once (`debounced`).
2. Fetches newer manifest / content versions and compares `version` & `source_updated_at`:
   - **Never overwrites** a newer verified record with an older payload.
   - **Never overwrites verified baseline KB entries** with unverified or malformed payloads.
   - **Never modifies or deletes** user-entered `CostEstimateRecord` or `ScreeningHistoryRecord` data.

---

## 3. Single Backend Service Design (`backend/app/`)

A single modular Python **FastAPI** application (`backend/app/main.py` + domain routers/services):
- `core/config.py`: Loads `DATA_GOV_API_KEY`, `AGRIVISION_API_CORS_ORIGINS`, `RATE_LIMIT_PER_MIN`, `HTTP_TIMEOUT_SECONDS` strictly from environment variables (`.env.example` documented; secrets never committed).
- `core/rate_limit.py`: Sliding-window IP rate limiter + bounded in-memory response TTL cache to protect upstream portals.
- `schemas/`: Strict Pydantic models for versioned envelopes (`schema_version = "1.0"`), source metadata, validation status, market records, weather advisories, and pagination.
- `services/knowledge_service.py`: Serves curated, source-attributed KB bundles synced from `knowledge_base/` with SHA/version tagging and strict chemical safety checks (`requires_label_verification` / `verified_label`).
- `services/market_service.py`: Fetches live daily wholesale commodity prices from AGMARKNET (`api.data.gov.in/resource/9ef84268-d588-465a-a308-a864a43d0070`) when `DATA_GOV_API_KEY` is present in environment; validates non-negative prices; cleanly returns HTTP `503` / structured `"provider_unconfigured"` or fallback state when upstream or key is unavailable (**never returns dummy market prices**).
- `services/weather_service.py`: Queries Open-Meteo HTTPS API and computes deterministic crop weather advisories (e.g., high-humidity fungal scouting alert, high-wind spray caution) without inventing forecasts.
- `routers/`: `/api/v1/health`, `/api/v1/knowledge/sync`, `/api/v1/advisories`, `/api/v1/market/prices`, `/api/v1/weather`.

---

## 4. Security & Reliability Controls

- **HTTPS Only**: Production base URLs enforce `https://` (`cleartextTraffic` blocked by default in Android; local dev emulator testing documented separately if opted-in cleanly).
- **Zero Embedded API Keys**: `DATA_GOV_API_KEY` resides exclusively in backend server environment variables—never in Flutter Dart code or APK assets.
- **Malformation Resilience**: Corrupt JSON or missing schema fields reject payloads at validation boundary and preserve last good cache or bundled baseline.
- **Privacy**: Zero PII required; weather coordinates use coarse selected district/region centroids rather than forced GPS tracking.
