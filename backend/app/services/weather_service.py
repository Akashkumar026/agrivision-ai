from __future__ import annotations

from datetime import datetime, timezone
from typing import Any

import httpx

from app.core.config import Settings
from app.core.rate_limit import BoundedTtlCache
from app.schemas.api_models import WeatherAdvisoryItem, WeatherAdvisoryResponse

OPEN_METEO_URL = "https://api.open-meteo.com/v1/forecast"


class WeatherService:
    """Queries Open-Meteo HTTPS API and derives deterministic crop advisories."""

    def __init__(
        self,
        settings: Settings,
        cache: BoundedTtlCache,
        client: httpx.AsyncClient | None = None,
    ) -> None:
        self._settings = settings
        self._cache = cache
        self._client = client

    async def get_weather_advisory(
        self,
        *,
        latitude: float,
        longitude: float,
        location_label: str = "Selected Region",
        crop: str | None = None,
    ) -> WeatherAdvisoryResponse:
        now_utc = datetime.now(timezone.utc).isoformat()
        lat_r = round(latitude, 2)
        lon_r = round(longitude, 2)
        crop_norm = (crop or "").strip().lower()
        cache_key = f"weather:{lat_r}:{lon_r}:{crop_norm or 'general'}"

        cached = self._cache.get(cache_key)
        if cached is not None:
            return cached

        params = {
            "latitude": lat_r,
            "longitude": lon_r,
            "current": "temperature_2m,relative_humidity_2m,precipitation,wind_speed_10m",
            "hourly": "soil_temperature_0cm",
            "forecast_days": 1,
            "timezone": "auto",
        }

        try:
            owns_client = self._client is None
            client = self._client or httpx.AsyncClient(
                timeout=self._settings.http_timeout_seconds
            )
            try:
                resp = await client.get(OPEN_METEO_URL, params=params)
                resp.raise_for_status()
                raw = resp.json()
            finally:
                if owns_client:
                    await client.aclose()
        except (httpx.HTTPError, ValueError):
            return WeatherAdvisoryResponse(
                content_id=cache_key,
                available=False,
                status="upstream_unavailable",
                message=(
                    "Open-Meteo weather provider unavailable or timed out. "
                    "Offline crop guidance remains fully accessible."
                ),
                retrieved_at=now_utc,
                validation_status="unavailable",
                latitude=lat_r,
                longitude=lon_r,
                location_label=location_label,
                advisories=[],
            )

        current = raw.get("current") if isinstance(raw, dict) else None
        if not isinstance(current, dict):
            return WeatherAdvisoryResponse(
                content_id=cache_key,
                available=False,
                status="upstream_unavailable",
                message="Unexpected response payload from Open-Meteo.",
                retrieved_at=now_utc,
                validation_status="invalid",
                latitude=lat_r,
                longitude=lon_r,
                location_label=location_label,
                advisories=[],
            )

        temp_c = _opt_float(current.get("temperature_2m"))
        humidity = _opt_float(current.get("relative_humidity_2m"))
        precip = _opt_float(current.get("precipitation"))
        wind = _opt_float(current.get("wind_speed_10m"))
        obs_time = str(current.get("time") or now_utc)

        soil_temp: float | None = None
        hourly = raw.get("hourly")
        if isinstance(hourly, dict):
            st_list = hourly.get("soil_temperature_0cm")
            if isinstance(st_list, list) and st_list:
                soil_temp = _opt_float(st_list[0])

        advisories = build_deterministic_advisories(
            temp_c=temp_c,
            humidity_pct=humidity,
            precipitation_mm=precip,
            wind_speed_kmh=wind,
            crop=crop_norm or None,
        )

        result = WeatherAdvisoryResponse(
            content_id=cache_key,
            available=True,
            status="verified",
            retrieved_at=now_utc,
            source_updated_at=obs_time,
            validation_status="verified",
            latitude=lat_r,
            longitude=lon_r,
            location_label=location_label,
            temperature_c=temp_c,
            humidity_pct=humidity,
            precipitation_mm=precip,
            wind_speed_kmh=wind,
            soil_temperature_0cm=soil_temp,
            advisories=advisories,
        )
        self._cache.set(cache_key, result, ttl_seconds=7200)
        return result


def _opt_float(val: Any) -> float | None:
    if val is None:
        return None
    try:
        return float(val)
    except (TypeError, ValueError):
        return None


def build_deterministic_advisories(
    *,
    temp_c: float | None,
    humidity_pct: float | None,
    precipitation_mm: float | None,
    wind_speed_kmh: float | None,
    crop: str | None = None,
) -> list[WeatherAdvisoryItem]:
    items: list[WeatherAdvisoryItem] = []

    if humidity_pct is not None and humidity_pct >= 80.0:
        crop_note = f" (especially for {crop} foliage)" if crop else ""
        items.append(
            WeatherAdvisoryItem(
                code="high_humidity_fungal_scouting",
                severity="warning",
                title="High Humidity — Increase Field Scouting",
                guidance=(
                    f"Relative humidity is elevated ({humidity_pct:.0f}%){crop_note}. "
                    "Inspect lower leaves for early fungal or blight spots and improve drainage/airflow."
                ),
            )
        )

    if precipitation_mm is not None and precipitation_mm > 0.2:
        items.append(
            WeatherAdvisoryItem(
                code="rainfall_spray_delay",
                severity="caution",
                title="Active Rain — Avoid Foliar Spraying",
                guidance=(
                    f"Observed rainfall is {precipitation_mm:.1f} mm. "
                    "Avoid spraying in wet foliage to prevent wash-off and mechanical bacterial spread."
                ),
            )
        )

    if wind_speed_kmh is not None and wind_speed_kmh >= 15.0:
        items.append(
            WeatherAdvisoryItem(
                code="high_wind_spray_caution",
                severity="caution",
                title="Windy Conditions — Drift Risk",
                guidance=(
                    f"Wind speed is {wind_speed_kmh:.1f} km/h. "
                    "Avoid foliar sprays due to drift hazard; wait for calmer conditions."
                ),
            )
        )

    if temp_c is not None and temp_c >= 36.0:
        items.append(
            WeatherAdvisoryItem(
                code="heat_irrigation_stress",
                severity="caution",
                title="High Temperature — Monitor Soil Moisture",
                guidance=(
                    f"Temperature is {temp_c:.1f} °C. "
                    "Schedule irrigation during cool morning or evening hours rather than midday."
                ),
            )
        )

    if not items:
        items.append(
            WeatherAdvisoryItem(
                code="moderate_field_conditions",
                severity="info",
                title="Moderate Field Conditions",
                guidance=(
                    "Current weather metrics show no acute rainfall or wind restrictions. "
                    "Continue routine scouting and confirm local symptoms with a KVK/agronomist before any input."
                ),
            )
        )

    return items
