from __future__ import annotations

from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Query, Request

from app.schemas.api_models import (
    SCHEMA_VERSION,
    AdvisoryFeedResponse,
    HealthResponse,
    KnowledgeSyncResponse,
    MarketPriceResponse,
    WeatherAdvisoryResponse,
)
from app.services.knowledge_service import KnowledgeService
from app.services.market_service import MarketService
from app.services.weather_service import WeatherService

router = APIRouter(prefix="/api/v1", tags=["v1"])


def enforce_rate_limit(request: Request) -> None:
    limiter = request.app.state.rate_limiter
    client_host = request.client.host if request.client else "unknown"
    if not limiter.allow(client_host):
        raise HTTPException(
            status_code=429,
            detail="Rate limit exceeded. Retry after 60 seconds.",
        )


@router.get("/health", response_model=HealthResponse, dependencies=[Depends(enforce_rate_limit)])
async def health(request: Request) -> HealthResponse:
    kb_service: KnowledgeService = request.app.state.kb_service
    settings = request.app.state.settings
    version_tag, _ = kb_service.compute_digest()
    return HealthResponse(
        schema_version=SCHEMA_VERSION,
        status="ok",
        knowledge_version=version_tag,
        agmarknet_configured=bool(settings.data_gov_api_key),
        server_time_utc=datetime.now(timezone.utc).isoformat(),
    )


@router.get("/knowledge/sync", response_model=KnowledgeSyncResponse, dependencies=[Depends(enforce_rate_limit)])
async def knowledge_sync(
    request: Request,
    crop: str | None = Query(default=None, description="Optional crop ID filter"),
) -> KnowledgeSyncResponse:
    kb_service: KnowledgeService = request.app.state.kb_service
    try:
        return kb_service.get_sync_payload(crop=crop)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except FileNotFoundError as exc:
        raise HTTPException(status_code=500, detail=str(exc)) from exc


@router.get("/market/prices", response_model=MarketPriceResponse, dependencies=[Depends(enforce_rate_limit)])
async def market_prices(
    request: Request,
    crop: str | None = Query(default=None),
    state: str | None = Query(default=None),
    limit: int = Query(default=20, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
) -> MarketPriceResponse:
    market_service: MarketService = request.app.state.market_service
    return await market_service.get_prices(
        crop=crop, state=state, limit=limit, offset=offset
    )


@router.get("/weather", response_model=WeatherAdvisoryResponse, dependencies=[Depends(enforce_rate_limit)])
async def weather(
    request: Request,
    latitude: float = Query(default=11.0168, ge=-90.0, le=90.0),
    longitude: float = Query(default=76.9558, ge=-180.0, le=180.0),
    location_label: str = Query(default="Coimbatore, Tamil Nadu", max_length=120),
    crop: str | None = Query(default=None),
) -> WeatherAdvisoryResponse:
    weather_service: WeatherService = request.app.state.weather_service
    return await weather_service.get_weather_advisory(
        latitude=latitude,
        longitude=longitude,
        location_label=location_label,
        crop=crop,
    )


@router.get("/advisories", response_model=AdvisoryFeedResponse, dependencies=[Depends(enforce_rate_limit)])
async def advisories(
    request: Request,
    latitude: float = Query(default=11.0168, ge=-90.0, le=90.0),
    longitude: float = Query(default=76.9558, ge=-180.0, le=180.0),
    location_label: str = Query(default="Coimbatore, Tamil Nadu", max_length=120),
    crop: str | None = Query(default=None),
) -> AdvisoryFeedResponse:
    weather_service: WeatherService = request.app.state.weather_service
    wx = await weather_service.get_weather_advisory(
        latitude=latitude,
        longitude=longitude,
        location_label=location_label,
        crop=crop,
    )
    return AdvisoryFeedResponse(
        content_id=f"adv:{wx.content_id}",
        retrieved_at=wx.retrieved_at,
        source_updated_at=wx.source_updated_at,
        validation_status=wx.validation_status,
        weather_available=wx.available,
        advisories=wx.advisories,
    )
