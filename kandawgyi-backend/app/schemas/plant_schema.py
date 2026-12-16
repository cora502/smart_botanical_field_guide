"""Pydantic Schema များ (Request / Response / Sync)။

NFR-06 အရ Client မှ ပေးပို့သော ဒေတာများကို တိကျစွာ စစ်ဆေးရန်
Schema များကို ဤနေရာတွင် သတ်မှတ်ထားသည်။
"""

from datetime import datetime, timezone
from typing import Annotated, Any

from pydantic import (
    BaseModel,
    BeforeValidator,
    ConfigDict,
    Field,
    field_validator,
)


def _stringify_object_id(value: Any) -> Any:
    """MongoDB ObjectId ကို JSON တွင် string အဖြစ် ပြသနိုင်ရန် ပြောင်းသည်။"""
    if value is None:
        return value
    return str(value)


# Beanie Document ၏ ObjectId ကို Response တွင် string အဖြစ် ပြသရန် အမျိုးအစား။
ObjectIdStr = Annotated[str, BeforeValidator(_stringify_object_id)]


class HotspotSchema(BaseModel):
    """3D Hotspot Request/Response Schema။"""

    model_config = ConfigDict(from_attributes=True, str_strip_whitespace=True)

    hotspot_id: str = Field(min_length=1, max_length=80)
    title_my: str = Field(min_length=1, max_length=120)
    title_en: str = Field(min_length=1, max_length=120)
    description_my: str = ""
    description_en: str = ""
    position_x: float = Field(default=0.5, ge=-100.0, le=100.0)
    position_y: float = Field(default=0.5, ge=-100.0, le=100.0)
    position_z: float = Field(default=0.0, ge=-100.0, le=100.0)
    normal_x: float = Field(default=0.0, ge=-10.0, le=10.0)
    normal_y: float = Field(default=1.0, ge=-10.0, le=10.0)
    normal_z: float = Field(default=0.0, ge=-10.0, le=10.0)
    order: int = 0


class ZoneBase(BaseModel):
    """ဇုန်၏ အခြေခံအကွက်များ။"""

    model_config = ConfigDict(from_attributes=True, str_strip_whitespace=True)

    zone_id: str = Field(min_length=1, max_length=60, pattern=r"^[a-zA-Z0-9_-]+$")
    name_my: str = Field(min_length=1, max_length=120)
    name_en: str = Field(min_length=1, max_length=120)
    description_my: str = ""
    description_en: str = ""
    directions_my: str = ""
    directions_en: str = ""
    landmarks: list[str] = Field(default_factory=list)
    icon: str = "local_florist"
    color_hex: str = Field(default="#2E7D32", pattern=r"^#[0-9a-fA-F]{6}$")
    order: int = 0
    map_x: float = Field(default=0.5, ge=0.0, le=1.0)
    map_y: float = Field(default=0.5, ge=0.0, le=1.0)
    latitude: float | None = Field(default=None, ge=-90.0, le=90.0)
    longitude: float | None = Field(default=None, ge=-180.0, le=180.0)


class ZoneCreate(ZoneBase):
    """Admin မှ ဇုန်အသစ် ဖန်တီးရန်။"""


class ZoneUpdate(BaseModel):
    """Admin မှ ဇုန်အချက်အလက် တစ်စိတ်တစ်ပိုင်း ပြင်ရန်။"""

    model_config = ConfigDict(str_strip_whitespace=True)

    name_my: str | None = Field(default=None, min_length=1, max_length=120)
    name_en: str | None = Field(default=None, min_length=1, max_length=120)
    description_my: str | None = None
    description_en: str | None = None
    directions_my: str | None = None
    directions_en: str | None = None
    landmarks: list[str] | None = None
    icon: str | None = None
    color_hex: str | None = Field(default=None, pattern=r"^#[0-9a-fA-F]{6}$")
    order: int | None = None
    map_x: float | None = Field(default=None, ge=0.0, le=1.0)
    map_y: float | None = Field(default=None, ge=0.0, le=1.0)
    latitude: float | None = Field(default=None, ge=-90.0, le=90.0)
    longitude: float | None = Field(default=None, ge=-180.0, le=180.0)


class ZoneResponse(ZoneBase):
    """Mobile App သို့ ပြန်ပေးမည့် ဇုန်ဒေတာ။"""

    id: ObjectIdStr
    plant_count: int = 0
    created_at: datetime
    updated_at: datetime


class PlantBase(BaseModel):
    """အပင်၏ အခြေခံအကွက်များ။"""

    model_config = ConfigDict(from_attributes=True, str_strip_whitespace=True)

    plant_id: str = Field(min_length=1, max_length=80, pattern=r"^[a-zA-Z0-9_-]+$")
    qr_code: str = Field(min_length=1, max_length=120)

    name_my: str = Field(min_length=1, max_length=160)
    name_en: str = Field(min_length=1, max_length=160)
    scientific_name: str = Field(min_length=1, max_length=200)
    family: str = Field(min_length=1, max_length=120)
    family_my: str = ""

    zone_id: str = Field(min_length=1, max_length=60)
    zone_name_my: str = ""
    zone_name_en: str = ""

    description_my: str = ""
    description_en: str = ""
    medicinal_uses_my: str = ""
    medicinal_uses_en: str = ""
    ecological_uses_my: str = ""
    ecological_uses_en: str = ""

    image_url: str | None = None
    model_url: str = ""
    model_size_mb: float = Field(default=0.0, ge=0.0)
    hotspots: list[HotspotSchema] = Field(default_factory=list)


