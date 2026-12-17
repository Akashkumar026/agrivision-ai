"""Quality inspection, deduplication, clean organization, and leakage-free splitting
for AgriVision AI (Step 2).

Reads raw datasets from `ai_engine/datasets/raw/`, inspects every image, logs
exclusions, copies verified images into `ai_engine/datasets/processed/`, builds
70/15/15 group-aware stratified splits, writes CSV manifests, and generates
summary reports and charts.
"""

from __future__ import annotations

import csv
import hashlib
import json
import random
import shutil
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any

import cv2
import matplotlib
import numpy as np
from PIL import Image, ImageOps

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

BASE_DIR = Path(__file__).resolve().parents[1]
DATASETS_DIR = BASE_DIR / "datasets"
RAW_DIR = DATASETS_DIR / "raw"
PROCESSED_DIR = DATASETS_DIR / "processed"
FIELD_EVAL_DIR = DATASETS_DIR / "processed_field_eval"
MANIFESTS_DIR = DATASETS_DIR / "manifests"
EXCLUDED_DIR = DATASETS_DIR / "excluded"
REPORTS_DIR = DATASETS_DIR / "reports"

SUPPORTED_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}
MIN_DIMENSION = 64
MIN_BLUR_VARIANCE = 10.0
RANDOM_SEED = 42

# (source_id, raw_folder_name) -> (crop, disease_class)
CLASS_MAP: dict[tuple[str, str], tuple[str, str]] = {
    # Rice (LeafNet75)
    ("leafnet75_rice", "Rice___Brown_Spot"): ("rice", "brown_spot"),
    ("leafnet75_rice", "Rice___Healthy"): ("rice", "healthy"),
    ("leafnet75_rice", "Rice___Leaf_Blast"): ("rice", "leaf_blast"),
    ("leafnet75_rice", "Rice___Neck_Blast"): ("rice", "neck_blast"),
    # Tomato (PlantVillage mirror via Gunjan12r)
    ("gunjan12r_plantvillage_tomato", "Tomato_Bacterial_spot"): ("tomato", "bacterial_spot"),
    ("gunjan12r_plantvillage_tomato", "Tomato_Early_blight"): ("tomato", "early_blight"),
    ("gunjan12r_plantvillage_tomato", "Tomato_Late_blight"): ("tomato", "late_blight"),
    ("gunjan12r_plantvillage_tomato", "Tomato_Septoria_leaf_spot"): ("tomato", "septoria_leaf_spot"),
    ("gunjan12r_plantvillage_tomato", "Tomato_healthy"): ("tomato", "healthy"),
    # Groundnut (Project-AgML)
    ("agml_groundnut", "early_leaf_spot"): ("groundnut", "early_leaf_spot"),
    ("agml_groundnut", "late_leaf_spot"): ("groundnut", "late_leaf_spot"),
    ("agml_groundnut", "rust"): ("groundnut", "rust"),
    ("agml_groundnut", "healthy_leaf"): ("groundnut", "healthy"),
    ("agml_groundnut", "nutrition_deficiency"): ("groundnut", "nutrition_deficiency"),
    # Chilli (Project-AgML COLD raw)
    ("agml_cold_chilli", "cercospora"): ("chilli", "cercospora_leaf_spot"),
    ("agml_cold_chilli", "healthy"): ("chilli", "healthy"),
    ("agml_cold_chilli", "mites_and_trips"): ("chilli", "mites_and_thrips"),
    ("agml_cold_chilli", "nutritional"): ("chilli", "nutritional_deficiency"),
    ("agml_cold_chilli", "powdery_mildew"): ("chilli", "powdery_mildew"),
    # Radish (Project-AgML)
    ("agml_radish", "black_leaf_spot"): ("radish", "black_leaf_spot"),
    ("agml_radish", "downey_mildew"): ("radish", "downy_mildew"),
    ("agml_radish", "mosaic_virus"): ("radish", "mosaic_virus"),
    ("agml_radish", "fresh_leaf"): ("radish", "healthy"),
    ("agml_radish", "flea_beetle"): ("radish", "flea_beetle"),
}

