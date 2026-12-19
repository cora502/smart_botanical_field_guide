"""အပင်နှင့် ဇုန်ဆိုင်ရာ Business Logic နှင့် Local/API Sync Handler။

ဤဖိုင်တွင် CRUD၊ QR Code ဖြင့် ရှာဖွေခြင်း၊ Multi-criteria Filter၊
Delta Sync တွက်ချက်ခြင်းနှင့် `.glb` မော်ဒယ် အပ်လုဒ် လုပ်ဆောင်ချက်များ
ပါဝင်သည်။ Routes များသည် ဤနေရာမှ Function များကိုသာ ခေါ်ယူသည်။
"""

import json
import logging
import re
from pathlib import Path

import aiofiles
from fastapi import HTTPException, UploadFile, status
from motor.motor_asyncio import AsyncIOMotorGridFSBucket
from pymongo.errors import DuplicateKeyError

from app.config import BASE_DIR, settings
from app.config.database import get_database
from app.models.plant_model import Hotspot, Plant, Zone, utcnow
from app.schemas.plant_schema import (
    ChatResponse,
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
from app.services.botanical_rag import botanical_rag
from app.services.plant_identifier import plant_identifier

logger = logging.getLogger(__name__)

SEED_DATA_PATH = BASE_DIR.parent / "kandawgyi" / "assets" / "data" / "seed_data.json"
MODEL_DIR = BASE_DIR / "static" / "models"
FLUTTER_MODEL_DIR = BASE_DIR.parent / "kandawgyi" / "assets" / "models"
LOCAL_MODEL_DIRS = (MODEL_DIR, FLUTTER_MODEL_DIR)
SHARED_DEFAULT_MODELS = frozenset(
    {"orchid.glb", "medicinal.glb", "waterlily.glb", "sample_plant.glb"}
)
ZONE_DEFAULT_MODELS = {
    "orchid": "orchid.glb",
    "rose": "rose_02-1796962883.glb",
    "medicinal": "medicinal.glb",
    "water": "waterlily.glb",
    "cherry_zone": "cherry_01-1797266412.glb",
}
DEFAULT_MODEL_FILENAME = "sample_plant.glb"
ALLOWED_MODEL_EXTENSIONS = {".glb"}
ALLOWED_MODEL_CONTENT_TYPES = {
    "model/gltf-binary",
    "application/octet-stream",
    "application/gltf-binary",
}


# ---------------------------------------------------------------------------
# အကူအညီ Function များ
# ---------------------------------------------------------------------------


def _plant_response(plant: Plant) -> PlantResponse:
    """Beanie Document ကို Response Schema အဖြစ် ပြောင်းသည်။"""
    return PlantResponse.model_validate(plant)


def _zone_response(zone: Zone, plant_count: int = 0) -> ZoneResponse:
    """ဇုန် Document ကို Response Schema အဖြစ် ပြောင်းသည်။"""
    return ZoneResponse(**zone.model_dump(), plant_count=plant_count)


async def _zone_plant_counts() -> dict[str, int]:
    """ဇုန်တစ်ခုချင်းစီရှိ မဖျက်ရသေးသော အပင်အရေအတွက်ကို တွက်သည်။"""
    pipeline = [
        {"$match": {"is_deleted": False}},
        {"$group": {"_id": "$zone_id", "count": {"$sum": 1}}},
    ]
    counts: dict[str, int] = {}
    cursor = Plant.get_motor_collection().aggregate(pipeline)
    async for item in cursor:
        counts[str(item["_id"])] = int(item["count"])
    return counts


async def _get_zone_or_404(zone_id: str) -> Zone:
    """ဇုန် ID ဖြင့် ရှာသည်။ မတွေ့ပါက 404 အမှားပြသည်။"""
    zone = await Zone.find_one(Zone.zone_id == zone_id)
    if zone is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"ဇုန် '{zone_id}' ကို မတွေ့ပါ။",
        )
    return zone


async def _get_plant_or_404(plant_id: str, include_deleted: bool = False) -> Plant:
    """အပင် ID ဖြင့် ရှာသည်။ မတွေ့ပါက 404 အမှားပြသည်။"""
    query: dict = {"plant_id": plant_id}
    if not include_deleted:
        query["is_deleted"] = False
    plant = await Plant.find_one(query)
    if plant is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"အပင် '{plant_id}' ကို မတွေ့ပါ။",
        )
    return plant


async def _export_seed_data_json() -> None:
    """Server ဒေတာ ပြောင်းလဲတိုင်း Flutter Offline Seed JSON ဖိုင်ကိုပါ အလိုအလျောက် Update လုပ်သည်။"""
    if not SEED_DATA_PATH.parent.exists():
        logger.debug(
            "Seed JSON folder မတွေ့ပါ (%s); export ကို ကျော်သွားသည်။",
            SEED_DATA_PATH.parent,
        )
        return

    try:
        counts = await _zone_plant_counts()
        zones = await Zone.find_all().sort(+Zone.order).to_list()
        plants = (
            await Plant.find(Plant.is_deleted == False)
            .sort(+Plant.name_en)
            .to_list()
        )

        assets_models_dir = SEED_DATA_PATH.parent.parent / "models"
        plants_data = []
        for plant in plants:
            item = _plant_response(plant).model_dump(mode="json")
            model_url = item.get("model_url") or ""
            if model_url.startswith("/static/models/"):
                model_name = Path(model_url).name
                if (assets_models_dir / model_name).is_file():
                    item["model_url"] = f"assets/models/{model_name}"
            plants_data.append(item)

        payload = {
            "zones": [
                _zone_response(zone, counts.get(zone.zone_id, 0)).model_dump(
                    mode="json"
                )
                for zone in zones
            ],
            "plants": plants_data,
        }

        async with aiofiles.open(SEED_DATA_PATH, "w", encoding="utf-8") as f:
            await f.write(json.dumps(payload, ensure_ascii=False, indent=2) + "\n")
    except Exception:
        logger.exception("seed_data.json သို့ Auto-export လုပ်ခြင်း မအောင်မြင်ပါ။")

    try:
        await botanical_rag.refresh_index()
    except Exception:
        logger.exception("RAG index auto-refresh failed after data update.")


# ---------------------------------------------------------------------------
# အပင်စာရင်း ရှာဖွေခြင်း (FR-04)
# ---------------------------------------------------------------------------


async def list_plants(
    query: str | None = None,
    zone_id: str | None = None,
    family: str | None = None,
    page: int = 1,
    page_size: int = 20,
) -> PlantListResponse:
    """မြန်မာအမည်၊ အင်္ဂလိပ်အမည်၊ Scientific Name တို့ဖြင့် ရှာပြီး

    ဇုန် သို့မဟုတ် မျိုးရင်းအလိုက် Filter လုပ်နိုင်သည်။
    """
    conditions: dict = {"is_deleted": False}

    if query and query.strip():
        safe_query = re.escape(query.strip())
        conditions["$or"] = [
            {"name_my": {"$regex": safe_query, "$options": "i"}},
            {"name_en": {"$regex": safe_query, "$options": "i"}},
            {"scientific_name": {"$regex": safe_query, "$options": "i"}},
            {"family": {"$regex": safe_query, "$options": "i"}},
            {"family_my": {"$regex": safe_query, "$options": "i"}},
            {"zone_name_my": {"$regex": safe_query, "$options": "i"}},
            {"zone_name_en": {"$regex": safe_query, "$options": "i"}},
        ]

    if zone_id:
        conditions["zone_id"] = zone_id

    if family:
        # မျိုးရင်းအမည်ကို စာလုံးအကြီးအသေးမခွဲဘဲ တိတိကျကျ စစ်သည်။
        conditions["family"] = {
            "$regex": f"^{re.escape(family.strip())}$",
            "$options": "i",
        }

    skip = (page - 1) * page_size
    find_query = Plant.find(conditions)
    total = await find_query.count()

    plants = (
        await find_query.sort(+Plant.name_en).skip(skip).limit(page_size).to_list()
    )

    return PlantListResponse(
        items=[_plant_response(plant) for plant in plants],
        total=total,
        page=page,
        page_size=page_size,
        has_more=skip + len(plants) < total,
    )


