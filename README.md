# AgriVision AI

**Offline-First AI Crop Disease Screening, Verified Farmer Assistance, and Smart Cost Estimation Application**

---

## 1. Project Overview & Key Features

AgriVision AI is an offline-first Android application with hybrid online synchronization built to assist farmers across **Rice, Tomato, Groundnut, Chilli, and Radish** across five unified destinations:

1. **Home Dashboard (`Home`)**:
   - Non-blocking launch displaying live **Online / Offline** status, **last successful sync timestamp**, **on-device AI model readiness**, quick-launch workflow cards, and live/cached **Open-Meteo (`CC BY 4.0`) Weather & Deterministic Crop Advisories**.
2. **Offline Leaf Screening (`Leaf Screening`)**:
   - On-device LiteRT (`flutter_litert`) inference using dual-output quantized Float16 `MobileNetV3-Small` (`v2_domain_generalized_3.0.0`, `24` verified crop/disease classes, `2.98 MB`), paired with **on-device analytical Grad-CAM (`7x7` attention overlay)**, interactive opacity slider & comparison toggle, and post-hoc **Temperature Scaling (`T = 0.7432`)**.
   - Camera & gallery image selection with local image quality checks (Laplacian sharpness, brightness/exposure, foliage visibility) executed in a background Dart `Isolate`.
   - Responsible pending-validation **Severity Estimation Card** (disables fake percentages until segmentation masks are validated), user-provided 5-crop filtering, and a **conservative uncertainty fallback** that avoids unverified diagnoses.
3. **Verified Farmer Assistance (`Farmer Guide`)**:
   - `100%` offline structured knowledge base (`crops`, `diseases`, `remedies`, `procedures`, `sources`, `translations`) backed by **TNAU Agritech Portal**, **ICAR**, **NHB**, and **CIB&RC / DPPQS**, with optional online reviewed updates (`HybridKnowledgeBaseRepository`), source URL/review date attribution, and online-only cache clearing.
   - Strict separation between educational guidance and automated screening; chemical guidance enforces expert / approved product-label verification (`"Chemical recommendation requires verification from an agricultural expert or approved product label."`).
4. **Smart Cost Estimator (`Cost Estimator`)**:
   - Offline **Per-Acre** (`9` categories, multi-acre scaling) and **Per-Plant** (`6` categories) calculators in Indian Rupees (`₹`) with 2 decimal places, estimation comparison, and confirmation-protected deletion.
   - Optional separated **AGMARKNET Wholesale Market Reference Card** (`INR/Quintal`) via backend proxy (`data.gov.in` resource `9ef84268-d588-465a-a308-a864a43d0070`) enforcing a 30-minute TTL without ever replacing user-entered cultivation costs or inventing market rates.
5. **Centralized My Records (`My Records`) & Persistent Multilingual UI**:
   - Unified view of saved offline leaf screenings (with experimental warnings) and saved cost estimates, permanently protected from cache cleanup (`ControlledCacheStore` isolates online caches from user records and AI assets).
   - Runtime switching and persistent offline storage (`SharedPreferences`) across **English (`en`)**, **Tamil (`தமிழ்`)**, **Hindi (`हिन्दी`)**, and **Telugu (`తెలుగు`)**.

### Design Direction
- Bright, minimal Material 3 interface built on **pure white** (`#FFFFFF`), **forest green** (`#1B5E20`), **pale green** (`#E8F5E9`), and **muted gold** (`#C5A059`) accents.

---

## 2. Architecture & Folder Structure

```text
agrivision-ai/
├── mobile_app/                 # Flutter Android app (com.agrivision.agrivision_ai)
│   ├── assets/
│   │   ├── models/             # Quantized FP16 LiteRT model & 24-class metadata
│   │   └── knowledge_base/     # Bundled offline JSON knowledge base
│   ├── lib/
│   │   ├── core/               # Theme, constants, l10n, network, cache & sync coordinator
│   │   └── features/
│   │       ├── home/           # Home Dashboard & weather/sync overview
│   │       ├── diagnosis/      # LiteRT inference, isolate preprocessing, screening UI
│   │       ├── assistance/     # Hybrid KB repository & Farmer Guide UI
│   │       ├── cost_estimator/ # Offline INR cost calculator & separated market card
│   │       ├── weather/        # Open-Meteo HTTPS client & deterministic crop advisories
│   │       ├── market/         # AGMARKNET price reference client (30-min TTL)
│   │       └── records/        # Centralized My Records (screenings + cost estimates)
│   └── test/                   # Unit, cache/sync, online/offline, 320x568 & 412x915 tests
├── backend/                    # Modular Python FastAPI API service (see backend/README.md)
├── ai_engine/                  # Python ML pipeline (.venv & .venv_export gitignored)
│   ├── preprocessing/          # Dataset download, quality check & leakage-free splits
│   ├── training/               # MobileNetV3-Small training & checkpoints
│   ├── evaluation/             # Test split, field set & confidence analysis
│   └── export/                 # PyTorch -> ONNX -> TF SavedModel -> TFLite FP32/FP16
├── knowledge_base/             # Source-of-truth agronomic JSON knowledge base
├── documentation/              # Step 2–7 technical & safety reports
└── release/                    # Local release APK output (published via GitHub Releases)
```

---

## 3. Technology Stack

