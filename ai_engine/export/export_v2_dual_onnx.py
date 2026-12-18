"""Export Priority 1 best_model_v2.pth to Dual-Output ONNX ([logits, conv_features])
plus compact Float32 binary classifier head weights for on-device Dart Grad-CAM."""

from __future__ import annotations

import json
import shutil
import sys
import time
from pathlib import Path

import numpy as np
import onnx
import onnxruntime as ort
import torch
import torch.nn as nn
from torch.utils.data import DataLoader

BASE_DIR = Path(__file__).resolve().parents[1]
TRAINING_DIR = BASE_DIR / "training"
if str(TRAINING_DIR) not in sys.path:
    sys.path.insert(0, str(TRAINING_DIR))

from config import MANIFESTS_DIR, TrainConfig  # noqa: E402
from dataset_loader import (  # noqa: E402
    CropDiseaseDataset,
    build_transforms,
    load_manifest_rows,
)
from model import build_mobilenet_v3_small  # noqa: E402

V2_CKPT_DIR = BASE_DIR / "training" / "outputs_v2" / "checkpoints"
EXPORT_V2_DIR = BASE_DIR / "exported_models"


class DualOutputMobileNetV3(nn.Module):
    """Emits both classification logits (1, 24) and spatial features (1, 576, 7, 7)."""

    def __init__(self, base: nn.Module) -> None:
        super().__init__()
        self.features = base.features
        self.avgpool = base.avgpool
        self.classifier = base.classifier

    def forward(self, x: torch.Tensor) -> tuple[torch.Tensor, torch.Tensor]:
        fmap = self.features(x)              # (B, 576, 7, 7)
        pooled = self.avgpool(fmap)          # (B, 576, 1, 1)
        flat = torch.flatten(pooled, 1)      # (B, 576)
        logits = self.classifier(flat)       # (B, 24)
        return logits, fmap


def main() -> None:
    EXPORT_V2_DIR.mkdir(parents=True, exist_ok=True)
    ckpt = torch.load(V2_CKPT_DIR / "best_model_v2.pth", map_location="cpu", weights_only=False)
    cal = json.loads((V2_CKPT_DIR / "calibration.json").read_text(encoding="utf-8"))
    class_to_idx: dict[str, int] = ckpt["class_to_idx"]
    cfg = TrainConfig(**ckpt["config"])

    base_model, _ = build_mobilenet_v3_small(len(class_to_idx), use_pretrained=False)
    base_model.load_state_dict(ckpt["model_state_dict"])
    base_model.eval()
    dual = DualOutputMobileNetV3(base_model).eval()

    for fname in ["class_to_idx.json", "idx_to_class.json", "preprocessing_config.json", "calibration.json"]:
        shutil.copy2(V2_CKPT_DIR / fname, EXPORT_V2_DIR / fname)

    # Save exact Float32 classifier head binary for analytical Grad-CAM in Flutter
    w1 = base_model.classifier[0].weight.detach().numpy().astype("<f4").ravel()  # (1024, 576)
    b1 = base_model.classifier[0].bias.detach().numpy().astype("<f4").ravel()    # (1024,)
    w2 = base_model.classifier[3].weight.detach().numpy().astype("<f4").ravel()  # (24, 1024)
    b2 = base_model.classifier[3].bias.detach().numpy().astype("<f4").ravel()    # (24,)
    head_bytes = np.concatenate([w1, b1, w2, b2]).tobytes()
    head_bin_path = EXPORT_V2_DIR / "classifier_head.bin"
    head_bin_path.write_bytes(head_bytes)
    print(f"Saved classifier_head.bin: {len(head_bytes)} bytes")

    onnx_path = EXPORT_V2_DIR / "agrivision_mobilenetv3_small_dual.onnx"
    dummy = torch.randn(1, 3, cfg.input_size, cfg.input_size, dtype=torch.float32)
    torch.onnx.export(
        dual,
        dummy,
        str(onnx_path),
        export_params=True,
        opset_version=18,
        do_constant_folding=True,
        input_names=["input"],
        output_names=["logits", "conv_features"],
        dynamo=False,
    )
    onnx.checker.check_model(onnx.load(str(onnx_path)))

    ort_sess = ort.InferenceSession(str(onnx_path), providers=["CPUExecutionProvider"])
    with torch.no_grad():
        pt_logits, pt_fmap = dual(dummy)
    ort_logits, ort_fmap = ort_sess.run(None, {"input": dummy.numpy()})
    print(
        f"Dual ONNX OK | logits max_diff={np.max(np.abs(pt_logits.numpy() - ort_logits)):.2e} "
        f"| fmap max_diff={np.max(np.abs(pt_fmap.numpy() - ort_fmap)):.2e}"
    )

    # Save PyTorch v2 reference logits on test & field_eval
    eval_tf = build_transforms(cfg, is_train=False)
    test_rows = load_manifest_rows(MANIFESTS_DIR / "test_manifest.csv")
    field_rows = load_manifest_rows(MANIFESTS_DIR / "field_eval_manifest.csv")

    def run_ref(rows: list[dict[str, str]]) -> tuple[np.ndarray, np.ndarray, float]:
        ds = CropDiseaseDataset(rows, class_to_idx, eval_tf)
        loader = DataLoader(ds, batch_size=64, shuffle=False, num_workers=0)
        outs, lbls = [], []
        t0 = time.perf_counter()
        with torch.no_grad():
            for imgs, ls, _ in loader:
                lg, _ = dual(imgs)
                outs.append(lg.numpy())
                lbls.append(ls.numpy())
        return np.concatenate(outs, axis=0), np.concatenate(lbls, axis=0), time.perf_counter() - t0

    t_logits, t_labels, t_sec = run_ref(test_rows)
    f_logits, f_labels, f_sec = run_ref(field_rows)
    np.savez(
        EXPORT_V2_DIR / "pytorch_v2_reference_outputs.npz",
        test_logits=t_logits,
        test_labels=t_labels,
        field_logits=f_logits,
        field_labels=f_labels,
        pt_test_sec=np.array([t_sec]),
        pt_field_sec=np.array([f_sec]),
    )
    print(f"Saved v2 PyTorch reference logits (temp={cal['temperature_global']})")


if __name__ == "__main__":
    main()
