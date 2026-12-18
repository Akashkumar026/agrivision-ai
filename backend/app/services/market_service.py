from __future__ import annotations

from datetime import datetime, timezone
from typing import Any

import httpx

from app.core.config import Settings
from app.core.rate_limit import BoundedTtlCache
from app.schemas.api_models import MarketPriceItem, MarketPriceResponse

AGMARKNET_RESOURCE_URL = (
    "https://api.data.gov.in/resource/9ef84268-d588-465a-a308-a864a43d0070"
)

CROP_TO_AGMARKNET_COMMODITY: dict[str, str] = {
    "rice": "Paddy(Dhan)(Common)",
    "tomato": "Tomato",
    "groundnut": "Groundnut",
    "chilli": "Chilli Red",
    "radish": "Raddish",
}


class MarketService:
    """Fetches & validates AGMARKNET daily wholesale prices via data.gov.in."""

    def __init__(
        self,
        settings: Settings,
        cache: BoundedTtlCache,
        client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._cache = cache
        self._client = client

    async def get_prices(
        self,
        *,
        crop: str | None = None,
        state: str | None = None,
        limit: int = 20,
        offset: int = 0,
    ) -> MarketPriceResponse:
        now_utc = datetime.now(timezone.utc).isoformat()
        norm_crop = crop.strip().lower() if crop else ""
        commodity = CROP_TO_AGMARKNET_COMMODITY.get(norm_crop, crop.strip() if crop else "")
        norm_state = state.strip() if state else ""
        content_id = f"market:{norm_crop or 'all'}:{norm_state or 'all'}:{limit}:{offset}"

        if not self._settings.data_gov_api_key:
            return MarketPriceResponse(
                content_id=content_id,
                available=False,
                status="provider_unconfigured",
                message=(
                    "DATA_GOV_API_KEY is not configured on backend. "
                    "Use your local mandi rate in the estimator."
                ),
                retrieved_at=now_utc,
                validation_status="unavailable",
                limit=limit,
                offset=offset,
                total=0,
                items=[],
            )

        cached = self._cache.get(content_id)
        if cached is not None:
            return cached

        params: dict[str, Any] = {
            "api-key": self._settings.data_gov_api_key,
            "format": "json",
            "limit": limit,
            "offset": offset,
        }
        if commodity:
            params["filters[commodity]"] = commodity
        if norm_state:
            params["filters[state]"] = norm_state

        try:
            owns_client = self._client is None
            client = self._client or httpx.AsyncClient(
                timeout=self._settings.http_timeout_seconds
            )
            try:
                resp = await client.get(AGMARKNET_RESOURCE_URL, params=params)
                resp.raise_for_status()
                raw = resp.json()
            finally:
                if owns_client:
                    await client.aclose()
        except (httpx.HTTPError, ValueError):
            return MarketPriceResponse(
                content_id=content_id,
                available=False,
                status="upstream_unavailable",
                message=(
                    "AGMARKNET upstream service unavailable or timed out. "
                    "Showing no live prices; user-entered estimator continues offline."
                ),
                retrieved_at=now_utc,
                validation_status="unavailable",
                limit=limit,
                offset=offset,
                total=0,
                items=[],
            )

        records = raw.get("records") if isinstance(raw, dict) else None
        if not isinstance(records, list):
            return MarketPriceResponse(
                content_id=content_id,
                available=False,
                status="upstream_unavailable",
                message="Unexpected payload schema from AGMARKNET.",
                retrieved_at=now_utc,
                validation_status="invalid",
                limit=limit,
                offset=offset,
                total=0,
                items=[],
            )

        valid_items: list[MarketPriceItem] = []
        latest_arrival: str | None = None
        for rec in records:
            if not isinstance(rec, dict):
                continue
            item = _parse_market_item(rec)
            if item is not None:
                valid_items.append(item)
                if latest_arrival is None and item.arrival_date:
                    latest_arrival = item.arrival_date

        result = MarketPriceResponse(
            content_id=content_id,
            available=True,
            status="verified",
            retrieved_at=now_utc,
            source_updated_at=latest_arrival,
            validation_status="verified",
            limit=limit,
            offset=offset,
            total=int(raw.get("total", len(valid_items))) if isinstance(raw, dict) else len(valid_items),
            items=valid_items,
        )
        self._cache.set(content_id, result, ttl_seconds=1800)
        return result


def _parse_market_item(rec: dict[str, Any]) -> MarketPriceItem | None:
    try:
        min_p = float(rec.get("min_price", -1))
        max_p = float(rec.get("max_price", -1))
        modal_p = float(rec.get("modal_price", -1))
        if min_p < 0 or max_p < 0 or modal_p < 0:
            return None
        market = str(rec.get("market", "")).strip()
        commodity = str(rec.get("commodity", "")).strip()
        state = str(rec.get("state", "")).strip()
        district = str(rec.get("district", "")).strip()
        arrival = str(rec.get("arrival_date", "")).strip()
        if not (market and commodity and arrival):
            return None
        return MarketPriceItem(
            state=state,
            district=district,
            market=market,
            commodity=commodity,
            variety=str(rec["variety"]).strip() if rec.get("variety") else None,
            grade=str(rec["grade"]).strip() if rec.get("grade") else None,
            min_price=min_p,
            max_price=max_p,
            modal_price=modal_p,
            arrival_date=arrival,
        )
    except (TypeError, ValueError):
        return None
