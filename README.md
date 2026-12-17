# AgriVision AI

**Offline-First AI Crop Disease Detection and Intelligent Farmer Assistance Application**

---

## 1. Project Objective

AgriVision AI is designed to empower farmers with reliable, offline-first crop disease detection and actionable agronomic guidance directly on Android devices. By running lightweight vision models on-device and pairing predictions with a structured, multilingual local knowledge base, the application delivers fast, explainable support even in low-connectivity rural environments.

### Design Direction
- **Visual Identity**: Bright, minimal interface built on **pure white** (`#FFFFFF`) and **forest green** (`#1B5E20`), with **muted gold** (`#C5A059`) used sparingly for accents and status indicators.

### Features Planned
- **Offline Crop Disease Detection**: On-device image classification using a quantized mobile-friendly vision model.
- **Explainable Predictions**: Grad-CAM visual heatmaps highlighting affected leaf regions.
- **Local Knowledge Base**: Offline agronomic remedies, treatment procedures, and preventive guidance.
- **Multilingual Farmer Assistance**: Localized content and accessible UI for rural deployment.
- **Scan History & Sync (Optional)**: Local scan records with optional backend synchronization when connectivity is available.

---

## 2. Project Architecture Overview

```text
agrivision-ai/
├── mobile_app/                 # Flutter Android application (offline-first UI & on-device inference)
│   └── lib/
│       ├── core/               # Theme, constants, shared configuration
│       ├── features/           # Feature modules (e.g., home, future detection/guidance flows)
│       └── shared/             # Shared widgets and utilities
├── ai_engine/                  # Python AI/ML pipeline (isolated .venv)
│   ├── datasets/               # Local dataset storage (gitignored)
│   ├── preprocessing/          # Image preprocessing & augmentation scripts
│   ├── training/               # Model training scripts
│   ├── evaluation/             # Metrics, confusion matrices, validation
│   ├── gradcam/                # Explainability (Grad-CAM heatmaps)
│   └── exported_models/        # Exported TFLite / ONNX / TorchScript artifacts (gitignored)
├── backend/                    # Optional sync / knowledge-base update service
│   └── app/
├── knowledge_base/             # Structured agronomic data & multilingual content
│   ├── crops/
│   ├── diseases/
│   ├── remedies/
│   ├── procedures/
│   ├── translations/
│   └── sources/
└── documentation/              # Architecture, testing, and security documentation
    ├── architecture/
    ├── testing/
    └── security/
```

---

## 3. Technology Stack

- **Mobile Client**: Flutter (Dart), Material 3, Android target
- **AI / ML Engine**: Python 3.12, PyTorch, torchvision, NumPy, Pandas, Pillow, Matplotlib, scikit-learn, OpenCV
- **Version Control**: Git

---

## 4. Setup Instructions

### Prerequisites
- Flutter SDK & Dart SDK
- Java JDK 17+ (JDK 21 LTS installed)
- Android SDK (with Android SDK 36 & accepted licenses recommended for Flutter Android builds)
- Python 3.12+ & `pip`
- Git

### Flutter Mobile App Setup
```powershell
cd agrivision-ai/mobile_app
flutter pub get
```

### Python AI Engine Setup
```powershell
cd agrivision-ai/ai_engine
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
```

### Physical Android Phone Testing (USB Debugging)
1. On your Android phone, open **Settings → About phone** and tap **Build number** 7 times to enable **Developer options**.
2. Open **Settings → System → Developer options** (or **Additional settings → Developer options**) and enable **USB debugging**.
3. Connect the phone to your PC via a USB data cable and accept the **"Allow USB debugging?"** RSA prompt on the phone.
4. Verify the device is detected:
```powershell
D:\Android\Sdk\platform-tools\adb.exe devices
cd agrivision-ai/mobile_app
flutter devices
flutter run
```
*(Optional: add `D:\Android\Sdk\platform-tools` to your system `PATH` so `adb` can be invoked directly.)*

---

## 5. Current Development Status

**Milestone 1 — Project Foundation (Completed)**
- Environment inspection and tool verification completed.
- Root monorepo structure (`mobile_app`, `ai_engine`, `backend`, `knowledge_base`, `documentation`) created.
- Flutter Android foundation initialized with minimal bright/forest-green/muted-gold theme and clean folder structure.
- Isolated Python virtual environment created in `ai_engine/.venv` with core AI/ML dependencies installed.
- Git repository initialized with `.gitignore` excluding build artifacts, virtual environments, datasets, and model checkpoints.

---

## 6. Common Commands

### Run Flutter Checks & App
```powershell
cd agrivision-ai/mobile_app
flutter doctor
flutter analyze
flutter test
flutter build apk --debug
flutter run
```

### Verify Python AI Environment
```powershell
cd agrivision-ai/ai_engine
.\.venv\Scripts\python.exe --version
.\.venv\Scripts\python.exe -c "import torch, torchvision, numpy, pandas, PIL, matplotlib, sklearn, cv2; print('All imports OK')"
```
