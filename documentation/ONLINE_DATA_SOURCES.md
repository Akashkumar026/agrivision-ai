# AgriVision AI — Verified Online Data Sources & Integration Rules (`v3.0.0`)

**Audit Principle**: Every listed institutional portal was investigated directly for public REST/JSON APIs, access protocols, licensing terms, and automated scraping restrictions. Where no open public developer API exists, AgriVision AI uses a **curated editorial verification pipeline** instead of unauthorized HTML scraping.

---

## 1. Source Availability, API & Licensing Matrix

| Source / Organization | Official Website | Public API / Machine Endpoint Status | Licence / Usage Terms | Integration Method in AgriVision AI |
| :--- | :--- | :--- | :--- | :--- |
| **Open-Meteo** | `https://open-meteo.com/` | **Live public HTTPS JSON REST API** (`https://api.open-meteo.com/v1/forecast`), **no API key required** for non-commercial use. Supports `temperature_2m`, `relative_humidity_2m`, `precipitation`, `wind_speed_10m`, `soil_temperature_0cm`, `soil_moisture_0_to_1cm`. | **CC BY 4.0** (free for non-commercial/educational use with visible attribution; commercial deployments require paid commercial tier). | **Direct HTTPS / Backend-proxied live retrieval** with `2 hr` TTL cache and deterministic spray/humidity advisories. |
| **NASA POWER (Agroclimatology)** | `https://power.larc.nasa.gov/` | **Live public HTTPS JSON REST API** (`community=AG`), **no API key required** for standard point queries. | US Government Public Domain / Open Data. | Optional secondary historical agroclimatology reference documented for backend enrichment. |
| **AGMARKNET via India OGD (`data.gov.in`)** | `https://agmarknet.gov.in/` & `https://data.gov.in/` | **Official HTTPS JSON REST API** (`https://api.data.gov.in/resource/9ef84268-d588-465a-a308-a864a43d0070`). Returns `state`, `district`, `market`, `commodity`, `variety`, `grade`, `min_price`, `max_price`, `modal_price`, `arrival_date`. | **Open Government Data License — India (OGDL)**: free integration with attribution; requires registered **`DATA_GOV_API_KEY`**. Sample keys are capped at 10 rows and rate-limited. | **Backend proxy (`/api/v1/market/prices`)** using server-side env var `DATA_GOV_API_KEY` (never in APK). Falls back cleanly when key unavailable; enforces `30 min` TTL. |
| **e-NAM (National Agriculture Market)** | `https://enam.gov.in/` | **No open documented public third-party REST API key program**. Frontend uses internal portal endpoints; select aggregated datasets are periodically published on `data.gov.in`. | Government portal terms; internal portal endpoints not licensed for unauthenticated mobile polling. | Do not poll internal web endpoints; surface e-NAM only via verified OGD datasets or explicit portal link/attribution. |
| **TNAU Agritech Portal** | `https://agritech.tnau.ac.in/` | **No public JSON REST API or RSS feed**. Server-rendered HTML/PHP pages. | TNAU educational copyright & portal attribution required. | **Bundled + curated backend sync updates**: agronomy updates reviewed and packaged as attributed JSON records (`source_url`, `last_reviewed`). No unauthorized automated scraping. |
| **ICAR (Indian Council of Agricultural Research)** | `https://icar.org.in/` | **No centralized public JSON REST API** for extension crop/disease guides (`epubs.icar.org.in` focuses on OAI-PMH journal metadata). | ICAR open educational attribution (`ICAR` / KVK). | **Bundled + curated backend sync updates** with explicit KVK/ICAR source URLs and review dates. |
| **National Horticulture Board (NHB)** | `https://nhb.gov.in/` | **No public JSON REST API** (internal ASP.NET `.asmx` SOAP web services tailored to portal web forms). | Government portal attribution. | Horticultural crop notes & statistics consumed strictly via documented OGD exports or curated reviewed updates. |
| **PPQS / CIB&RC (Pesticide Labels)** | `https://ppqs.gov.in/` | **No public JSON REST API**; official approved registrations & Major Uses of Pesticides (`CROP`) are published as periodic PDFs/Excel/HTML tables. | Legal compliance under the *Insecticides Act, 1968*; unverified chemical claims are unsafe and prohibited. | **Strict verification gate**: chemical guidance requires `verification_status == 'verified_label'` backed by explicit audited CIB&RC label fields (`formulation`, `dose`, `PPE`, `PHI`, `REI`). Absent exact label records, the app strictly shows expert/label-verification notice. |

---

## 2. Mandatory Metadata on Every Online / Synced Record

Every online response cached or displayed in AgriVision AI must include and preserve:
- `source` (organization name, e.g. `"Open-Meteo (CC BY 4.0)"`, `"AGMARKNET / data.gov.in"`)
- `source_url` (exact traceable URL)
- `source_updated_at` (reporting date / publication date supplied by upstream)
- `retrieved_at` (device/server UTC ISO-8601 retrieval timestamp)
- `validation_status` (`verified`, `verified_label`, or `pending_expert_verification`)

No screen or backend endpoint may fabricate market prices, weather forecasts, disease remedies, or chemical dosages when an external source or API key is unavailable.
