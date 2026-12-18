"""Step 4 — Export trained PyTorch MobileNetV3-Small to ONNX and save exact
PyTorch reference logits/predictions on test & field_eval splits for validation.
"""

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
from torch.utils.data import DataLoader

BASE_DIR = Path(__file__).resolve().parents[1]
TRAINING_DIR = BASE_DIR / "training"
if str(TRAINING_DIR) not in sys.path:
    sys.path.insert(0, str(TRAINING_DIR))

from config import CHECKPOINTS_DIR, MANIFESTS_DIR, TrainConfig  # noqa: E402
from dataset_loader import (  # noqa: E402
    CropDiseaseDataset,
    build_transforms,
    load_manifest_rows,
)
from model import build_mobilenet_v3_small  # noqa: E402

EXPORT_DIR = BASE_DIR / "exported_models"


def _run_pytorch_inference(
    model: torch.nn.Module,
    rows: list[dict[str, str]],
    class_to_idx: dict[str, int],
    cfg: TrainConfig,
) -> tuple[np.ndarray, np.ndarray, float]:
    ds = CropDiseaseDataset(rows, class_to_idx, build_transforms(cfg, is_train=False))
    loader = DataLoader(ds, batch_size=64, shuffle=False, num_workers=0)
    logits_list = []
    labels_list = []
    t0 = time.perf_counter()
    with torch.no_grad():
        for imgs, lbls, _ in loader:
            out = model(imgs)
            logits_list.append(out.cpu().numpy())
            labels_list.append(lbls.cpu().numpy())
    elapsed = time.perf_counter() - t0
    return np.concatenate(logits_list, axis=0), np.concatenate(labels_list, axis=0), elapsed


def main() -> None:
    EXPORT_DIR.mkdir(parents=True, exist_ok=True)
    ckpt_path = CHECKPOINTS_DIR / "best_model.pth"
    if not ckpt_path.exists():
        raise FileNotFoundError(f"Missing checkpoint: {ckpt_path}")

    ckpt = torch.load(ckpt_path, map_location="cpu", weights_only=False)
    class_to_idx: dict[str, int] = ckpt["class_to_idx"]
    cfg = TrainConfig(**ckpt["config"])

    model, _ = build_mobilenet_v3_small(num_classes=len(class_to_idx), use_pretrained=False)
    model.load_state_dict(ckpt["model_state_dict"])
    model.eval()

    # Copy exact metadata from Step 3 checkpoint folder
    for fname in ["class_to_idx.json", "idx_to_class.json", "preprocessing_config.json"]:
        shutil.copy2(CHECKPOINTS_DIR / fname, EXPORT_DIR / fname)

    # Export ONNX (static batch=1 for cleanest mobile TFLite conversion)
    onnx_path = EXPORT_DIR / "agrivision_mobilenetv3_small.onnx"
    dummy_input = torch.randn(1, 3, cfg.input_size, cfg.input_size, dtype=torch.float32)
    torch.onnx.export(
        model,
        dummy_input,
        str(onnx_path),
        export_params=True,
        opset_version=18,
        do_constant_folding=True,
        input_names=["input"],
        output_names=["logits"],
        dynamo=False,
    )
    onnx_model = onnx.load(str(onnx_path))
    onnx.checker.check_model(onnx_model)

    # Quick ONNXRuntime parity check
    ort_sess = ort.InferenceSession(str(onnx_path), providers=["CPUExecutionProvider"])
    with torch.no_grad():
        pt_sample = model(dummy_input).numpy()
    ort_sample = ort_sess.run(None, {"input": dummy_input.numpy()})[0]
    onnx_max_diff = float(np.max(np.abs(pt_sample - ort_sample)))
    print(f"ONNX export OK | size={onnx_path.stat().st_size} bytes | sample max_abs_diff={onnx_max_diff:.2e}")

    # Compute & save PyTorch reference logits on full test & field_eval sets
    test_rows = load_manifest_rows(MANIFESTS_DIR / "test_manifest.csv")
    test_logits, test_labels, pt_test_sec = _run_pytorch_inference(model, test_rows, class_to_idx, cfg)

    field_rows = load_manifest_rows(MANIFESTS_DIR / "field_eval_manifest.csv")
    field_logits, field_labels, pt_field_sec = _run_pytorch_inference(model, field_rows, class_to_idx, cfg)

    ref_npz = EXPORT_DIR / "pytorch_reference_outputs.npz"
    np.savez_compressed(
        ref_npz,
        test_logits=test_logits,
        test_labels=test_labels,
        field_logits=field_logits,
        field_labels=field_labels,
    )
    ref_meta = {
        "onnx_size_bytes": onnx_path.stat().st_size,
        "onnx_sample_max_abs_diff": onnx_max_diff,
        "pytorch_test_seconds": round(pt_test_sec, 4),
        "pytorch_test_ms_per_image": round(1000.0 * pt_test_sec / len(test_rows), 3),
        "pytorch_field_seconds": round(pt_field_sec, 4),
    }
    (EXPORT_DIR / "onnx_reference_meta.json").write_text(
        json.dumps(ref_meta, indent=2), encoding="utf-8"
    )
    print("Saved PyTorch reference outputs:", ref_meta)


if __name__ == "__main__":
    main()
