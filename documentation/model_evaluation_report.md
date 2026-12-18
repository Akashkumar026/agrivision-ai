# AgriVision AI — Model Evaluation Report (Step 3)

## 1. Untouched Test Split Evaluation (`test_manifest.csv`)
Evaluated once using `ai_engine/training/outputs/checkpoints/best_model.pth` (Epoch `6`) on `2,797` held-out test images:

- **Overall Test Accuracy**: `0.9457` (`94.57%`)
- **Macro Precision / Recall / F1**: `0.9183` / `0.9204` / `0.9181`
- **Weighted Precision / Recall / F1**: `0.9466` / `0.9457` / `0.9452`

### Per-Class Test Performance (`classification_report.csv`)
| Class | Precision | Recall | F1-Score | Support |
| :--- | :---: | :---: | :---: | :---: |
| `chilli/cercospora_leaf_spot` | 0.9167 | 0.9565 | 0.9362 | 23 |
| `chilli/healthy` | 0.7778 | 0.6364 | 0.7000 | 11 |
| `chilli/mites_and_thrips` | 0.7500 | 0.7500 | 0.7500 | 16 |
| `chilli/nutritional_deficiency` | 0.7222 | 0.8125 | 0.7647 | 16 |
| `chilli/powdery_mildew` | 1.0000 | 1.0000 | 1.0000 | 15 |
| `groundnut/early_leaf_spot` | 0.8571 | 0.7218 | 0.7837 | 133 |
| `groundnut/healthy` | 0.8194 | 0.9071 | 0.8610 | 140 |
| `groundnut/late_leaf_spot` | 0.9712 | 0.9712 | 0.9712 | 104 |
| `groundnut/nutrition_deficiency` | 0.8846 | 0.9388 | 0.9109 | 49 |
| `groundnut/rust` | 0.9167 | 0.9706 | 0.9429 | 34 |
| `radish/black_leaf_spot` | 1.0000 | 1.0000 | 1.0000 | 79 |
| `radish/downy_mildew` | 1.0000 | 1.0000 | 1.0000 | 88 |
| `radish/flea_beetle` | 1.0000 | 1.0000 | 1.0000 | 70 |
| `radish/healthy` | 1.0000 | 1.0000 | 1.0000 | 91 |
| `radish/mosaic_virus` | 1.0000 | 1.0000 | 1.0000 | 82 |
| `rice/brown_spot` | 0.7184 | 0.8222 | 0.7668 | 90 |
| `rice/healthy` | 0.8627 | 0.9054 | 0.8835 | 222 |
| `rice/leaf_blast` | 0.8760 | 0.7310 | 0.7970 | 145 |
| `rice/neck_blast` | 1.0000 | 1.0000 | 1.0000 | 133 |
| `tomato/bacterial_spot` | 1.0000 | 1.0000 | 1.0000 | 319 |
| `tomato/early_blight` | 0.9800 | 0.9800 | 0.9800 | 150 |
| `tomato/healthy` | 0.9958 | 1.0000 | 0.9979 | 237 |
| `tomato/late_blight` | 0.9895 | 0.9895 | 0.9895 | 285 |
| `tomato/septoria_leaf_spot` | 1.0000 | 0.9962 | 0.9981 | 265 |

### Analysis of Weak-Performing Classes
- **Chilli minority classes** (`chilli/healthy`: `0.7000`, `chilli/mites_and_thrips`: `0.7500`, `chilli/nutritional_deficiency`: `0.7647`): Limited training data (`531` total Chilli images, only `69` total `chilli/healthy` before splitting) caused higher intra-crop confusion despite class-weighted loss.
- **Rice foliar spot/blast overlap** (`rice/brown_spot`: `0.7668`, `rice/leaf_blast`: `0.7970`): Visually similar early-stage necrotic leaf lesions led to cross-confusion between Brown Spot, Leaf Blast, and Healthy.
- **Groundnut early leaf spot** (`0.7837`): Confused with `groundnut/healthy` (`0.8610`), likely due to small early lesions in wide-canopy field photos.

---

## 2. Separate Field Evaluation (`field_eval_manifest.csv`, `n = 110`)
Evaluated on the isolated Indian field-photo dataset (`DigiGreen/Crop_Disease_Images`), which was never used during training or validation:

- **Supported Exact-Match Field Samples**: `49` images across `8` classes -> **Accuracy: `0.0000` (`0 / 49`)**
- **Unsupported / Out-of-Distribution (OOD) Field Samples**: `61` images across `3` classes (`chilli/leaf_curl_virus`: `44`, `groundnut/leaf_spot`: `9`, `chilli/anthracnose`: `8`)

