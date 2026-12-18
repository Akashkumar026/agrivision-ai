"""Dataset loading, verification, and transforms for AgriVision AI."""

from __future__ import annotations

import csv
from collections import Counter
from pathlib import Path
from typing import Any

import torch
from PIL import Image, ImageOps
from torch.utils.data import Dataset
from torchvision import transforms

from config import BASE_DIR, TrainConfig


def build_transforms(cfg: TrainConfig, is_train: bool) -> transforms.Compose:
    """Build deterministic eval transforms or realistic training augmentations."""
    if is_train:
        return transforms.Compose([
            transforms.RandomResizedCrop(
                cfg.input_size, scale=(0.82, 1.0), ratio=(0.9, 1.1)
            ),
            transforms.RandomHorizontalFlip(p=0.5),
            transforms.RandomRotation(degrees=12),
            transforms.ColorJitter(brightness=0.15, contrast=0.15),
            transforms.ToTensor(),
            transforms.Normalize(mean=cfg.mean, std=cfg.std),
        ])
    return transforms.Compose([
        transforms.Resize((cfg.input_size, cfg.input_size)),
        transforms.ToTensor(),
        transforms.Normalize(mean=cfg.mean, std=cfg.std),
    ])


def load_manifest_rows(manifest_path: Path) -> list[dict[str, str]]:
    """Read manifest CSV and verify every referenced image file exists."""
    if not manifest_path.exists():
        raise FileNotFoundError(f"Manifest not found: {manifest_path}")
    with manifest_path.open("r", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    missing = [r["image_path"] for r in rows if not (BASE_DIR / r["image_path"]).exists()]
    if missing:
        raise FileNotFoundError(
            f"{len(missing)} images missing in {manifest_path.name}; first={missing[0]}"
        )
    return rows


def build_class_mapping(rows: list[dict[str, str]]) -> tuple[dict[str, int], dict[int, str]]:
    """Create deterministic sorted class_to_idx and idx_to_class mappings."""
    classes = sorted({f"{r['crop']}/{r['disease_class']}" for r in rows})
    class_to_idx = {cls_name: idx for idx, cls_name in enumerate(classes)}
    idx_to_class = {idx: cls_name for cls_name, idx in class_to_idx.items()}
    return class_to_idx, idx_to_class


def compute_class_weights(
    rows: list[dict[str, str]],
    class_to_idx: dict[str, int],
    max_weight: float = 10.0,
) -> torch.Tensor:
    """Compute inverse-frequency balanced class weights, capped for stability."""
    counts = Counter(class_to_idx[f"{r['crop']}/{r['disease_class']}"] for r in rows)
    total = sum(counts.values())
    num_classes = len(class_to_idx)
    raw_weights = [total / (num_classes * max(1, counts[i])) for i in range(num_classes)]
    mean_w = sum(raw_weights) / num_classes
    norm_weights = [min(max_weight, w / mean_w) for w in raw_weights]
    return torch.tensor(norm_weights, dtype=torch.float32)


class CropDiseaseDataset(Dataset):
    """PyTorch Dataset backed by a verified AgriVision AI CSV manifest."""

    def __init__(
        self,
        rows: list[dict[str, str]],
        class_to_idx: dict[str, int],
        transform: transforms.Compose,
    ) -> None:
        self.rows = rows
        self.class_to_idx = class_to_idx
        self.transform = transform

    def __len__(self) -> int:
        return len(self.rows)

    def __getitem__(self, idx: int) -> tuple[torch.Tensor, int, dict[str, Any]]:
        row = self.rows[idx]
        img_path = BASE_DIR / row["image_path"]
        label_name = f"{row['crop']}/{row['disease_class']}"
        label = self.class_to_idx.get(label_name, -1)
        with Image.open(img_path) as im:
            im = ImageOps.exif_transpose(im).convert("RGB")
            tensor = self.transform(im)
        meta = {
            "image_path": row["image_path"],
            "label_name": label_name,
            "dataset_source": row.get("dataset_source", ""),
            "domain": row.get("domain", ""),
        }
        return tensor, label, meta
