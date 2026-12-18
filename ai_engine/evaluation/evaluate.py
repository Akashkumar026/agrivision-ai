"""Independent evaluation script for AgriVision AI (Step 3: Test, Field, Confidence)."""

from __future__ import annotations

import csv
import json
import sys
from collections import Counter, defaultdict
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

from config import (  # noqa: E402
    CHECKPOINTS_DIR,
    EVAL_DIR,
    FIELD_EVAL_DIR,
    MANIFESTS_DIR,
    TrainConfig,
)
from dataset_loader import (  # noqa: E402
    CropDiseaseDataset,
    build_transforms,
    load_manifest_rows,
)
from model import build_mobilenet_v3_small  # noqa: E402
from utils import get_device, save_json  # noqa: E402


def _predict_dataset(
    model: torch.nn.Module,
    loader: DataLoader,
    device: torch.device,
) -> list[dict[str, Any]]:
    model.eval()
    results: list[dict[str, Any]] = []
    with torch.no_grad():
        for images, labels, metas in loader:
            images = images.to(device)
            logits = model(images)
            probs = F.softmax(logits, dim=1).cpu().numpy()
            top2_idx = np.argsort(-probs, axis=1)[:, :2]
            for i in range(len(labels)):
                p_vec = probs[i]
                pred_idx = int(top2_idx[i, 0])
                second_idx = int(top2_idx[i, 1])
                results.append({
                    "image_path": metas["image_path"][i],
                    "label_name": metas["label_name"][i],
                    "dataset_source": metas["dataset_source"][i],
                    "domain": metas["domain"][i],
                    "true_idx": int(labels[i]),
                    "pred_idx": pred_idx,
                    "confidence": float(p_vec[pred_idx]),
                    "second_idx": second_idx,
                    "second_confidence": float(p_vec[second_idx]),
                    "margin": float(p_vec[pred_idx] - p_vec[second_idx]),
                })
    return results


def _plot_confusion_matrix(
    y_true: list[int],
    y_pred: list[int],
    labels: list[str],
    out_path: Path,
    title: str,
) -> None:
    cm = confusion_matrix(y_true, y_pred, labels=list(range(len(labels))))
    fig_size = max(8, len(labels) * 0.45)
    fig, ax = plt.subplots(figsize=(fig_size, fig_size * 0.88))
    im = ax.imshow(cm, interpolation="nearest", cmap="Greens")
    ax.figure.colorbar(im, ax=ax, fraction=0.046, pad=0.04)
    ax.set(
        xticks=np.arange(len(labels)),
        yticks=np.arange(len(labels)),
        xticklabels=labels,
        yticklabels=labels,
        title=title,
        ylabel="True Label",
        xlabel="Predicted Label",
    )
    plt.setp(ax.get_xticklabels(), rotation=45, ha="right", rotation_mode="anchor", fontsize=7)
    plt.setp(ax.get_yticklabels(), fontsize=7)
    thresh = cm.max() / 2.0 if cm.max() > 0 else 0.5
    for i in range(cm.shape[0]):
        for j in range(cm.shape[1]):
            if cm[i, j] > 0:
                ax.text(
                    j, i, str(cm[i, j]),
                    ha="center", va="center", fontsize=6,
                    color="white" if cm[i, j] > thresh else "black",
                )
    plt.tight_layout()
    plt.savefig(out_path, dpi=150)
    plt.close(fig)


def _summarize_confidence(confs: list[float]) -> dict[str, float]:
    if not confs:
        return {"count": 0}
    arr = np.array(confs, dtype=np.float64)
    return {
        "count": int(len(arr)),
        "mean": round(float(np.mean(arr)), 4),
        "median": round(float(np.median(arr)), 4),
        "std": round(float(np.std(arr)), 4),
        "p10": round(float(np.percentile(arr, 10)), 4),
        "p25": round(float(np.percentile(arr, 25)), 4),
        "p75": round(float(np.percentile(arr, 75)), 4),
        "p90": round(float(np.percentile(arr, 90)), 4),
        "min": round(float(np.min(arr)), 4),
        "max": round(float(np.max(arr)), 4),
    }


