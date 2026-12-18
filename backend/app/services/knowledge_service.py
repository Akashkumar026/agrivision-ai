from __future__ import annotations

import hashlib
import json
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from app.schemas.api_models import (
    UNVERIFIED_CHEMICAL_FALLBACK,
    KnowledgeSyncResponse,
)

SUPPORTED_CROPS = {"rice", "tomato", "groundnut", "chilli", "radish"}


class KnowledgeService:
    """Loads, validates, and serves curated agricultural knowledge updates."""

    def __init__(self, kb_dir: Path) -> None:
        self._kb_dir = kb_dir

    def _read_json(self, rel_path: str) -> dict[str, Any]:
        target = self._kb_dir / rel_path
        if not target.exists():
            raise FileNotFoundError(f"Missing knowledge base asset: {rel_path}")
        raw = target.read_text(encoding="utf-8")
        data = json.loads(raw)
        if not isinstance(data, dict):
            raise ValueError(f"Invalid JSON object in {rel_path}")
        return data

    def compute_digest(self) -> tuple[str, str]:
        """Returns (version_tag, last_reviewed) deterministically from curated JSONs."""
        hasher = hashlib.sha256()
        files = [
            "crops/crops.json",
            "diseases/diseases.json",
            "remedies/remedies.json",
            "procedures/procedures.json",
            "sources/sources.json",
            "translations/kb_translations.json",
        ]
        last_reviewed = "2026-12-18"
        for rel in files:
            target = self._kb_dir / rel
            if target.exists():
                content = target.read_bytes()
                hasher.update(content)
                if rel == "translations/kb_translations.json":
                    parsed = json.loads(content.decode("utf-8"))
                    if isinstance(parsed.get("last_reviewed"), str):
                        last_reviewed = parsed["last_reviewed"]
        return f"3.0.0+{hasher.hexdigest()[:10]}", last_reviewed

    def get_sync_payload(self, crop: str | None = None) -> KnowledgeSyncResponse:
        crop_filter = crop.strip().lower() if crop else None
        if crop_filter and crop_filter not in SUPPORTED_CROPS:
            raise ValueError(f"Unsupported crop filter: {crop_filter}")

        crops_doc = self._read_json("crops/crops.json")
        diseases_doc = self._read_json("diseases/diseases.json")
        remedies_doc = self._read_json("remedies/remedies.json")
        procedures_doc = self._read_json("procedures/procedures.json")
        sources_doc = self._read_json("sources/sources.json")
        translations_doc = self._read_json("translations/kb_translations.json")

        crops = [
            c
            for c in crops_doc.get("crops", [])
            if not crop_filter or c.get("crop_id") == crop_filter
        ]
        diseases = [
            d
            for d in diseases_doc.get("diseases", [])
            if not crop_filter or d.get("crop") == crop_filter
        ]

        referenced_remedy_ids = {
            rid for d in diseases for rid in d.get("remedy_ids", [])
        }
        remedies = []
        for rem in remedies_doc.get("remedies", []):
            if crop_filter and rem.get("remedy_id") not in referenced_remedy_ids:
                continue
            item = dict(rem)
            # Enforce chemical label safety strictly on server output as well.
            if (
                item.get("category") == "chemical"
                and item.get("verification_status") != "verified_label"
            ):
                item["guidance"] = UNVERIFIED_CHEMICAL_FALLBACK
                for secret_key in ("dose", "ppe", "phi", "rei"):
                    item.pop(secret_key, None)
            remedies.append(item)

        version_tag, last_reviewed = self.compute_digest()
        now_utc = datetime.now(timezone.utc).isoformat()

        return KnowledgeSyncResponse(
            content_version=version_tag,
            retrieved_at=now_utc,
            source_updated_at=last_reviewed,
            crop_filter=crop_filter,
            crops=crops,
            diseases=diseases,
            remedies=remedies,
            procedures=procedures_doc.get("procedures", []),
            sources=sources_doc.get("sources", []),
            translations=translations_doc,
        )
