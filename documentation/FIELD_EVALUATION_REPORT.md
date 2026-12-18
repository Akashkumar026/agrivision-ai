# Real-Field Evaluation & Domain Generalization Report (Priority 1)

**Project**: AgriVision AI (`agrivision-ai`)  
**Evaluation Scope**: Requirement 4 (Real-Field Evaluation & Domain Shift Investigation) and Requirement 6 (Post-Hoc Confidence Calibration)  
**Model Status**: **NOT FIELD-READY** (clearly disclosed in app UI, metadata, and fallback gates)

---

## 1. Executive Summary

Independent external evaluation on the isolated 110-image real-field benchmark (`DigiGreen/Crop_Disease_Images`, saved in `datasets/processed_field_eval/`) revealed a severe lab-to-field domain gap in the Step 3 baseline model (`best_model.pth`): **0.00% (`0/49`)** top-1 global accuracy and **24.49% (`12/49`)** within-crop accuracy.

To investigate and address domain shift without contaminating the external field set, a dedicated domain-generalization training pipeline (`ai_engine/training/train_v2_field_gen.py`) and validation temperature calibration workflow were executed, followed by independent re-evaluation (`ai_engine/evaluation/evaluate_v2.py`) and FP16 LiteRT export validation (`ai_engine/exported_models/v2_export_report.json`).

**Headline Outcome**:
- **Internal Test Set (`n = 2,797`)**: Accuracy **`94.32%`**, Macro F1 **`90.65%`**, Weighted F1 **`94.17%`** (v2 FP16 TFLite matches at `99.86%` agreement, `94.32%` acc, `90.68%` F1).
- **Confidence Calibration (`n = 2,797`)**: Post-hoc temperature scaling fitted on `val_manifest.csv` (`T = 0.7432`) reduced Expected Calibration Error (ECE) by **88.0%**, from **`0.05018`** to **`0.00604`**.
- **Isolated Real-Field Set (`n = 49` supported across 8 classes)**: Top-1 global accuracy increased slightly from `0.00%` (`0/49`) to **`4.08%` (`2/49`)** (`rice/leaf_blast`: `2/5 = 40.0%`), while within-crop accuracy was **`12.24%` (`6/49`)**. Out-of-distribution (`n = 61`) samples still triggered `>= 0.70` calibrated score in `30/61` (`49.2%`) cases.
- **Conclusion**: Synthetic background augmentation and temperature calibration **do not bridge genuine real-field canopy backgrounds or missing field training images**. The model must remain gated behind the multi-signal uncertainty fallback and explicit non-field-ready disclosures until authentic multi-condition field training data is collected and validated.

---

## 2. Root-Cause Diagnosis: Lab Bias vs. Real-Field Conditions

Pixel-level boundary variance (`border_std`) and framing diagnostics between Step 2 training crops and `DigiGreen` field photos exposed severe visual distribution shift:

| Domain / Subset | Typical Background Border Std | Visual & Framing Characteristics |
|---|---|---|
| Tomato & Radish training splits (PlantVillage / lab) | **16.2 – 29.0** | Uniform gray/black studio backdrop, single detached leaf centered at 70–90% frame area |
| Groundnut training split | **52.5** | Textured soil/grass field background already present in source dataset |
| Isolated `DigiGreen` field eval | **46.5** | Wide-angle foliage canopies, overlapping leaves, varied sunlight, sky/soil edges |

Because Tomato/Radish/Chilli/Rice classes were dominated by studio or tight single-leaf crops while Groundnut contained heterogeneous textured backgrounds, unfamiliar field foliage in `DigiGreen` triggered spurious spatial-texture matches skewed heavily toward Groundnut disease classes (e.g., `tomato/early_blight` and `chilli/healthy` misclassified as `groundnut/early_leaf_spot` / `groundnut/late_leaf_spot`).

---

## 3. Domain-Generalization Interventions (`v2`)

1. **`ai_engine/training/field_augmentations.py` (`FieldBackgroundAugmenter`)**:
   - Multi-scale `RandomResizedCrop(scale=(0.45, 1.0))` to simulate wider leaf-to-frame distances.
   - Synthetic textured foliage/soil cutout borders, Gaussian blur, shadows, color jitter, perspective distortion, and `RandomErasing` to disrupt uniform background shortcutting.
2. **`ai_engine/training/train_v2_field_gen.py`**:
   - Rebalanced class exposure via smoothed `WeightedRandomSampler(power=0.55)` and `label_smoothing=0.05` across `8` fine-tuning epochs (`best Epoch 7`, `val_acc = 0.9374`, `best_val_f1 = 0.9037`).
   - Fitted global Temperature Scaling (`T = 0.7432`) strictly on `val_manifest.csv` (zero access to `test_manifest.csv` or `processed_field_eval/`).
3. **Strict Split Hygiene**:
   - Zero images from `processed_field_eval/` or `test_manifest.csv` were touched during training, augmentation parameter tuning, or calibration fitting.

---

## 4. Comparative Quantitative Results

### 4.1 Internal Hold-Out Test & Calibration (`n = 2,797`)

