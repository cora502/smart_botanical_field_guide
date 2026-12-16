"""RESTful API Endpoint များ (FR-07)။

Mobile App နှင့် Admin Portal တို့သည် ဤ Route များကို အသုံးပြုမည်။
ဖတ်ရှုခြင်း (GET) ကို အများပြည်သူ ခွင့်ပြုပြီး ရေးသားခြင်း (POST/PATCH/PUT/DELETE)
အတွက် `X-API-Key` Header လိုအပ်သည် (NFR-06)။
"""

import secrets

from fastapi import APIRouter, Depends, File, Header, HTTPException, Query, UploadFile, status
from fastapi.security import APIKeyHeader

from app.config import settings
from app.controllers import plant_controller
from app.schemas.plant_schema import (
    ChatRequest,
    ChatResponse,
    MessageResponse,
    ModelUploadResponse,
    PlantCreate,
    PlantIdentifyResponse,
    PlantListResponse,
    PlantResponse,
    PlantUpdate,
    SyncRequest,
    SyncResponse,
    ZoneCreate,
    ZoneResponse,
    ZoneUpdate,
)

router = APIRouter(prefix=settings.api_prefix)

api_key_header = APIKeyHeader(name="X-API-Key", auto_error=False)


async def require_api_key(
    x_api_key: str | None = Depends(api_key_header),
    authorization: str | None = Header(default=None),
) -> None:
    """Admin လုပ်ဆောင်ချက်များအတွက် API Key ကို စစ်ဆေးသည်။

    `X-API-Key` Header သို့မဟုတ် `Authorization: Bearer <key>` ကို
    လက်ခံသည်။ `.env` ရှိ `API_KEY` ဗလာဖြစ်ပါက စစ်ဆေးမှုကို ပိတ်ထားသည်
    (ဖွံ့ဖြိုးရေး စမ်းသပ်မှုအတွက်သာ)။
    """
    expected = settings.api_key.strip()
    if not expected:
        return

    supplied = (x_api_key or "").strip()
    if not supplied and authorization and authorization.lower().startswith("bearer "):
        supplied = authorization[7:].strip()

    if not supplied or not secrets.compare_digest(supplied, expected):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="API Key မမှန်ကန်ပါ သို့မဟုတ် မပါဝင်ပါ။",
            headers={"WWW-Authenticate": "Bearer"},
        )


# ---------------------------------------------------------------------------
# အပင်များ
# ---------------------------------------------------------------------------


@router.get(
    "/plants",
    response_model=PlantListResponse,
    summary="အပင်စာရင်း ရှာဖွေခြင်း",
)
async def get_plants(
    q: str | None = Query(default=None, description="မြန်မာ/အင်္ဂလိပ်/Scientific Name ရှာရန်"),
    zone_id: str | None = Query(default=None, description="ဥယျာဉ်ဇုန် ID"),
    family: str | None = Query(default=None, description="မျိုးရင်းအမည်"),
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=20, ge=1, le=100),
) -> PlantListResponse:
    """အပင်များကို ရှာဖွေ၊ ဇုန်/မျိုးရင်းအလိုက် Filter လုပ်ပြီး ရယူသည်။"""
    return await plant_controller.list_plants(
        query=q,
        zone_id=zone_id,
        family=family,
        page=page,
        page_size=page_size,
    )


@router.get(
    "/plants/qr/{qr_code}",
    response_model=PlantResponse,
    summary="QR Code ဖြင့် အပင်ရှာခြင်း",
)
async def get_plant_by_qr_code(qr_code: str) -> PlantResponse:
    """Scan ဖတ်ရရှိသော QR တန်ဖိုးဖြင့် အပင်ကို ရှာသည်။ မတွေ့ပါက 404။"""
    return await plant_controller.get_plant_by_qr(qr_code)


@router.get("/plants/{plant_id}", response_model=PlantResponse, summary="အပင်အသေးစိတ်")
async def get_plant_detail(plant_id: str) -> PlantResponse:
    """အပင် ID ဖြင့် အသေးစိတ် ရယူသည်။"""
    return await plant_controller.get_plant(plant_id)


@router.post(
    "/plants",
    response_model=PlantResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(require_api_key)],
    summary="အပင်အသစ် ထည့်ခြင်း (Admin)",
)
async def create_new_plant(payload: PlantCreate) -> PlantResponse:
    """Admin မှ အပင်အသစ် ထည့်သွင်းသည်။"""
    return await plant_controller.create_plant(payload)


@router.patch(
    "/plants/{plant_id}",
    response_model=PlantResponse,
    dependencies=[Depends(require_api_key)],
    summary="အပင်အချက်အလက် ပြင်ခြင်း (Admin)",
)
async def update_existing_plant(plant_id: str, payload: PlantUpdate) -> PlantResponse:
    """အပင်အချက်အလက် တစ်စိတ်တစ်ပိုင်း ပြင်ဆင်သည်။"""
    return await plant_controller.update_plant(plant_id, payload)


@router.put(
    "/plants/{plant_id}",
    response_model=PlantResponse,
    dependencies=[Depends(require_api_key)],
    summary="အပင်အချက်အလက် အစားထိုးခြင်း (Admin)",
)
async def replace_existing_plant(plant_id: str, payload: PlantUpdate) -> PlantResponse:
    """PATCH နှင့် တူညီသော အစားထိုးခြင်း Endpoint။"""
    return await plant_controller.update_plant(plant_id, payload)


