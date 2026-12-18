from __future__ import annotations

import httpx
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.config import Settings
from app.core.rate_limit import BoundedTtlCache, SlidingWindowRateLimiter
from app.routers.v1 import router as v1_router
from app.services.knowledge_service import KnowledgeService
from app.services.market_service import MarketService
from app.services.weather_service import WeatherService


def create_app(
    settings: Settings | None = None,
    http_client: httpx.AsyncClient | None = None,
) -> FastAPI:
    cfg = settings or Settings.from_env()
    app = FastAPI(
        title="AgriVision AI API",
        version="3.0.0",
        description="Validated offline-first sync & agricultural data proxy for AgriVision AI.",
    )

    app.add_middleware(
        CORSMiddleware,
        allow_origins=list(cfg.cors_origins),
        allow_credentials=False,
        allow_methods=["GET"],
        allow_headers=["*"],
    )

    cache = BoundedTtlCache(max_items=256)
    app.state.settings = cfg
    app.state.rate_limiter = SlidingWindowRateLimiter(cfg.rate_limit_per_min)
    app.state.kb_service = KnowledgeService(cfg.knowledge_base_dir)
    app.state.market_service = MarketService(cfg, cache, client=http_client)
    app.state.weather_service = WeatherService(cfg, cache, client=http_client)

    app.include_router(v1_router)
    return app


app = create_app()
