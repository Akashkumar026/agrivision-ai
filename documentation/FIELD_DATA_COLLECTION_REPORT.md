# Self-Taken Field Photo Data Collection Report (Requirement 5)

**Project**: AgriVision AI (`agrivision-ai`)  
**Requirement**: Minimum 30+ genuine self-taken photographs captured by the project team under real agricultural field conditions  
**Current Status**: **IN PROGRESS / PENDING FIELD CAPTURE — `0 / 30` Photos Collected (`30` remaining)**

---

## 1. Strict Honesty Statement

Zero genuine self-taken team field photographs currently exist in the repository (`0 / 30`). Consistent with strict scientific and engineering ethics:
- No synthetic images were generated to pad the count.
- No public web/dataset images (such as `PlantVillage` or `DigiGreen`) were relabeled or misattributed as self-taken photographs.
- Completion of Requirement 5 (`>= 30` verified field photos) is **honestly reported as `0 / 30` (`30` remaining)** until real team captures are logged and archived.

---

## 2. Implemented Workflow & Collection Infrastructure

To make field data acquisition structured, reproducible, and ready for immediate team use without violating privacy or split hygiene, both **repository documentation governance** and an **in-app offline logging workflow** have been built:

### 2.1 Canonical Collection Register
- File: [`documentation/field_photo_collection_register.csv`](field_photo_collection_register.csv)
- Current row count: **0 data rows** (12-column schema header initialized).
- Required schema columns:
  1. `image_id` (unique non-overlapping ID, e.g., `team_rice_001`)
  2. `crop` (`rice`, `tomato`, `groundnut`, `chilli`, `radish`)
  3. `suspected_condition` (observed disease/pest or `healthy`)
  4. `capture_date` (ISO `YYYY-MM-DD`)
  5. `collection_method` (`phone_camera_close_up`, `phone_camera_mid_range`, etc.)
  6. `location_district_state` (privacy-safe district/state level only; no GPS coordinates or farmer PII)
  7. `lighting_condition` (`direct_sunlight`, `overcast`, `partial_shade`, etc.)
  8. `distance_framing` (`close_up_leaf`, `mid_canopy`, `angled`)
  9. `verification_status` (`pending_expert_review` -> `agronomist_verified`)
  10. `dataset_split` (`field_validation` — isolated from training until protocol sign-off)
  11. `consent_status` (`team_captured_consented` / `farmer_plot_permission_obtained`)
  12. `notes`

### 2.2 In-App Offline Collection Logger
- Data layer: `mobile_app/lib/features/diagnosis/data/field_collection_repository.dart` (`FieldPhotoEntry`, `LocalFieldCollectionRepository`).
- Capabilities:
  - Tracks live verified count against `requiredTargetCount = 30` (`0 / 30`, `30 remaining` shown clearly).
  - Records metadata offline via `SharedPreferences` (`agrivision_field_photo_register_v1`) with CSV-safe escaping.
  - Generates clean CSV text matching `documentation/field_photo_collection_register.csv` for one-tap clipboard export and inclusion in Git documentation.

---

## 3. Team Capture Protocol & Target Distribution (`30` Remaining)

To address the exact domain gaps identified in `FIELD_EVALUATION_REPORT.md`, the 30+ real field photographs should satisfy:

| Supported Crop | Minimum Target Photos | Required Mix | Required Variation |
|---|---|---|---|
| **Rice** | 6+ photos | Leaf Blast, Brown Spot, Healthy | Morning/noon sun, flooded paddy background |
| **Tomato** | 6+ photos | Early/Late Blight, Bacterial/Septoria Spot, Healthy | Stake/soil background, front & underside leaf |
| **Groundnut** | 6+ photos | Early/Late Leaf Spot, Rust, Healthy | Red/black soil background, mid-distance & close-up |
| **Chilli** | 6+ photos | Cercospora Spot, Powdery Mildew, Mites/Thrips, Healthy | Canopy shadows, stem/fruit adjacent leaves |
| **Radish** | 6+ photos | Black Leaf Spot, Downy Mildew, Mosaic, Healthy | Dense row soil background, overcast vs bright sun |

### Collection Guardrails
1. **No Duplicate Burst Captures**: Only one sharp representative angle per single leaf lesion cluster, or visually distinct leaf/plant distances.
2. **Privacy Compliance**: Strip EXIF GPS tags or store only district/state level in `location_district_state`; record grower permission in `consent_status`.
3. **Agronomist Review**: All labels remain `pending_expert_review` until reviewed by an agricultural specialist/KVK officer.
4. **Split Isolation**: Collected images go strictly to external evaluation first (`field_validation`), never mixed silently into training splits.