async def get_plant(plant_id: str) -> PlantResponse:
    """အပင် ID ဖြင့် အသေးစိတ် ရယူသည်။"""
    plant = await _get_plant_or_404(plant_id)
    return _plant_response(plant)


async def get_plant_by_qr(qr_code: str) -> PlantResponse:
    """QR Code ဖတ်ရှုရရှိသည့် တန်ဖိုးဖြင့် အပင်ကို ရှာသည် (FR-01)။"""
    cleaned = qr_code.strip()
    if not cleaned:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="QR Code ဗလာ ဖြစ်နေသည်။",
        )

    plant = await Plant.find_one(
        {"$or": [{"qr_code": cleaned}, {"plant_id": cleaned}], "is_deleted": False}
    )
    if plant is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Invalid Plant QR Code",
        )
    return _plant_response(plant)


async def get_plants_by_zone(zone_id: str) -> list[PlantResponse]:
    """ဇုန်တစ်ခုအတွင်းရှိ အပင်အားလုံးကို ပြန်ပေးသည် (FR-05)။"""
    await _get_zone_or_404(zone_id)
    plants = (
        await Plant.find({"zone_id": zone_id, "is_deleted": False})
        .sort(+Plant.name_en)
        .to_list()
    )
    return [_plant_response(plant) for plant in plants]


# ---------------------------------------------------------------------------
# ဇုန်များ (FR-05)
# ---------------------------------------------------------------------------


async def list_zones() -> list[ZoneResponse]:
    """ဇုန်အားလုံးနှင့် ဇုန်အလိုက် အပင်အရေအတွက်ကို ပြန်ပေးသည်။"""
    zones = await Zone.find_all().sort(+Zone.order).to_list()
    counts = await _zone_plant_counts()
    return [_zone_response(zone, counts.get(zone.zone_id, 0)) for zone in zones]


async def create_zone(payload: ZoneCreate) -> ZoneResponse:
    """ဇုန်အသစ် ဖန်တီးသည်။"""
    existing = await Zone.find_one(Zone.zone_id == payload.zone_id)
    if existing is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"ဇုန် ID '{payload.zone_id}' သည် ရှိပြီးဖြစ်သည်။",
        )

    now = utcnow()
    zone = Zone(**payload.model_dump(), created_at=now, updated_at=now)
    await zone.insert()
    await _export_seed_data_json()
    return _zone_response(zone, 0)


async def update_zone(zone_id: str, payload: ZoneUpdate) -> ZoneResponse:
    """ဇုန်အချက်အလက် တစ်စိတ်တစ်ပိုင်း ပြင်ဆင်သည်။"""
    zone = await _get_zone_or_404(zone_id)
    updates = payload.model_dump(exclude_unset=True)
    if not updates:
        counts = await _zone_plant_counts()
        return _zone_response(zone, counts.get(zone.zone_id, 0))

    merged = zone.model_dump()
    merged.update(updates)
    merged["updated_at"] = utcnow()
    updated = Zone.model_validate(merged)
    await updated.save()

    # ဇုန်အမည် ပြောင်းပါက အပင်များရှိ Denormalized အမည်များကိုပါ Update လုပ်သည်။
    if "name_my" in updates or "name_en" in updates:
        plants = await Plant.find(Plant.zone_id == zone_id).to_list()
        for plant in plants:
            plant.zone_name_my = updated.name_my
            plant.zone_name_en = updated.name_en
            plant.updated_at = utcnow()
            await plant.save()

    counts = await _zone_plant_counts()
    await _export_seed_data_json()
    return _zone_response(updated, counts.get(updated.zone_id, 0))


# ---------------------------------------------------------------------------
# အပင် CRUD (FR-07)
# ---------------------------------------------------------------------------


async def create_plant(payload: PlantCreate) -> PlantResponse:
    """အပင်အသစ် ထည့်သွင်းသည်။"""
    qr_code = (payload.qr_code or payload.plant_id).strip()
    existing = await Plant.find_one(
        {"$or": [{"plant_id": payload.plant_id}, {"qr_code": qr_code}]}
    )
    if existing is not None:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="အပင် ID သို့မဟုတ် QR Code သည် ရှိပြီးဖြစ်သည်။",
        )

    zone = await _get_zone_or_404(payload.zone_id)
    now = utcnow()
    data = payload.model_dump()
    data["qr_code"] = qr_code
    data["zone_name_my"] = zone.name_my
    data["zone_name_en"] = zone.name_en
    data["created_at"] = now
    data["updated_at"] = now

    plant = Plant(**data)
    try:
        await plant.insert()
    except DuplicateKeyError as exc:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="အပင် ID သို့မဟုတ် QR Code သည် ရှိပြီးဖြစ်သည်။",
        ) from exc

    await _export_seed_data_json()
    return _plant_response(plant)


async def update_plant(plant_id: str, payload: PlantUpdate) -> PlantResponse:
    """အပင်အချက်အလက် တစ်စိတ်တစ်ပိုင်း ပြင်ဆင်သည်။"""
    plant = await _get_plant_or_404(plant_id)
    updates = payload.model_dump(exclude_unset=True)
    if not updates:
        return _plant_response(plant)

    # QR Code ထပ်နေခြင်းကို စစ်ဆေးသည်။
    if "qr_code" in updates and updates["qr_code"]:
        duplicate = await Plant.find_one(
            {"qr_code": updates["qr_code"], "plant_id": {"$ne": plant.plant_id}}
        )
        if duplicate is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="QR Code သည် အခြားအပင်တွင် အသုံးပြုထားသည်။",
            )

    # ဇုန်ပြောင်းပါက ဇုန်အမည်များကိုပါ ပြောင်းသည်။
    if "zone_id" in updates and updates["zone_id"]:
        zone = await _get_zone_or_404(updates["zone_id"])
        updates["zone_name_my"] = zone.name_my
        updates["zone_name_en"] = zone.name_en

    merged = plant.model_dump()
    merged.update(updates)
    merged["updated_at"] = utcnow()
    updated = Plant.model_validate(merged)
    await updated.save()
    await _export_seed_data_json()
    return _plant_response(updated)


async def soft_delete_plant(plant_id: str) -> None:
    """အပင်ကို ရုပ်ပိုင်းမဖျက်ဘဲ Soft Delete လုပ်သည်။

    Delta Sync အတွက် ဖျက်ထားကြောင်း အချက်အလက် လိုအပ်သောကြောင့်
    မှတ်တမ်းကို ချက်ချင်း မဖျက်ပါ။
    """
    plant = await _get_plant_or_404(plant_id)
    plant.is_deleted = True
    plant.deleted_at = utcnow()
    plant.updated_at = utcnow()
    await plant.save()
    await _export_seed_data_json()


# ---------------------------------------------------------------------------
# Delta Sync (FR-06)
# ---------------------------------------------------------------------------


