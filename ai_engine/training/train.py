"""Training pipeline for AgriVision AI (Step 3 — MobileNetV3-Small)."""

from __future__ import annotations

import csv
import time
from collections import Counter
from pathlib import Path

import matplotlib
import torch
import torch.nn as nn
from sklearn.metrics import accuracy_score, precision_recall_fscore_support
from torch.utils.data import DataLoader

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

from config import CHECKPOINTS_DIR, MANIFESTS_DIR, OUTPUTS_DIR, TrainConfig
from dataset_loader import (
    CropDiseaseDataset,
    build_class_mapping,
    build_transforms,
    compute_class_weights,
    load_manifest_rows,
)
from model import build_mobilenet_v3_small
from utils import collect_environment_info, get_device, save_json, set_seed


def _plot_training_curves(history: list[dict], out_dir: Path) -> None:
    epochs = [h["epoch"] for h in history]

    # 1. Loss curve
    fig, ax = plt.subplots(figsize=(7, 4.5))
    ax.plot(epochs, [h["train_loss"] for h in history], marker="o", label="Train Loss", color="#1B5E20")
    ax.plot(epochs, [h["val_loss"] for h in history], marker="s", label="Val Loss", color="#C5A059")
    ax.set_xlabel("Epoch")
    ax.set_ylabel("Cross-Entropy Loss")
    ax.set_title("Training vs Validation Loss")
    ax.legend()
    ax.grid(alpha=0.25)
    plt.tight_layout()
    plt.savefig(out_dir / "loss_curve.png", dpi=150)
    plt.close(fig)

    # 2. Accuracy curve
    fig, ax = plt.subplots(figsize=(7, 4.5))
    ax.plot(epochs, [h["train_acc"] for h in history], marker="o", label="Train Accuracy", color="#1B5E20")
    ax.plot(epochs, [h["val_acc"] for h in history], marker="s", label="Val Accuracy", color="#C5A059")
    ax.set_xlabel("Epoch")
    ax.set_ylabel("Accuracy")
    ax.set_title("Training vs Validation Accuracy")
    ax.set_ylim(0, 1.02)
    ax.legend()
    ax.grid(alpha=0.25)
    plt.tight_layout()
    plt.savefig(out_dir / "accuracy_curve.png", dpi=150)
    plt.close(fig)

    # 3. Precision / Recall / F1 history
    fig, ax = plt.subplots(figsize=(7, 4.5))
    ax.plot(epochs, [h["val_macro_precision"] for h in history], marker="o", label="Val Macro Precision")
    ax.plot(epochs, [h["val_macro_recall"] for h in history], marker="^", label="Val Macro Recall")
    ax.plot(epochs, [h["val_macro_f1"] for h in history], marker="s", label="Val Macro F1", linewidth=2)
    ax.set_xlabel("Epoch")
    ax.set_ylabel("Score")
    ax.set_title("Validation Macro Precision, Recall & F1-Score")
    ax.set_ylim(0, 1.02)
    ax.legend()
    ax.grid(alpha=0.25)
    plt.tight_layout()
    plt.savefig(out_dir / "prf_curve.png", dpi=150)
    plt.close(fig)


def _plot_class_distribution(
    train_rows: list[dict[str, str]],
    val_rows: list[dict[str, str]],
    out_dir: Path,
) -> None:
    train_c = Counter(f"{r['crop']}/{r['disease_class']}" for r in train_rows)
    val_c = Counter(f"{r['crop']}/{r['disease_class']}" for r in val_rows)
    labels = sorted(train_c.keys())
    y = list(range(len(labels)))

    fig, ax = plt.subplots(figsize=(11, 7.5))
    ax.barh([i - 0.18 for i in y], [train_c[k] for k in labels], height=0.36, label="Train", color="#1B5E20")
    ax.barh([i + 0.18 for i in y], [val_c[k] for k in labels], height=0.36, label="Validation", color="#C5A059")
    ax.set_yticks(y)
    ax.set_yticklabels(labels, fontsize=8)
    ax.invert_yaxis()
    ax.set_xlabel("Image Count")
    ax.set_title("Train & Validation Class Distribution (24 Classes)")
    ax.legend()
    plt.tight_layout()
    plt.savefig(out_dir / "class_distribution.png", dpi=150)
    plt.close(fig)