def _plot_confidence_histogram(
    correct_confs: list[float],
    wrong_confs: list[float],
    ood_confs: list[float],
    out_path: Path,
) -> None:
    fig, ax = plt.subplots(figsize=(8, 4.8))
    bins = np.linspace(0.0, 1.0, 21)
    if correct_confs:
        ax.hist(correct_confs, bins=bins, alpha=0.65, label=f"Test Correct (n={len(correct_confs)})", color="#1B5E20", density=True)
    if wrong_confs:
        ax.hist(wrong_confs, bins=bins, alpha=0.75, label=f"Test Incorrect (n={len(wrong_confs)})", color="#C5A059", density=True)
    if ood_confs:
        ax.hist(ood_confs, bins=bins, alpha=0.55, label=f"Field Unsupported/OOD (n={len(ood_confs)})", color="#B71C1C", density=True)
    ax.set_xlabel("Max Softmax Probability (Un-calibrated Confidence)")
    ax.set_ylabel("Density")
    ax.set_title("Confidence Distribution: Test Correct vs Incorrect vs Field OOD")
    ax.legend()
    ax.grid(alpha=0.25)
    plt.tight_layout()
    plt.savefig(out_path, dpi=150)
    plt.close(fig)


def evaluate() -> None:
    EVAL_DIR.mkdir(parents=True, exist_ok=True)
    FIELD_EVAL_DIR.mkdir(parents=True, exist_ok=True)

    ckpt_path = CHECKPOINTS_DIR / "best_model.pth"
    if not ckpt_path.exists():
        raise FileNotFoundError(f"Best checkpoint not found: {ckpt_path}")

    device = get_device()
    ckpt = torch.load(ckpt_path, map_location=device, weights_only=False)
    class_to_idx: dict[str, int] = ckpt["class_to_idx"]
    idx_to_class: dict[int, str] = {int(k): v for k, v in ckpt["idx_to_class"].items()}
    cfg_dict = ckpt["config"]
    cfg = TrainConfig(**cfg_dict)

    model, _ = build_mobilenet_v3_small(num_classes=len(class_to_idx), use_pretrained=False)
    model.load_state_dict(ckpt["model_state_dict"])
    model = model.to(device)
    model.eval()

    eval_tf = build_transforms(cfg, is_train=False)

    # ------------------------------------------------------------------
    # 1. Untouched Test Split Evaluation
    # ------------------------------------------------------------------
    print("=== 1. Evaluating on untouched test_manifest.csv ===")
    test_rows = load_manifest_rows(MANIFESTS_DIR / "test_manifest.csv")
    test_ds = CropDiseaseDataset(test_rows, class_to_idx, eval_tf)
    test_loader = DataLoader(test_ds, batch_size=cfg.batch_size, shuffle=False, num_workers=0)
    test_preds = _predict_dataset(model, test_loader, device)

    y_true = [r["true_idx"] for r in test_preds]
    y_pred = [r["pred_idx"] for r in test_preds]
    ordered_labels = [idx_to_class[i] for i in range(len(idx_to_class))]

    test_acc = float(accuracy_score(y_true, y_pred))
    macro_p, macro_r, macro_f1, _ = precision_recall_fscore_support(
        y_true, y_pred, average="macro", zero_division=0
    )
    weighted_p, weighted_r, weighted_f1, _ = precision_recall_fscore_support(
        y_true, y_pred, average="weighted", zero_division=0
    )

    rep_dict = classification_report(
        y_true,
        y_pred,
        labels=list(range(len(ordered_labels))),
        target_names=ordered_labels,
        output_dict=True,
        zero_division=0,
    )

    rep_csv = EVAL_DIR / "classification_report.csv"
    with rep_csv.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(
            f, fieldnames=["class_name", "precision", "recall", "f1_score", "support"]
        )
        writer.writeheader()
        for cls_name in ordered_labels:
            m = rep_dict[cls_name]
            writer.writerow({
                "class_name": cls_name,
                "precision": round(float(m["precision"]), 4),
                "recall": round(float(m["recall"]), 4),
                "f1_score": round(float(m["f1-score"]), 4),
                "support": int(m["support"]),
            })

    _plot_confusion_matrix(
        y_true,
        y_pred,
        ordered_labels,
        EVAL_DIR / "confusion_matrix.png",
        f"Test Set Confusion Matrix (n={len(test_preds)}, Acc={test_acc:.4f})",
    )

    metrics_out = {
        "checkpoint_path": str(ckpt_path.relative_to(BASE_DIR)).replace("\\", "/"),
        "best_epoch": ckpt["epoch"],
        "test_samples": len(test_preds),
        "accuracy": round(test_acc, 4),
        "macro_precision": round(float(macro_p), 4),
        "macro_recall": round(float(macro_r), 4),
        "macro_f1": round(float(macro_f1), 4),
        "weighted_precision": round(float(weighted_p), 4),
        "weighted_recall": round(float(weighted_r), 4),
        "weighted_f1": round(float(weighted_f1), 4),
        "per_class": {
            cls_name: {
                "precision": round(float(rep_dict[cls_name]["precision"]), 4),
                "recall": round(float(rep_dict[cls_name]["recall"]), 4),
                "f1_score": round(float(rep_dict[cls_name]["f1-score"]), 4),
                "support": int(rep_dict[cls_name]["support"]),
            }
            for cls_name in ordered_labels
        },
    }
    save_json(metrics_out, EVAL_DIR / "metrics.json")

    weakest = sorted(
        [(c, v["f1_score"], v["support"]) for c, v in metrics_out["per_class"].items()],
        key=lambda x: x[1],
    )[:5]
    eval_md = [
        "# Test Set Evaluation Summary",
        "",
        f"- **Checkpoint**: `{metrics_out['checkpoint_path']}` (Best Epoch `{ckpt['epoch']}`)",
        f"- **Test Samples**: `{len(test_preds)}`",
        f"- **Overall Accuracy**: `{test_acc:.4f}`",
        f"- **Macro Precision / Recall / F1**: `{macro_p:.4f}` / `{macro_r:.4f}` / `{macro_f1:.4f}`",
        f"- **Weighted Precision / Recall / F1**: `{weighted_p:.4f}` / `{weighted_r:.4f}` / `{weighted_f1:.4f}`",
        "",
        "## Lowest F1-Score Classes",
        "| Class | F1-Score | Support |",
        "| :--- | :---: | :---: |",
    ]
    for c, f1_v, sup in weakest:
        eval_md.append(f"| `{c}` | {f1_v:.4f} | {sup} |")
    (EVAL_DIR / "evaluation_summary.md").write_text("\n".join(eval_md) + "\n", encoding="utf-8")

    # ------------------------------------------------------------------
    # 2. Separate Field Evaluation (110 DigiGreen images)
    # ------------------------------------------------------------------
    print("=== 2. Evaluating on separate field_eval_manifest.csv ===")
    field_rows = load_manifest_rows(MANIFESTS_DIR / "field_eval_manifest.csv")
    field_ds = CropDiseaseDataset(field_rows, class_to_idx, eval_tf)
    field_loader = DataLoader(field_ds, batch_size=cfg.batch_size, shuffle=False, num_workers=0)
    field_preds = _predict_dataset(model, field_loader, device)

    supported = [r for r in field_preds if r["true_idx"] >= 0]
    unsupported = [r for r in field_preds if r["true_idx"] < 0]

    sup_y_true = [r["true_idx"] for r in supported]
    sup_y_pred = [r["pred_idx"] for r in supported]
    sup_acc = float(accuracy_score(sup_y_true, sup_y_pred)) if supported else 0.0
    sup_mp, sup_mr, sup_mf1, _ = precision_recall_fscore_support(
        sup_y_true, sup_y_pred, average="macro", zero_division=0
    )

    sup_by_class: dict[str, dict[str, Any]] = {}
    by_lbl = defaultdict(list)
    for r in supported:
        by_lbl[r["label_name"]].append(r)
    for lbl, items in sorted(by_lbl.items()):
        correct_n = sum(1 for x in items if x["true_idx"] == x["pred_idx"])
        pred_dist = Counter(idx_to_class[x["pred_idx"]] for x in items)
        sup_by_class[lbl] = {
            "support": len(items),
            "correct": correct_n,
            "accuracy": round(correct_n / len(items), 4),
            "mean_confidence": round(float(np.mean([x["confidence"] for x in items])), 4),
            "top_predictions": dict(pred_dist.most_common(3)),
        }

    ood_by_class: dict[str, dict[str, Any]] = {}
    ood_lbls = defaultdict(list)
    for r in unsupported:
        ood_lbls[r["label_name"]].append(r)
    for lbl, items in sorted(ood_lbls.items()):
        pred_dist = Counter(idx_to_class[x["pred_idx"]] for x in items)
        ood_by_class[lbl] = {
            "support": len(items),
            "mean_confidence": round(float(np.mean([x["confidence"] for x in items])), 4),
            "top_predictions": dict(pred_dist.most_common(3)),
        }

    field_metrics = {
        "total_field_images": len(field_preds),
        "supported_samples": len(supported),
        "unsupported_ood_samples": len(unsupported),
        "supported_accuracy": round(sup_acc, 4),
        "supported_macro_precision": round(float(sup_mp), 4),
        "supported_macro_recall": round(float(sup_mr), 4),
        "supported_macro_f1": round(float(sup_mf1), 4),
        "supported_per_class": sup_by_class,
        "unsupported_ood_summary": ood_by_class,
    }
    save_json(field_metrics, FIELD_EVAL_DIR / "field_metrics.json")

    with (FIELD_EVAL_DIR / "field_classification_report.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["class_name", "support", "correct", "accuracy", "mean_confidence"])
        w.writeheader()
        for lbl, d in sup_by_class.items():
            w.writerow({
                "class_name": lbl,
                "support": d["support"],
                "correct": d["correct"],
                "accuracy": d["accuracy"],
                "mean_confidence": d["mean_confidence"],
            })

    f_md = [
        "# Separate Field Evaluation Summary (DigiGreen India)",
        "",
        f"- **Total Field Images**: `{len(field_preds)}`",
        f"- **Supported Classes (exact match in 24-class model)**: `{len(supported)}` images across `{len(sup_by_class)}` classes",
        f"- **Unsupported / Out-of-Distribution Classes**: `{len(unsupported)}` images across `{len(ood_by_class)}` classes",
        f"- **Supported Accuracy**: `{sup_acc:.4f}`",
        "",
        "## Supported Field Classes",
        "| Class | Support | Correct | Accuracy | Mean Conf |",
        "| :--- | :---: | :---: | :---: | :---: |",
    ]
    for lbl, d in sup_by_class.items():
        f_md.append(f"| `{lbl}` | {d['support']} | {d['correct']} | {d['accuracy']:.4f} | {d['mean_confidence']:.4f} |")
    f_md.extend([
        "",
        "## Unsupported / Out-of-Distribution Field Classes",
        "| Field Label | Support | Mean Conf | Top Predicted Classes |",
        "| :--- | :---: | :---: | :--- |",
    ])
    for lbl, d in ood_by_class.items():
        f_md.append(f"| `{lbl}` | {d['support']} | {d['mean_confidence']:.4f} | `{d['top_predictions']}` |")
    (FIELD_EVAL_DIR / "field_evaluation_summary.md").write_text("\n".join(f_md) + "\n", encoding="utf-8")

    # ------------------------------------------------------------------
    # 3. Confidence & Uncertainty Analysis
    # ------------------------------------------------------------------
    print("=== 3. Running Confidence & Uncertainty Analysis ===")
    correct_confs = [r["confidence"] for r in test_preds if r["true_idx"] == r["pred_idx"]]
    wrong_confs = [r["confidence"] for r in test_preds if r["true_idx"] != r["pred_idx"]]
    ood_confs = [r["confidence"] for r in unsupported]

    _plot_confidence_histogram(
        correct_confs, wrong_confs, ood_confs, EVAL_DIR / "confidence_histogram.png"
    )

    wrong_sorted = sorted(
        [r for r in test_preds if r["true_idx"] != r["pred_idx"]],
        key=lambda x: x["confidence"],
        reverse=True,
    )
    low_conf_sorted = sorted(test_preds, key=lambda x: x["confidence"])

    conf_analysis = {
        "test_correct_confidence": _summarize_confidence(correct_confs),
        "test_incorrect_confidence": _summarize_confidence(wrong_confs),
        "field_supported_confidence": _summarize_confidence([r["confidence"] for r in supported]),
        "field_unsupported_ood_confidence": _summarize_confidence(ood_confs),
        "top_10_high_confidence_errors": [
            {
                "image_path": r["image_path"],
                "true_class": idx_to_class[r["true_idx"]],
                "predicted_class": idx_to_class[r["pred_idx"]],
                "confidence": round(r["confidence"], 4),
            }
            for r in wrong_sorted[:10]
        ],
        "top_10_lowest_confidence_test_cases": [
            {
                "image_path": r["image_path"],
                "true_class": idx_to_class[r["true_idx"]],
                "predicted_class": idx_to_class[r["pred_idx"]],
                "confidence": round(r["confidence"], 4),
                "second_class": idx_to_class[r["second_idx"]],
                "margin": round(r["margin"], 4),
            }
            for r in low_conf_sorted[:10]
        ],
    }
    save_json(conf_analysis, EVAL_DIR / "confidence_analysis.json")
    print(f"=== Evaluation Complete | Test Acc={test_acc:.4f} MacroF1={macro_f1:.4f} | Field Supported Acc={sup_acc:.4f} ===")


if __name__ == "__main__":
    evaluate()
