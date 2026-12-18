"""Independent evaluation of Priority 1 model (Test split, Field eval, Within-Crop, ECE calibration)."""

from __future__ import annotations

import csv
import json
import sys
from collections import Counter
from pathlib import Path
from typing import Any

import matplotlib
import numpy as np
import torch
import torch.nn.functional as F
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
    precision_recall_fscore_support,
)
from torch.utils.data import DataLoader

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

BASE_DIR = Path(__file__).resolve().parents[1]
TRAINING_DIR = BASE_DIR / "training"
if str(TRAINING_DIR) not in sys.path:
    sys.path.insert(0, str(TRAINING_DIR))

from config import MANIFESTS_DIR, TrainConfig  # noqa: E402
from dataset_loader import CropDiseaseDataset, build_transforms, load_manifest_rows  # noqa: E402
from model import build_mobilenet_v3_small  # noqa: E402
from utils import get_device, save_json  # noqa: E402

V2_CKPT_DIR = BASE_DIR / "training" / "outputs_v2" / "checkpoints"
V2_EVAL_DIR = BASE_DIR / "evaluation" / "v2_field_generalization"


def compute_ece(probs: np.ndarray, y_true: np.ndarray, n_bins: int = 10) -> float:
    """Expected Calibration Error (ECE)."""
    confs = np.max(probs, axis=1)
    preds = np.argmax(probs, axis=1)
    accs = (preds == y_true).astype(np.float32)
    bins = np.linspace(0.0, 1.0, n_bins + 1)
    ece = 0.0
    n = len(y_true)
    for i in range(n_bins):
        lo, hi = bins[i], bins[i + 1]
        mask = (confs > lo) & (confs <= hi) if i > 0 else (confs >= lo) & (confs <= hi)
        if np.any(mask):
            ece += (np.sum(mask) / n) * abs(float(accs[mask].mean()) - float(confs[mask].mean()))
    return round(float(ece), 5)


def collect_logits(model: torch.nn.Module, loader: DataLoader, device: torch.device) -> tuple[np.ndarray, np.ndarray, list[dict]]:
    model.eval()
    logits_all = []
    labels_all = []
    metas_all = []
    with torch.no_grad():
        for imgs, lbls, metas in loader:
            out = model(imgs.to(device))
            logits_all.append(out.cpu().numpy())
            labels_all.append(lbls.cpu().numpy())
            for i in range(len(lbls)):
                metas_all.append({
                    "image_path": metas["image_path"][i],
                    "label_name": metas["label_name"][i],
                    "dataset_source": metas["dataset_source"][i],
                })
    return np.concatenate(logits_all, axis=0), np.concatenate(labels_all, axis=0), metas_all


