# AgriVision AI — Application Workflow & UX Specification (`v3.0.0`)

**Document Version**: 3.0.0  
**Target UX Theme**: Pure White (`#FFFFFF`), Soft Surface (`#F8FBF8`), Forest Green (`#1B5E20`), Pale Green (`#E8F5E9`), Muted Gold (`#C5A059`), Dark Charcoal text (`#1F2933`).

---

## 1. End-to-End Launch & Navigation Flow

```text
[App Launch (main.dart)]
   ├─► Immediately render Home Dashboard (never block on network!)
   └─► Parallel non-blocking init:
         1. Load LocaleRepository -> restore en/ta/hi/te
         2. Initialize ControlledCacheStore & protected User Record repositories
         3. Load OfflineAssetKnowledgeBaseRepository (+ merge valid online cache overlay if fresh)
         4. Initialize LiteRtDiseaseClassifier (on-device FP16 .tflite status)
         5. Probe ConnectivityMonitor -> if online & due by TTL, run background SyncCoordinator check
```

### Primary Navigation Structure
The bottom `NavigationBar` connects 5 clear destinations anchored by the **Home Dashboard** (`index 0`):
0. **Home (`Dashboard`)** — Central hub:
   - Status strip: **Online / Offline** live indicator, **Last Successful Sync** timestamp (`Never` / `YYYY-MM-DD HH:mm` / `Bundled baseline only`), **On-Device AI Model Status** (`Ready` / `Loading` / `Unavailable`), and **Manual Sync / Refresh** action.
   - Four large accessible Farmer Action Cards:
     1. **Detect Crop Disease** -> navigates cleanly to Screening tab (`index 1`).
     2. **Farmer Assistance** -> navigates cleanly to Farmer Guide tab (`index 2`).
     3. **Crop Cost Estimator** -> navigates cleanly to Cost Estimator tab (`index 3`).
     4. **My Records** -> navigates cleanly to My Records tab (`index 4`) with saved counts badge.
   - **Live / Cached Weather & Crop Advisory Card** (Open-Meteo HTTPS with explicit region selector, observation/forecast timestamp, stale/expired warning if cached past TTL, and deterministic crop-care advisories).
1. **Detect (`Leaf Screening`)**:
   `1. Select Crop (User-Provided)` → `2. Camera / Gallery` → `3. Image Preview` → `4. Local Image Quality Validation (Isolate)` → `5. On-Device LiteRT Inference` → `6. Result + Uncertainty & Field-Accuracy Warning` → `7. Save Record (auto or explicit Save to My Records) / Retake / Open Crop Education / Consult Expert`.
   - Online mode may surface synced crop education links, **never** modifying or replacing on-device inference scores.
2. **Guide (`Farmer Assistance`)**:
   `Select Crop` → `Crop Overview + Weather/Sync Status Badge` → `Select / Expand Disease` → `Description + Cause + Symptoms + Prevention` → `Management Guidance (Natural, Biological, Verified Chemical Safety)` → `Step-by-Step Procedures` → `Sources, Source URL & Last Updated Date` → `Expert Consultation Dialog`.
   - Includes **Refresh Updates** action when online (`KB Sync` status + attribution banner clearly distinguishing **Bundled Offline Baseline** vs **Online Reviewed Update**).
3. **Costs (`Crop Cost Estimator`)**:
   - **User-Entered Cultivation Calculator** (Per-Acre `9` categories / Per-Plant `6` categories in `₹` with validation, save, compare, and confirmation delete).
   - **Collapsible Online Commodity Market Reference Card** (AGMARKNET via backend proxy): displays commodity, APMC market & district/state, reporting date, min/modal/max wholesale price (`₹/Quintal`), source (`AGMARKNET / data.gov.in`), and retrieval/expiry state. Explicitly separated with a notice: *"Reference wholesale selling prices only — never substituted for your cultivation input costs."*
4. **Records (`My Records`)**:
   - Segmented filter / sections: **All / Leaf Screenings / Cost Estimates**.
   - Shows crop name, date, screening status (`Supported Screening` vs `Uncertain Fallback`, experimental disclaimer) or cost total + mode (`Per Acre` / `Per Plant`), detailed expandable record view, and confirmation-protected **Delete** action.
   - Explicitly protected from cache expiration and clear-cache operations.

---

## 2. Back-Navigation & State Safety
- Pressing Android Back on any secondary tab (`1..4`) cleanly returns to **Home Dashboard (`index 0`)** via `PopScope`; pressing Back on Home allows normal exit.
- Duplicate taps during image capture/analysis, cost saving, or manual refresh are guarded by loading locks (`_processingImage`, `_saving`, `_syncing`) with visible progress indicators.
- Switching language in AppBar updates every screen, error message, cached status badge, dialog, and date label immediately and persists across restarts.
