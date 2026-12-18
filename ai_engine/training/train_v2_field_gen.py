"""Priority 1 — Domain-Generalized Training + Validation Temperature Scaling Calibration."""

from __future__ import annotations

import csv
import json
import math
import time
from collections import Counter
from pathlib import Path

import matplotlib
import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F
from torch.utils.data import DataLoader, WeightedRandomSampler
from torchvision import transforms

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

from config import BASE_DIR, MANIFESTS_DIR, TrainConfig
from dataset_loader import CropDiseaseDataset, build_class_mapping, load_manifest_rows
from field_augmentations import FieldBackgroundAugmenter
from model import build_mobilenet_v3_small
from sklearn.metrics import accuracy_score, precision_recall_fscore_support
from utils import collect_environment_info, get_device, save_json, set_seed

V2_OUTPUTS_DIR = BASE_DIR / "training" / "outputs_v2"
V2_CHECKPOINTS_DIR = V2_OUTPUTS_DIR / "checkpoints"


def build_v2_transforms(cfg: TrainConfig, is_train: bool) -> transforms.Compose:
    if is_train:
        return transforms.Compose([
            FieldBackgroundAugmenter(prob=0.72),
            transforms.RandomResizedCrop(
                cfg.input_size, scale=(0.45, 1.0), ratio=(0.75, 1.33)
            ),
            transforms.RandomHorizontalFlip(p=0.5),
            transforms.RandomVerticalFlip(p=0.25),
            transforms.RandomRotation(degrees=24),
            transforms.RandomPerspective(distortion_scale=0.22, p=0.35),
            transforms.ColorJitter(brightness=0.28, contrast=0.28, saturation=0.22, hue=0.04),
            transforms.RandomApply([transforms.GaussianBlur(kernel_size=3, sigma=(0.1, 1.4))], p=0.25),
            transforms.ToTensor(),
            transforms.Normalize(mean=cfg.mean, std=cfg.std),
            transforms.RandomErasing(p=0.15, scale=(0.02, 0.10)),
        ])
    return transforms.Compose([
        transforms.Resize((cfg.input_size, cfg.input_size)),
        transforms.ToTensor(),
        transforms.Normalize(mean=cfg.mean, std=cfg.std),
    ])


def build_smoothed_sampler(
    rows: list[dict[str, str]],
    class_to_idx: dict[str, int],
    power: float = 0.55,
) -> WeightedRandomSampler:
    counts = Counter(class_to_idx[f"{r['crop']}/{r['disease_class']}"] for r in rows)
    weights = [
        1.0 / (max(1, counts[class_to_idx[f"{r['crop']}/{r['disease_class']}"]]) ** power)
        for r in rows
    ]
    return WeightedRandomSampler(weights=weights, num_samples=len(rows), replacement=True)


def fit_temperature_scaling(logits: np.ndarray, labels: np.ndarray) -> float:
    """Fit positive temperature scalar T minimizing NLL on held-out validation logits."""
    logits_t = torch.tensor(logits, dtype=torch.float32)
    labels_t = torch.tensor(labels, dtype=torch.long)
    log_temp = nn.Parameter(torch.zeros(1, dtype=torch.float32))
    optimizer = torch.optim.LBFGS([log_temp], lr=0.05, max_iter=80)

    def closure() -> torch.Tensor:
        optimizer.zero_grad()
        temp = torch.exp(log_temp).clamp(0.1, 10.0)
        loss = F.cross_entropy(logits_t / temp, labels_t)
        loss.backward()
        return loss

    optimizer.step(closure)
    fitted = float(torch.exp(log_temp).clamp(0.1, 10.0).item())
    return round(fitted, 4)


