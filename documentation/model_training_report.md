# AgriVision AI — Model Training Report (Step 3)

## 1. Dataset Verification Summary
Verified directly from Step 2 manifests (`ai_engine/datasets/manifests/`) and `dataset_summary.json` prior to training:
- **Crops (5)**: Rice, Tomato, Groundnut, Chilli, Radish
- **Verified Classes**: `24`
- **Main Dataset Total**: `18,644` images (`0` missing files, `0` SHA-256 or `dHash` group leaks across splits)
  - **Train (`train_manifest.csv`)**: `13,052`
  - **Validation (`val_manifest.csv`)**: `2,795`
  - **Test (`test_manifest.csv`)**: `2,797` (untouched during training/selection)
- **Separate Field Evaluation (`field_eval_manifest.csv`)**: `110` images (kept strictly isolated from training and model selection)

---

## 2. Model Architecture & Preprocessing
- **Backbone**: `torchvision.models.mobilenet_v3_small`
- **Pretrained Weights**: `IMAGENET1K_V1` (legitimately downloaded and hash-verified via `torchvision.models`)
- **Classifier Head**: Final `nn.Linear(in_features=1024, out_features=24)` replacing the 1000-class ImageNet head
- **Input Image Dimensions**: `224 × 224` RGB
- **Normalization**: ImageNet channel mean `(0.485, 0.456, 0.406)` and std `(0.229, 0.224, 0.225)`
- **Training-Only Augmentation**:
  - `RandomResizedCrop(224, scale=(0.82, 1.0), ratio=(0.9, 1.1))`
  - `RandomHorizontalFlip(p=0.5)`
  - `RandomRotation(degrees=12)`
  - `ColorJitter(brightness=0.15, contrast=0.15)`
- **Validation / Test / Field Evaluation Transform**: Deterministic `Resize((224, 224))` + `ToTensor()` + `Normalize()` only.

---

## 3. Training Configuration & Hardware
- **Batch Size**: `64` (`num_workers=4`, `persistent_workers=True`)
- **Optimizer**: `AdamW` (`lr=0.001`, `weight_decay=1e-4`)
- **Scheduler**: `CosineAnnealingLR` (`T_max=6`, `eta_min=1e-5`)
- **Loss Function**: Class-weighted `CrossEntropyLoss` (inverse-frequency balanced weights normalized to mean `1.0`, capped at `10.0`, justified by the `15.8×` crop imbalance between Tomato `8,384` and Chilli `531`)
- **Epochs Configured**: `6` (with early stopping `patience=3` on `val_macro_f1`)
- **Random Seed**: `42` (Python, NumPy, PyTorch, `PYTHONHASHSEED`)
- **Hardware & Environment**:
  - Device: `cpu` (`cuda_available=False`, `cpu_threads=10`)
  - Python `3.12.10`, PyTorch `2.15.0+cpu`, torchvision `0.29.2+cpu`, NumPy `2.5.5`, Pillow `13.0.0`, scikit-learn `1.10.0`, Matplotlib `3.11.2`
- **Actual Training Duration**: `1,139.23` seconds (~`18.99` minutes)

---

## 4. Measured Training History (`epoch_log.csv`)

| Epoch | LR | Train Loss | Train Acc | Val Loss | Val Acc | Val Macro Precision | Val Macro Recall | Val Macro F1 | Time (s) |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| 1 | 0.000934 | 0.70606 | 0.79382 | 0.54801 | 0.79571 | 0.75589 | 0.77104 | 0.73503 | 203.90 |
| 2 | 0.000753 | 0.34778 | 0.89733 | 0.27027 | 0.89302 | 0.86096 | 0.86536 | 0.85411 | 172.46 |
| 3 | 0.000505 | 0.28305 | 0.91741 | 0.28328 | 0.88193 | 0.83944 | 0.85211 | 0.83294 | 251.94 |
| 4 | 0.000258 | 0.18558 | 0.94039 | 0.22369 | 0.90447 | 0.88479 | 0.89026 | 0.88217 | 171.09 |
| 5 | 0.000076 | 0.13304 | 0.95188 | 0.17980 | 0.93059 | 0.89099 | 0.89391 | 0.89036 | 169.70 |
| **6** | **0.000010** | **0.10835** | **0.96016** | **0.16541** | **0.93631** | **0.90606** | **0.90444** | **0.90318** | **169.93** |

- **Best Checkpoint Selected**: Epoch `6` (`val_macro_f1 = 0.90318`, `val_acc = 0.93631`) saved at `ai_engine/training/outputs/checkpoints/best_model.pth`.
- **Training Visualizations**:
  - `ai_engine/training/outputs/loss_curve.png`
  - `ai_engine/training/outputs/accuracy_curve.png`
  - `ai_engine/training/outputs/prf_curve.png`
  - `ai_engine/training/outputs/class_distribution.png`

---

## 5. Reproducibility Instructions
```powershell
cd d:\vit 2\agrivision-ai\ai_engine
.\.venv\Scripts\python.exe -u training\train.py
```
All configuration, class mappings, preprocessing constants, and dependency versions are saved alongside the checkpoints in `ai_engine/training/outputs/checkpoints/`.
