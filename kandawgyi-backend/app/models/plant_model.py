"""MongoDB Collection အတွက် Document မော်ဒယ်များ။

ဤဖိုင်တွင် ဥယျာဉ်ဇုန် (Zone)၊ အပင် (Plant) နှင့် 3D Hotspot တို့၏
ဒေတာဖွဲ့စည်းပုံကို သတ်မှတ်ထားသည်။ Beanie ODM သည် ဤ Class များမှ
MongoDB Collection များကို အလိုအလျောက် ဖန်တီးပေးမည်။
"""

from datetime import datetime, timezone

from beanie import Document
from pydantic import BaseModel, Field
from pymongo import ASCENDING, DESCENDING, IndexModel


def utcnow() -> datetime:
    """UTC အချိန်ကို timezone ပါဝင်စွာ ပြန်ပေးသည်။"""
    return datetime.now(timezone.utc)


class Hotspot(BaseModel):
    """3D မော်ဒယ်ပေါ်ရှိ အပင်အစိတ်အပိုင်း အမှတ်အသား (Hotspot)။

    `position_x`, `position_y` သည် Mobile UI ရှိ Viewer ဧရိယာအတွင်း
    0.0 မှ 1.0 အတွင်း တည်နေရာကို ကိုယ်စားပြုသည်။
    `position_z` ကို အနာဂတ် 3D Anchor တွက်ချက်မှုအတွက် သိမ်းထားသည်။
    """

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


class Zone(Document):
    """ကန်တော်ကြီးဥယျာဉ်အတွင်းရှိ ရုက္ခဗေဒဇုန်။"""

    zone_id: str = Field(min_length=1, max_length=60)
    name_my: str = Field(min_length=1, max_length=120)
    name_en: str = Field(min_length=1, max_length=120)
    description_my: str = ""
    description_en: str = ""
    directions_my: str = ""
    directions_en: str = ""
    landmarks: list[str] = Field(default_factory=list)
    icon: str = "local_florist"
    color_hex: str = "#2E7D32"
    order: int = 0

    # ဇုန်မြေပုံပေါ်ရှိ နှိုင်းယှဉ်တည်နေရာ (0.0 - 1.0)။
    map_x: float = Field(default=0.5, ge=0.0, le=1.0)
    map_y: float = Field(default=0.5, ge=0.0, le=1.0)

    latitude: float | None = None
    longitude: float | None = None

    created_at: datetime = Field(default_factory=utcnow)
    updated_at: datetime = Field(default_factory=utcnow)

    class Settings:
        name = "zones"
        indexes = [
            IndexModel([("zone_id", ASCENDING)], unique=True, name="uq_zone_id"),
            IndexModel([("order", ASCENDING)], name="ix_zone_order"),
            IndexModel([("updated_at", DESCENDING)], name="ix_zone_updated_at"),
        ]


class Plant(Document):
    """အပင်တစ်မျိုးစိတ်၏ ရုက္ခဗေဒဆိုင်ရာ အချက်အလက်များ။"""

    # QR Code ဖတ်လိုက်သည့်အခါ ရရှိမည့် အမှတ်သီးသန့် ID။
    plant_id: str = Field(min_length=1, max_length=80)
    qr_code: str = Field(min_length=1, max_length=120)

    name_my: str = Field(min_length=1, max_length=160)
    name_en: str = Field(min_length=1, max_length=160)
    scientific_name: str = Field(min_length=1, max_length=200)
    family: str = Field(min_length=1, max_length=120)
    family_my: str = ""

    # Offline အသုံးပြုနိုင်ရန် ဇုန်အမည်များကို အပင်နှင့်အတူ သိမ်းထားသည်။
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

    # Backend Static Folder မှ .glb ဖိုင်၏ လမ်းကြောင်း သို့မဟုတ် URL။
    model_url: str = ""
    model_size_mb: float = Field(default=0.0, ge=0.0)

    hotspots: list[Hotspot] = Field(default_factory=list)

    # Soft delete ဖြင့် Delta Sync အတွက် ဖျက်ထားကြောင်း အချက်အလက် ထိန်းထားသည်။
    is_deleted: bool = False
    deleted_at: datetime | None = None

    created_at: datetime = Field(default_factory=utcnow)
    updated_at: datetime = Field(default_factory=utcnow)

    class Settings:
        name = "plants"
        indexes = [
            IndexModel([("plant_id", ASCENDING)], unique=True, name="uq_plant_id"),
            IndexModel([("qr_code", ASCENDING)], unique=True, name="uq_plant_qr_code"),
            IndexModel([("zone_id", ASCENDING)], name="ix_plant_zone"),
            IndexModel([("family", ASCENDING)], name="ix_plant_family"),
            IndexModel([("updated_at", DESCENDING)], name="ix_plant_updated_at"),
            IndexModel(
                [("is_deleted", ASCENDING), ("updated_at", DESCENDING)],
                name="ix_plant_delta_sync",
            ),
        ]

    def to_cache_dict(self) -> dict:
        """Mobile App သို့ ပေးပို့ရန် အခြေခံ Dictionary အဖြစ် ပြောင်းပေးသည်။"""
        return self.model_dump(mode="json")
