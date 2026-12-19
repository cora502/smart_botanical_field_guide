"""FastAPI Application Entry Point။

Server စတင်ချိန်တွင် MongoDB နှင့် ချိတ်ဆက်၊ နမူနာဒေတာ ထည့်သွင်း၊
CORS နှင့် Static File (3D Model) ဝန်ဆောင်မှုများကို ပြင်ဆင်ပေးသည်။
"""

import io
import logging
import mimetypes
from contextlib import asynccontextmanager
from pathlib import Path

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, Response
from fastapi.staticfiles import StaticFiles
from gridfs.errors import NoFile
from motor.motor_asyncio import AsyncIOMotorGridFSBucket

from app.config import BASE_DIR, settings
from app.config.database import (
    close_mongo_connection,
    connect_to_mongo,
    get_database,
)
from app.controllers.plant_controller import seed_database
from app.routes.plant_routes import router
from app.schemas.plant_schema import HealthResponse
from app.services.botanical_rag import botanical_rag
from app.services.plant_identifier import plant_identifier

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)-8s | %(name)s | %(message)s",
)
logger = logging.getLogger(__name__)

STATIC_DIR = BASE_DIR / "static"
MODEL_DIR = STATIC_DIR / "models"
MODEL_DIR.mkdir(parents=True, exist_ok=True)
mimetypes.add_type("model/gltf-binary", ".glb")


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application စတင်ခြင်းနှင့် ပိတ်ခြင်း လုပ်ငန်းစဉ်များ။"""
    await connect_to_mongo()

    if settings.seed_on_startup:
        try:
            await seed_database()
        except Exception:  # noqa: BLE001 - Seed မအောင်မြင်လည်း Server ဆက်လည်ပတ်စေရန်
            logger.exception("နမူနာဒေတာ ထည့်သွင်းမှု မအောင်မြင်ပါ။")

    try:
        plant_identifier.load()
    except Exception:  # noqa: BLE001 - AI assets မရှိသေးပါက Server ဆက်လည်ပတ်စေရန်
        logger.exception("ONNX Plant Identifier ဖွင့်လှစ်မှု မအောင်မြင်ပါ။")

    try:
        await botanical_rag.refresh_index()
    except Exception:  # noqa: BLE001 - Gemini offline ဖြစ်လည်း Server ဆက်လည်ပတ်စေရန်
        logger.exception("RAG Botanical Guide index startup refresh failed.")

    yield

    await close_mongo_connection()


app = FastAPI(
    title=settings.app_name,
    version=settings.app_version,
    description=(
        "ကန်တော်ကြီးအမျိုးသားဥယျာဉ် ရုက္ခဗေဒလမ်းညွှန် မိုဘိုင်းအက်ပလီကေးရှင်းအတွက် "
        "RESTful API။ QR အပင်ရှာဖွေခြင်း၊ 3D မော်ဒယ်၊ ဇုန်လမ်းညွှန်နှင့် "
        "Offline Delta Sync တို့ကို ပံ့ပိုးသည်။"
    ),
    lifespan=lifespan,
    docs_url="/docs",
    redoc_url="/redoc",
)

# NFR-06: CORS ကို လိုအပ်သလောက်သာ ခွင့်ပြုသည်။
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_origin_regex=(
        r"https?://(localhost|127\.0\.0\.1)(:\d+)?"
        r"|https://[a-z0-9-]+\.vercel\.app"
    ),
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["*"],
)

# 3D `.glb` ဖိုင်များကို `/static/models/...` မှ CORS Header နှင့်တကွ ဝန်ဆောင်မှုပေးသည်။
class CORSStaticFiles(StaticFiles):
    """Static ဖိုင်များအတွက် Access-Control-Allow-Origin: * Header ထည့်ပေးသော StaticFiles။"""

    async def get_response(self, path: str, scope):
        if scope.get("method") == "OPTIONS":
            return Response(
                status_code=204,
                headers={
                    "Access-Control-Allow-Origin": "*",
                    "Access-Control-Allow-Methods": "GET, HEAD, OPTIONS",
                    "Access-Control-Allow-Headers": "*",
                },
            )
        response = await super().get_response(path, scope)
        if path.lower().endswith(".glb") and response.status_code == 200:
            response.headers["Content-Type"] = "model/gltf-binary"
        response.headers["Access-Control-Allow-Origin"] = "*"
        response.headers.setdefault("Access-Control-Allow-Methods", "GET, HEAD, OPTIONS")
        response.headers.setdefault("Access-Control-Allow-Headers", "*")
        return response


@app.get("/static/models/{filename}", include_in_schema=False)
async def get_model_file(filename: str) -> Response:
    """MongoDB GridFS မှ `.glb` ဖိုင်ကို ဝန်ဆောင်မှုပေးသည်။ မတွေ့ပါက local static သို့ ပြန်စစ်သည်။"""
    headers = {
        "Access-Control-Allow-Origin": "*",
        "Cache-Control": "public, max-age=31536000",
    }
    safe_name = Path(filename).name

    try:
        bucket = AsyncIOMotorGridFSBucket(get_database())
        buf = io.BytesIO()
        await bucket.download_to_stream_by_name(safe_name, buf)
        return Response(
            content=buf.getvalue(),
            media_type="model/gltf-binary",
            headers=headers,
        )
    except NoFile:
        pass

    local_file = MODEL_DIR / safe_name
    if local_file.is_file():
        return FileResponse(
            local_file,
            media_type="model/gltf-binary",
            headers=headers,
        )

    raise HTTPException(status_code=404, detail="Model not found")

app.mount("/static", CORSStaticFiles(directory=str(STATIC_DIR)), name="static")

app.include_router(router)


@app.get("/", tags=["အထွေထွေ"], summary="API အချက်အလက်")
async def root() -> dict:
    """API အခြေခံလိပ်စာနှင့် Documentation လမ်းကြောင်း။"""
    return {
        "message": "Kandawgyi Botanical Field Guide API",
        "version": settings.app_version,
        "docs": "/docs",
        "admin": "/admin",
        "qr_codes": "/qr-codes",
        "api_prefix": settings.api_prefix,
    }


@app.get("/admin", include_in_schema=False)
async def admin_portal() -> FileResponse:
    """ရုက္ခဗေဒပညာရှင်နှင့် Admin များအတွက် Web Admin Portal။"""
    return FileResponse(STATIC_DIR / "admin.html")


@app.get("/qr-codes", include_in_schema=False)
async def qr_codes_gallery() -> FileResponse:
    """စမ်းသပ်ရန်နှင့် ဆိုင်းဘုတ်ထုတ်ရန် QR Code များ စာမျက်နှာ။"""
    return FileResponse(STATIC_DIR / "qr_codes.html")


@app.get("/health", response_model=HealthResponse, include_in_schema=False)
@app.get(
    f"{settings.api_prefix}/health",
    response_model=HealthResponse,
    tags=["အထွေထွေ"],
    summary="Server ကျန်းမာရေး စစ်ဆေးခြင်း",
)
async def health_check() -> HealthResponse:
    """Server နှင့် MongoDB ချိတ်ဆက်မှု အခြေအနေကို ပြန်ပေးသည်။"""
    from app.models.plant_model import utcnow

    database_status = "connected"
    try:
        await get_database().command("ping")
    except Exception:  # noqa: BLE001 - Health Check တွင် အမှားပြရန်သာ
        database_status = "disconnected"

    return HealthResponse(
        status="ok" if database_status == "connected" else "degraded",
        app_name=settings.app_name,
        app_version=settings.app_version,
        database=database_status,
        server_time=utcnow(),
    )
