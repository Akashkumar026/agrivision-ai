from __future__ import annotations

from typing import Any
from pydantic import BaseModel, Field

SCHEMA_VERSION = "1.0.0"
UNVERIFIED_CHEMICAL_FALLBACK = (
    "Chemical recommendation requires verification from an agricultural expert "
    "or approved product label."
)


class HealthResponse(BaseModel):
    schema_version: str = SCHEMA_VERSION
    status: str = "ok"
    knowledge_version: str
    agmarknet_configured: bool
    server_time_utc: str


class KnowledgeSyncResponse(BaseModel):
    schema_version: str = SCHEMA_VERSION
    content_id: str = "kb:bundle:v3"
    content_version: str
    source: str = "AgriVision Curated Agronomic Registry (ICAR / TNAU / NHB / PPQS)"
    source_url: str = "https://icar.org.in/"
    retrieved_at: str
    source_updated_at: str
    validation_status: str = "verified"
    crop_filter: str | None = None
    crops: list[dict[str, Any]]
    diseases: list[dict[str, Any]]
    remedies: list[dict[str, Any]]
    procedures: list[dict[str, Any]]
    sources: list[dict[str, Any]]
    translations: dict[str, Any] = Field(default_factory=dict)


class MarketPriceItem(BaseModel):
    state: str
    district: str
    market: str
    commodity: str
    variety: str | None = None
    grade: str | None = None
    unit: str = "INR/Quintal"
    min_price: float = Field(ge=0.0)
    max_price: float = Field(ge=0.0)
    modal_price: float = Field(ge=0.0)
    arrival_date: str


class MarketPriceResponse(BaseModel):
    schema_version: str = SCHEMA_VERSION
    content_id: str
    available: bool
    status: str  # verified | provider_unconfigured | upstream_unavailable
    message: str | None = None
    source: str = "AGMARKNET / Directorate of Marketing & Inspection (data.gov.in)"
    source_url: str = (
        "https://api.data.gov.in/resource/9ef84268-d588-465a-a308-a864a43d0070"
    )
    retrieved_at: str
    source_updated_at: str | None = None
    ttl_seconds: int = 1800
    validation_status: str
    limit: int
    offset: int
    total: int
    items: list[MarketPriceItem] = Field(default_factory=list)


class WeatherAdvisoryItem(BaseModel):
    code: str
    severity: str  # info | caution | warning
    title: str
    guidance: str


class WeatherAdvisoryResponse(BaseModel):
    schema_version: str = SCHEMA_VERSION
    content_id: str
    available: bool
    status: str  # verified | upstream_unavailable
    message: str | None = None
    source: str = "Open-Meteo Weather API (CC BY 4.0)"
    source_url: str = "https://api.open-meteo.com/v1/forecast"
    retrieved_at: str
    source_updated_at: str | None = None
    ttl_seconds: int = 7200
    validation_status: str
    latitude: float
    longitude: float
    location_label: str
    temperature_c: float | None = None
    humidity_pct: float | None = None
    precipitation_mm: float | None = None
    wind_speed_kmh: float | None = None
    soil_temperature_0cm: float | None = None
    advisories: list[WeatherAdvisoryItem] = Field(default_factory=list)


class AdvisoryFeedResponse(BaseModel):
    schema_version: str = SCHEMA_VERSION
    content_id: str
    source: str = "Open-Meteo + AgriVision Deterministic Crop Rule Engine"
    source_url: str = "https://open-meteo.com/"
    retrieved_at: str
    source_updated_at: str | None = None
    validation_status: str
    weather_available: bool
    advisories: list[WeatherAdvisoryItem] = Field(default_factory=list)
