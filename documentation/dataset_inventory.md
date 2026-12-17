# AgriVision AI — Dataset Inventory (Step 2)

## 1. Investigated Dataset Sources

| Source | Platform | Access Status | Target Crops Covered | Image Type | Licence | Action Taken |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `abdallahalidev/plantvillage-dataset` | Kaggle | Requires Kaggle API token (`kaggle.json` not configured) | Tomato (10 classes; does not cover Rice, Groundnut, Chilli, Radish) | Laboratory | CC BY-NC-SA 4.0 | Not downloaded; replaced by public MIT HF mirror |
| `Gunjan12r/plant-disease-detection` | Hugging Face | Public, un-gated | Tomato (5 target classes extracted: 8,398 raw images) | Laboratory | MIT | **Downloaded & processed** |
| `Project-AgML/tomato_disease_detection` | Hugging Face | Public, un-gated (~3.0 GB object detection) | Tomato (Bacterial Wilt, Gray Mold, Viral — not in candidate classes) | Greenhouse / Field | CC BY 4.0 | Documented; skipped (non-target classes) |
| `data.mendeley.com/datasets/6243z8r6t6/1` | Mendeley Data | Public metadata API accessible; programmatic file download returned `HTTP 403 Forbidden` | Chilli, Radish, Groundnut (plus Banana, Cauliflower; 21,875 images) | Field | CC BY 4.0 | Documented; skipped programmatic download due to 403 restriction |
| `DigiGreen/Crop_Disease_Images` | Hugging Face | Public, un-gated | Rice/Paddy, Tomato, Groundnut, Chilli, Radish (236 target-crop images) | Real Field (India) | CC BY 4.0 | **Downloaded & used as separate `field_eval` set** |
| `LeafNet75/Rice-Disease-Classification-Dataset` | Hugging Face | Public, un-gated | Rice (`Brown Spot`, `Healthy`, `Leaf Blast`, `Neck Blast`: 4,078 images) | Mixed / Field | Apache-2.0 | **Downloaded & processed** |
| `Project-AgML/groundnut_leaf_disease_classification_2` | Hugging Face | Public, un-gated | Groundnut (5 classes: 3,058 images) | Field | CC BY 4.0 | **Downloaded & processed** |
| `Project-AgML/COLD_chili_leaf_disease_classification` | Hugging Face | Public, un-gated (`raw` config selected) | Chilli (5 classes: 532 raw images) | Field | CC BY 4.0 | **Downloaded & processed** |
| `Project-AgML/radish_leaf_disease_classification` | Hugging Face | Public, un-gated | Radish (5 classes: 2,801 images) | Field | CC BY 4.0 | **Downloaded & processed** |

---

## 2. Dataset Availability Matrix & Class Selection