class PlantCreate(PlantBase):
    """Admin မှ အပင်အသစ် ထည့်ရန်။ `qr_code` မပေးပါက plant_id ကို အသုံးပြုမည်။"""

    qr_code: str | None = Field(default=None, min_length=1, max_length=120)


class PlantUpdate(BaseModel):
    """Admin မှ အပင်အချက်အလက် တစ်စိတ်တစ်ပိုင်း ပြင်ရန်။"""

    model_config = ConfigDict(str_strip_whitespace=True)

    qr_code: str | None = Field(default=None, min_length=1, max_length=120)
    name_my: str | None = Field(default=None, min_length=1, max_length=160)
    name_en: str | None = Field(default=None, min_length=1, max_length=160)
    scientific_name: str | None = Field(default=None, min_length=1, max_length=200)
    family: str | None = Field(default=None, min_length=1, max_length=120)
    family_my: str | None = None
    zone_id: str | None = Field(default=None, min_length=1, max_length=60)
    zone_name_my: str | None = None
    zone_name_en: str | None = None
    description_my: str | None = None
    description_en: str | None = None
    medicinal_uses_my: str | None = None
    medicinal_uses_en: str | None = None
    ecological_uses_my: str | None = None
    ecological_uses_en: str | None = None
    image_url: str | None = None
    model_url: str | None = None
    model_size_mb: float | None = Field(default=None, ge=0.0)
    hotspots: list[HotspotSchema] | None = None


class PlantResponse(PlantBase):
    """Mobile App သို့ ပြန်ပေးမည့် အပင်ဒေတာ။"""

    id: ObjectIdStr
    created_at: datetime
    updated_at: datetime
    is_deleted: bool = False


class PlantListResponse(BaseModel):
    """အပင်စာရင်း (Pagination ပါဝင်)။"""

    items: list[PlantResponse]
    total: int
    page: int
    page_size: int
    has_more: bool


class SyncRequest(BaseModel):
    """Mobile App မှ Delta Sync တောင်းခံရာတွင် ပေးပို့သည့် ဒေတာ။"""

    last_sync: datetime | None = None
    device_id: str | None = Field(default=None, max_length=120)

    @field_validator("last_sync")
    @classmethod
    def ensure_timezone(cls, value: datetime | None) -> datetime | None:
        """Timezone မပါသော အချိန်ကို UTC အဖြစ် သတ်မှတ်သည်။"""
        if value is None:
            return None
        if value.tzinfo is None:
            return value.replace(tzinfo=timezone.utc)
        return value.astimezone(timezone.utc)


class SyncResponse(BaseModel):
    """Delta Sync အတွက် ပြန်ပေးသည့် ဒေတာအစုအဝေး။"""

    server_time: datetime
    full_sync: bool
    plants: list[PlantResponse]
    zones: list[ZoneResponse]
    deleted_plant_ids: list[str]
    total_changes: int


class ModelUploadResponse(BaseModel):
    """3D `.glb` ဖိုင် အပ်လုဒ် ရလဒ်။"""

    plant_id: str
    model_url: str
    model_size_mb: float
    message: str


class MessageResponse(BaseModel):
    """ရိုးရှင်းသော လုပ်ဆောင်ချက် ရလဒ်။"""

    message: str
    plant_id: str | None = None


class PlantIdentifyResponse(BaseModel):
    """Few-Shot ONNX အပင်ခွဲခြားမှု ရလဒ်။"""

    recognized: bool
    confidence: float
    message: str
    plant: PlantResponse | None = None


class ChatRequest(BaseModel):
    """AI Botanical Tour Guide မေးခွန်း Request။"""

    model_config = ConfigDict(str_strip_whitespace=True)

    question: str = Field(min_length=1, max_length=1000)


class ChatSource(BaseModel):
    """RAG မှ ပြန်လည်ရရှိသော ဆက်စပ်အပင် အညွှန်း။"""

    plant_id: str
    name_en: str
    name_my: str
    score: float


class ChatResponse(BaseModel):
    """AI Botanical Tour Guide ဖြေကြားချက် Response။"""

    answer: str
    sources: list[ChatSource] = Field(default_factory=list)
    zone_id: str | None = None
    zone_name_en: str | None = None
    zone_name_my: str | None = None


class HealthResponse(BaseModel):
    """Server ကျန်းမာရေး စစ်ဆေးမှု ရလဒ်။"""

    status: str
    app_name: str
    app_version: str
    database: str
    server_time: datetime
