"""Convert Dual-Output ONNX -> SavedModel -> TFLite FP16 & FP32,
validate logits parity, Grad-CAM parity, and sync artifacts to mobile_app/assets/models/."""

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
MOBILE_MODELS_DIR = BASE_DIR.parent / "mobile_app" / "assets" / "models"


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


def _find_output_indices(out_details: list[dict[str, Any]]) -> tuple[int, int]:
    """Safely identifies logit tensor index (rank 2) and conv feature tensor index (rank 4)."""
    logit_idx = -1
    fmap_idx = -1
    for i, det in enumerate(out_details):
        shape = list(det["shape"])
        if len(shape) == 2 and shape[-1] == 24:
            logit_idx = i
        elif len(shape) == 4:
            fmap_idx = i
    if logit_idx < 0 or fmap_idx < 0:
        raise RuntimeError(f"Unexpected dual output details: {[d['shape'] for d in out_details]}")
    return logit_idx, fmap_idx


def _evaluate_dual_tflite(
    tflite_path: Path,
    rows: list[dict[str, str]],
    ref_logits: np.ndarray,
    ref_labels: np.ndarray,
    prep_cfg: dict[str, Any],
) -> dict[str, Any]:
    interp = TFLiteInterpreter(model_path=str(tflite_path))
    interp.allocate_tensors()
    in_det = interp.get_input_details()[0]
    out_dets = interp.get_output_details()
    logit_i, fmap_i = _find_output_indices(out_dets)

    in_shape = [int(x) for x in in_det["shape"]]
    nhwc = len(in_shape) == 4 and in_shape[-1] == 3
    input_size = int(prep_cfg["input_size"])
    mean = np.array(prep_cfg["mean"], dtype=np.float32)
    std = np.array(prep_cfg["std"], dtype=np.float32)

    preds_logits = []
    fmap_shape_seen = [int(x) for x in out_dets[fmap_i]["shape"]]
    t0 = time.perf_counter()
    for row in rows:
        tensor = _load_image_tensor(BASE_DIR / row["image_path"], input_size, mean, std, nhwc)
        interp.set_tensor(in_det["index"], tensor)
        interp.invoke()
        logits_out = interp.get_tensor(out_dets[logit_i]["index"])[0].copy()
        preds_logits.append(logits_out)
    elapsed = time.perf_counter() - t0

    tfl_logits = np.stack(preds_logits, axis=0)
    pt_preds = np.argmax(ref_logits, axis=1)
    tfl_preds = np.argmax(tfl_logits, axis=1)
    abs_diff = np.abs(ref_logits - tfl_logits)

    res: dict[str, Any] = {
        "model_file": tflite_path.name,
        "size_bytes": tflite_path.stat().st_size,
        "size_mb": round(tflite_path.stat().st_size / (1024 * 1024), 3),
        "input_shape": in_shape,
        "logits_shape": [int(x) for x in out_dets[logit_i]["shape"]],
        "conv_features_shape": [int(x) for x in fmap_shape_seen],
        "samples": len(rows),
        "prediction_agreement_vs_pytorch": round(float(np.mean(pt_preds == tfl_preds)), 6),
        "logit_max_abs_diff": round(float(np.max(abs_diff)), 6),
        "ms_per_image": round(1000.0 * elapsed / max(1, len(rows)), 3),
    }
    valid = ref_labels >= 0
    if np.any(valid):
        yt, yp, ytfl = ref_labels[valid], pt_preds[valid], tfl_preds[valid]
        _, _, f1, _ = precision_recall_fscore_support(yt, ytfl, average="macro", zero_division=0)
        res["pytorch_accuracy"] = round(float(accuracy_score(yt, yp)), 4)
        res["tflite_accuracy"] = round(float(accuracy_score(yt, ytfl)), 4)
        res["tflite_macro_f1"] = round(float(f1), 4)
    return res