@router.delete(
    "/plants/{plant_id}",
    response_model=MessageResponse,
    dependencies=[Depends(require_api_key)],
    summary="အပင်ဖျက်ခြင်း (Admin)",
)
async def delete_existing_plant(plant_id: str) -> MessageResponse:
    """အပင်ကို Soft Delete လုပ်သည်။ Delta Sync အတွက် မှတ်တမ်း ကျန်သည်။"""
    await plant_controller.soft_delete_plant(plant_id)
    return MessageResponse(message="အပင်ကို ဖျက်လိုက်ပါပြီ။", plant_id=plant_id)


@router.post(
    "/plants/{plant_id}/model",
    response_model=ModelUploadResponse,
    dependencies=[Depends(require_api_key)],
    summary="3D .glb မော်ဒယ် အပ်လုဒ်တင်ခြင်း (Admin)",
)
async def upload_model(
    plant_id: str,
    file: UploadFile = File(..., description="5 MB အောက် .glb ဖိုင်"),
) -> ModelUploadResponse:
    """အပင်အတွက် 3D Model ဖိုင် အပ်လုဒ်တင်ပြီး URL ကို Update လုပ်သည်။"""
    model_url, size_mb = await plant_controller.upload_plant_model(plant_id, file)
    return ModelUploadResponse(
        plant_id=plant_id,
        model_url=model_url,
        model_size_mb=size_mb,
        message="3D မော်ဒယ်ကို အောင်မြင်စွာ အပ်လုဒ်တင်ပြီးပါပြီ။",
    )


# ---------------------------------------------------------------------------
# ဇုန်များ (FR-05)
# ---------------------------------------------------------------------------


@router.get("/zones", response_model=list[ZoneResponse], summary="ဥယျာဉ်ဇုန်များ")
async def get_zones() -> list[ZoneResponse]:
    """ဇုန်အားလုံးနှင့် ဇုန်အလိုက် အပင်အရေအတွက် ရယူသည်။"""
    return await plant_controller.list_zones()


@router.post(
    "/zones",
    response_model=ZoneResponse,
    status_code=status.HTTP_201_CREATED,
    dependencies=[Depends(require_api_key)],
    summary="ဇုန်အသစ် ထည့်ခြင်း (Admin)",
)
async def create_new_zone(payload: ZoneCreate) -> ZoneResponse:
    """Admin မှ ဇုန်အသစ် ဖန်တီးသည်။"""
    return await plant_controller.create_zone(payload)


@router.patch(
    "/zones/{zone_id}",
    response_model=ZoneResponse,
    dependencies=[Depends(require_api_key)],
    summary="ဇုန်အချက်အလက် ပြင်ခြင်း (Admin)",
)
async def update_existing_zone(zone_id: str, payload: ZoneUpdate) -> ZoneResponse:
    """ဇုန်အချက်အလက် ပြင်ဆင်သည်။"""
    return await plant_controller.update_zone(zone_id, payload)


@router.get(
    "/zones/{zone_id}/plants",
    response_model=list[PlantResponse],
    summary="ဇုန်တစ်ခုအတွင်းရှိ အပင်များ",
)
async def get_zone_plants(zone_id: str) -> list[PlantResponse]:
    """ရွေးချယ်ထားသော ဇုန်အတွင်းရှိ အပင်အားလုံးကို ရယူသည်။"""
    return await plant_controller.get_plants_by_zone(zone_id)


# ---------------------------------------------------------------------------
# Offline Sync (FR-06)
# ---------------------------------------------------------------------------


@router.post(
    "/sync",
    response_model=SyncResponse,
    summary="Mobile App Delta Sync",
)
async def sync_mobile_cache(payload: SyncRequest) -> SyncResponse:
    """နောက်ဆုံး Sync အချိန်နောက်ပိုင်း ပြောင်းလဲထားသော ဒေတာများကို ပြန်ပေးသည်။

    `last_sync` မပါပါက Full Sync ပြုလုပ်သည်။ Mobile App သည်
    Response ရှိ `server_time` ကို နောက်တစ်ကြိမ် Sync အတွက် သိမ်းထားရမည်။
    """
    return await plant_controller.sync_data(payload)


# ---------------------------------------------------------------------------
# AI Plant Recognition (Few-Shot ONNX)
# ---------------------------------------------------------------------------


@router.post(
    "/identify",
    response_model=PlantIdentifyResponse,
    summary="ဓာတ်ပုံဖြင့် အပင်ခွဲခြားခြင်း (AI)",
)
async def identify_plant(
    file: UploadFile = File(..., description="ခွဲခြားလိုသော အပင်ဓာတ်ပုံ"),
) -> PlantIdentifyResponse:
    """ONNX Few-Shot Embedding နှင့် Cosine Similarity ဖြင့် အပင်ကို ခွဲခြားသည်။"""
    return await plant_controller.identify_plant_from_image(file)


@router.post(
    "/chat",
    response_model=ChatResponse,
    summary="AI Botanical Tour Guide (RAG)",
)
async def chat_botanical_guide(payload: ChatRequest) -> ChatResponse:
    """ကန်တော်ကြီးဥယျာဉ် အပင်ဒေတာဘေ့စ်ကို အခြေခံ၍ မေးခွန်းများကို ဖြေကြားသည်။"""
    return await plant_controller.chat_with_botanical_guide(payload.question)
