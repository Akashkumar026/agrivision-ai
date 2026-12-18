# AgriVision AI Backend API Service (`backend/app/`)

Single modular FastAPI service providing validated, versioned, source-attributed endpoints for the AgriVision AI mobile client.

## Endpoints (`v1`)

- `GET /api/v1/health`: Health, schema version, knowledge-base digest, and AGMARKNET key configuration status.
- `GET /api/v1/knowledge/sync`: Serves schema-validated, source-attributed crops, diseases, remedies (with strict chemical label verification gate), procedures, sources, and EN/TA/HI/TE translations.
- `GET /api/v1/market/prices`: Proxies live AGMARKNET daily commodity mandi prices (`data.gov.in` resource `9ef84268-d588-465a-a308-a864a43d0070`) when `DATA_GOV_API_KEY` is configured; returns an honest `provider_unconfigured` / `upstream_unavailable` status with empty list otherwise (never fabricates prices).
- `GET /api/v1/weather`: Queries Open-Meteo HTTPS API (`CC BY 4.0`) for forecast & soil telemetry plus deterministic crop-care weather advisories.
- `GET /api/v1/advisories`: Combines localized weather/agronomic scouting advisories and source metadata.

## Environment Setup

1. Create isolated virtual environment inside `backend/`:
   ```powershell
   cd backend
   python -m venv .venv
   .\.venv\Scripts\pip.exe install -r requirements.txt
   ```
2. Copy `.env.example` to `.env` and configure `DATA_GOV_API_KEY` if using live AGMARKNET market references. Never commit `.env`.
3. Run tests:
   ```powershell
   .\.venv\Scripts\pytest.exe -v
   ```
4. Start local API server:
   ```powershell
   .\.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000
   ```
   *(Android emulator accesses host via `http://10.0.2.2:8000`; production deployments should terminate TLS via HTTPS.)*
