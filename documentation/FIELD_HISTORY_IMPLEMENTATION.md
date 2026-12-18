# Field-Wise Screening History, Timeline & Comparison Report (Requirement 10)

**Project**: AgriVision AI (`agrivision-ai`)  
**Scope**: Complete offline Field-Wise History workflow, persistence schema, safe migration, timeline filtering, and side-by-side comparison  
**Status**: **IMPLEMENTED & VERIFIED** (`mobile_app/test/field_history_test.dart`)

---

## 1. Architecture & Data Model

### 1.1 Domain Models (`mobile_app/lib/features/records/domain/field_record_models.dart`)
- **`FieldProfile`**:
  - `fieldId`: Unique plot identifier
  - `fieldName`: User-defined field/plot name (e.g., `North Paddy`, `General Farm Plot`)
  - `primaryCrop`: Default `CropType` associated with the plot
  - `createdAt`, `notes`
- **`FieldScreeningRecord`**:
  - `recordId`, `fieldId`, `fieldName`
  - `crop`, `imageRefPath` (optional local file path when available; renders safe placeholder when omitted or unreadable)
  - `predictedLabel`, `confidence` (raw softmax), `calibratedConfidence` (when temperature-scaled)
  - `isUncertain` (`!result.isReliable`), `severityStatus` (`SeverityEstimateStatus.pendingValidation`)
  - `createdAt`, `notes`, `modelVersion` (`v2_domain_generalized_3.0.0`)

### 1.2 Offline Persistence & Legacy Migration (`field_history_repository.dart`)
- **`LocalFieldHistoryRepository`**:
  - Persists fields under `SharedPreferences` key `agrivision_fields_v1` and field-scoped screenings under `agrivision_field_records_v1` (protected from online `ControlledCacheStore` expiry/eviction).
  - Performs an idempotent one-time migration (`agrivision_field_migration_v1_done`) importing any historical `agrivision_screening_history_v1` entries cleanly into the default plot (`fld_general_default`) without altering or duplicating legacy records.
  - Supports isolated queries by `fieldId`, `crop`, `dateFilter` (`all`, `last7Days`, `last30Days`), and `statusFilter` (`all`, `supportedOnly`, `uncertainOnly`).

---

## 2. User Journey Integration (Phase 3 Workflow)

1. **Field Selection / Creation (`DiagnosisScreen`)**:
   - Users select an existing plot from the **Select or Create Field** card or create a new plot (`fieldName`, `primaryCrop`, optional `notes`) before capturing/analyzing leaves.
2. **Save to Field History**:
   - Immediately after on-device screening, Grad-CAM inspection, and severity review, farmers can attach optional notes and tap **"Save to Field History"** to store the complete record under that specific plot.
3. **Timeline, Filtering & Safe Comparison (`MyRecordsScreen`)**:
   - Filter records independently by **Field**, **Crop**, **Date**, and **Screening Status** (`Supported Match` vs `Uncertain Fallback`).
   - Tap any record to inspect full details (`recordId`, thumbnail preview, raw & calibrated scores, uncertainty status, pending severity status, model version, notes).
   - Select any 2 records via checkboxes for **Side-by-Side Record Comparison**, paired with the mandatory scientific disclaimer that comparing two separate leaf photographs cannot confirm disease progression across an entire plot.
   - Destructive deletion always requires explicit user confirmation.

---

## 3. Automated Test Verification

Verified cleanly in `mobile_app/test/field_history_test.dart` (at `320px` small screen and across English, Tamil, Hindi, Telugu):
- Idempotent migration of legacy v1–v3 screenings into `fld_general_default`.
- Strict isolation across independent plots (`North Paddy` vs `South Tomato`).
- Filter accuracy for `fieldId`, `crop`, `statusFilter`, `dateFilter`, and `deleteRecord`.
- Timeline + 2-record side-by-side comparison card + disclaimer + zero overflow exceptions at `320x640` across all 4 languages.
