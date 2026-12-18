# Offline Grad-CAM Visual Attention Implementation Report (Requirement 3)

**Project**: AgriVision AI (`agrivision-ai`)  
**Feature**: On-Device Grad-CAM Heat-Map Visualization & Dual-Output LiteRT Architecture  
**Status**: **IMPLEMENTED & VERIFIED IN AUTOMATED PYTHON + FLUTTER TESTS** (Physical phone smoke-test pending ADB connection)

---

## 1. Architecture Overview

MobileNetV3-Small (`best_model_v2.pth`) terminates its convolutional backbone at `model.features[-1]` producing a spatial activation tensor of shape `[1, 7, 7, 576]` (NHWC), followed by:
1. `GlobalAveragePooling2D` (`576` dims)
2. `Linear(576 -> 1024)` + `Hardswish`
3. `Dropout(0.2)` (identity at eval time)
4. `Linear(1024 -> 24)` (`logits`)

Instead of bundling TensorFlow gradient ops on Android or relying on heavy occlusion perturbation, AgriVision AI uses a **Dual-Output LiteRT + Analytical Classifier-Head Grad-CAM** design:
- **`agrivision_mobilenetv3_small_fp16.tflite`** (`3,129,392` bytes / `2.984 MB`): Outputs both `logits` (`[1, 24]`) and the last convolutional feature map `conv_features` (`[1, 7, 7, 576]`).
- **`classifier_head.bin`** (`2,461,792` bytes): Exact little-endian IEEE-754 float32 weights (`w1`, `b1`, `w2`, `b2`) of the MobileNetV3-Small head.
- **`GradCamGenerator` (`mobile_app/lib/features/diagnosis/data/gradcam_generator.dart`)**: Computes the exact chain-rule gradient of `logit[target_class]` with respect to `conv_features[y, x, c]` inside a background Dart `Isolate.run` call so UI rendering stays non-blocking, then bilinearly upsamples the ReLU-clamped `7x7` saliency grid into a `224x224` transparent RGBA Jet heat-map PNG (`overlayPngBytes`).

---

## 2. Numerical Parity & Export Validation

1. **PyTorch `autograd` vs. Analytical Chain-Rule Parity** (`ai_engine/gradcam/gradcam.py`, `gradcam_summary.json`):
   - Verified across `7` real test and field examples (`chilli/cercospora_leaf_spot`, `groundnut/early_leaf_spot`, `radish/black_leaf_spot`, `tomato/bacterial_spot`, `rice/brown_spot`, `rice/leaf_blast`, `tomato/early_blight`).
   - Maximum spatial cell difference vs. `torch.autograd`: **`3.58e-07`**.
2. **Dual-Output FP16 LiteRT Export Parity** (`ai_engine/export/convert_and_validate_v2_tflite.py`, `v2_export_report.json`):
   - Internal test split (`n = 2,797`): **`99.86%`** top-1 agreement vs PyTorch (`94.32%` accuracy, `90.68%` Macro F1, `17.37 ms/img`).
   - Isolated `DigiGreen` field benchmark (`n = 110`): **`100.0%`** agreement (`4.08%` global accuracy, `16.23 ms/img`).

---

## 3. Flutter UI Controls & Safety Disclaimers (`gradcam_heatmap_card.dart`)

- **Interactive View Modes**: Choice chips switching cleanly between **Overlay**, **Original**, and **Compare** (side-by-side Original vs. Overlay).
- **Transparency Control**: Continuous `Slider` (`15%` to `90%`) adjusting heat-map alpha smoothly over the captured/gallery leaf photograph.
- **Gradient Color Legend**: Blue (`Low influence`) -> Cyan -> Green -> Yellow -> Red (`High influence`), responsive at `320px` small screens in `en`, `ta`, `hi`, and `te`.
- **Mandatory Honesty Disclosure**: Explicitly displays in all four languages:  
  *"Grad-CAM highlights regions that influenced the classifier prediction. It does not perform pixel-accurate lesion segmentation."*

---

## 4. Automated Test Coverage (`mobile_app/test/gradcam_test.dart`)

- Verified bundled `classifier_head.bin` byte length (`576 -> 1024 -> 24`).
- Verified `computeGrid7x7` peak cell localization (`1.0`) and zero leakage into unactivated regions.
- Verified `renderOverlayPng` outputs valid `224x224` RGBA PNG with transparent low-activation border (`alpha < 20`) and high-opacity hotspot (`alpha > 150`).
- Verified `GradCamHeatmapCard` renders all view modes, opacity slider, gradient legend, and disclaimer across **English, Tamil, Hindi, and Telugu** at **`320px`** screen width with **zero overflow exceptions**.
