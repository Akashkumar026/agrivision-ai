# AgriVision AI — Dataset Licences & Attribution (Step 2)

All datasets used in Step 2 were verified from their official repository metadata before downloading.

| Source ID | Repository / URL | Verified Licence | Usage & Attribution Notes |
| :--- | :--- | :--- | :--- |
| `leafnet75_rice` | https://huggingface.co/datasets/LeafNet75/Rice-Disease-Classification-Dataset | **Apache-2.0** | Permissive commercial & research use with attribution and licence notice. |
| `gunjan12r_plantvillage_tomato` | https://huggingface.co/datasets/Gunjan12r/plant-disease-detection | **MIT** | Permissive use with copyright & permission notice. *(Note: Upstream PlantVillage on Kaggle is CC BY-NC-SA 4.0.)* |
| `agml_groundnut` | https://huggingface.co/datasets/Project-AgML/groundnut_leaf_disease_classification_2 | **CC BY 4.0** | Share and adapt for any purpose with attribution to Project-AgML / original creators. |
| `agml_cold_chilli` | https://huggingface.co/datasets/Project-AgML/COLD_chili_leaf_disease_classification | **CC BY 4.0** | Share and adapt for any purpose with attribution to Project-AgML / original creators. |
| `agml_radish` | https://huggingface.co/datasets/Project-AgML/radish_leaf_disease_classification | **CC BY 4.0** | Share and adapt for any purpose with attribution to Project-AgML / original creators. |
| `digigreen_india` | https://huggingface.co/datasets/DigiGreen/Crop_Disease_Images | **CC BY 4.0** | Share and adapt for any purpose with attribution to DigiGreen. |

### Investigated Sources Not Downloaded
- **Kaggle PlantVillage** (`abdallahalidev/plantvillage-dataset`): `CC BY-NC-SA 4.0` (Non-Commercial; requires Kaggle API token).
- **Mendeley Multi-Crop Disease Dataset** (`10.17632/6243z8r6t6.1`): `CC BY 4.0` (programmatic file download returned `HTTP 403 Forbidden`; requires manual browser download if needed later).
- **Project-AgML Tomato Object Detection** (`Project-AgML/tomato_disease_detection`): `CC BY 4.0` (skipped because its 3 classes—Bacterial Wilt, Gray Mold, Viral—do not match the 5 target Tomato classes).