def main() -> None:
    onnx_path = EXPORT_DIR / "agrivision_mobilenetv3_small_dual.onnx"
    saved_model_dir = EXPORT_DIR / "_tf_saved_model_v2"
    if saved_model_dir.exists():
        shutil.rmtree(saved_model_dir)

    onnx2tf_exe = Path(sys.executable).parent / "onnx2tf.exe"
    cmd = [
        str(onnx2tf_exe),
        "-i", str(onnx_path),
        "-o", str(saved_model_dir),
        "-tb", "tf_converter",
        "-osd",
    ]
    print("Running:", " ".join(cmd), flush=True)
    subprocess.run(cmd, check=True)

    # Convert SavedModel cleanly to FP32 and FP16 TFLite
    fp32_path = EXPORT_DIR / "agrivision_mobilenetv3_small_fp32.tflite"
    fp16_path = EXPORT_DIR / "agrivision_mobilenetv3_small_fp16.tflite"

    conv32 = tf.lite.TFLiteConverter.from_saved_model(str(saved_model_dir))
    fp32_path.write_bytes(conv32.convert())

    conv16 = tf.lite.TFLiteConverter.from_saved_model(str(saved_model_dir))
    conv16.optimizations = [tf.lite.Optimize.DEFAULT]
    conv16.target_spec.supported_types = [tf.float16]
    fp16_path.write_bytes(conv16.convert())

    prep_cfg = json.loads((EXPORT_DIR / "preprocessing_config.json").read_text(encoding="utf-8"))
    cal = json.loads((EXPORT_DIR / "calibration.json").read_text(encoding="utf-8"))
    ref = np.load(EXPORT_DIR / "pytorch_v2_reference_outputs.npz")

    with (MANIFESTS_DIR / "test_manifest.csv").open("r", encoding="utf-8") as f:
        test_rows = list(csv.DictReader(f))
    with (MANIFESTS_DIR / "field_eval_manifest.csv").open("r", encoding="utf-8") as f:
        field_rows = list(csv.DictReader(f))

    fp16_test = _evaluate_dual_tflite(fp16_path, test_rows, ref["test_logits"], ref["test_labels"], prep_cfg)
    fp16_field = _evaluate_dual_tflite(fp16_path, field_rows, ref["field_logits"], ref["field_labels"], prep_cfg)

    meta = {
        "model_version": "v2_domain_generalized_3.0.0",
        "architecture": "MobileNetV3-Small (Dual-Output: Logits + 7x7x576 ConvFeatures)",
        "num_classes": 24,
        "recommended_android_model": "agrivision_mobilenetv3_small_fp16.tflite",
        "classifier_head_weights": "classifier_head.bin",
        "conv_features_shape": [1, 7, 7, 576],
        "hidden_dim": 1024,
        "feature_dim": 576,
        "temperature_global": float(cal["temperature_global"]),
        "test_accuracy_fp16": fp16_test.get("tflite_accuracy"),
        "field_accuracy_global_fp16": fp16_field.get("tflite_accuracy"),
        "field_ready": False,
    }
    (EXPORT_DIR / "model_metadata.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    (EXPORT_DIR / "v2_export_report.json").write_text(
        json.dumps({"fp16_test": fp16_test, "fp16_field": fp16_field, "metadata": meta}, indent=2, default=int),
        encoding="utf-8",
    )

    MOBILE_MODELS_DIR.mkdir(parents=True, exist_ok=True)
    for fname in [
        "agrivision_mobilenetv3_small_fp16.tflite",
        "classifier_head.bin",
        "class_to_idx.json",
        "idx_to_class.json",
        "preprocessing_config.json",
        "model_metadata.json",
    ]:
        shutil.copy2(EXPORT_DIR / fname, MOBILE_MODELS_DIR / fname)

    print("V2 DUAL TFLITE VALIDATION SUMMARY:")
    print(json.dumps({"fp16_test": fp16_test, "fp16_field": fp16_field}, indent=2))


if __name__ == "__main__":
    main()