def run_epoch(
    model: nn.Module,
    loader: DataLoader,
    criterion: nn.Module,
    device: torch.device,
    optimizer: torch.optim.Optimizer | None = None,
) -> tuple[float, list[int], list[int], np.ndarray]:
    is_train = optimizer is not None
    model.train(is_train)
    total_loss = 0.0
    total_samples = 0
    y_true: list[int] = []
    y_pred: list[int] = []
    all_logits: list[np.ndarray] = []

    with torch.set_grad_enabled(is_train):
        for images, labels, _ in loader:
            images = images.to(device)
            labels = labels.to(device)
            if is_train:
                optimizer.zero_grad()
            logits = model(images)
            loss = criterion(logits, labels)
            if is_train:
                loss.backward()
                optimizer.step()

            bs = images.size(0)
            total_loss += loss.item() * bs
            total_samples += bs
            preds = torch.argmax(logits, dim=1)
            y_true.extend(labels.cpu().tolist())
            y_pred.extend(preds.cpu().tolist())
            if not is_train:
                all_logits.append(logits.detach().cpu().numpy())

    avg_loss = total_loss / max(1, total_samples)
    logits_arr = np.concatenate(all_logits, axis=0) if all_logits else np.empty((0, 0))
    return avg_loss, y_true, y_pred, logits_arr