| Metric | v1 Baseline | v2 Domain-Generalized (PyTorch) | v2 FP16 TFLite |
|---|---|---|---|
| Test Accuracy | 94.57% | **94.32%** | **94.32%** |
| Macro Precision | — | 91.31% | — |
| Macro Recall | — | 90.57% | — |
| Macro F1 | 91.81% | **90.65%** | **90.68%** |
| Weighted F1 | — | 94.17% | — |
| Test ECE (Uncalibrated -> Calibrated) | — | **0.05018 -> 0.00604** | Paired w/ `T=0.7432` |
| Agreement vs PyTorch | — | 100% ref | **99.86%** |
| Latency / Image (CPU desktop bench) | — | — | **17.37 ms** |

### 4.2 External Isolated Real-Field Set (`DigiGreen`, `n = 110`)

- **Supported Exact-Match Subset (`n = 49` across 8 classes)**:
  - Global Top-1 Correct: **`2 / 49` (`4.08%`)** vs `0 / 49` (`0.00%`) in v1.
  - Within-Crop Correct (crop fixed to user-selected crop): **`6 / 49` (`12.24%`)** vs `12 / 49` (`24.49%`) in v1.
- **Out-of-Distribution (`n = 61`)**:
  - Samples with calibrated score `>= 0.70`: **`30 / 61` (`49.18%`)**, proving post-hoc temperature scaling calibrates *in-distribution* reliability (`ECE = 0.0060`) but **does not enable standalone OOD detection**.

#### Per-Class Field Evaluation (`n = 49` Supported Samples)

| True Class (`processed_field_eval`) | Support | Global Correct | Within-Crop Correct | Dominant Misclassifications (Global / Within-Crop) |
|---|---|---|---|---|
| `chilli/healthy` | 6 | 0 (0.0%) | 0 (0.0%) | Global: `groundnut/early_leaf_spot` (2); Within: `chilli/mites_and_thrips` (3) |
| `groundnut/healthy` | 5 | 0 (0.0%) | 0 (0.0%) | `groundnut/late_leaf_spot` (2), `groundnut/early_leaf_spot` (1), `groundnut/nutrition_deficiency` (1) |
| `radish/healthy` | 2 | 0 (0.0%) | 0 (0.0%) | Global: `groundnut/early_leaf_spot` (1), `groundnut/late_leaf_spot` (1); Within: `downy_mildew` (1), `black_leaf_spot` (1) |
| `rice/healthy` | 16 | 0 (0.0%) | 3 (18.8%) | Global: `rice/neck_blast` (4), `groundnut/rust` (3); Within: `rice/neck_blast` (13) |
| `rice/leaf_blast` | 5 | **2 (40.0%)** | **2 (40.0%)** | `rice/leaf_blast` (2); Within: `rice/neck_blast` (3) |
| `tomato/early_blight` | 2 | 0 (0.0%) | 0 (0.0%) | Global: `groundnut/early_leaf_spot` (2); Within: `tomato/healthy` (1), `tomato/late_blight` (1) |
| `tomato/healthy` | 11 | 0 (0.0%) | 1 (9.1%) | Global: `groundnut/late_leaf_spot` (4), `groundnut/early_leaf_spot` (4); Within: `late_blight` (4), `early_blight` (3) |
| `tomato/late_blight` | 2 | 0 (0.0%) | 0 (0.0%) | Global: `groundnut/late_leaf_spot` (2); Within: `tomato/healthy` (2) |

### 4.3 Concrete Field Failure Examples (`v2_evaluation_report.json`)

1. **`chilli/healthy/chilli_healthy_00003.jpg`**: Predicted `groundnut/early_leaf_spot` globally (calibrated `0.5824`) and `chilli/mites_and_thrips` within-crop (margin `0.9866`) — outdoor stem/canopy lighting triggered false pest texture.
2. **`groundnut/healthy/groundnut_healthy_00002.jpg`**: Predicted `groundnut/nutrition_deficiency` both globally and within-crop at `0.9914` calibrated confidence — sunlit yellow highlights on healthy foliage mimicked nutrient chlorosis.
3. **`rice/leaf_blast/rice_leaf_blast_00001.jpg`**: Predicted `groundnut/early_leaf_spot` globally (`0.3433`) and `rice/neck_blast` within-crop (narrow margin `0.1068` -> caught by the Android narrow-margin uncertainty gate).

---

## 5. Safety & Product Decisions Enforced

- Raw and temperature-calibrated scores are displayed side-by-side in `DiagnosisScreen` (`calibratedConfidence` with `T = 0.7432`) alongside an explicit disclosure that scores are unverified on wide-angle field images.
- The multi-signal uncertainty gate (`DiagnosisEvaluator.evaluate`) continues blocking high-confidence but narrow-margin, low-quality (blur/lighting/low-foliage), and crop-mismatched predictions into `AppConstants.uncertaintyFallbackMessage`.
- Automated disease-specific chemical remedies remain strictly prohibited from model outputs.
- **Next Genuine Engineering Requirement**: Collect `>= 30` self-taken, agronomist-reviewed team field photos across all 5 crops (tracked in `documentation/field_photo_collection_register.csv`) and scale authentic in-field training datasets before claiming field readiness.