### Measured Supported Field Results (`field_metrics.json`)
| Field Class | Support | Correct | Accuracy | Mean Softmax Conf | Top Predicted Classes |
| :--- | :---: | :---: | :---: | :---: | :--- |
| `chilli/healthy` | 6 | 0 | 0.0000 | 0.6603 | `groundnut/early_leaf_spot` (2), `groundnut/rust` (2), `tomato/late_blight` (1) |
| `groundnut/healthy` | 5 | 0 | 0.0000 | 0.7552 | `groundnut/late_leaf_spot` (2), `groundnut/early_leaf_spot` (1), `groundnut/nutrition_deficiency` (1) |
| `radish/healthy` | 2 | 0 | 0.0000 | 0.5366 | `groundnut/early_leaf_spot` (2) |
| `rice/healthy` | 16 | 0 | 0.0000 | 0.5747 | `groundnut/rust` (6), `groundnut/nutrition_deficiency` (3), `groundnut/late_leaf_spot` (2) |
| `rice/leaf_blast` | 5 | 0 | 0.0000 | 0.6004 | `chilli/nutritional_deficiency` (2), `groundnut/early_leaf_spot` (1), `groundnut/rust` (1) |
| `tomato/early_blight` | 2 | 0 | 0.0000 | 0.9340 | `groundnut/early_leaf_spot` (2) |
| `tomato/healthy` | 11 | 0 | 0.0000 | 0.6523 | `groundnut/late_leaf_spot` (4), `groundnut/rust` (2), `groundnut/early_leaf_spot` (2) |
| `tomato/late_blight` | 2 | 0 | 0.0000 | 0.7737 | `groundnut/late_leaf_spot` (2) |

### Why Field Accuracy Dropped to `0.00%` (Measured Observation & Diagnosis)
1. **Source-Domain Shortcut Learning**: In the 24-class training set, each crop comes from a different dataset with distinct framing and backgrounds (Tomato = single excised leaf on uniform lab background; Radish/Chilli/Rice = close-up single leaf; Groundnut = wide-angle field canopy with soil and multiple leaves). Because `DigiGreen` images are wide-angle farm-plot/canopy field photos, the single-stage classifier associated the **wide-field soil/canopy background** with **`groundnut/*`** regardless of crop!
2. **Small Sample Size & Missing Field Classes**: Only `49` supported samples exist across `8` classes (`2`–`16` per class), and `61` images belong to diseases not present in the 24-class head (`chilli/leaf_curl_virus`, `chilli/anthracnose`, `groundnut/leaf_spot`).

---

## 3. Confidence & Uncertainty Analysis (`confidence_analysis.json`)
- **Test Correct (`n = 2,645`)**: mean `0.9602`, median `0.9999`, p10 `0.8442`, min `0.4611`
- **Test Incorrect (`n = 152`)**: mean `0.7133`, median `0.7197`, p90 `0.9367`, max `0.9976`
- **Field Supported (`n = 49`)**: mean `0.6449`, median `0.6554`, p90 `0.9679`, max `0.9999`
- **Field Unsupported / OOD (`n = 61`)**: mean `0.6919`, median `0.7502`, p90 `0.9498`, max `0.9969`

### Key Findings
- **Overconfident Wrong & OOD Predictions**: Max softmax probability is **not** a calibrated probability. Incorrect test predictions reached `0.9976` (`chilli/cercospora_leaf_spot` → `chilli/nutritional_deficiency`), and unsupported OOD field classes (`chilli/leaf_curl_virus`, `chilli/anthracnose`) had `p90 = 0.9498` softmax confidence.
- **Ambiguous Low-Confidence Cases**: Lowest-confidence test predictions (`0.2709`–`0.4611`) had tiny top-1 vs top-2 margins (`0.0055`–`0.1331`), mostly between visually similar classes (`rice/leaf_blast` vs `brown_spot`, `groundnut/early_leaf_spot` vs `healthy`).

### Preliminary Recommendation for Future Uncertainty Fallback (Not Implemented in Step 3)
1. **Crop-Conditioned / Two-Stage Inference**: Ask the farmer to select the crop (or run a leaf/crop detector first) so wide-field images of Tomato/Rice/Chilli cannot be misrouted into Groundnut classes.
2. **Post-Hoc Calibration + Margin/Entropy Gate**: Apply temperature scaling on the validation set and combine calibrated confidence with top-1/top-2 margin or predictive entropy (plus an explicit "Uncertain / Retake Close-Up Photo" UI state) rather than relying on a raw un-calibrated softmax threshold.

---

## 4. Recommended Next Improvements (Distinct from Measured Results)
1. **Close-up Leaf Cropping / Segmentation & Domain Augmentation**: Add random background/soil-noise or leaf-crop preprocessing, and incorporate real-field Tomato/Chilli/Rice data (e.g., manual Mendeley `6243z8r6t6` download) into training.
2. **Balance Chilli Data**: Expand Chilli training samples (especially `healthy`, `leaf_curl_virus`, and `anthracnose`) before farmer deployment.
3. **Grad-CAM & Quantization (Future Steps)**: Verify with Grad-CAM that the model attends to leaf lesions rather than soil/background before exporting to TFLite/ONNX.

---

## 5. Evaluation Artifacts
- Script: [evaluate.py](file:///d:/vit%202/agrivision-ai/ai_engine/evaluation/evaluate.py)
- Test Metrics & Plots: `ai_engine/evaluation/{metrics.json,classification_report.csv,confusion_matrix.png,confidence_histogram.png,confidence_analysis.json,evaluation_summary.md}`
- Field Metrics: `ai_engine/evaluation/field_evaluation/{field_metrics.json,field_classification_report.csv,field_evaluation_summary.md}`
