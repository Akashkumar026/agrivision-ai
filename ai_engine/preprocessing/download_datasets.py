"""Reproducible, resumable dataset downloader for AgriVision AI (Step 2).

Downloads verified, open-licensed datasets from Hugging Face into
`ai_engine/datasets/raw/<source_id>/` and records source & licence metadata.
"""

from __future__ import annotations

import json
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import pyarrow.parquet as pq
from huggingface_hub import hf_hub_download

BASE_DIR = Path(__file__).resolve().parents[1]
RAW_DIR = BASE_DIR / "datasets" / "raw"

SOURCES: list[dict[str, Any]] = [
    {
        "source_id": "leafnet75_rice",
        "repo_id": "LeafNet75/Rice-Disease-Classification-Dataset",
        "url": "https://huggingface.co/datasets/LeafNet75/Rice-Disease-Classification-Dataset",
        "license": "Apache-2.0",
        "domain": "mixed/field",
        "files": ["README.md", "rename.zip"],
        "type": "zip",
    },
    {
        "source_id": "gunjan12r_plantvillage_tomato",
        "repo_id": "Gunjan12r/plant-disease-detection",
        "url": "https://huggingface.co/datasets/Gunjan12r/plant-disease-detection",
        "license": "MIT",
        "domain": "laboratory",
        "files": [
            "README.md",
            "data/train-00000-of-00001.parquet",
            "data/validation-00000-of-00001.parquet",
            "data/test-00000-of-00001.parquet",
        ],
        "type": "parquet_tomato",
    },
    {
        "source_id": "agml_groundnut",
        "repo_id": "Project-AgML/groundnut_leaf_disease_classification_2",
        "url": "https://huggingface.co/datasets/Project-AgML/groundnut_leaf_disease_classification_2",
        "license": "CC-BY-4.0",
        "domain": "field",
        "files": [
            "README.md",
            "data/train-00000-of-00002.parquet",
            "data/train-00001-of-00002.parquet",
        ],
        "type": "parquet_all",
    },
    {
        "source_id": "agml_cold_chilli",
        "repo_id": "Project-AgML/COLD_chili_leaf_disease_classification",
        "url": "https://huggingface.co/datasets/Project-AgML/COLD_chili_leaf_disease_classification",
        "license": "CC-BY-4.0",
        "domain": "field",
        "files": [
            "README.md",
            "raw/train-00000-of-00001.parquet",
        ],
        "type": "parquet_all",
    },
    {
        "source_id": "agml_radish",
        "repo_id": "Project-AgML/radish_leaf_disease_classification",
        "url": "https://huggingface.co/datasets/Project-AgML/radish_leaf_disease_classification",
        "license": "CC-BY-4.0",
        "domain": "field",
        "files": [
            "README.md",
            "data/train-00000-of-00001.parquet",
        ],
        "type": "parquet_all",
    },
    {
        "source_id": "digigreen_india",
        "repo_id": "DigiGreen/Crop_Disease_Images",
        "url": "https://huggingface.co/datasets/DigiGreen/Crop_Disease_Images",
        "license": "CC-BY-4.0",
        "domain": "field",
        "files": [
            "README.md",
            "annotations.csv",
            "annotations.parquet",
        ],
        "type": "digigreen_parquet",
    },
]

TOMATO_KEEP_LABELS = {
    13: "Tomato_Bacterial_spot",
    14: "Tomato_Early_blight",
    15: "Tomato_Late_blight",
    17: "Tomato_Septoria_leaf_spot",
    22: "Tomato_healthy",
}

GROUNDNUT_LABELS = {
    0: "early_leaf_spot",
    1: "healthy_leaf",
    2: "late_leaf_spot",
    3: "nutrition_deficiency",
    4: "rust",
}

CHILLI_LABELS = {
    0: "cercospora",
    1: "healthy",
    2: "mites_and_trips",
    3: "nutritional",
    4: "powdery_mildew",
}

RADISH_LABELS = {
    0: "black_leaf_spot",
    1: "downey_mildew",
    2: "fresh_leaf",
    3: "mosaic_virus",
    4: "flea_beetle",
}


def _save_image_bytes(raw_img: Any, out_path: Path) -> bool:
    if out_path.exists() and out_path.stat().st_size > 0:
        return False
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if isinstance(raw_img, dict) and raw_img.get("bytes"):
        out_path.write_bytes(raw_img["bytes"])
        return True
    if isinstance(raw_img, (bytes, bytearray)):
        out_path.write_bytes(bytes(raw_img))
        return True
    return False


