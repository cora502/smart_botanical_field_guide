# Kandawgyi Botanical Field Guide (Mobile App)

**ပြင်ဦးလွင် ကန်တော်ကြီးအမျိုးသားဥယျာဉ် ရုက္ခဗေဒ လမ်းညွှန်အက်ပလီကေးရှင်း**

Offline-First Flutter mobile application built with **BLoC / Cubit**, **Dio**, **`mobile_scanner`**, and **`model_viewer_plus`** for interactive 3D plant exploration at National Kandawgyi Gardens, Pyin Oo Lwin.

## Architecture (`lib/`)

```text
lib/
├── constants/      # Theme colors, API endpoints, bilingual Myanmar/English strings
├── models/         # PlantModel, ZoneModel, HotspotModel, SyncResultModel
├── services/       # DioClient, PlantApiService, ModelCacheService, ConnectivityService
├── cache/          # LocalCache (SharedPreferences) & SeedLoader (assets/data/seed_data.json)
├── repositories/   # PlantRepository (Offline-First read + Delta Sync)
├── logic/          # PlantBloc, QrScannerCubit, SyncCubit, LocaleCubit
├── ui/             # Home, QR Scanner, Plant Detail, Search & Filter, Zone Map, Widgets
└── main.dart
```

## Key Features

- **QR Code Identification (FR-01):** Scan garden QR signs via `mobile_scanner` or enter codes manually (e.g. `orchid_01`, `rose_01`, `med_01`, `water_01`). Invalid codes show a safe error dialog without crashing.
- **Interactive 3D Viewer (FR-02):** 360° rotate, pinch-to-zoom, auto-rotate toggle, fullscreen view, and tappable morphological hotspots on `.glb` models (< 5 MB).
- **100% Offline-First & Delta Sync (FR-06, NFR-02):** Pre-bundled botanical dataset (`assets/data/seed_data.json`) and `.glb` models (`assets/models/`) work even on a cold offline first launch, and automatically delta-sync with FastAPI `/api/v1/sync` when online.
- **Bilingual UI (NFR-04):** Instant Myanmar / English switching.

## Running the App

```bash
flutter pub get
# Default Android emulator backend URL is http://10.0.2.2:8000
flutter run

# Override backend URL for a physical device:
flutter run --dart-define=API_BASE_URL=http://<YOUR_LAN_IP>:8000
```

## Running Static Analysis & Tests

```bash
flutter analyze
flutter test
```