DIGIGREEN_FIELD_MAP: dict[tuple[str, str], tuple[str, str]] = {
    ("rice", "healthy"): ("rice", "healthy"),
    ("paddy", "healthy"): ("rice", "healthy"),
    ("rice", "blast"): ("rice", "leaf_blast"),
    ("paddy", "blast"): ("rice", "leaf_blast"),
    ("tomato", "healthy"): ("tomato", "healthy"),
    ("tomato", "early_blight"): ("tomato", "early_blight"),
    ("tomato", "late_blight"): ("tomato", "late_blight"),
    ("groundnut", "healthy"): ("groundnut", "healthy"),
    ("groundnut", "leaf_spot"): ("groundnut", "leaf_spot"),
    ("chilli", "healthy"): ("chilli", "healthy"),
    ("chilli", "anthracnose"): ("chilli", "anthracnose"),
    ("chilli", "leaf_curl_virus"): ("chilli", "leaf_curl_virus"),
    ("radish", "healthy"): ("radish", "healthy"),
}


def _compute_sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def _compute_dhash(img: Image.Image, hash_size: int = 8) -> str:
    gray = ImageOps.grayscale(img).resize(
        (hash_size + 1, hash_size), Image.Resampling.LANCZOS
    )
    arr = np.asarray(gray, dtype=np.int16)
    diff = arr[:, 1:] > arr[:, :-1]
    bits = "".join("1" if b else "0" for b in diff.flatten())
    return f"{int(bits, 2):016x}"


def _compute_blur_variance(path: Path) -> float:
    data = np.fromfile(str(path), dtype=np.uint8)
    bgr = cv2.imdecode(data, cv2.IMREAD_GRAYSCALE)
    if bgr is None:
        return 0.0
    return float(cv2.Laplacian(bgr, cv2.CV_64F).var())


def _inspect_image(path: Path) -> tuple[bool, str, dict[str, Any]]:
    if path.suffix.lower() not in SUPPORTED_EXTS:
        return False, "unsupported_format", {"ext": path.suffix.lower()}
    try:
        with Image.open(path) as im:
            im.verify()
        with Image.open(path) as im:
            im = ImageOps.exif_transpose(im)
            im.load()
            w, h = im.size
            if min(w, h) < MIN_DIMENSION:
                return False, "too_small", {"width": w, "height": h}
            dhash = _compute_dhash(im)
    except Exception as exc:
        return False, "corrupted_image", {"error": str(exc)[:160]}

    blur = _compute_blur_variance(path)
    if blur < MIN_BLUR_VARIANCE:
        return False, "extremely_blurred", {"blur_variance": round(blur, 2), "width": w, "height": h}

    sha = _compute_sha256(path)
    return True, "ok", {
        "width": w,
        "height": h,
        "blur_variance": round(blur, 2),
        "sha256": sha,
        "dhash": dhash,
    }


def _load_source_meta(source_dir: Path) -> dict[str, Any]:
    meta_path = source_dir / "SOURCE_METADATA.json"
    if meta_path.exists():
        return json.loads(meta_path.read_text(encoding="utf-8"))
    return {"license": "unknown", "domain": "unknown", "url": ""}


