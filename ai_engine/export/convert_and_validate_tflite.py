"""Step 4 — Convert ONNX -> SavedModel -> TFLite (Float32 & Float16) and run
full numerical, accuracy, latency, and field-diagnostic validation against PyTorch.
"""

from __future__ import annotations

import csv
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Any

import numpy as np
import tensorflow as tf
from PIL import Image, ImageOps
from sklearn.metrics import accuracy_score, precision_recall_fscore_support

try:
    from ai_edge_litert.interpreter import Interpreter as TFLiteInterpreter
except ImportError:
    TFLiteInterpreter = tf.lite.Interpreter

BASE_DIR = Path(__file__).resolve().parents[1]
EXPORT_DIR = BASE_DIR / "exported_models"
MANIFESTS_DIR = BASE_DIR / "datasets" / "manifests"


def _load_image_tensor(
    img_path: Path, input_size: int, mean: np.ndarray, std: np.ndarray, nhwc: bool
) -> np.ndarray:
    with Image.open(img_path) as im:
        im = ImageOps.exif_transpose(im).convert("RGB")
        im = im.resize((input_size, input_size), Image.Resampling.BILINEAR)
        arr = np.asarray(im, dtype=np.float32) / 255.0
    arr = (arr - mean) / std
    if not nhwc:
        arr = np.transpose(arr, (2, 0, 1))
    return np.expand_dims(arr, axis=0).astype(np.float32)


