# AgriVision AI — Dataset Quality Report (Step 2)

## 1. Inspection Summary

- **Raw Main Images Inspected**: `18,867`
- **Verified Main Images Retained**: `18,644`
- **DigiGreen Target-Crop Images Inspected**: `236`
- **DigiGreen Verified Field Evaluation Images**: `110`
- **Total Excluded Files (Main + DigiGreen)**: `349`

### Exclusion Breakdown (`ai_engine/datasets/excluded/excluded_files.csv`)
| Exclusion Reason | Count | Description |
| :--- | :---: | :--- |
| `exact_duplicate` | 82 | Identical `SHA-256` file hash within the dataset |
| `extremely_blurred` | 146 | Laplacian blur variance `< 10.0` (unusable focus/smudge) |
| `unmapped_or_multilabel_digigreen` | 121 | Multi-label or non-target diagnoses in DigiGreen field set |
| `corrupted_image` | 0 | Unreadable or truncated image files |
| `too_small` | 0 | Images with `min(width, height) < 64` px |

---

## 2. Crop & Class Distribution

| Crop | Verified Images | Classes |
| :--- | :---: | :---: |
| **Tomato** | 8,384 | 5 |
| **Rice** | 3,936 | 4 |
| **Groundnut** | 3,054 | 5 |
| **Radish** | 2,739 | 5 |
| **Chilli** | 531 | 5 |

### Key Observations & Risks
1. **Class & Crop Imbalance**:
   - Tomato (`8,384`) has ~15.8× more images than Chilli (`531`), and `chilli/healthy` has only `69` images.
   - During Step 3 training, class-weighted loss / focal loss or balanced sampling will be required so Chilli and minority classes (`groundnut/rust`: `226`) are not dominated by Tomato.
2. **Domain Gap (Laboratory vs. Field)**:
   - Tomato training images from `Gunjan12r/plant-disease-detection` (PlantVillage) are **laboratory** images with uniform backgrounds, whereas Rice, Groundnut, Chilli, and Radish are predominantly **field** images.
   - Laboratory accuracy on Tomato **must not** be reported as field accuracy. The separate `field_eval_manifest.csv` (from `DigiGreen/Crop_Disease_Images`) provides an initial real-field sanity check.
3. **Zero-Leakage Verification**:
   - Near-duplicate / burst groups were identified using 64-bit `dHash` (`dup_group_id`) and assigned atomically to a single split.
   - Automated verification confirmed `0` missing files, `0` `dup_group_id` overlaps, and `0` `SHA-256` overlaps across `train`, `val`, and `test`.

---

## 3. Generated Charts
- `ai_engine/datasets/reports/class_distribution.png`
- `ai_engine/datasets/reports/split_distribution.png`
- `ai_engine/datasets/reports/dataset_summary.json`