async def sync_data(payload: SyncRequest) -> SyncResponse:
    """Mobile Local Cache နှင့် Server ဒေတာကို တိုက်ဆိုင်စစ်ဆေးသည်။

    `last_sync` မပါပါက Full Sync ပြုလုပ်သည်။ ပါဝင်ပါက ထိုအချိန်နောက်ပိုင်း
    ပြောင်းလဲထားသော အပင်များ၊ ဇုန်များနှင့် ဖျက်လိုက်သော အပင် ID များကို
    သာ ပြန်ပေးသည်။
    """
    server_time = utcnow()
    is_full_sync = payload.last_sync is None

    if is_full_sync:
        plant_conditions: dict = {}
        zone_conditions: dict = {}
    else:
        time_filter = {"$gt": payload.last_sync, "$lte": server_time}
        plant_conditions = {"updated_at": time_filter}
        zone_conditions = {"updated_at": time_filter}

    changed_plants = (
        await Plant.find(plant_conditions).sort(+Plant.updated_at).to_list()
    )
    changed_zones = await Zone.find(zone_conditions).sort(+Zone.order).to_list()

    deleted_plant_ids = [
        plant.plant_id for plant in changed_plants if plant.is_deleted
    ]
    active_plants = [plant for plant in changed_plants if not plant.is_deleted]

    if is_full_sync:
        # Cache တွင် ကျန်နေနိုင်သော ဖျက်ပြီးအပင်များကို ဖယ်ရှားနိုင်ရန်
        # ဖျက်ထားသော ID အားလုံးကို တစ်ကြိမ် ပေးပို့သည်။
        deleted_docs = await Plant.find({"is_deleted": True}).to_list()
        deleted_plant_ids = [plant.plant_id for plant in deleted_docs]

    counts = await _zone_plant_counts()
    zones = [
        _zone_response(zone, counts.get(zone.zone_id, 0)) for zone in changed_zones
    ]

    return SyncResponse(
        server_time=server_time,
        full_sync=is_full_sync,
        plants=[_plant_response(plant) for plant in active_plants],
        zones=zones,
        deleted_plant_ids=deleted_plant_ids,
        total_changes=len(active_plants) + len(deleted_plant_ids) + len(zones),
    )


# ---------------------------------------------------------------------------
# 3D Model Upload (NFR-01)
# ---------------------------------------------------------------------------


async def _gridfs_file_exists(filename: str) -> bool:
    """GridFS တွင် အမည်တူဖိုင် ရှိမရှိ စစ်ဆေးသည်။"""
    bucket = AsyncIOMotorGridFSBucket(get_database())
    async for _ in bucket.find({"filename": filename}).limit(1):
        return True
    return False


async def _sync_local_models_to_gridfs() -> None:
    """Local `.glb` ဖိုင်အားလုံးကို GridFS သို့ တစ်ကြိမ်သာ အပ်လုဒ်တင်သည်။"""
    bucket = AsyncIOMotorGridFSBucket(get_database())
    seen: set[str] = set()
    uploaded = 0

    for model_dir in LOCAL_MODEL_DIRS:
        if not model_dir.is_dir():
            continue
        for model_file in sorted(model_dir.glob("*.glb")):
            if model_file.name in seen:
                continue
            seen.add(model_file.name)
            if await _gridfs_file_exists(model_file.name):
                continue
            try:
                async with aiofiles.open(model_file, "rb") as f:
                    data = await f.read()
                await bucket.upload_from_stream(
                    model_file.name,
                    data,
                    metadata={"contentType": "model/gltf-binary"},
                )
                uploaded += 1
            except Exception:
                logger.exception(
                    "GridFS သို့ 3D မော်ဒယ် %s အပ်လုဒ်တင်ခြင်း မအောင်မြင်ပါ။",
                    model_file,
                )

    if uploaded:
        logger.info("Synced %d local 3D model(s) to GridFS.", uploaded)


async def _delete_gridfs_files(filename: str) -> None:
    """GridFS မှ အမည်တူဖိုင်အားလုံးကို ဖျက်သည်။"""
    bucket = AsyncIOMotorGridFSBucket(get_database())
    async for grid_file in bucket.find({"filename": filename}):
        await bucket.delete(grid_file._id)


async def upload_plant_model(plant_id: str, file: UploadFile) -> tuple[str, float]:
    """`.glb` ဖိုင်ကို GridFS သို့ အပ်လုဒ်တင်ပြီး အပင်နှင့် ချိတ်ဆက်သည်။

    ဖိုင်အရွယ်အစားကို `MAX_MODEL_SIZE_MB` (မူလ 5 MB) ဖြင့် ကန့်သတ်သည်။
    """
    plant = await _get_plant_or_404(plant_id)

    original_name = Path(file.filename or "").name
    extension = Path(original_name).suffix.lower()
    if extension not in ALLOWED_MODEL_EXTENSIONS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="`.glb` ဖိုင်အမျိုးအစားကိုသာ အပ်လုဒ်တင်နိုင်သည်။",
        )

    if file.content_type and file.content_type not in ALLOWED_MODEL_CONTENT_TYPES:
        logger.warning("မမျှော်လင့်သော Content-Type: %s", file.content_type)

    max_bytes = settings.max_model_size_mb * 1024 * 1024
    safe_plant_id = re.sub(r"[^a-zA-Z0-9_-]", "_", plant.plant_id)
    filename = f"{safe_plant_id}-{int(utcnow().timestamp())}.glb"

    chunks = bytearray()
    try:
        while chunk := await file.read(1024 * 1024):
            if len(chunks) + len(chunk) > max_bytes:
                raise HTTPException(
                    status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
                    detail=(
                        f"3D မော်ဒယ်ဖိုင်သည် {settings.max_model_size_mb} MB "
                        "ထက် မကြီးရပါ။"
                    ),
                )
            chunks.extend(chunk)
    finally:
        await file.close()

    if not chunks:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="အပ်လုဒ်လုပ်ထားသော ဖိုင်သည် ဗလာ ဖြစ်နေသည်။",
        )

    try:
        bucket = AsyncIOMotorGridFSBucket(get_database())
        await bucket.upload_from_stream(
            filename,
            bytes(chunks),
            metadata={"contentType": "model/gltf-binary"},
        )
    except Exception as exc:
        logger.exception("3D မော်ဒယ် သိမ်းဆည်းမှု မအောင်မြင်ပါ။")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="3D မော်ဒယ်ဖိုင်ကို သိမ်းဆည်းမရပါ။",
        ) from exc

    size_mb = round(len(chunks) / (1024 * 1024), 2)
    model_url = f"/static/models/{filename}"

    old_url = plant.model_url or ""
    plant.model_url = model_url
    plant.model_size_mb = size_mb
    plant.updated_at = utcnow()
    await plant.save()

    # မျှဝေသုံး သို့မဟုတ် အခြားအပင်များ ရည်ညွှန်းနေဆဲ မော်ဒယ်များကို မဖျက်ပါ။
    if old_url.startswith("/static/models/"):
        old_filename = Path(old_url).name
        in_use = await Plant.find_one(
            {
                "plant_id": {"$ne": plant.plant_id},
                "is_deleted": False,
                "model_url": old_url,
            }
        )
        if (
            old_filename != filename
            and old_filename not in SHARED_DEFAULT_MODELS
            and in_use is None
        ):
            await _delete_gridfs_files(old_filename)

    await _export_seed_data_json()

    return model_url, size_mb