def _collect_main_records(
    excluded_rows: list[dict[str, str]],
) -> list[dict[str, Any]]:
    records: list[dict[str, Any]] = []
    seen_sha: dict[str, str] = {}

    for (source_id, raw_cls), (crop, disease) in sorted(CLASS_MAP.items()):
        src_dir = RAW_DIR / source_id
        meta = _load_source_meta(src_dir)
        img_root = src_dir / ("extracted" if source_id == "leafnet75_rice" else "images")
        cls_dir = img_root / raw_cls
        if not cls_dir.exists():
            print(f"  [WARN] Missing expected folder: {cls_dir}")
            continue

        files = sorted(p for p in cls_dir.rglob("*") if p.is_file() and not p.name.startswith("."))
        print(f"  Inspecting {source_id}/{raw_cls} -> {crop}/{disease} ({len(files)} files)")
        for p in files:
            ok, reason, info = _inspect_image(p)
            if not ok:
                excluded_rows.append({
                    "original_path": str(p.relative_to(BASE_DIR)),
                    "crop": crop,
                    "disease_class": disease,
                    "dataset_source": source_id,
                    "reason": reason,
                    "details": json.dumps(info),
                })
                continue

            sha = info["sha256"]
            if sha in seen_sha:
                excluded_rows.append({
                    "original_path": str(p.relative_to(BASE_DIR)),
                    "crop": crop,
                    "disease_class": disease,
                    "dataset_source": source_id,
                    "reason": "exact_duplicate",
                    "details": json.dumps({"duplicate_of": seen_sha[sha], "sha256": sha}),
                })
                continue

            seen_sha[sha] = str(p.relative_to(BASE_DIR))
            records.append({
                "raw_path": p,
                "crop": crop,
                "disease_class": disease,
                "dataset_source": source_id,
                "licence_reference": f"{meta.get('license', 'unknown')} ({meta.get('url', '')})",
                "original_filename": p.name,
                "quality_status": "verified",
                "dup_group_id": f"{crop}_{disease}_{info['dhash']}",
                "sha256": sha,
                "dhash": info["dhash"],
                "width": info["width"],
                "height": info["height"],
                "blur_score": info["blur_variance"],
                "domain": meta.get("domain", "unknown"),
            })
    return records


def _collect_field_eval_records(
    excluded_rows: list[dict[str, str]],
) -> list[dict[str, Any]]:
    src_id = "digigreen_india"
    src_dir = RAW_DIR / src_id
    if not src_dir.exists():
        return []
    meta = _load_source_meta(src_dir)
    img_root = src_dir / "organized"
    if not img_root.exists():
        return []

    records: list[dict[str, Any]] = []
    seen_sha: set[str] = set()
    for crop_dir in sorted(p for p in img_root.iterdir() if p.is_dir()):
        raw_crop = crop_dir.name.lower()
        for diag_dir in sorted(p for p in crop_dir.iterdir() if p.is_dir()):
            raw_diag = diag_dir.name.lower()
            mapped = DIGIGREEN_FIELD_MAP.get((raw_crop, raw_diag))
            files = sorted(p for p in diag_dir.rglob("*") if p.is_file())
            if mapped is None:
                for p in files:
                    excluded_rows.append({
                        "original_path": str(p.relative_to(BASE_DIR)),
                        "crop": raw_crop,
                        "disease_class": raw_diag,
                        "dataset_source": src_id,
                        "reason": "unmapped_or_multilabel_digigreen",
                        "details": "{}",
                    })
                continue

            crop, disease = mapped
            for p in files:
                ok, reason, info = _inspect_image(p)
                if not ok:
                    excluded_rows.append({
                        "original_path": str(p.relative_to(BASE_DIR)),
                        "crop": crop,
                        "disease_class": disease,
                        "dataset_source": src_id,
                        "reason": reason,
                        "details": json.dumps(info),
                    })
                    continue
                if info["sha256"] in seen_sha:
                    excluded_rows.append({
                        "original_path": str(p.relative_to(BASE_DIR)),
                        "crop": crop,
                        "disease_class": disease,
                        "dataset_source": src_id,
                        "reason": "exact_duplicate",
                        "details": json.dumps({"sha256": info["sha256"]}),
                    })
                    continue
                seen_sha.add(info["sha256"])
                records.append({
                    "raw_path": p,
                    "crop": crop,
                    "disease_class": disease,
                    "dataset_source": src_id,
                    "licence_reference": f"{meta.get('license', 'unknown')} ({meta.get('url', '')})",
                    "original_filename": p.name,
                    "split_assignment": "field_eval",
                    "quality_status": "verified",
                    "dup_group_id": f"field_{crop}_{disease}_{info['dhash']}",
                    "sha256": info["sha256"],
                    "dhash": info["dhash"],
                    "width": info["width"],
                    "height": info["height"],
                    "blur_score": info["blur_variance"],
                    "domain": "field",
                })
    return records