def _load_manifest(path: Path) -> list[dict[str, str]]:
    with path.open("r", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def _evaluate_tflite(
    tflite_path: Path,
    rows: list[dict[str, str]],
    ref_logits: np.ndarray,
    ref_labels: np.ndarray,
    prep_cfg: dict[str, Any],
) -> dict[str, Any]:
    interpreter = TFLiteInterpreter(model_path=str(tflite_path))
    interpreter.allocate_tensors()
    in_det = interpreter.get_input_details()[0]
    out_det = interpreter.get_output_details()[0]

    in_shape = list(in_det["shape"])
    nhwc = len(in_shape) == 4 and in_shape[-1] == 3
    input_size = int(prep_cfg["input_size"])
    mean = np.array(prep_cfg["mean"], dtype=np.float32)
    std = np.array(prep_cfg["std"], dtype=np.float32)

    preds_logits = []
    t0 = time.perf_counter()
    for row in rows:
        tensor = _load_image_tensor(
            BASE_DIR / row["image_path"], input_size, mean, std, nhwc=nhwc
        )
        interpreter.set_tensor(in_det["index"], tensor)
        interpreter.invoke()
        out = interpreter.get_tensor(out_det["index"])
        preds_logits.append(out[0].copy())
    elapsed = time.perf_counter() - t0

    tfl_logits = np.stack(preds_logits, axis=0)
    pt_preds = np.argmax(ref_logits, axis=1)
    tfl_preds = np.argmax(tfl_logits, axis=1)

    abs_diff = np.abs(ref_logits - tfl_logits)
    agreement = float(np.mean(pt_preds == tfl_preds))

    valid_mask = ref_labels >= 0
    res: dict[str, Any] = {
        "model_file": tflite_path.name,
        "size_bytes": tflite_path.stat().st_size,
        "size_mb": round(tflite_path.stat().st_size / (1024 * 1024), 3),
        "input_shape": [int(x) for x in in_det["shape"]],
        "input_dtype": str(in_det["dtype"]),
        "input_layout": "NHWC" if nhwc else "NCHW",
        "output_shape": [int(x) for x in out_det["shape"]],
        "output_dtype": str(out_det["dtype"]),
        "samples": len(rows),
        "prediction_agreement_vs_pytorch": round(agreement, 6),
        "logit_max_abs_diff": round(float(np.max(abs_diff)), 6),
        "logit_mean_abs_diff": round(float(np.mean(abs_diff)), 6),
        "total_inference_seconds": round(elapsed, 4),
        "ms_per_image": round(1000.0 * elapsed / max(1, len(rows)), 3),
    }

    if np.any(valid_mask):
        y_true = ref_labels[valid_mask]
        y_pt = pt_preds[valid_mask]
        y_tfl = tfl_preds[valid_mask]
        pt_acc = float(accuracy_score(y_true, y_pt))
        tfl_acc = float(accuracy_score(y_true, y_tfl))
        _, _, pt_f1, _ = precision_recall_fscore_support(y_true, y_pt, average="macro", zero_division=0)
        _, _, tfl_f1, _ = precision_recall_fscore_support(y_true, y_tfl, average="macro", zero_division=0)
        res.update({
            "supported_samples": int(np.sum(valid_mask)),
            "pytorch_accuracy": round(pt_acc, 4),
            "tflite_accuracy": round(tfl_acc, 4),
            "accuracy_diff": round(tfl_acc - pt_acc, 6),
            "pytorch_macro_f1": round(float(pt_f1), 4),
            "tflite_macro_f1": round(float(tfl_f1), 4),
        })
    return res


def main() -> None:
    onnx_path = EXPORT_DIR / "agrivision_mobilenetv3_small.onnx"
    saved_model_dir = EXPORT_DIR / "_tf_saved_model"
    prep_cfg = json.loads((EXPORT_DIR / "preprocessing_config.json").read_text(encoding="utf-8"))
    class_to_idx = json.loads((EXPORT_DIR / "class_to_idx.json").read_text(encoding="utf-8"))
    onnx_meta = json.loads((EXPORT_DIR / "onnx_reference_meta.json").read_text(encoding="utf-8"))

    print("=== 1. Converting ONNX -> TF SavedModel via onnx2tf ===")
    onnx2tf_exe = Path(sys.executable).parent / "onnx2tf.exe"
    cmd = [
        str(onnx2tf_exe),
        "-i", str(onnx_path),
        "-o", str(saved_model_dir),
        "-tb", "tf_converter",
        "-osd",
        "-n",
    ]
    subprocess.run(cmd, check=True)

    print("=== 2. Exporting Float32 & Float16 TFLite models via TFLiteConverter ===")
    fp32_path = EXPORT_DIR / "agrivision_mobilenetv3_small_fp32.tflite"
    converter_fp32 = tf.lite.TFLiteConverter.from_saved_model(str(saved_model_dir))
    fp32_path.write_bytes(converter_fp32.convert())

    fp16_path = EXPORT_DIR / "agrivision_mobilenetv3_small_fp16.tflite"
    converter_fp16 = tf.lite.TFLiteConverter.from_saved_model(str(saved_model_dir))
    converter_fp16.optimizations = [tf.lite.Optimize.DEFAULT]
    converter_fp16.target_spec.supported_types = [tf.float16]
    fp16_path.write_bytes(converter_fp16.convert())

    print(f"FP32 size: {fp32_path.stat().st_size:,} bytes | FP16 size: {fp16_path.stat().st_size:,} bytes")

    print("=== 3. Validating TFLite vs PyTorch on Test & Field Datasets ===")
    ref = np.load(EXPORT_DIR / "pytorch_reference_outputs.npz")
    test_rows = _load_manifest(MANIFESTS_DIR / "test_manifest.csv")
    field_rows = _load_manifest(MANIFESTS_DIR / "field_eval_manifest.csv")

    fp32_test = _evaluate_tflite(fp32_path, test_rows, ref["test_logits"], ref["test_labels"], prep_cfg)
    fp32_field = _evaluate_tflite(fp32_path, field_rows, ref["field_logits"], ref["field_labels"], prep_cfg)

    try:
        fp16_test = _evaluate_tflite(fp16_path, test_rows, ref["test_logits"], ref["test_labels"], prep_cfg)
        fp16_field = _evaluate_tflite(fp16_path, field_rows, ref["field_logits"], ref["field_labels"], prep_cfg)
        fp16_ok = fp16_test["prediction_agreement_vs_pytorch"] >= 0.995
    except Exception as exc:
        fp16_ok = False
        fp16_test = {"model_file": fp16_path.name, "error": str(exc)}
        fp16_field = {"model_file": fp16_path.name, "error": str(exc)}

    model_metadata = {
        "model_name": "AgriVision AI MobileNetV3-Small",
        "architecture": "mobilenet_v3_small",
        "pretrained_backbone": "IMAGENET1K_V1",
        "num_classes": len(class_to_idx),
        "input_size": prep_cfg["input_size"],
        "input_layout": fp32_test["input_layout"],
        "mean": prep_cfg["mean"],
        "std": prep_cfg["std"],
        "color_space": prep_cfg["color_space"],
        "recommended_android_model": fp16_path.name if fp16_ok else fp32_path.name,
        "fp32_model": fp32_path.name,
        "fp16_model": fp16_path.name,
    }
    (EXPORT_DIR / "model_metadata.json").write_text(
        json.dumps(model_metadata, indent=2), encoding="utf-8"
    )

    report = {
        "onnx_reference": onnx_meta,
        "test_validation": {"fp32": fp32_test, "fp16": fp16_test},
        "field_diagnostic_validation": {"fp32": fp32_field, "fp16": fp16_field},
    }
    (EXPORT_DIR / "export_report.json").write_text(
        json.dumps(report, indent=2), encoding="utf-8"
    )
    print("=== VALIDATION SUMMARY ===")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