def main() -> None:
    V2_EVAL_DIR.mkdir(parents=True, exist_ok=True)
    ckpt = torch.load(V2_CKPT_DIR / "best_model_v2.pth", map_location="cpu", weights_only=False)
    cal = json.loads((V2_CKPT_DIR / "calibration.json").read_text(encoding="utf-8"))
    temp = float(cal["temperature_global"])
    class_to_idx: dict[str, int] = ckpt["class_to_idx"]
    idx_to_class = {int(v): k for k, v in class_to_idx.items()}
    cfg = TrainConfig(**ckpt["config"])
    device = get_device()

    model, _ = build_mobilenet_v3_small(len(class_to_idx), use_pretrained=False)
    model.load_state_dict(ckpt["model_state_dict"])
    model.to(device).eval()

    eval_tf = build_transforms(cfg, is_train=False)

    # 1. Untouched Test Split Evaluation
    test_rows = load_manifest_rows(MANIFESTS_DIR / "test_manifest.csv")
    test_ds = CropDiseaseDataset(test_rows, class_to_idx, eval_tf)
    test_loader = DataLoader(test_ds, batch_size=64, shuffle=False, num_workers=0)
    test_logits, test_labels, test_metas = collect_logits(model, test_loader, device)

    raw_probs = F.softmax(torch.tensor(test_logits), dim=1).numpy()
    cal_probs = F.softmax(torch.tensor(test_logits / temp), dim=1).numpy()
    test_preds = np.argmax(test_logits, axis=1)

    test_acc = float(accuracy_score(test_labels, test_preds))
    mp, mr, mf1, _ = precision_recall_fscore_support(test_labels, test_preds, average="macro", zero_division=0)
    wp, wr, wf1, _ = precision_recall_fscore_support(test_labels, test_preds, average="weighted", zero_division=0)
    ece_raw = compute_ece(raw_probs, test_labels)
    ece_cal = compute_ece(cal_probs, test_labels)

    names = [idx_to_class[i] for i in range(len(idx_to_class))]
    rep_dict = classification_report(test_labels, test_preds, target_names=names, output_dict=True, zero_division=0)
    with (V2_EVAL_DIR / "test_classification_report.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["class", "precision", "recall", "f1_score", "support"])
        for n in names:
            row = rep_dict[n]
            w.writerow([n, round(row["precision"], 4), round(row["recall"], 4), round(row["f1-score"], 4), int(row["support"])])

    cm = confusion_matrix(test_labels, test_preds)
    fig, ax = plt.subplots(figsize=(12, 10))
    im = ax.imshow(cm, cmap="Greens")
    plt.colorbar(im, ax=ax)
    ax.set_xticks(range(len(names)))
    ax.set_yticks(range(len(names)))
    ax.set_xticklabels(names, rotation=90, fontsize=7)
    ax.set_yticklabels(names, fontsize=7)
    ax.set_title(f"v2 Test Confusion Matrix (Acc={test_acc:.4f}, Macro F1={mf1:.4f})")
    plt.tight_layout()
    plt.savefig(V2_EVAL_DIR / "v2_confusion_matrix.png", dpi=150)
    plt.close(fig)

    # 2. Separate DigiGreen Field Evaluation (Global + Within-Crop)
    field_rows = load_manifest_rows(MANIFESTS_DIR / "field_eval_manifest.csv")
    field_ds = CropDiseaseDataset(field_rows, class_to_idx, eval_tf)
    field_loader = DataLoader(field_ds, batch_size=32, shuffle=False, num_workers=0)
    f_logits, f_labels, f_metas = collect_logits(model, field_loader, device)
    f_cal_probs = F.softmax(torch.tensor(f_logits / temp), dim=1).numpy()

    sup_global_ok = 0
    sup_within_ok = 0
    sup_total = 0
    by_class = {}
    failures = []
    ood_high_conf = 0
    ood_total = 0

    for i, meta in enumerate(f_metas):
        true_lbl = meta["label_name"]
        crop = true_lbl.split("/")[0]
        pred_global_idx = int(np.argmax(f_logits[i]))
        pred_global = idx_to_class[pred_global_idx]
        conf_cal = float(f_cal_probs[i, pred_global_idx])

        crop_indices = [idx for idx, name in idx_to_class.items() if name.startswith(crop + "/")]
        best_within_idx = max(crop_indices, key=lambda idx: float(f_logits[i, idx]))
        pred_within = idx_to_class[best_within_idx]

        # Compute within-crop calibrated softmax
        crop_logits = torch.tensor([f_logits[i, idx] for idx in crop_indices]) / temp
        crop_probs = F.softmax(crop_logits, dim=0).numpy()
        sorted_cp = np.sort(crop_probs)[::-1]
        within_margin = float(sorted_cp[0] - sorted_cp[1]) if len(sorted_cp) > 1 else float(sorted_cp[0])

        if true_lbl in class_to_idx:
            sup_total += 1
            entry = by_class.setdefault(true_lbl, {"support": 0, "global_ok": 0, "within_ok": 0, "preds_global": Counter(), "preds_within": Counter()})
            entry["support"] += 1
            entry["preds_global"][pred_global] += 1
            entry["preds_within"][pred_within] += 1
            if pred_global == true_lbl:
                sup_global_ok += 1
                entry["global_ok"] += 1
            if pred_within == true_lbl:
                sup_within_ok += 1
                entry["within_ok"] += 1
            else:
                if len(failures) < 12:
                    failures.append({
                        "image_path": meta["image_path"],
                        "true_label": true_lbl,
                        "pred_global": pred_global,
                        "pred_within_crop": pred_within,
                        "calibrated_global_conf": round(conf_cal, 4),
                        "within_margin": round(within_margin, 4),
                    })
        else:
            ood_total += 1
            if conf_cal >= 0.70:
                ood_high_conf += 1

    # Convert Counters cleanly
    by_class_clean = {
        k: {
            "support": v["support"],
            "global_correct": v["global_ok"],
            "within_crop_correct": v["within_ok"],
            "global_acc": round(v["global_ok"] / v["support"], 4),
            "within_crop_acc": round(v["within_ok"] / v["support"], 4),
            "top_global_preds": dict(v["preds_global"].most_common(3)),
            "top_within_preds": dict(v["preds_within"].most_common(3)),
        }
        for k, v in sorted(by_class.items())
    }

    report = {
        "model_version": "v2_domain_generalized",
        "temperature_global": temp,
        "test_split": {
            "samples": len(test_rows),
            "accuracy": round(test_acc, 4),
            "macro_precision": round(float(mp), 4),
            "macro_recall": round(float(mr), 4),
            "macro_f1": round(float(mf1), 4),
            "weighted_f1": round(float(wf1), 4),
            "ece_uncalibrated": ece_raw,
            "ece_calibrated": ece_cal,
        },
        "field_eval": {
            "total_samples": len(field_rows),
            "supported_samples": sup_total,
            "supported_global_correct": sup_global_ok,
            "supported_global_accuracy": round(sup_global_ok / max(1, sup_total), 4),
            "supported_within_crop_correct": sup_within_ok,
            "supported_within_crop_accuracy": round(sup_within_ok / max(1, sup_total), 4),
            "ood_samples": ood_total,
            "ood_high_calibrated_conf_ge_0_70": ood_high_conf,
            "per_class": by_class_clean,
            "sample_failures": failures,
        },
    }
    save_json(report, V2_EVAL_DIR / "v2_evaluation_report.json")
    print(json.dumps({
        "test_acc": report["test_split"]["accuracy"],
        "test_macro_f1": report["test_split"]["macro_f1"],
        "ece_raw": ece_raw,
        "ece_cal": ece_cal,
        "field_global": f"{sup_global_ok}/{sup_total} ({report['field_eval']['supported_global_accuracy']:.4f})",
        "field_within_crop": f"{sup_within_ok}/{sup_total} ({report['field_eval']['supported_within_crop_accuracy']:.4f})",
    }, indent=2))


if __name__ == "__main__":
    main()
