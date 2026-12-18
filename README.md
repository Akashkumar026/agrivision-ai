# AgriVision AI

**Offline-First AI Crop Disease Screening, Verified Farmer Assistance, and Smart Cost Estimation Application**

---

## 1. Project Overview & Key Features

AgriVision AI is an offline-first Android application built to assist farmers across **Rice, Tomato, Groundnut, Chilli, and Radish** with three integrated modules:

1. **Offline Leaf Screening (`Leaf Screening`)**:
   - On-device LiteRT (`flutter_litert`) inference using quantized Float16 `MobileNetV3-Small` (`24` verified crop/disease classes, `2.98 MB`).
   - Camera & gallery image selection with local image quality checks (Laplacian sharpness, brightness/exposure, foliage visibility) executed in a background Dart `Isolate`.
   - User-provided 5-crop filtering and a **conservative uncertainty fallback** that avoids unverified diagnoses.
2. **Verified Farmer Assistance (`Farmer Guide`)**:
   - `100%` offline structured knowledge base (`crops`, `diseases`, `remedies`, `procedures`, `sources`, `translations`) backed by **TNAU Agritech Portal**, **ICAR**, **NHB**, and **CIB&RC / DPPQS**.
   - Strict separation between educational guidance and automated screening; chemical guidance enforces expert / approved product-label verification (`"Chemical recommendation requires verification from an agricultural expert or approved product label."`).
3. **Smart Cost Estimator (`Cost Estimator`)**:
   - Offline **Per-Acre** (`9` categories, multi-acre scaling) and **Per-Plant** (`6` categories) calculators in Indian Rupees (`₹`) with 2 decimal places.
   - Local `SharedPreferences` persistence to save, view, compare two estimates, and delete records using **user-entered local rates** (never invented market prices).
4. **Multilingual Interface**:
   - Runtime switching across **English (`en`)**, **Tamil (`தமிழ்`)**, **Hindi (`हिन्दी`)**, and **Telugu (`తెలుగు`)**.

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
│   │   ├── core/               # Theme, constants, EN/TA/HI/TE localizations
│   │   └── features/
│   │       ├── diagnosis/      # LiteRT inference, isolate preprocessing, screening UI
│   │       ├── assistance/     # Offline KB repository & Farmer Guide UI
│   │       └── cost_estimator/ # Offline INR cost calculator, storage & UI
│   └── test/                   # Unit, widget, small-screen & integration tests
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

## 4. Download & Install Android APK (`v1.0.0`)

1. Download **`AgriVision-AI-v1.0.0.apk`** from the GitHub Release page:
   - **GitHub Release**: https://github.com/Akashkumar026/agrivision-ai/releases/tag/v1.0.0
   - **Direct Asset**: `AgriVision-AI-v1.0.0.apk` (`85,075,259` bytes / `81.13 MB`)
   - **SHA-256**: `5AE03E59C125DF5D59FE53BB981F158D7A0AD18EA309FF0554384E2C4B39A9F4`
2. Note: The release APK is currently signed with debug keys for testing/distribution (release keystore signing is not configured in `build.gradle.kts`).
3. On Android, open the downloaded APK and allow installation from your browser/file manager when prompted, or install via ADB:
   ```powershell
   adb install -r AgriVision-AI-v1.0.0.apk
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

### Python AI Environment
```powershell
cd agrivision-ai/ai_engine
.\.venv\Scripts\python.exe --version
.\.venv\Scripts\python.exe -c "import torch, torchvision, numpy, pandas, PIL, matplotlib, sklearn, cv2; print('All imports OK')"
```

---

## 6. Testing Results Summary

- **`flutter analyze`**: `No issues found!`
- **`flutter test`**: **`24 / 24` passed** (end-to-end 3-tab user journey, `320×568` small-screen overflow check across EN/TA/HI/TE, isolate preprocessing, offline KB & chemical safety, cost calculation & storage, uncertainty fallback)
- **Model Parity (TFLite FP16 vs PyTorch on `n = 2,797` test images)**: `99.96%` agreement, `94.53%` test accuracy, `0.9178` macro F1.
- **Physical Android Handset Testing**: Pending (no physical phone connected via ADB during Step 7 verification).

---

## 7. Known Model & Content Limitations (Important)

- **Severe Field Domain Gap (`0.00%` Field Accuracy)**: On `49` supported wide-angle field images from `DigiGreen/Crop_Disease_Images`, the trained model achieved **`0.00%` accuracy** due to close-up/laboratory vs. wide-field domain shift. **The classifier is NOT field-ready** and must only be treated as an experimental close-up screening aid.
- **Uncalibrated Softmax**: Raw softmax scores can be high on out-of-distribution inputs and are not calibrated probabilities.
- **Partial Translations**: UI, crop summaries, tips, and cost estimator are translated into EN, TA, HI, and TE; detailed per-disease technical paragraphs remain in English pending agronomic translation review.
- **Chemical Label Verification**: No CIB&RC product-label database is bundled; all chemical entries enforce expert or approved-label verification.