def _run_epoch(
    model: nn.Module,
    loader: DataLoader,
    criterion: nn.Module,
    device: torch.device,
    optimizer: torch.optim.Optimizer | None = None,
) -> tuple[float, list[int], list[int]]:
    is_train = optimizer is not None
    model.train(is_train)
    total_loss = 0.0
    total_samples = 0
    y_true: list[int] = []
    y_pred: list[int] = []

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
            total_loss += float(loss.item()) * bs
            total_samples += bs
            preds = logits.argmax(dim=1)
            y_true.extend(labels.cpu().tolist())
            y_pred.extend(preds.cpu().tolist())

    avg_loss = total_loss / max(1, total_samples)
    return avg_loss, y_true, y_pred


def train() -> None:
    cfg = TrainConfig()
    set_seed(cfg.random_seed)
    device = get_device()
    env_info = collect_environment_info(device)

    OUTPUTS_DIR.mkdir(parents=True, exist_ok=True)
    CHECKPOINTS_DIR.mkdir(parents=True, exist_ok=True)

    print("=== 1. Loading & Verifying Train/Val Manifests ===")
    train_rows = load_manifest_rows(MANIFESTS_DIR / "train_manifest.csv")
    val_rows = load_manifest_rows(MANIFESTS_DIR / "val_manifest.csv")

    class_to_idx, idx_to_class = build_class_mapping(train_rows)
    val_classes = sorted({f"{r['crop']}/{r['disease_class']}" for r in val_rows})
    assert list(class_to_idx.keys()) == val_classes, "Train/Val class mismatch!"
    assert len(class_to_idx) == cfg.num_classes, (
        f"Expected {cfg.num_classes} classes, found {len(class_to_idx)}"
    )
    print(f"Verified train={len(train_rows)}, val={len(val_rows)}, classes={len(class_to_idx)}")

    train_ds = CropDiseaseDataset(train_rows, class_to_idx, build_transforms(cfg, is_train=True))
    val_ds = CropDiseaseDataset(val_rows, class_to_idx, build_transforms(cfg, is_train=False))

    train_loader = DataLoader(
        train_ds,
        batch_size=cfg.batch_size,
        shuffle=True,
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

    print("=== 2. Building MobileNetV3-Small ===")
    model, weight_label = build_mobilenet_v3_small(
        num_classes=cfg.num_classes, use_pretrained=cfg.use_pretrained
    )
    model = model.to(device)

    class_weights = (
        compute_class_weights(train_rows, class_to_idx, cfg.max_class_weight).to(device)
        if cfg.use_class_weights
        else None
    )
    criterion = nn.CrossEntropyLoss(weight=class_weights)
    optimizer = torch.optim.AdamW(
        model.parameters(), lr=cfg.learning_rate, weight_decay=cfg.weight_decay
    )
    scheduler = torch.optim.lr_scheduler.CosineAnnealingLR(
        optimizer, T_max=cfg.num_epochs, eta_min=1e-5
    )

    # Save configs & mappings
    save_json(cfg.to_dict(), OUTPUTS_DIR / "train_config.json")
    save_json(cfg.to_dict(), CHECKPOINTS_DIR / "train_config.json")
    save_json(
        {
            "input_size": cfg.input_size,
            "mean": list(cfg.mean),
            "std": list(cfg.std),
            "color_space": "RGB",
        },
        CHECKPOINTS_DIR / "preprocessing_config.json",
    )
    save_json(class_to_idx, CHECKPOINTS_DIR / "class_to_idx.json")
    save_json({str(k): v for k, v in idx_to_class.items()}, CHECKPOINTS_DIR / "idx_to_class.json")
    save_json({**env_info, "pretrained_weights": weight_label}, CHECKPOINTS_DIR / "environment_info.json")
    _plot_class_distribution(train_rows, val_rows, OUTPUTS_DIR)

    print(f"=== 3. Training on {device} (seed={cfg.random_seed}, weights={weight_label}) ===")
    history: list[dict] = []
    best_val_f1 = -1.0
    best_epoch = -1
    no_improve = 0
    total_start = time.time()

    log_csv = OUTPUTS_DIR / "epoch_log.csv"
    fieldnames = [
        "epoch",
        "lr",
        "train_loss",
        "train_acc",
        "val_loss",
        "val_acc",
        "val_macro_precision",
        "val_macro_recall",
        "val_macro_f1",
        "epoch_seconds",
    ]
    with log_csv.open("w", newline="", encoding="utf-8") as f:
        csv.DictWriter(f, fieldnames=fieldnames).writeheader()

    for epoch in range(1, cfg.num_epochs + 1):
        t0 = time.time()
        train_loss, y_tr_true, y_tr_pred = _run_epoch(
            model, train_loader, criterion, device, optimizer=optimizer
        )
        val_loss, y_va_true, y_va_pred = _run_epoch(
            model, val_loader, criterion, device, optimizer=None
        )
        scheduler.step()

        train_acc = float(accuracy_score(y_tr_true, y_tr_pred))
        val_acc = float(accuracy_score(y_va_true, y_va_pred))
        val_p, val_r, val_f1, _ = precision_recall_fscore_support(
            y_va_true, y_va_pred, average="macro", zero_division=0
        )
        ep_sec = round(time.time() - t0, 2)
        cur_lr = float(optimizer.param_groups[0]["lr"])

        row = {
            "epoch": epoch,
            "lr": round(cur_lr, 6),
            "train_loss": round(train_loss, 5),
            "train_acc": round(train_acc, 5),
            "val_loss": round(val_loss, 5),
            "val_acc": round(val_acc, 5),
            "val_macro_precision": round(float(val_p), 5),
            "val_macro_recall": round(float(val_r), 5),
            "val_macro_f1": round(float(val_f1), 5),
            "epoch_seconds": ep_sec,
        }
        history.append(row)
        with log_csv.open("a", newline="", encoding="utf-8") as f:
            csv.DictWriter(f, fieldnames=fieldnames).writerow(row)

        print(
            f"Epoch {epoch:02d}/{cfg.num_epochs} | "
            f"train_loss={train_loss:.4f} acc={train_acc:.4f} | "
            f"val_loss={val_loss:.4f} acc={val_acc:.4f} macro_f1={val_f1:.4f} | "
            f"{ep_sec:.1f}s",
            flush=True,
        )

        ckpt_payload = {
            "epoch": epoch,
            "model_state_dict": model.state_dict(),
            "class_to_idx": class_to_idx,
            "idx_to_class": idx_to_class,
            "config": cfg.to_dict(),
            "metrics": row,
        }
        torch.save(ckpt_payload, CHECKPOINTS_DIR / "last_model.pth")

        if float(val_f1) > best_val_f1:
            best_val_f1 = float(val_f1)
            best_epoch = epoch
            no_improve = 0
            torch.save(ckpt_payload, CHECKPOINTS_DIR / "best_model.pth")
            print(f"  -> Saved new best_model.pth (val_macro_f1={best_val_f1:.4f})", flush=True)
        else:
            no_improve += 1
            if no_improve >= cfg.early_stopping_patience:
                print(f"Early stopping triggered at epoch {epoch}.", flush=True)
                break

    total_sec = round(time.time() - total_start, 2)
    _plot_training_curves(history, OUTPUTS_DIR)
    save_json(
        {
            "best_epoch": best_epoch,
            "best_val_macro_f1": round(best_val_f1, 5),
            "total_epochs_run": len(history),
            "total_training_seconds": total_sec,
            "hardware": env_info,
        },
        OUTPUTS_DIR / "training_summary.json",
    )
    print(f"=== Training Complete in {total_sec:.1f}s | Best Epoch={best_epoch} (val_macro_f1={best_val_f1:.4f}) ===")


if __name__ == "__main__":
    train()
