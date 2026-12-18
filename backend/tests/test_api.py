from __future__ import annotations

import json
from pathlib import Path

import httpx
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app
from app.schemas.api_models import UNVERIFIED_CHEMICAL_FALLBACK

REPO_KB_DIR = Path(__file__).resolve().parents[2] / "knowledge_base"


def _build_client(
    *,
    api_key: str = "",
    rate_limit: int = 60,
    handler=None,
) -> TestClient:
    settings = Settings(
        data_gov_api_key=api_key,
        rate_limit_per_min=rate_limit,
        http_timeout_seconds=5.0,
        knowledge_base_dir=REPO_KB_DIR,
    )
    async_client = (
        httpx.AsyncClient(transport=httpx.MockTransport(handler))
        if handler is not None
        else None
    )
    return TestClient(create_app(settings=settings, http_client=async_client))


def test_health_and_knowledge_sync_chemical_safety() -> None:
    client = _build_client()
    r = client.get("/api/v1/health")
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ok"
    assert body["agmarknet_configured"] is False
    assert body["knowledge_version"].startswith("3.0.0+")

    kb = client.get("/api/v1/knowledge/sync?crop=rice")
    assert kb.status_code == 200
    kb_json = kb.json()
    assert len(kb_json["crops"]) == 1
    assert kb_json["crops"][0]["crop_id"] == "rice"
    chem_items = [x for x in kb_json["remedies"] if x["category"] == "chemical"]
    assert chem_items
    for c in chem_items:
        assert c["guidance"] == UNVERIFIED_CHEMICAL_FALLBACK
        assert "dose" not in c

    bad = client.get("/api/v1/knowledge/sync?crop=mango")
    assert bad.status_code == 400


def test_market_prices_unconfigured_never_invents_prices() -> None:
    client = _build_client(api_key="")
    res = client.get("/api/v1/market/prices?crop=tomato&limit=5&offset=0")
    assert res.status_code == 200
    data = res.json()
    assert data["available"] is False
    assert data["status"] == "provider_unconfigured"
    assert data["items"] == []


def test_market_prices_validates_and_filters_negative_upstream_records() -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        assert "api.data.gov.in" in str(request.url)
        payload = {
            "total": 2,
            "records": [
                {
                    "state": "Tamil Nadu",
                    "district": "Coimbatore",
                    "market": "Coimbatore APMC",
                    "commodity": "Tomato",
                    "min_price": "1200",
                    "max_price": "1800",
                    "modal_price": "1500",
                    "arrival_date": "18/12/2026",
                },
                {
                    "state": "Tamil Nadu",
                    "district": "Erode",
                    "market": "BadRow",
                    "commodity": "Tomato",
                    "min_price": "-10",
                    "max_price": "100",
                    "modal_price": "50",
                    "arrival_date": "18/12/2026",
                },
            ],
        }
        return httpx.Response(200, content=json.dumps(payload))

    client = _build_client(api_key="test-key", handler=handler)
    res = client.get("/api/v1/market/prices?crop=tomato")
    assert res.status_code == 200
    data = res.json()
    assert data["available"] is True
    assert data["status"] == "verified"
    assert len(data["items"]) == 1
    assert data["items"][0]["modal_price"] == 1500.0
    assert data["source_updated_at"] == "18/12/2026"


def test_weather_advisories_and_upstream_timeout_graceful_fallback() -> None:
    def ok_handler(request: httpx.Request) -> httpx.Response:
        assert "open-meteo.com" in str(request.url)
        return httpx.Response(
            200,
            json={
                "current": {
                    "time": "2026-12-18T09:00",
                    "temperature_2m": 28.4,
                    "relative_humidity_2m": 86.0,
                    "precipitation": 0.0,
                    "wind_speed_10m": 8.0,
                },
                "hourly": {"soil_temperature_0cm": [26.2]},
            },
        )

    client = _build_client(handler=ok_handler)
    wx = client.get("/api/v1/weather?latitude=11.0&longitude=77.0&crop=tomato")
    assert wx.status_code == 200
    wdata = wx.json()
    assert wdata["available"] is True
    assert wdata["humidity_pct"] == 86.0
    assert any(a["code"] == "high_humidity_fungal_scouting" for a in wdata["advisories"])

    adv = client.get("/api/v1/advisories?latitude=11.0&longitude=77.0&crop=tomato")
    assert adv.status_code == 200
    assert adv.json()["weather_available"] is True

    def fail_handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ReadTimeout("timeout", request=request)

    down_client = _build_client(handler=fail_handler)
    down_res = down_client.get("/api/v1/weather")
    assert down_res.status_code == 200
    assert down_res.json()["available"] is False
    assert down_res.json()["status"] == "upstream_unavailable"


def test_rate_limit_enforced() -> None:
    client = _build_client(rate_limit=5)
    statuses = [client.get("/api/v1/health").status_code for _ in range(7)]
    assert statuses[:5] == [200, 200, 200, 200, 200]
    assert 429 in statuses[5:]
