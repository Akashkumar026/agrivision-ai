# AgriVision AI — Android Model Integration Report (Step 4)

## 1. Model Export Workflow & Sizes
- **Source Model**: `ai_engine/training/outputs/checkpoints/best_model.pth` (`MobileNetV3-Small`, `IMAGENET1K_V1` backbone, Epoch `6`, `24` classes, `224 × 224` RGB).
- **Conversion Pipeline**:
  1. PyTorch → ONNX (`ai_engine/export/export_onnx.py` -> `agrivision_mobilenetv3_small.onnx`, `6,179,437` bytes, static `(1, 3, 224, 224)`, ONNXRuntime parity `max_abs_diff = 1.77e-6`).
  2. ONNX → TensorFlow SavedModel (`onnx2tf -tb tf_converter`, transposed to `NHWC` `(1, 224, 224, 3)`).
  3. SavedModel → TFLite Float32 (`agrivision_mobilenetv3_small_fp32.tflite`, `6,184,112` bytes / `5.898 MB`).
  4. SavedModel → TFLite Float16 (`agrivision_mobilenetv3_small_fp16.tflite`, `3,129,460` bytes / `2.984 MB`, `49.4%` smaller).
- **Bundled Android Asset**: `mobile_app/assets/models/agrivision_mobilenetv3_small_fp16.tflite` (`3,129,460` bytes), accompanied by `class_to_idx.json`, `idx_to_class.json`, `preprocessing_config.json`, and `model_metadata.json`.

---

## 2. Conversion Validation & Field Diagnostic Comparison
All validation ran on the exact `2,797`-image test split and `110`-image separate field set (`ai_engine/exported_models/export_report.json`):

| Variant | Size (MB) | Test Agreement vs PyTorch | Logit Max Diff | Test Acc | Test Macro F1 | Host CPU Latency (ms/img) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| PyTorch (`best_model.pth`) | — | — | — | 0.9457 | 0.9181 | 16.827 |
| TFLite Float32 (`fp32`) | 5.898 | 100.00% (`1.0000`) | 0.000070 | 0.9457 | 0.9181 | 27.006 |
| TFLite Float16 (`fp16`) | 2.984 | 99.96% (`0.999642`) | 0.260464 | 0.9453 | 0.9178 | 26.714 |

### Separate Field Evaluation Diagnostic (`DigiGreen`, `n = 110`, `49` supported)
- **TFLite Float32**: `100.00%` agreement with PyTorch, **`0.00%` (`0.0000`)** supported field accuracy (`24.308 ms/img`).
- **TFLite Float16**: `99.09%` (`109/110`) agreement with PyTorch, **`0.00%` (`0.0000`)** supported field accuracy (`23.703 ms/img`).
- **Important**: TFLite conversion preserves the original model's behavior and does **not** fix the close-up vs. wide-angle field domain gap.

---

## 3. Flutter Android Integration Details
- **Package ID Preserved**: `com.agrivision.agrivision_ai`
- **Runtime**: `flutter_litert: ^4.5.0` (successor to discontinued `tflite_flutter`), running 100% offline with zero cloud AI APIs.
- **Image Capture & Permissions**: `image_picker: ^1.2.4` and `permission_handler: ^12.0.3` with `CAMERA` permission in `AndroidManifest.xml`, plus `androidResources { noCompress += listOf("tflite", "lite") }` in `build.gradle.kts` and `kotlin.incremental=false` in `gradle.properties` for cross-drive Windows builds.
- **Preprocessing (`image_preprocessor.dart`)**:
  - Pure Dart decoding (`package:image`), EXIF orientation normalization, minimum `64×64` check, bilinear resize to `224×224`, and RGB ImageNet normalization (`mean=[0.485, 0.456, 0.406]`, `std=[0.229, 0.224, 0.225]`) in `NHWC` `[1, 224, 224, 3]`.
  - Local image quality heuristics: Laplacian blur variance, mean brightness (dark/overexposed), and foliage-area check encouraging close-up leaf shots.
- **Crop Selection & Conservative Uncertainty Fallback (`crop_type.dart`, `prediction_result.dart`)**:
  - User selects one of the 5 supported crops (`Rice`, `Tomato`, `Groundnut`, `Chilli`, `Radish`), explicitly labeled as user-provided filtering over the verified 24-class head.
  - Multi-signal fallback triggers when image quality fails, global top prediction disagrees strongly with the selected crop, or top-1/top-2 margin is narrow—displaying `"Unable to identify the disease reliably. Please capture a clear close-up image or consult an agricultural expert."` without any disease-specific treatment recommendations.
  - Softmax scores are explicitly labeled as un-calibrated model outputs.

---

## 4. Offline, Automated, and Physical Device Testing
- **`flutter analyze`**: `No issues found!`
- **`flutter test`**: `9/9` passed (asset bundling & 24-class mapping, preprocessing & invalid-image handling, quality heuristics, missing-model safe error handling, uncertainty fallback, and UI widget flows).
- **`flutter build apk --debug`**: Built `mobile_app/build/app/outputs/flutter-apk/app-debug.apk`.
- **Physical Android Device Testing**: **Pending** — no physical Android phone was connected via USB debugging during this run (`adb devices` list was empty). On-device camera/gallery capture and real device latency should be verified when a phone is connected.

---

## 5. Known Domain Gap & Remaining Limitations
1. **Severe Domain Gap**: `94.53%` test accuracy (`FP16`) vs. `0.00%` on the 49 supported `DigiGreen` wide-angle field images. The model is **not field-ready** for uncropped farm/canopy photos.
2. **Un-calibrated Softmax & OOD Behavior**: Unsupported classes (`chilli/leaf_curl_virus`, `chilli/anthracnose`, `groundnut/leaf_spot`) can receive high un-calibrated softmax scores.
3. **Physical Phone Verification Pending**: Native ARM64 `flutter_litert` inference latency and live Android camera intent remain to be tested on a physical phone.
