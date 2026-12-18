from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path


@dataclass(frozen=True)
class Settings:
    """Environment-driven configuration for AgriVision AI Backend API."""

    data_gov_api_key: str = ""
    cors_origins: tuple[str, ...] = ("https://localhost", "http://localhost:8080")
    rate_limit_per_min: int = 60
    http_timeout_seconds: float = 10.0
    knowledge_base_dir: Path = field(default_factory=lambda: _default_kb_dir())

    @classmethod
    def from_env(cls) -> "Settings":
        raw_origins = os.getenv(
            "AGRIVISION_API_CORS_ORIGINS",
            "https://localhost,http://localhost:8080",
        )
        origins = tuple(o.strip() for o in raw_origins.split(",") if o.strip())
        raw_kb = os.getenv("KNOWLEDGE_BASE_DIR", "").strip()
        kb_dir = Path(raw_kb).resolve() if raw_kb else _default_kb_dir()
        return cls(
            data_gov_api_key=os.getenv("DATA_GOV_API_KEY", "").strip(),
            cors_origins=origins,
            rate_limit_per_min=max(5, int(os.getenv("RATE_LIMIT_PER_MIN", "60"))),
            http_timeout_seconds=max(
                2.0, float(os.getenv("HTTP_TIMEOUT_SECONDS", "10.0"))
            ),
            knowledge_base_dir=kb_dir,
        )


def _default_kb_dir() -> Path:
    return Path(__file__).resolve().parents[3] / "knowledge_base"