| Crop | Disease Class | Primary Source | Verified Count | Licence | Image Type | Status |
| :--- | :--- | :--- | :---: | :--- | :--- | :--- |
| **Rice** | `brown_spot` | `LeafNet75/Rice-Disease-Classification-Dataset` | 596 | Apache-2.0 | Mixed/Field | Retained |
| **Rice** | `healthy` | `LeafNet75/Rice-Disease-Classification-Dataset` | 1,484 | Apache-2.0 | Mixed/Field | Retained (+16 `field_eval`) |
| **Rice** | `leaf_blast` | `LeafNet75/Rice-Disease-Classification-Dataset` | 968 | Apache-2.0 | Mixed/Field | Retained (+5 `field_eval`) |
| **Rice** | `neck_blast` | `LeafNet75/Rice-Disease-Classification-Dataset` | 888 | Apache-2.0 | Mixed/Field | Retained |
| **Rice** | *Bacterial leaf blight* | — | 0 | — | — | Missing from selected open sources (not forced) |
| **Tomato** | `bacterial_spot` | `Gunjan12r/plant-disease-detection` | 2,127 | MIT | Laboratory | Retained |
| **Tomato** | `early_blight` | `Gunjan12r/plant-disease-detection` | 1,000 | MIT | Laboratory | Retained (+2 `field_eval`) |
| **Tomato** | `late_blight` | `Gunjan12r/plant-disease-detection` | 1,901 | MIT | Laboratory | Retained (+2 `field_eval`) |
| **Tomato** | `septoria_leaf_spot` | `Gunjan12r/plant-disease-detection` | 1,771 | MIT | Laboratory | Retained |
| **Tomato** | `healthy` | `Gunjan12r/plant-disease-detection` | 1,585 | MIT | Laboratory | Retained (+11 `field_eval`) |
| **Groundnut** | `early_leaf_spot` | `Project-AgML/groundnut_leaf_disease_classification_2` | 883 | CC BY 4.0 | Field | Retained |
| **Groundnut** | `late_leaf_spot` | `Project-AgML/groundnut_leaf_disease_classification_2` | 689 | CC BY 4.0 | Field | Retained |
| **Groundnut** | `rust` | `Project-AgML/groundnut_leaf_disease_classification_2` | 226 | CC BY 4.0 | Field | Retained |
| **Groundnut** | `healthy` | `Project-AgML/groundnut_leaf_disease_classification_2` | 929 | CC BY 4.0 | Field | Retained (+5 `field_eval`) |
| **Groundnut** | `nutrition_deficiency` | `Project-AgML/groundnut_leaf_disease_classification_2` | 327 | CC BY 4.0 | Field | Retained |
| **Chilli** | `cercospora_leaf_spot` | `Project-AgML/COLD_chili_leaf_disease_classification` | 152 | CC BY 4.0 | Field | Retained |
| **Chilli** | `healthy` | `Project-AgML/COLD_chili_leaf_disease_classification` | 69 | CC BY 4.0 | Field | Retained (+6 `field_eval`) |
| **Chilli** | `mites_and_thrips` | `Project-AgML/COLD_chili_leaf_disease_classification` | 107 | CC BY 4.0 | Field | Retained |
| **Chilli** | `nutritional_deficiency` | `Project-AgML/COLD_chili_leaf_disease_classification` | 102 | CC BY 4.0 | Field | Retained |
| **Chilli** | `powdery_mildew` | `Project-AgML/COLD_chili_leaf_disease_classification` | 101 | CC BY 4.0 | Field | Retained |
| **Chilli** | `leaf_curl_virus` / `anthracnose` | `DigiGreen/Crop_Disease_Images` | 44 / 8 | CC BY 4.0 | Field | Kept in `field_eval` only (too small for main train split) |
| **Radish** | `black_leaf_spot` | `Project-AgML/radish_leaf_disease_classification` | 526 | CC BY 4.0 | Field | Retained |
| **Radish** | `downy_mildew` | `Project-AgML/radish_leaf_disease_classification` | 591 | CC BY 4.0 | Field | Retained |
| **Radish** | `mosaic_virus` | `Project-AgML/radish_leaf_disease_classification` | 548 | CC BY 4.0 | Field | Retained |
| **Radish** | `healthy` | `Project-AgML/radish_leaf_disease_classification` | 607 | CC BY 4.0 | Field | Retained (+2 `field_eval`) |
| **Radish** | `flea_beetle` | `Project-AgML/radish_leaf_disease_classification` | 467 | CC BY 4.0 | Field | Retained |

---

## 3. Split Summary (70% Train / 15% Val / 15% Test)

- **Total Verified Main Dataset**: **18,644 images** across 5 crops and 24 classes.
  - **Train**: `13,052` (70.01%)
  - **Validation**: `2,795` (14.99%)
  - **Test**: `2,797` (15.00%)
- **Separate Field Evaluation Set (`DigiGreen/Crop_Disease_Images`)**: **110 images** across 11 crop/disease combinations.
- **Manifests**:
  - `ai_engine/datasets/manifests/master_manifest.csv`
  - `ai_engine/datasets/manifests/train_manifest.csv`
  - `ai_engine/datasets/manifests/val_manifest.csv`
  - `ai_engine/datasets/manifests/test_manifest.csv`
  - `ai_engine/datasets/manifests/field_eval_manifest.csv`