def main() -> None:
    cfg = TrainConfig(
        num_epochs=8,
        batch_size=64,
        learning_rate=6e-4,
        weight_decay=2e-4,
        max_class_weight=3.0,
        random_seed=42,
        num_workers=4,
    )
    set_seed(cfg.random_seed)
    device = get_device()
    env_info = collect_environment_info(device)

    V2_OUTPUTS_DIR.mkdir(parents=True, exist_ok=True)
    V2_CHECKPOINTS_DIR.mkdir(parents=True, exist_ok=True)

    train_rows = load_manifest_rows(MANIFESTS_DIR / "train_manifest.csv")
    val_rows = load_manifest_rows(MANIFESTS_DIR / "val_manifest.csv")
    class_to_idx, idx_to_class = build_class_mapping(train_rows)

    train_ds = CropDiseaseDataset(train_rows, class_to_idx, build_v2_transforms(cfg, True))
    val_ds = CropDiseaseDataset(val_rows, class_to_idx, build_v2_transforms(cfg, False))

    sampler = build_smoothed_sampler(train_rows, class_to_idx, power=0.55)
    train_loader = DataLoader(
        train_ds,
        batch_size=cfg.batch_size,
        sampler=sampler,
        num_workers=cfg.num_workers,
        persistent_workers=(cfg.num_workers > 0),
    )
    val_loader = DataLoader(
        val_ds,
        batch_size=cfg.batch_size,
        shuffle=False,
        num_workers=cfg.num_workers,
        persistent_workers=(cfg.num_workers > 0),
    )

    model, weight_label = build_mobilenet_v3_small(cfg.num_classes, use_pretrained=True)
    # Increase classifier dropout slightly for domain regularization
    for m in model.classifier:
        if isinstance(m, nn.Dropout):
            m.p = 0.30
    model = model.to(device)

    criterion = nn.CrossEntropyLoss(label_smoothing=0.05)
    optimizer = torch.optim.AdamW(model.parameters(), lr=cfg.learning_rate, weight_decay=cfg.weight_decay)
    scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, T_max=cfg.num_epochs, eta_min=1e-5)

    save_json({**cfg.to_dict(), "augmentation": "FieldBackgroundAugmenter+MultiScale+LabelSmooth0.05"}, V2_OUTPUTS_DIR / "train_config.json")
    save_json(class_to_idx, V2_CHECKPOINTS_DIR / "class_to_idx.json")
    save_json({str(k): v for k, v in idx_to_class.items()}, V2_CHECKPOINTS_DIR / "idx_to_class.json")
    save_json(
        {"input_size": cfg.input_size, "mean": list(cfg.mean), "std": list(cfg.std), "color_space": "RGB"},
        V2_CHECKPOINTS_DIR / "preprocessing_config.json",
    )
    save_json({**env_info, "pretrained_weights": weight_label}, V2_CHECKPOINTS_DIR / "environment_info.json")

    best_f1 = -1.0
    best_epoch = 0
    best_val_logits = np.empty((0, cfg.num_classes))
    best_val_labels = np.empty((0,))
    history: list[dict] = []
    start_all = time.perf_counter()

    for epoch in range(1, cfg.num_epochs + 1):
        t0 = time.perf_counter()
        lr_now = optimizer.param_groups[0]["lr"]
        tr_loss, tr_y, tr_p, _ = run_epoch(model, train_loader, criterion, device, optimizer)
        val_loss, val_y, val_p, val_logits = run_epoch(model, val_loader, criterion, device, None)
        scheduler.step()

        tr_acc = accuracy_score(tr_y, tr_p)
        val_acc = accuracy_score(val_y, val_p)
        val_prec, val_rec, val_f1, _ = precision_recall_fscore_support(
            val_y, val_p, average="macro", zero_division=0
        )
        ep_sec = time.perf_counter() - t0
        row = {
            "epoch": epoch,
            "lr": round(lr_now, 6),
            "train_loss": round(tr_loss, 5),
            "train_acc": round(tr_acc, 5),
            "val_loss": round(val_loss, 5),
            "val_acc": round(val_acc, 5),
            "val_macro_precision": round(float(val_prec), 5),
            "val_macro_recall": round(float(val_rec), 5),
            "val_macro_f1": round(float(val_f1), 5),
            "seconds": round(ep_sec, 2),
        }
        history.append(row)
        print(
            f"[Epoch {epoch}/{cfg.num_epochs}] tr_loss={tr_loss:.4f} tr_acc={tr_acc:.4f} | "
            f"val_loss={val_loss:.4f} val_acc={val_acc:.4f} val_f1={val_f1:.4f} ({ep_sec:.1f}s)",
            flush=True,
        )

        if val_f1 > best_f1:
            best_f1 = float(val_f1)
            best_epoch = epoch
            best_val_logits = val_logits
            best_val_labels = np.array(val_y, dtype=np.int64)
            torch.save(
                {
                    "epoch": epoch,
                    "model_state_dict": model.state_dict(),
                    "val_macro_f1": best_f1,
                    "val_acc": float(val_acc),
                    "class_to_idx": class_to_idx,
                    "idx_to_class": idx_to_class,
                    "config": cfg.to_dict(),
                },
                V2_CHECKPOINTS_DIR / "best_model_v2.pth",
            )

    total_sec = time.perf_counter() - start_all

    # Fit Temperature Scaling strictly on validation logits (no test/field leakage)
    temp_global = fit_temperature_scaling(best_val_logits, best_val_labels)
    calibration = {
        "fitted_on": "val_manifest.csv",
        "val_samples": int(len(best_val_labels)),
        "temperature_global": temp_global,
        "best_epoch": best_epoch,
        "best_val_macro_f1": round(best_f1, 5),
        "training_duration_seconds": round(total_sec, 2),
    }
    save_json(calibration, V2_CHECKPOINTS_DIR / "calibration.json")
    save_json(calibration, V2_OUTPUTS_DIR / "training_summary.json")

    with (V2_OUTPUTS_DIR / "epoch_log.csv").open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=list(history[0].keys()))
        writer.writeheader()
        writer.writerows(history)

    epochs = [h["epoch"] for h in history]
    fig, ax = plt.subplots(figsize=(7, 4.5))
    ax.plot(epochs, [h["train_acc"] for h in history], marker="o", label="Train Acc", color="#1B5E20")
    ax.plot(epochs, [h["val_acc"] for h in history], marker="s", label="Val Acc", color="#C5A059")
    ax.plot(epochs, [h["val_macro_f1"] for h in history], marker="^", label="Val Macro F1", color="#4F5B4F")
    ax.set_xlabel("Epoch")
    ax.set_ylabel("Score")
    ax.set_title("Priority 1 Domain-Generalized Training Progress")
    ax.legend()
    ax.grid(alpha=0.25)
    plt.tight_layout()
    plt.savefig(V2_OUTPUTS_DIR / "v2_training_curve.png", dpi=150)
    plt.close(fig)

    print(f"DONE v2 training in {total_sec:.1f}s | best_epoch={best_epoch} | best_val_f1={best_f1:.4f} | T={temp_global}")


if __name__ == "__main__":
    main()