def _assign_group_stratified_splits(records: list[dict[str, Any]]) -> None:
    rng = random.Random(RANDOM_SEED)
    by_strata: dict[tuple[str, str], dict[str, list[dict[str, Any]]]] = defaultdict(
        lambda: defaultdict(list)
    )
    for rec in records:
        by_strata[(rec["crop"], rec["disease_class"])][rec["dup_group_id"]].append(rec)

    for (_, _), groups_dict in sorted(by_strata.items()):
        groups = list(groups_dict.values())
        rng.shuffle(groups)
        total_imgs = sum(len(g) for g in groups)
        target_train = int(round(0.70 * total_imgs))
        target_val = int(round(0.15 * total_imgs))

        n_train = 0
        n_val = 0
        for g in groups:
            if n_train < target_train:
                split = "train"
                n_train += len(g)
            elif n_val < target_val:
                split = "val"
                n_val += len(g)
            else:
                split = "test"
            for rec in g:
                rec["split_assignment"] = split


def _copy_to_processed(records: list[dict[str, Any]], base_out: Path) -> None:
    if base_out.exists():
        shutil.rmtree(base_out)
    for crop in ("rice", "tomato", "groundnut", "chilli", "radish"):
        (base_out / crop).mkdir(parents=True, exist_ok=True)

    counters: Counter[tuple[str, str]] = Counter()
    for rec in records:
        crop = rec["crop"]
        disease = rec["disease_class"]
        counters[(crop, disease)] += 1
        idx = counters[(crop, disease)]
        ext = rec["raw_path"].suffix.lower()
        dest = base_out / crop / disease / f"{crop}_{disease}_{idx:05d}{ext}"
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(rec["raw_path"], dest)
        rec["image_path"] = str(dest.relative_to(BASE_DIR)).replace("\\", "/")


def _write_manifest(rows: list[dict[str, Any]], out_csv: Path) -> None:
    out_csv.parent.mkdir(parents=True, exist_ok=True)
    fields = [
        "image_path",
        "crop",
        "disease_class",
        "dataset_source",
        "licence_reference",
        "original_filename",
        "split_assignment",
        "quality_status",
        "dup_group_id",
        "width",
        "height",
        "blur_score",
        "domain",
    ]
    with out_csv.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)


def _generate_charts(records: list[dict[str, Any]]) -> None:
    REPORTS_DIR.mkdir(parents=True, exist_ok=True)
    cls_counts = Counter(f"{r['crop']} / {r['disease_class']}" for r in records)
    labels = sorted(cls_counts.keys())
    counts = [cls_counts[k] for k in labels]

    fig, ax = plt.subplots(figsize=(11, max(6, len(labels) * 0.35)))
    ax.barh(labels, counts, color="#1B5E20")
    ax.set_xlabel("Verified Image Count")
    ax.set_title("AgriVision AI — Verified Images per Crop & Disease Class")
    ax.invert_yaxis()
    for i, v in enumerate(counts):
        ax.text(v + max(counts) * 0.01, i, str(v), va="center", fontsize=8)
    plt.tight_layout()
    plt.savefig(REPORTS_DIR / "class_distribution.png", dpi=150)
    plt.close(fig)

    split_counts = Counter(r["split_assignment"] for r in records)
    fig2, ax2 = plt.subplots(figsize=(6, 4))
    splits = ["train", "val", "test"]
    s_vals = [split_counts[s] for s in splits]
    ax2.bar(splits, s_vals, color=["#1B5E20", "#4CAF50", "#C5A059"])
    ax2.set_ylabel("Image Count")
    ax2.set_title("AgriVision AI — 70/15/15 Split Distribution")
    for i, v in enumerate(s_vals):
        ax2.text(i, v + max(s_vals) * 0.01, str(v), ha="center", fontsize=9)
    plt.tight_layout()
    plt.savefig(REPORTS_DIR / "split_distribution.png", dpi=150)
    plt.close(fig2)