# ---------------------------------------------------------------------------
# နမူနာဒေတာ (Seed) — ဥယျာဉ်ဇုန် ၅ ခုနှင့် အပင် ၁၇ မျိုး
# ---------------------------------------------------------------------------

SEED_ZONES: list[dict] = [
    {
        "zone_id": "orchid",
        "name_my": "သစ်ခွဥယျာဉ်",
        "name_en": "Orchid Garden",
        "description_my": "ရှားပါးသစ်ခွမျိုးစိတ်များ စုဝေးထားသော ဇုန်။",
        "description_en": "A collection of rare and native orchid species.",
        "directions_my": (
            "ဥယျာဉ်ဝင်ပေါက်မှ အလယ်လမ်းမကြီးအတိုင်း ချယ်ရီပန်းဇုန်အထိ လျှောက်ပြီး "
            "ဘယ်ဘက် (အနောက်မြောက်) လမ်းခွဲသို့ ချိုးကွေ့ပါက သစ်ခွဥယျာဉ်သို့ ရောက်ရှိပါမည်။"
        ),
        "directions_en": (
            "From the Entrance, follow the Main Pathway to the Cherry Blossom Zone, "
            "then take the left (northwest) branch to reach the Orchid Garden."
        ),
        "landmarks": [
            "Main Pathway (အလယ်လမ်းမကြီး)",
            "Northwest of Cherry Blossom Zone (ချယ်ရီပန်းဇုန်)",
        ],
        "icon": "local_florist",
        "color_hex": "#8E44AD",
        "order": 1,
        "map_x": 0.24,
        "map_y": 0.28,
    },
    {
        "zone_id": "rose",
        "name_my": "နှင်းဆီဥယျာဉ်",
        "name_en": "Rose Garden",
        "description_my": "ရောင်စုံနှင်းဆီများ စိုက်ပျိုးထားသော အလှအပဇုန်။",
        "description_en": "A colourful formal garden dedicated to roses.",
        "directions_my": (
            "ဥယျာဉ်ဝင်ပေါက်မှ အလယ်လမ်းမကြီးအတိုင်း ချယ်ရီပန်းဇုန်ကို ဖြတ်ကျော်ပြီး "
            "အရှေ့မြောက်ဘက်သို့ ဆက်လျှောက်ပါက နှင်းဆီဥယျာဉ်သို့ ရောက်ရှိပါမည်။"
        ),
        "directions_en": (
            "From the Entrance, walk along the Main Pathway past the Cherry Blossom Zone "
            "toward the northeast to reach the Rose Garden."
        ),
        "landmarks": [
            "Main Pathway (အလယ်လမ်းမကြီး)",
            "Northeast of Cherry Blossom Zone (ချယ်ရီပန်းဇုန်)",
        ],
        "icon": "rose",
        "color_hex": "#D81B60",
        "order": 2,
        "map_x": 0.72,
        "map_y": 0.26,
    },
    {
        "zone_id": "medicinal",
        "name_my": "ဆေးဖက်ဝင်အပင်ဇုန်",
        "name_en": "Medicinal Plant Zone",
        "description_my": "မြန်မာ့ရိုးရာ ဆေးဖက်ဝင်အပင်များ လေ့လာနိုင်သောဇုန်။",
        "description_en": "Traditional medicinal plants used in Myanmar herbal medicine.",
        "directions_my": (
            "ဥယျာဉ်ဝင်ပေါက်မှ အလယ်လမ်းမကြီးအတိုင်း ဝင်ရောက်ပြီး ချယ်ရီပန်းဇုန်မရောက်မီ "
            "ဘယ်ဘက်အနီးရှိ ဆေးဖက်ဝင်အပင်ဇုန်သို့ ရောက်ရှိပါမည်။"
        ),
        "directions_en": (
            "From the Entrance, walk along the Main Pathway and turn slightly left "
            "before the Cherry Blossom Zone to reach the Medicinal Plant Zone."
        ),
        "landmarks": [
            "Main Pathway (အလယ်လမ်းမကြီး)",
            "Near Entrance (ဥယျာဉ်ဝင်ပေါက်)",
        ],
        "icon": "spa",
        "color_hex": "#2E7D32",
        "order": 3,
        "map_x": 0.28,
        "map_y": 0.72,
    },
    {
        "zone_id": "water",
        "name_my": "ရေကန်ဇုန်",
        "name_en": "Aquatic & Lakeside Zone",
        "description_my": "ကြာ၊ ဗေဒါ စသည့် ရေနေအပင်များ တည်ရှိရာဇုန်။",
        "description_en": "Lotus, waterlily and other aquatic plants around the lake.",
        "directions_my": (
            "ဥယျာဉ်ဝင်ပေါက်မှ အလယ်လမ်းမကြီးအတိုင်း ချယ်ရီပန်းဇုန်အနီးသို့ လျှောက်ပြီး "
            "ညာဘက် (အရှေ့တောင်) ကန်ဘေးလမ်းခွဲအတိုင်း ဆင်းပါက ရေကန်ဇုန်သို့ ရောက်ရှိပါမည်။"
        ),
        "directions_en": (
            "From the Entrance, walk along the Main Pathway toward the Cherry Blossom Zone, "
            "then take the right (southeast) branch down to the Lake / Water Zone."
        ),
        "landmarks": [
            "Main Pathway (အလယ်လမ်းမကြီး)",
            "Lake (ရေကန်)",
        ],
        "icon": "water",
        "color_hex": "#0277BD",
        "order": 4,
        "map_x": 0.72,
        "map_y": 0.74,
    },
    {
        "zone_id": "cherry_zone",
        "name_my": "ချယ်ရီပန်းဇုန်",
        "name_en": "Cherry Blossom Zone",
        "description_my": "ပန်းနုရောင် ချယ်ရီပန်းများ ဖူးပွင့်ရာ ဇုန်။",
        "description_en": "A scenic zone featuring Himalayan cherry blossom trees.",
        "directions_my": (
            "ဥယျာဉ်ဝင်ပေါက်မှ အလယ်လမ်းမကြီးအတိုင်း တည့်တည့်လျှောက်ပါက "
            "ဥယျာဉ်အလယ်ဗဟိုရှိ ချယ်ရီပန်းဇုန်သို့ တိုက်ရိုက်ရောက်ရှိပါမည်။"
        ),
        "directions_en": (
            "From the Entrance, walk straight up the Main Pathway to the center of the garden "
            "to reach the Cherry Blossom Zone."
        ),
        "landmarks": [
            "Main Pathway (အလယ်လမ်းမကြီး)",
            "Between Orchid Garden & Rose Garden",
        ],
        "icon": "cherry",
        "color_hex": "#EC407A",
        "order": 5,
        "map_x": 0.50,
        "map_y": 0.48,
    },
]


def _p(
    plant_id: str,
    name_my: str,
    name_en: str,
    scientific_name: str,
    family: str,
    family_my: str,
    zone_id: str,
    description_my: str,
    description_en: str,
    medicinal_my: str,
    medicinal_en: str,
    ecological_my: str,
    ecological_en: str,
    model: str,
    hotspots: list[dict],
) -> dict:
    """Seed အပင် Dictionary တစ်ခု ဖန်တီးရန် အကူအညီ Function။"""
    zone = next(item for item in SEED_ZONES if item["zone_id"] == zone_id)
    return {
        "plant_id": plant_id,
        "qr_code": plant_id,
        "name_my": name_my,
        "name_en": name_en,
        "scientific_name": scientific_name,
        "family": family,
        "family_my": family_my,
        "zone_id": zone_id,
        "zone_name_my": zone["name_my"],
        "zone_name_en": zone["name_en"],
        "description_my": description_my,
        "description_en": description_en,
        "medicinal_uses_my": medicinal_my,
        "medicinal_uses_en": medicinal_en,
        "ecological_uses_my": ecological_my,
        "ecological_uses_en": ecological_en,
        "model_url": f"/static/models/{model}",
        "model_size_mb": 0.08,
        "hotspots": hotspots,
    }