- **Mobile Client**: Flutter `3.47.7`, Dart `3.13.5`, Material 3, `flutter_litert ^4.5.0`, `image_picker ^1.2.4`, `image ^4.13.1`, `permission_handler ^12.0.3`, `shared_preferences ^2.5.6`, `flutter_localizations`
- **AI / ML Engine**: Python `3.12.10`, PyTorch `2.15.0+cpu`, torchvision `0.29.2+cpu`, ONNX `1.23.2`, `onnx2tf 2.6.9`, TensorFlow `2.22.0`
- **Version Control & Release**: Git & GitHub Releases

---

## 4. Download & Install Android APK (`v6.0.0`)

1. Download **`AgriVision-AI-v6.0.0.apk`** from the GitHub Release page:
   - **GitHub Release**: https://github.com/Akashkumar026/agrivision-ai/releases/tag/v6.0.0
   - **Direct Download**: https://github.com/Akashkumar026/agrivision-ai/releases/download/v6.0.0/AgriVision-AI-v6.0.0.apk
   - **Direct Asset**: `AgriVision-AI-v6.0.0.apk` (`90,709,384` bytes / `86.51 MiB`)
   - **SHA-256**: `37583777C142D94E4A36FC21C39E4C5AF0D0EE805753113645B6F89EEF2BA21D`
2. Note: The release APK is currently signed with debug keys for testing/distribution (release keystore signing is not configured in `build.gradle.kts`).
3. On Android, open the downloaded APK and allow installation from your browser/file manager when prompted, or install via ADB:
   ```powershell
   adb install -r AgriVision-AI-v6.0.0.apk
   ```

---

## 5. Setup & Build Instructions

### Flutter App & Tests
```powershell
cd agrivision-ai/mobile_app
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release
```

### Python Backend API & Tests
```powershell
cd agrivision-ai/backend
.\.venv\Scripts\python.exe -m pytest -v
.\.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000
```

### Python AI Environment
```powershell
cd agrivision-ai/ai_engine
.\.venv\Scripts\python.exe --version
.\.venv\Scripts\python.exe -c "import torch, torchvision, numpy, pandas, PIL, matplotlib, sklearn, cv2; print('All imports OK')"
```

---

## 6. Testing Results Summary (`v6.0.0+6`)

- **`flutter analyze`**: `No issues found!`
- **`flutter test`**: **`50 / 50` passed** (Grad-CAM asset/math/overlay & transparent thermal alignment, gallery permission fallback & lost-data recovery, severity pending & segmentation guards, team field photo register workflow, field-wise history/timeline/comparison & idempotent migration, conditional within-crop screening margins, temperature scaling & healthy vs diseased checks, end-to-end 5-tab workflow, online ↔ offline sync & cache isolation, `320×568` & `412×915` layout checks across EN/TA/HI/TE, full offline KB & chemical safety, cost estimator & AGMARKNET isolation)
- **Backend `pytest`**: **`5 / 5` passed** (health, KB sync + chemical safety gate, `provider_unconfigured` fallback without fake data, negative price validation, Open-Meteo advisories & timeout fallback, rate limiting)
- **Model Parity (v2 Dual-Output TFLite FP16 vs PyTorch on `n = 2,797` test images)**: `99.86%` agreement, `94.32%` test accuracy, `0.9068` macro F1, calibrated ECE `0.00604` (`T = 0.7432`).
- **Physical Android Handset Testing (User-Reported)**: Hardware testing completed — app installation, navigation, offline workflows, camera/gallery access, Farmer Guide, Cost Estimator, and Field History work properly; **real-field classification accuracy and Grad-CAM heat-map accuracy remain weak on live outdoor farm photos**.

---

## 7. Known Model & Content Limitations (Important)

- **Severe Field Domain Gap (`4.08%` v2 / `0.00%` v1 on `DigiGreen`; `0.00%` Global on User Chilli Farm Photos)**: On `49` supported wide-angle field images from `DigiGreen/Crop_Disease_Images`, v1 achieved `0.00%` and domain-generalized v2 achieved **`4.08%` global (`12.24%` within-crop)** accuracy due to lab-to-field domain shift. On `9` unique self-taken farm Chilli photos (`10` uploaded files including `1` duplicate), global accuracy was **`0.00%`** (`94.57 pp` gap vs. baseline), with background soil triggering `groundnut/*` predictions. **The classifier is NOT field-ready** and remains gated behind conservative fallbacks and disclosures.
- **Grad-CAM Heat-Map Accuracy Limitation**: On-device Grad-CAM visualizes coarse `7×7` classification feature influence rather than pixel-accurate disease segmentation, and its highlighted regions can be inaccurate when the underlying classifier attends to soil/background textures on real outdoor photos.
- **Self-Taken Field Dataset (`9` Unique Chilli Photos Uploaded / `30+` Target)**: `0` rows are formally verified in `documentation/field_photo_collection_register.csv` yet; logging workflow and CSV register are ready (`21+` additional unique cross-crop photos still needed alongside expert review).
- **Severity Estimation & OOD Limits**: Visible-leaf severity estimation stays in `pendingValidation` until lesion segmentation masks exist; temperature calibration (`T = 0.7432`) calibrates in-distribution ECE but `49.2%` of OOD field samples still receive `>= 0.70` scores.
- **Full Translation Review & Chemical Verification**: UI strings and KB guidance are localized across EN, TA, HI, and TE (agronomic peer review recommended), and all chemical recommendations require approved product-label verification.