def _extract_parquet_source(
    source_id: str,
    parquet_paths: list[Path],
    out_dir: Path,
    label_map: dict[int, str],
    filter_labels: set[int] | None = None,
) -> int:
    marker = out_dir / ".extracted.ok"
    if marker.exists():
        print(f"  [{source_id}] Already extracted, skipping.")
        return 0

    count = 0
    for pq_path in parquet_paths:
        split_tag = pq_path.stem
        table = pq.read_table(pq_path)
        images = table["image"].to_pylist()
        labels = table["label"].to_pylist()
        for idx, (img_obj, lbl) in enumerate(zip(images, labels)):
            if filter_labels is not None and lbl not in filter_labels:
                continue
            cls_name = label_map.get(lbl, f"label_{lbl}")
            orig_name = ""
            if isinstance(img_obj, dict) and img_obj.get("path"):
                orig_name = Path(img_obj["path"]).name
            ext = Path(orig_name).suffix.lower() if orig_name else ".jpg"
            if ext not in {".jpg", ".jpeg", ".png", ".webp", ".bmp"}:
                ext = ".jpg"
            fname = f"{split_tag}_{idx:06d}{ext}"
            out_path = out_dir / "images" / cls_name / fname
            _save_image_bytes(img_obj, out_path)
            count += 1
    marker.write_text(f"extracted={count}\n", encoding="utf-8")
    return count


def _extract_digigreen(csv_path: Path, out_dir: Path, repo_id: str) -> int:
    marker = out_dir / ".extracted.ok"
    if marker.exists() and (out_dir / "images").exists():
        print("  [digigreen_india] Already extracted, skipping.")
        return 0

    import csv as _csv

    target_crops = {"rice", "paddy", "tomato", "groundnut", "chilli", "radish"}
    count = 0
    with csv_path.open("r", encoding="utf-8", errors="replace") as f:
        reader = _csv.DictReader(f)
        for idx, row in enumerate(reader):
            crop = str(row.get("crop", "")).strip()
            if crop.lower() not in target_crops:
                continue
            rel_img = str(row.get("image_file", "")).strip()
            if not rel_img:
                continue
            diag = str(row.get("diagnosis", "unknown")).strip().replace("/", "_").replace(";", "_")
            safe_crop = crop.lower().replace(" ", "_")
            safe_diag = "_".join(diag.lower().split())[:60]
            try:
                dl_path = Path(
                    hf_hub_download(
                        repo_id=repo_id,
                        filename=rel_img,
                        repo_type="dataset",
                        local_dir=str(out_dir),
                    )
                )
            except Exception as exc:
                print(f"    [WARN] Failed {rel_img}: {exc}")
                continue
            dest = out_dir / "organized" / safe_crop / safe_diag / f"dg_{idx:05d}_{dl_path.name}"
            dest.parent.mkdir(parents=True, exist_ok=True)
            if not dest.exists():
                dest.write_bytes(dl_path.read_bytes())
            count += 1
    marker.write_text(f"extracted={count}\n", encoding="utf-8")
    return count


def download_all() -> None:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    for src in SOURCES:
        sid = src["source_id"]
        repo_id = src["repo_id"]
        src_dir = RAW_DIR / sid
        src_dir.mkdir(parents=True, exist_ok=True)
        print(f"=== Downloading {sid} ({repo_id}) ===")

        local_files: list[Path] = []
        for rel_file in src["files"]:
            print(f"  Fetching {rel_file} ...")
            downloaded_path = hf_hub_download(
                repo_id=repo_id,
                filename=rel_file,
                repo_type="dataset",
                local_dir=str(src_dir),
            )
            local_files.append(Path(downloaded_path))

        meta = {
            "source_id": sid,
            "repo_id": repo_id,
            "url": src["url"],
            "license": src["license"],
            "domain": src["domain"],
            "downloaded_at_utc": datetime.now(timezone.utc).isoformat(),
            "files": src["files"],
        }
        (src_dir / "SOURCE_METADATA.json").write_text(
            json.dumps(meta, indent=2), encoding="utf-8"
        )

        stype = src["type"]
        if stype == "zip":
            zip_path = src_dir / "rename.zip"
            extract_dir = src_dir / "extracted"
            marker = extract_dir / ".extracted.ok"
            if not marker.exists():
                print(f"  Extracting {zip_path.name} ...")
                extract_dir.mkdir(parents=True, exist_ok=True)
                with zipfile.ZipFile(zip_path, "r") as zf:
                    zf.extractall(extract_dir)
                marker.write_text("ok\n", encoding="utf-8")
            else:
                print(f"  [{sid}] Already extracted, skipping.")
        elif stype == "parquet_tomato":
            pqs = [p for p in local_files if p.suffix == ".parquet"]
            n = _extract_parquet_source(
                sid, pqs, src_dir, TOMATO_KEEP_LABELS, set(TOMATO_KEEP_LABELS.keys())
            )
            print(f"  Extracted {n} tomato images.")
        elif stype == "parquet_all":
            pqs = [p for p in local_files if p.suffix == ".parquet"]
            if sid == "agml_groundnut":
                lmap = GROUNDNUT_LABELS
            elif sid == "agml_cold_chilli":
                lmap = CHILLI_LABELS
            else:
                lmap = RADISH_LABELS
            n = _extract_parquet_source(sid, pqs, src_dir, lmap)
            print(f"  Extracted {n} images.")
        elif stype == "digigreen_parquet":
            csv_p = src_dir / "annotations.csv"
            if csv_p.exists():
                n = _extract_digigreen(csv_p, src_dir, repo_id)
                print(f"  Extracted {n} target-crop DigiGreen images.")


if __name__ == "__main__":
    download_all()