SEED_PLANTS: list[dict] = [
    _p(
        "orchid_01",
        "ရွှေသစ်ခွ",
        "Golden Dendrobium",
        "Dendrobium chrysotoxum",
        "Orchidaceae",
        "သစ်ခွမျိုးရင်း",
        "orchid",
        "ရွှေဝါရောင်ပန်းခိုင်များ ထွက်ရှိသော သစ်ခွမျိုးစိတ်။ ကန်တော်ကြီး သစ်ခွဥယျာဉ်တွင် အဓိက ပြသထားသည်။",
        "An epiphytic orchid with golden-yellow flower clusters, commonly displayed in the orchid house.",
        "အမြစ်ကို ချောင်းဆိုးပျောက်ဆေးအဖြစ် ရိုးရာနည်းဖြင့် အသုံးပြုသည်။",
        "The roots are used in traditional remedies for coughs.",
        "ပျားနှင့် လိပ်ပြာများကို ဆွဲဆောင်ပြီး ဇီဝမျိုးစုံမှုကို ထောက်ပံ့သည်။",
        "Attracts bees and butterflies, supporting local biodiversity.",
        "orchid.glb",
        [
            {
                "hotspot_id": "flower",
                "title_my": "ပန်းပွင့်",
                "title_en": "Flower",
                "description_my": "ရွှေဝါရောင် ပန်းပွင့်များသည် ဝတ်မှုန်ကူးသူများကို ဆွဲဆောင်သည်။",
                "description_en": "Golden flowers attract pollinators.",
                "position_x": 0.50,
                "position_y": 0.18,
                "order": 1,
            },
            {
                "hotspot_id": "root",
                "title_my": "အမြစ်",
                "title_en": "Root",
                "description_my": "လေထဲမှ အစိုဓာတ်ကို စုပ်ယူနိုင်သော လေထွက်အမြစ်များ။",
                "description_en": "Aerial roots absorb moisture from the air.",
                "position_x": 0.62,
                "position_y": 0.78,
                "order": 2,
            },
        ],
    ),
    _p(
        "orchid_02",
        "ပုလဲသစ်ခွ",
        "Moon Orchid",
        "Phalaenopsis amabilis",
        "Orchidaceae",
        "သစ်ခွမျိုးရင်း",
        "orchid",
        "အဖြူရောင်ပန်းပွင့်ကြီးများ ထွက်ရှိသော သစ်ခွမျိုးစိတ်။",
        "A moth orchid with large white blooms and long-lasting flowers.",
        "အပင်ကို အလှဆင်ရုံသာမက စိတ်ဖိစီးမှုလျှော့ချရေး ပတ်ဝန်းကျင်တွင် အသုံးပြုသည်။",
        "Grown mainly for ornamental and therapeutic garden settings.",
        "အခန်းတွင်း လေသန့်စင်မှုကို အထောက်အကူပြုသည်။",
        "Improves indoor air quality.",
        "orchid.glb",
        [
            {
                "hotspot_id": "petal",
                "title_my": "ပန်းပွင့်ချပ်",
                "title_en": "Petal",
                "description_my": "ဖြူဖွေးသော ပန်းပွင့်ချပ်များသည် ညဘက် ဝတ်မှုန်ကူးသူများအတွက် ထင်ရှားသည်။",
                "description_en": "Bright white petals remain visible at dusk.",
                "position_x": 0.44,
                "position_y": 0.24,
                "order": 1,
            }
        ],
    ),
    _p(
        "orchid_03",
        "ကတ္တလီယာသစ်ခွ",
        "Cattleya Orchid",
        "Cattleya labiata",
        "Orchidaceae",
        "သစ်ခွမျိုးရင်း",
        "orchid",
        "ရောင်စုံပန်းပွင့်များနှင့် မွှေးကြိုင်သော အနံ့ရှိသည့် သစ်ခွမျိုးစိတ်။",
        "A fragrant orchid with showy purple and pink flowers.",
        "ပန်းများကို ရိုးရာပန်းအလှဆင်မှုတွင် အသုံးပြုသည်။",
        "Flowers are used in traditional floral decoration.",
        "သစ်ခွမျိုးစိတ်များ ထိန်းသိမ်းရေးအတွက် မျိုးရင်းအရင်းအမြစ် ဖြစ်သည်။",
        "An important genetic resource for orchid conservation.",
        "orchid_03-1796878935.glb",
        [
            {
                "hotspot_id": "lip",
                "title_my": "ပန်းခံတံ",
                "title_en": "Labellum",
                "description_my": "ဝတ်မှုန်ကူးသူများကို လမ်းညွှန်ပေးသော အထူးပန်းပွင့်အစိတ်အပိုင်း။",
                "description_en": "A specialised petal that guides pollinators.",
                "position_x": 0.52,
                "position_y": 0.42,
                "order": 1,
            }
        ],
    ),
    _p(
        "orchid_04",
        "ခရမ်းရောင်ဗန်ဒါ",
        "Vanda Orchid",
        "Vanda coerulea",
        "Orchidaceae",
        "သစ်ခွမျိုးရင်း",
        "orchid",
        "ခရမ်းပြာရောင် ပန်းပွင့်များအတွက် ကျော်ကြားသော သစ်ခွမျိုးစိတ်။",
        "A rare blue-violet orchid prized by collectors and botanists.",
        "မျိုးသုဉ်းရန် အန္တရာယ်ရှိသော မျိုးစိတ်အဖြစ် ထိန်းသိမ်းရေး ပညာပေးတွင် အသုံးပြုသည်။",
        "Used in conservation education as a threatened species.",
        "သစ်ပင်ကြီးများပေါ်တွင် ကပ်ပါးမဟုတ်ဘဲ မှီတင်းနေထိုင်သည်။",
        "An epiphyte that grows harmlessly on large trees.",
        "orchid.glb",
        [
            {
                "hotspot_id": "leaf",
                "title_my": "အရွက်",
                "title_en": "Leaf",
                "description_my": "အလင်းရောင်ကို စုပ်ယူရန် ထူထဲသော အရွက်များ။",
                "description_en": "Thick leaves capture filtered light.",
                "position_x": 0.66,
                "position_y": 0.62,
                "order": 1,
            }
        ],
    ),
    _p(
        "rose_01",
        "ငြိမ်းချမ်းရေးနှင်းဆီ",
        "Peace Rose",
        "Rosa 'Peace'",
        "Rosaceae",
        "နှင်းဆီမျိုးရင်း",
        "rose",
        "ဝါနှင့် ပန်းရောင်ရောစပ်သော ပန်းပွင့်ကြီးများ ထွက်ရှိသည့် နှင်းဆီမျိုးစိတ်။",
        "A famous hybrid tea rose with cream and pink blended blooms.",
        "ပန်းရနံ့ကို စိတ်အပန်းပြေစေရန် ဥယျာဉ်အတွင်း ခံစားနိုင်သည်။",
        "The fragrance is enjoyed for relaxation in the garden.",
        "ပျားများနှင့် အခြားဝတ်မှုန်ကူးသူများအတွက် ပန်းဝတ်ရည် ပံ့ပိုးသည်။",
        "Provides nectar for bees and other pollinators.",
        "rose_02-1796962883.glb",
        [
            {
                "hotspot_id": "thorn",
                "title_my": "ဆူးများ",
                "title_en": "Thorns",
                "description_my": "ကိုင်တွယ်ရာတွင် သတိထားရမည့် ချွန်ထက်သော ဆူးများ။",
                "description_en": "Sharp prickles protect the stems.",
                "position_x": 0.38,
                "position_y": 0.70,
                "order": 1,
            },
            {
                "hotspot_id": "bloom",
                "title_my": "ပန်းပွင့်",
                "title_en": "Bloom",
                "description_my": "ထပ်ခါထပ်ခါ ပွင့်သော ရောင်စုံပန်းပွင့်များ။",
                "description_en": "Repeat-flowering blooms with a sweet scent.",
                "position_x": 0.55,
                "position_y": 0.22,
                "order": 2,
            },
        ],
    ),
    _p(
        "rose_02",
        "နှစ်ဆင့်သောနှင်းဆီ",
        "Double Delight Rose",
        "Rosa 'Double Delight'",
        "Rosaceae",
        "နှင်းဆီမျိုးရင်း",
        "rose",
        "အနီနှင့် အဖြူရောင် နှစ်ထပ်ပန်းပွင့်များ ထွက်ရှိသည်။",
        "A bi-colour rose with red edges and creamy white centres.",
        "နှင်းဆီရေမွှေးနှင့် ပန်းခိုင်များအတွက် စီးပွားဖြစ် စိုက်ပျိုးသည်။",
        "Grown commercially for rose water and cut flowers.",
        "ဥယျာဉ်အလှဆင်မှုနှင့် ဇီဝမျိုးစုံမှုအတွက် အထောက်အကူပြုသည်။",
        "Supports garden aesthetics and biodiversity.",
        "rose_02-1796962883.glb",
        [
            {
                "hotspot_id": "petal",
                "title_my": "ပန်းပွင့်ချပ်",
                "title_en": "Petal",
                "description_my": "အနီရောင်အစွန်းများရှိသော နူးညံ့သည့် ပန်းပွင့်ချပ်များ။",
                "description_en": "Velvety petals with crimson edges.",
                "position_x": 0.48,
                "position_y": 0.30,
                "order": 1,
            }
        ],
    ),
    _p(
        "rose_03",
        "ရေခဲဖြူနှင်းဆီ",
        "Iceberg Rose",
        "Rosa 'Iceberg'",
        "Rosaceae",
        "နှင်းဆီမျိုးရင်း",
        "rose",
        "အဖြူရောင်ပန်းခိုင်များ အများအပြား ပွင့်သော နှင်းဆီမျိုးစိတ်။",
        "A floribunda rose producing clusters of pure white flowers.",
        "ပန်းခိုင်များကို ပန်းအလှဆင်ရာတွင် အသုံးပြုသည်။",
        "Flower clusters are used in floral arrangements.",
        "အဖြူရောင်ပန်းများသည် ညဘက် ဝတ်မှုန်ကူးသူများကို ဆွဲဆောင်သည်။",
        "White blooms attract nocturnal pollinators.",
        "rose_02-1796962883.glb",
        [
            {
                "hotspot_id": "cluster",
                "title_my": "ပန်းခိုင်",
                "title_en": "Flower Cluster",
                "description_my": "တစ်ခိုင်တည်း ပွင့်သော ပန်းပွင့်ငယ်များ။",
                "description_en": "Many small blooms open together in a cluster.",
                "position_x": 0.58,
                "position_y": 0.26,
                "order": 1,
            }
        ],
    ),
    _p(
        "rose_04",
        "ဘုရင်မနှင်းဆီ",
        "Queen Elizabeth Rose",
        "Rosa 'Queen Elizabeth'",
        "Rosaceae",
        "နှင်းဆီမျိုးရင်း",
        "rose",
        "မြင့်မားစွာ ကြီးထွားပြီး ပန်းရောင်ပန်းပွင့်များ ထွက်ရှိသည်။",
        "A tall grandiflora rose with clear pink blooms.",
        "ဥယျာဉ်အတွင်း နယ်နိမိတ်အလှဆင်ရန် စိုက်ပျိုးသည်။",
        "Planted as an ornamental border in formal gardens.",
        "အမြင့်ကြီးထွားသော ပင်ပုံစံဖြင့် ငှက်များအတွက် ခိုနားစရာ ဖြစ်သည်။",
        "Its tall habit offers shelter for small birds.",
        "rose_02-1796962883.glb",
        [
            {
                "hotspot_id": "stem",
                "title_my": "ပင်စည်",
                "title_en": "Stem",
                "description_my": "မြင့်မားစွာ ကြီးထွားသော ခိုင်မာသည့် ပင်စည်။",
                "description_en": "A strong upright stem.",
                "position_x": 0.45,
                "position_y": 0.62,
                "order": 1,
            }
        ],
    ),
    _p(
        "med_01",
        "ကလေးခါး",
        "Green Chiretta",
        "Andrographis paniculata",
        "Acanthaceae",
        "အကန်သက်စီအီးမျိုးရင်း",
        "medicinal",
        "ခါးသော အရသာရှိပြီး ဖျားနာမှုလျှော့ချရေး ရိုးရာဆေးအဖြစ် ကျော်ကြားသည်။",
        "A bitter herb widely used in traditional medicine for fever and colds.",
        "အရွက်နှင့် ပင်စည်ကို ဖျားနာခြင်း၊ လည်ချောင်းနာခြင်းအတွက် အသုံးပြုသည်။",
        "Leaves and stems are used for fever and sore throat.",
        "ခြောက်သွေ့သော ဒေသများတွင် ပေါက်ရောက်နိုင်ပြီး မြေဆီလွှာကို ထိန်းသိမ်းသည်။",
        "Tolerates dry conditions and helps stabilize soil.",
        "medicinal.glb",
        [
            {
                "hotspot_id": "leaf",
                "title_my": "အရွက်",
                "title_en": "Leaf",
                "description_my": "ခါးသောအရသာရှိသော အစိမ်းရောင်အရွက်များ။",
                "description_en": "Bitter green leaves used in herbal preparations.",
                "position_x": 0.64,
                "position_y": 0.46,
                "order": 1,
            },
            {
                "hotspot_id": "flower",
                "title_my": "ပန်းပွင့်",
                "title_en": "Flower",
                "description_my": "အဖြူရောင်ပန်းပွင့်ငယ်များ။",
                "description_en": "Small white flowers.",
                "position_x": 0.45,
                "position_y": 0.22,
                "order": 2,
            },
        ],
    ),
    _p(
        "med_02",
        "နနွင်း",
        "Turmeric",
        "Curcuma longa",
        "Zingiberaceae",
        "ဂျင်းမျိုးရင်း",
        "medicinal",
        "အဝါရောင်အမြစ်ဥရှိပြီး ဟင်းခတ်အမွှေးအကြိုင်နှင့် ဆေးဖက်ဝင်အပင်အဖြစ် သုံးသည်။",
        "A rhizomatous herb with golden rhizomes used as spice and medicine.",
        "အမြစ်ဥကို အနာကျက်စေရန်၊ အရောင်တင်ဆီနှင့် အစာအိမ်ဆိုင်ရာ ရိုးရာကုသမှုတွင် အသုံးပြုသည်။",
        "Rhizomes are used for wound healing, oils and digestive remedies.",
        "မြေဆီလွှာအတွင်း အစိုဓာတ်ကို ထိန်းသိမ်းပြီး အကျိုးပြုဘက်တီးရီးယားများကို ထောက်ပံ့သည်။",
        "Retains soil moisture and supports beneficial soil microbes.",
        "medicinal.glb",
        [
            {
                "hotspot_id": "rhizome",
                "title_my": "အမြစ်ဥ",
                "title_en": "Rhizome",
                "description_my": "အဝါရောင်အတွင်းသား ရှိသော အမြစ်ဥ။",
                "description_en": "Golden rhizome rich in curcumin.",
                "position_x": 0.50,
                "position_y": 0.84,
                "order": 1,
            }
        ],
    ),
    _p(
        "med_03",
        "ရှားစောင်းလက်ပတ်",
        "Aloe Vera",
        "Aloe vera",
        "Asphodelaceae",
        "ရှားစောင်းမျိုးရင်း",
        "medicinal",
        "အရွက်အတွင်း ဂျယ်လ်ရည်ရှိပြီး အရေပြားကုသရာတွင် အသုံးပြုသည်။",
        "A succulent with soothing gel used for skin care and minor burns.",
        "အရွက်ဂျယ်လ်ကို အရေပြားလောင်ကျွမ်းမှုနှင့် အစိုဓာတ်ထိန်းသိမ်းရန် အသုံးပြုသည်။",
        "Leaf gel soothes minor burns and moisturises skin.",
        "ရေနည်းသောဒေသတွင် ရှင်သန်နိုင်ပြီး မြေဆီလွှာတိုက်စားမှုကို လျှော့ချသည်။",
        "Survives in dry conditions and reduces soil erosion.",
        "medicinal.glb",
        [
            {
                "hotspot_id": "gel",
                "title_my": "အရွက်ဂျယ်လ်",
                "title_en": "Leaf Gel",
                "description_my": "အအေးဓာတ်ပေးသော ကြည်လင်သည့် ဂျယ်လ်။",
                "description_en": "Clear cooling gel inside the leaf.",
                "position_x": 0.36,
                "position_y": 0.58,
                "order": 1,
            }
        ],
    ),
    _p(
        "med_04",
        "မြင်းခွာရွက်",
        "Gotu Kola",
        "Centella asiatica",
        "Apiaceae",
        "နံနံမျိုးရင်း",
        "medicinal",
        "မြင်းခွာပုံ အရွက်ငယ်များရှိသော ဆေးဖက်ဝင်အပင်ငယ်။",
        "A low-growing herb with kidney-shaped leaves used in traditional medicine.",
        "အရွက်ကို အနာကျက်စေရန်၊ မှတ်ဉာဏ်ကောင်းစေရန်နှင့် အရေပြားကျန်းမာရေးအတွက် အသုံးပြုသည်။",
        "Leaves are used for wound healing, memory and skin health.",
        "မြေပြင်ဖုံးလွှမ်းအပင်အဖြစ် မြေဆီလွှာကို စိုစွတ်စေသည်။",
        "Acts as ground cover and keeps soil moist.",
        "medicinal.glb",
        [
            {
                "hotspot_id": "leaf",
                "title_my": "အရွက်",
                "title_en": "Leaf",
                "description_my": "မြင်းခွာပုံသဏ္ဌာန် အစိမ်းရောင်အရွက်များ။",
                "description_en": "Kidney-shaped green leaves.",
                "position_x": 0.60,
                "position_y": 0.74,
                "order": 1,
            }
        ],
    ),
    _p(
        "water_01",
        "ကြာနီ",
        "Sacred Lotus",
        "Nelumbo nucifera",
        "Nelumbonaceae",
        "ကြာမျိုးရင်း",
        "water",
        "ကန်တော်ကြီး၏ ရေကန်များတွင် ပွင့်သော ပန်းရောင်ကြာပန်း။",
        "A sacred aquatic plant with large pink flowers rising above the water.",
        "အစေ့နှင့် အမြစ်ဥကို အစားအစာအဖြစ် သုံးပြီး ပန်းကို ဘာသာရေးအခမ်းအနားတွင် အသုံးပြုသည်။",
        "Seeds and rhizomes are edible; flowers are used in religious offerings.",
        "ရေကန်၏ ဂေဟစနစ်တွင် ငါးများနှင့် ရေနေသတ္တဝါများအတွက် ခိုနားစရာ ဖြစ်သည်။",
        "Provides shelter for fish and aquatic organisms.",
        "waterlily.glb",
        [
            {
                "hotspot_id": "flower",
                "title_my": "ကြာပန်း",
                "title_en": "Lotus Flower",
                "description_my": "ရေပေါ်တွင် မြင့်တက်ပွင့်သော ပန်းရောင်ကြာပန်း။",
                "description_en": "Pink lotus flower raised above the water.",
                "position_x": 0.50,
                "position_y": 0.18,
                "order": 1,
            },
            {
                "hotspot_id": "pad",
                "title_my": "ကြာရွက်",
                "title_en": "Lotus Pad",
                "description_my": "ရေပေါ်တွင် ပြန့်နေသော အစိမ်းရောင် ကြာရွက်။",
                "description_en": "Broad green leaf floating on the water.",
                "position_x": 0.68,
                "position_y": 0.64,
                "order": 2,
            },
        ],
    ),
    _p(
        "water_02",
        "ကြာဖြူ",
        "Blue Waterlily",
        "Nymphaea nouchali",
        "Nymphaeaceae",
        "ကြာဖြူမျိုးရင်း",
        "water",
        "အပြာနှင့် အဖြူရောင် ပန်းပွင့်များရှိသော ရေနေအပင်။",
        "A waterlily with blue-white petals that floats on calm water.",
        "ပန်းကို ရိုးရာပန်းအလှဆင်မှုတွင် အသုံးပြုပြီး အမြစ်ကို ဆေးဖက်ဝင်အဖြစ် သုံးသည်။",
        "Flowers are used in decoration and rhizomes in herbal medicine.",
        "ရေကန်၏ အောက်ဆီဂျင်ပမာဏကို ထိန်းညှိရန် အထောက်အကူပြုသည်။",
        "Helps maintain oxygen levels in pond water.",
        "water_02-1796878897.glb",
        [
            {
                "hotspot_id": "petal",
                "title_my": "ပန်းပွင့်ချပ်",
                "title_en": "Petal",
                "description_my": "အပြာရောင်အစွန်းရှိသော ပန်းပွင့်ချပ်များ။",
                "description_en": "Blue-tipped floating petals.",
                "position_x": 0.46,
                "position_y": 0.30,
                "order": 1,
            }
        ],
    ),
    _p(
        "water_03",
        "ဗေဒါ",
        "Water Hyacinth",
        "Eichhornia crassipes",
        "Pontederiaceae",
        "ဗေဒါမျိုးရင်း",
        "water",
        "ရေပေါ်တွင် မျောပါနေတတ်သော ခရမ်းရောင်ပန်းပွင့်ရှိ ရေနေအပင်။",
        "A free-floating aquatic plant with lavender flowers.",
        "အပင်မှ ဖိုက်ဘာကို လက်မှုပညာနှင့် မြေသြဇာအဖြစ် အသုံးပြုနိုင်သည်။",
        "Fibres can be used for handicrafts and compost.",
        "အလွန်လျင်မြန်စွာ ကြီးထွားနိုင်ပြီး ရေကန်ဂေဟစနစ်ကို ထိခိုက်နိုင်သဖြင့် စီမံခန့်ခွဲမှု လိုအပ်သည်။",
        "Grows rapidly and requires management to protect pond ecosystems.",
        "waterlily.glb",
        [
            {
                "hotspot_id": "float",
                "title_my": "ရေပေါ်အမြစ်",
                "title_en": "Floating Roots",
                "description_my": "ရေထဲမှ အာဟာရကို စုပ်ယူသော အမြစ်များ။",
                "description_en": "Feathery roots absorb nutrients from water.",
                "position_x": 0.52,
                "position_y": 0.78,
                "order": 1,
            }
        ],
    ),
    _p(
        "water_04",
        "ကျူပင်",
        "Papyrus Sedge",
        "Cyperus papyrus",
        "Cyperaceae",
        "ကျူမျိုးရင်း",
        "water",
        "ရေစပ်တွင် ပေါက်ရောက်ပြီး ရှည်လျားသော ပင်စည်ရှိသည့် ရေနေအပင်။",
        "A tall sedge growing at the water's edge, historically used to make paper.",
        "ပင်စည်မှ ဖိုက်ဘာကို စက္ကူနှင့် လက်မှုပညာပစ္စည်းများ ပြုလုပ်ရန် အသုံးပြုခဲ့သည်။",
        "Stems were traditionally used to make paper and woven items.",
        "ရေစပ်တွင် မြေဆီလွှာတိုက်စားမှုကို ကာကွယ်ပေးသည်။",
        "Stabilises soil along the water's edge.",
        "waterlily.glb",
        [
            {
                "hotspot_id": "stem",
                "title_my": "ပင်စည်",
                "title_en": "Stem",
                "description_my": "သုံးထောင့်ပုံသဏ္ဌာန် ရှည်လျားသော ပင်စည်။",
                "description_en": "Tall triangular stems.",
                "position_x": 0.55,
                "position_y": 0.58,
                "order": 1,
            }
        ],
    ),
    _p(
        "cherry_01",
        "ချယ်ရီပန်း",
        "Cherry Blossom",
        "Prunus cerasoides",
        "Rosaceae",
        "နှင်းဆီမျိုးရင်း",
        "cherry_zone",
        "ပန်းနုရောင် အပွင့်များ ဖူးပွင့်တတ်ပြီး ပြင်ဦးလွင်နှင့် ကန်တော်ကြီးဥယျာဉ်၏ အထင်ကရ ပန်းမျိုးစိတ် ဖြစ်သည်။",
        "Wild Himalayan cherry famous for its delicate pink blossoms in Pyin Oo Lwin and Kandawgyi Gardens.",
        "အခေါက်ကို ရိုးရာတိုင်းရင်းဆေးပညာတွင် အဖျားနှင့် အရေပြားရောဂါများအတွက် အသုံးပြုသည်။",
        "The bark is traditionally used in herbal remedies for fever and skin ailments.",
        "ဆောင်းရာသီတွင် ဝတ်မှုန်ကူးပျားများနှင့် ငှက်များအတွက် အစာနှင့် ခိုနားရာ ပေးသည်။",
        "Provides winter nectar and shelter for pollinating bees and birds.",
        "cherry_01-1797266412.glb",
        [
            {
                "hotspot_id": "blossom",
                "title_my": "ပန်းပွင့်",
                "title_en": "Blossom",
                "description_my": "ပန်းနုရောင် ငါးချပ်ပွင့် ချယ်ရီပန်းများ။",
                "description_en": "Delicate five-petaled pink cherry blossoms.",
                "position_x": 0.50,
                "position_y": 0.25,
                "order": 1,
            },
            {
                "hotspot_id": "bark",
                "title_my": "အခေါက်",
                "title_en": "Bark",
                "description_my": "တောက်ပသော အညိုရောင် ပင်စည်အခေါက်။",
                "description_en": "Smooth reddish-brown lenticellate bark.",
                "position_x": 0.50,
                "position_y": 0.68,
                "order": 2,
            },
        ],
    ),
]