def _verify_integrity(
    records: list[dict[str, Any]], field_records: list[dict[str, Any]]
) -> dict[str, Any]:
    split_groups: dict[str, set[str]] = defaultdict(set)
    split_shas: dict[str, set[str]] = defaultdict(set)
    missing_files = 0
    for rec in records:
        p = BASE_DIR / rec["image_path"]
        if not p.exists():
            missing_files += 1
        sp = rec["split_assignment"]
        split_groups[sp].add(rec["dup_group_id"])
        split_shas[sp].add(rec["sha256"])

    group_leaks = (
        len(split_groups["train"] & split_groups["val"])
        + len(split_groups["train"] & split_groups["test"])
        + len(split_groups["val"] & split_groups["test"])
    )
    sha_leaks = (
        len(split_shas["train"] & split_shas["val"])
        + len(split_shas["train"] & split_shas["test"])
        + len(split_shas["val"] & split_shas["test"])
    )
    assert missing_files == 0, f"Missing processed files: {missing_files}"
    assert group_leaks == 0, f"Group leakage across splits: {group_leaks}"
    assert sha_leaks == 0, f"SHA-256 leakage across splits: {sha_leaks}"

    return {
        "total_verified": len(records),
        "total_field_eval": len(field_records),
        "missing_files": missing_files,
        "group_leaks": group_leaks,
        "sha_leaks": sha_leaks,
        "splits": dict(Counter(r["split_assignment"] for r in records)),
        "by_crop": dict(Counter(r["crop"] for r in records)),
        "by_class": {
            f"{k[0]}/{k[1]}": v
            for k, v in sorted(Counter((r["crop"], r["disease_class"]) for r in records).items())
        },
        "field_eval_by_class": {
            f"{k[0]}/{k[1]}": v
            for k, v in sorted(
                Counter((r["crop"], r["disease_class"]) for r in field_records).items()
            )
        },
    }


def main() -> None:
    MANIFESTS_DIR.mkdir(parents=True, exist_ok=True)
    EXCLUDED_DIR.mkdir(parents=True, exist_ok=True)
    REPORTS_DIR.mkdir(parents=True, exist_ok=True)

    excluded_rows: list[dict[str, str]] = []
    print("=== Step A: Inspecting main datasets ===")
    records = _collect_main_records(excluded_rows)
    print(f"Verified main images: {len(records)}")

    print("=== Step B: Inspecting DigiGreen field evaluation supplement ===")
    field_records = _collect_field_eval_records(excluded_rows)
    print(f"Verified field_eval images: {len(field_records)}")

    print("=== Step C: Assigning leakage-free 70/15/15 splits ===")
    _assign_group_stratified_splits(records)

    print("=== Step D: Copying verified images to processed/ ===")
    _copy_to_processed(records, PROCESSED_DIR)
    _copy_to_processed(field_records, FIELD_EVAL_DIR)

    print("=== Step E: Writing CSV manifests & exclusion log ===")
    _write_manifest(records, MANIFESTS_DIR / "master_manifest.csv")
    _write_manifest([r for r in records if r["split_assignment"] == "train"], MANIFESTS_DIR / "train_manifest.csv")
    _write_manifest([r for r in records if r["split_assignment"] == "val"], MANIFESTS_DIR / "val_manifest.csv")
    _write_manifest([r for r in records if r["split_assignment"] == "test"], MANIFESTS_DIR / "test_manifest.csv")
    _write_manifest(field_records, MANIFESTS_DIR / "field_eval_manifest.csv")

    excl_csv = EXCLUDED_DIR / "excluded_files.csv"
    with excl_csv.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(
            f,
            fieldnames=["original_path", "crop", "disease_class", "dataset_source", "reason", "details"],
        )
        writer.writeheader()
        writer.writerows(excluded_rows)

    print("=== Step F: Verifying integrity & generating charts ===")
    summary = _verify_integrity(records, field_records)
    summary["excluded_counts"] = dict(Counter(r["reason"] for r in excluded_rows))
    summary["total_excluded"] = len(excluded_rows)
    (REPORTS_DIR / "dataset_summary.json").write_text(
        json.dumps(summary, indent=2), encoding="utf-8"
    )
    _generate_charts(records)
    print("=== DONE ===")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
