# Kandawgyi Botanical Field Guide — Backend REST API

Python **FastAPI + MongoDB (Motor / Beanie ODM)** backend for the **Smart Botanical Field-Guide Mobile Application with Interactive 3D Visualization for Kandawgyi National Gardens** (Pyin Oo Lwin).

## Directory Structure

```text
kandawgyi-backend/
├── app/
│   ├── main.py                 # FastAPI entry point, CORS, /static, /admin, /api/v1/health
│   ├── config/
│   │   ├── __init__.py         # Pydantic Settings loaded from .env
│   │   └── database.py         # Motor + Beanie ODM connection
│   ├── models/
│   │   └── plant_model.py      # Plant, Zone, Hotspot MongoDB documents
│   ├── schemas/
│   │   └── plant_schema.py     # Request, Response, and Delta Sync schemas
│   ├── controllers/
│   │   └── plant_controller.py # CRUD, QR lookup, Delta Sync, .glb upload, 16-species seed
│   └── routes/
│       └── plant_routes.py     # REST endpoints + X-API-Key guard
├── static/
│   ├── admin.html              # Web Admin Portal (/admin)
│   └── models/                 # .glb 3D models (< 5 MB)
├── tests/
│   └── test_api.py             # Backend unit & integration tests
├── .env.example
└── requirements.txt
```

## Setup & Run

1. Create and configure `.env` from `.env.example`:
   ```bash
   cp .env.example .env
   ```
2. Activate the virtual environment and install dependencies:
   ```powershell
   .\venv\Scripts\activate
   pip install -r requirements.txt
   ```
3. Ensure MongoDB is running (default: `mongodb://localhost:27017`), then start FastAPI:
   ```powershell
   uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
   ```
4. Access interactive API docs & Admin Portal:
   - Swagger UI: `http://localhost:8000/docs`
   - Admin Web Portal: `http://localhost:8000/admin`
   - Health Check: `http://localhost:8000/api/v1/health`

## Key Endpoints

- `GET /api/v1/plants` — Search (`q`) and filter (`zone_id`, `family`) with pagination
- `GET /api/v1/plants/qr/{qr_code}` — Lookup plant by QR identifier
- `GET /api/v1/plants/{plant_id}` — Plant detail
- `POST /api/v1/plants` / `PATCH` / `DELETE` — Admin CRUD (`X-API-Key` header)
- `POST /api/v1/plants/{plant_id}/model` — Upload `.glb` 3D model (max 5 MB)
- `GET /api/v1/zones` & `GET /api/v1/zones/{zone_id}/plants` — Garden zone directory
- `POST /api/v1/sync` — Full & Delta Sync (`last_sync`, `deleted_plant_ids`, `server_time`)

## Running Tests

```powershell
.\venv\Scripts\python.exe -m unittest discover -s tests -v
```
