"""PyTorch Grad-CAM & Grad-CAM++ visual explanation verification (Priority 2).

Generates genuine gradient-weighted class activation maps from the last
convolutional layer (`model.features[-1]`) for test and field images, and
cross-checks analytical classifier-head Grad-CAM parity for offline Flutter.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import matplotlib
import numpy as np
import torch
import torch.nn.functional as F
from PIL import Image, ImageOps

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

BASE_DIR = Path(__file__).resolve().parents[1]
TRAINING_DIR = BASE_DIR / "training"
if str(TRAINING_DIR) not in sys.path:
    sys.path.insert(0, str(TRAINING_DIR))

from config import MANIFESTS_DIR, TrainConfig  # noqa: E402
from dataset_loader import build_transforms, load_manifest_rows  # noqa: E402
from model import build_mobilenet_v3_small  # noqa: E402

V2_CKPT_DIR = BASE_DIR / "training" / "outputs_v2" / "checkpoints"
GRADCAM_OUT_DIR = BASE_DIR / "gradcam" / "outputs"


class MobileNetGradCAM:
    """Computes exact Grad-CAM and Grad-CAM++ on `model.features[-1]`."""

    def __init__(self, model: torch.nn.Module) -> None:
        self.model = model
        self.model.eval()
        self.target_layer = model.features[-1]
        self._activations: torch.Tensor | None = None
        self._gradients: torch.Tensor | None = None
        self._fwd_hook = self.target_layer.register_forward_hook(self._save_act)
        self._bwd_hook = self.target_layer.register_full_backward_hook(self._save_grad)

    def _save_act(self, _module, _inp, out) -> None:
        self._activations = out.detach()

    def _save_grad(self, _module, _grad_in, grad_out) -> None:
        self._gradients = grad_out[0].detach()

    def compute(
        self, input_tensor: torch.Tensor, class_idx: int | None = None
    ) -> tuple[np.ndarray, np.ndarray, int, np.ndarray]:
        """Returns (gradcam_7x7, gradcam_pp_7x7, pred_idx, logits)."""
        self.model.zero_grad()
        x = input_tensor.clone().detach().requires_grad_(True)
        logits = self.model(x)
        target_idx = int(logits.argmax(dim=1).item()) if class_idx is None else int(class_idx)
        score = logits[0, target_idx]
        score.backward()

        acts = self._activations[0]  # (C, H, W) = (576, 7, 7)
        grads = self._gradients[0]   # (C, H, W)

        # Standard Grad-CAM
        weights_gc = grads.mean(dim=(1, 2), keepdim=True)
        cam_gc = F.relu((weights_gc * acts).sum(dim=0)).cpu().numpy()
        cam_gc = _normalize_map(cam_gc)

        # Grad-CAM++
        grads_sq = grads.pow(2)
        grads_cu = grads.pow(3)
        sum_acts_cu = (acts * grads_cu).sum(dim=(1, 2), keepdim=True)
        denom = 2.0 * grads_sq + sum_acts_cu
        denom = torch.where(denom != 0.0, denom, torch.ones_like(denom))
        alpha = grads_sq / denom
        pos_grads = F.relu(grads)
        weights_pp = (alpha * pos_grads).sum(dim=(1, 2), keepdim=True)
        cam_pp = F.relu((weights_pp * acts).sum(dim=0)).cpu().numpy()
        cam_pp = _normalize_map(cam_pp)

        return cam_gc, cam_pp, target_idx, logits.detach().cpu().numpy()[0]

    def close(self) -> None:
        self._fwd_hook.remove()
        self._bwd_hook.remove()


def _normalize_map(m: np.ndarray) -> np.ndarray:
    max_v = float(np.max(m))
    if max_v <= 1e-8:
        return np.zeros_like(m, dtype=np.float32)
    min_v = float(np.min(m))
    if max_v - min_v <= 1e-8:
        return np.zeros_like(m, dtype=np.float32)
    return ((m - min_v) / (max_v - min_v)).astype(np.float32)


def _analytical_head_gradcam(
    feat_nhwc: np.ndarray,
    logits: np.ndarray,
    class_idx: int,
    w1: np.ndarray,
    b1: np.ndarray,
    w2: np.ndarray,
    b2: np.ndarray,
) -> np.ndarray:
    """Exact mirror of offline Dart Grad-CAM for parity verification."""
    gap = feat_nhwc.mean(axis=(0, 1))  # (576,)
    h1 = w1 @ gap + b1                 # (1024,)
    # Hardswish derivative: x * clamp(x+3, 0, 6)/6
    d_hw = np.where(h1 <= -3.0, 0.0, np.where(h1 >= 3.0, 1.0, (2.0 * h1 + 3.0) / 6.0))
    d_a1 = w2[class_idx]               # (1024,)
    d_h1 = d_a1 * d_hw                 # (1024,)
    d_gap = w1.T @ d_h1                # (576,)
    weights = d_gap / 49.0
    cam = np.maximum(0.0, np.tensordot(feat_nhwc, weights, axes=([2], [0])))
    return _normalize_map(cam)


def render_comparison_panel(
    orig_rgb: np.ndarray,
    cam_pp_7x7: np.ndarray,
    title_top: str,
    out_path: Path,
) -> None:
    heat_up = np.asarray(
        Image.fromarray((cam_pp_7x7 * 255).astype(np.uint8)).resize(
            (orig_rgb.shape[1], orig_rgb.shape[0]), Image.Resampling.BILINEAR
        ),
        dtype=np.float32,
    ) / 255.0

    fig, axes = plt.subplots(1, 3, figsize=(11.5, 4.0))
    axes[0].imshow(orig_rgb)
    axes[0].set_title("Original Leaf Image", fontsize=10)
    axes[0].axis("off")

    axes[1].imshow(heat_up, cmap="jet", vmin=0.0, vmax=1.0)
    axes[1].set_title("Grad-CAM++ Activation", fontsize=10)
    axes[1].axis("off")

    axes[2].imshow(orig_rgb)
    axes[2].imshow(heat_up, cmap="jet", alpha=0.45, vmin=0.0, vmax=1.0)
    axes[2].set_title("Overlay (Influence != Segmentation)", fontsize=10)
    axes[2].axis("off")

    fig.suptitle(title_top, fontsize=11, fontweight="bold")
    plt.tight_layout()
    plt.savefig(out_path, dpi=150)
    plt.close(fig)


def main() -> None:
    GRADCAM_OUT_DIR.mkdir(parents=True, exist_ok=True)
    ckpt = torch.load(V2_CKPT_DIR / "best_model_v2.pth", map_location="cpu", weights_only=False)
    class_to_idx: dict[str, int] = ckpt["class_to_idx"]
    idx_to_class = {int(v): k for k, v in class_to_idx.items()}
    cfg = TrainConfig(**ckpt["config"])

    model, _ = build_mobilenet_v3_small(len(class_to_idx), use_pretrained=False)
    model.load_state_dict(ckpt["model_state_dict"])
    model.eval()

    # Extract exact head weights for parity check
    w1 = model.classifier[0].weight.detach().numpy()
    b1 = model.classifier[0].bias.detach().numpy()
    w2 = model.classifier[3].weight.detach().numpy()
    b2 = model.classifier[3].bias.detach().numpy()

    gcam = MobileNetGradCAM(model)
    eval_tf = build_transforms(cfg, is_train=False)

    test_rows = load_manifest_rows(MANIFESTS_DIR / "test_manifest.csv")
    field_rows = load_manifest_rows(MANIFESTS_DIR / "field_eval_manifest.csv")

    picked = []
    seen_crops = set()
    for r in test_rows:
        if r["crop"] not in seen_crops and "healthy" not in r["disease_class"]:
            seen_crops.add(r["crop"])
            picked.append(("test", r))
        if len(seen_crops) == 5:
            break
    # Add 2 field examples (one correct rice/leaf_blast and one domain-shifted tomato)
    for r in field_rows:
        if f"{r['crop']}/{r['disease_class']}" == "rice/leaf_blast":
            picked.append(("field", r))
            break
    for r in field_rows:
        if f"{r['crop']}/{r['disease_class']}" == "tomato/early_blight":
            picked.append(("field", r))
            break

    parity_diffs = []
    summary_items = []
    for i, (tag, row) in enumerate(picked):
        img_path = BASE_DIR / row["image_path"]
        with Image.open(img_path) as im:
            im_rgb = ImageOps.exif_transpose(im).convert("RGB")
            vis_rgb = np.asarray(im_rgb.resize((224, 224), Image.Resampling.BILINEAR))
            tensor = eval_tf(im_rgb).unsqueeze(0)

        cam_gc, cam_pp, pred_idx, logits = gcam.compute(tensor)
        with torch.no_grad():
            fmap_nchw = model.features(tensor)[0].numpy()
        fmap_nhwc = np.transpose(fmap_nchw, (1, 2, 0))
        cam_analytical = _analytical_head_gradcam(fmap_nhwc, logits, pred_idx, w1, b1, w2, b2)
        max_diff = float(np.max(np.abs(cam_gc - cam_analytical)))
        parity_diffs.append(max_diff)

        out_png = GRADCAM_OUT_DIR / f"gradcam_{i+1}_{tag}_{row['crop']}_{row['disease_class']}.png"
        true_lbl = f"{row['crop']}/{row['disease_class']}"
        pred_lbl = idx_to_class[pred_idx]
        render_comparison_panel(
            vis_rgb,
            cam_pp,
            f"[{tag.upper()}] True: {true_lbl} | Pred: {pred_lbl}",
            out_png,
        )
        summary_items.append({
            "split": tag,
            "image_path": row["image_path"],
            "true_label": true_lbl,
            "pred_label": pred_lbl,
            "gradcam_pytorch_vs_analytical_max_diff": round(max_diff, 7),
            "output_png": str(out_png.relative_to(BASE_DIR)),
        })

    gcam.close()
    report = {
        "layer": "model.features[-1]",
        "feature_map_shape": [7, 7, 576],
        "max_analytical_parity_diff": float(max(parity_diffs)),
        "examples": summary_items,
    }
    (GRADCAM_OUT_DIR / "gradcam_summary.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(f"Grad-CAM++ generated {len(summary_items)} panels | max_analytical_parity_diff={report['max_analytical_parity_diff']:.2e}")


if __name__ == "__main__":
    main()
