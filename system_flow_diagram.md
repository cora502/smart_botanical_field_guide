# System Flow Diagram — Kandawgyi Botanical Field Guide

**Project:** Smart Botanical Field-Guide Mobile Application with Interactive 3D Visualization for Kandawgyi National Gardens  
**Stack:** Flutter (BLoC / Cubit, Dio, `mobile_scanner`, `model_viewer_plus`) + Python FastAPI + MongoDB (Motor / Beanie ODM)

---

## ၁။ Overall System Flow Diagram

```mermaid
flowchart TD
    Start(["App Launch (main.dart)"]) --> SeedCheck{"LocalCache Empty?"}
    SeedCheck -- Yes --> LoadSeed["Load Bundled Seed (assets/data/seed_data.json)"]
    SeedCheck -- No --> Home["HomeScreen (Featured Plants & Quick Actions)"]
    LoadSeed --> Home

    Home --> NetCheck{"Internet Online?"}
    NetCheck -- Yes --> BgSync["SyncCubit -> POST /api/v1/sync"]
    NetCheck -- No --> OfflineBanner["Show Offline Banner (100% Offline Mode)"]

    BgSync --> MongoDB[("MongoDB (plants, zones)")]
    MongoDB --> UpdateCache["Update LocalCache (SharedPreferences)"]
    UpdateCache --> Home

    Home --> ScanAction["QR Scanner (QrScannerScreen)"]
    Home --> SearchAction["Search & Filter (SearchScreen)"]
    Home --> ZoneAction["Garden Zone Map (ZoneMapScreen)"]

    ScanAction --> ScanInput{"Scan Mode"}
    ScanInput -- Camera --> CameraQR["Live Camera (mobile_scanner)"]
    ScanInput -- Gallery / File --> PhotoQR["Pick Photo (analyzeImage / BarcodeDetector)"]
    ScanInput -- Manual Input --> ManualQR["Enter QR Code (e.g. orchid_01)"]

    CameraQR --> ValidateQR["QrScannerCubit.handleCode()"]
    PhotoQR --> ValidateQR
    ManualQR --> ValidateQR

    ValidateQR --> FormatOK{"Valid Format?"}
    FormatOK -- No --> InvalidDialog["Show Dialog: Invalid Plant QR Code"]
    FormatOK -- Yes --> LookupCache{"Found in LocalCache?"}

    LookupCache -- Yes --> Detail["PlantDetailScreen"]
    LookupCache -- No --> OnlineLookup{"Online?"}
    OnlineLookup -- No --> InvalidDialog
    OnlineLookup -- Yes --> ApiQR["GET /api/v1/plants/qr/{code}"]
    ApiQR -- 200 OK --> SaveOne["Upsert to LocalCache"] --> Detail
    ApiQR -- 404 --> InvalidDialog

    SearchAction --> FilterLogic["PlantBloc Filter (Query / Zone / Family)"] --> Detail
    ZoneAction --> SelectZone["Select Zone -> Filter Plants"] --> SearchAction

    Detail --> Resolve3D["ModelCacheService.resolve()"]
    Resolve3D --> IsBundled{"Bundled .glb Asset?"}
    IsBundled -- Yes --> LoadAsset["Load assets/models/*.glb (0ms)"]
    IsBundled -- No --> CheckFile{"Valid Cached .glb File?"}
    CheckFile -- Yes --> LoadFile["Load Local Cached .glb"]
    CheckFile -- No --> DownloadGLB["Download /static/models/*.glb (< 5 MB)"]
    DownloadGLB --> LoadFile

    LoadAsset --> Viewer3D["ModelViewerCard (360° Rotate, Zoom, Hotspots)"]
    LoadFile --> Viewer3D
```

---

## ၂။ Offline-First & Delta Sync Sequence Diagram

```mermaid
sequenceDiagram
    actor User as Garden Visitor
    participant UI as Flutter UI (HomeScreen)
    participant Bloc as PlantBloc / SyncCubit
    participant Repo as PlantRepository
    participant Cache as LocalCache + SeedLoader
    participant API as FastAPI (/api/v1)
    participant DB as MongoDB (Beanie ODM)

    User->>UI: Open App
    UI->>Cache: ensureOfflineSeed()
    alt Cache is empty on cold start
        Cache-->>UI: Load seed_data.json (4 zones, 16 plants, lastSync = null)
    else Cache already populated
        Cache-->>UI: Return cached plants & zones immediately
    end

    UI->>Bloc: Check connectivity
    alt Online
        Bloc->>Repo: sync()
        Repo->>Cache: getLastSync()
        Repo->>API: POST /api/v1/sync (last_sync)
        API->>DB: Query plants & zones updated_at > last_sync
        DB-->>API: Changed plants, zones, deleted_plant_ids
        API-->>Repo: SyncResponse (server_time, full_sync, changes)
        Repo->>Cache: Save/Upsert plants & zones, remove deleted_plant_ids, saveLastSync(server_time)
        Repo-->>Bloc: SyncResultModel
        Bloc-->>UI: Refresh UI silently
    else Offline
        Bloc-->>UI: Show Offline Banner & serve 100% from LocalCache
    end
```

---

## ၃။ Admin Content Management Flow (`/admin` & REST API)

```mermaid
flowchart LR
    Admin(["Botanist / Admin"]) --> Portal["Admin Web Portal (/admin)"]
    Portal --> Auth{"Valid X-API-Key?"}
    Auth -- No --> Err401["401 Unauthorized"]
    Auth -- Yes --> Action{"Admin Action"}
    Action -- "Create / Edit Plant" --> CrudAPI["POST / PATCH /api/v1/plants"]
    Action -- "Soft Delete" --> DelAPI["DELETE /api/v1/plants/{id}"]
    Action -- "Upload 3D Model" --> UploadAPI["POST /api/v1/plants/{id}/model"]
    UploadAPI --> ValidateGLB{"Extension == .glb & Size <= 5 MB?"}
    ValidateGLB -- No --> Err400["400 / 413 Rejected"]
    ValidateGLB -- Yes --> SaveStatic["Save to static/models/ & Update MongoDB"]
    CrudAPI --> MongoDB2[("MongoDB")]
    DelAPI --> MongoDB2
    SaveStatic --> MongoDB2
    Portal --> QRPrint["Printable QR Labels (/qr-codes)"]
```