async def seed_database() -> None:
    """Seed missing zones and plants into MongoDB without overwriting existing records."""
    await _sync_local_models_to_gridfs()

    now = utcnow()
    added_zones = 0
    added_plants = 0

    for zone_data in SEED_ZONES:
        existing_zone = await Zone.find_one(Zone.zone_id == zone_data["zone_id"])
        if existing_zone is None:
            zone = Zone(**zone_data, created_at=now, updated_at=now)
            await zone.insert()
            added_zones += 1
        elif (
            existing_zone.directions_my != zone_data.get("directions_my", "")
            or existing_zone.directions_en != zone_data.get("directions_en", "")
            or existing_zone.landmarks != list(zone_data.get("landmarks", []))
        ):
            existing_zone.directions_my = zone_data.get("directions_my", "")
            existing_zone.directions_en = zone_data.get("directions_en", "")
            existing_zone.landmarks = list(zone_data.get("landmarks", []))
            existing_zone.updated_at = now
            await existing_zone.save()

    for plant_data in SEED_PLANTS:
        existing_plant = await Plant.find_one(Plant.plant_id == plant_data["plant_id"])
        if existing_plant is None:
            data = dict(plant_data)
            hotspots = [Hotspot(**item) for item in data.pop("hotspots", [])]
            plant = Plant(**data, hotspots=hotspots, created_at=now, updated_at=now)
            await plant.insert()
            added_plants += 1
        elif existing_plant.model_url.startswith("/static/models/"):
            model_file = BASE_DIR / existing_plant.model_url.lstrip("/")
            if not model_file.exists() and not await _gridfs_file_exists(model_file.name):
                candidate = plant_data["model_url"]
                if not await _gridfs_file_exists(Path(candidate).name):
                    zone_model = ZONE_DEFAULT_MODELS.get(
                        existing_plant.zone_id, DEFAULT_MODEL_FILENAME
                    )
                    if not await _gridfs_file_exists(zone_model):
                        continue
                    candidate = f"/static/models/{zone_model}"
                existing_plant.model_url = candidate
                existing_plant.updated_at = now
                await existing_plant.save()

    if added_zones or added_plants:
        logger.info(
            "Seeded missing data — %d zones, %d plants added.",
            added_zones,
            added_plants,
        )
    else:
        logger.info("All seed zones and plants already exist in MongoDB.")


async def identify_plant_from_image(file: UploadFile) -> PlantIdentifyResponse:
    """Identify a plant from an uploaded image using ONNX cosine similarity."""
    image_bytes = await file.read()
    if not image_bytes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded image file is empty.",
        )

    try:
        plant_id, confidence = plant_identifier.identify_bytes(image_bytes)
    except RuntimeError as exc:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail=str(exc),
        ) from exc
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=str(exc),
        ) from exc

    rounded_confidence = round(confidence, 4)
    if plant_id is None:
        return PlantIdentifyResponse(
            recognized=False,
            confidence=rounded_confidence,
            message="Plant not recognized",
            plant=None,
        )

    plant = await get_plant(plant_id)
    return PlantIdentifyResponse(
        recognized=True,
        confidence=rounded_confidence,
        message="Plant recognized",
        plant=plant,
    )


async def chat_with_botanical_guide(question: str) -> ChatResponse:
    """Answer a visitor question using the RAG Botanical Tour Guide."""
    return await botanical_rag.answer_question(question)
