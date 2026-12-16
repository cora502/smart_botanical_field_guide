"""ဆက်တင်များနှင့် ပတ်ဝန်းကျင် ကွန်ဖစ်ဂျယ်ရေးရှင်း။

NFR-06 အရ Database URI နှင့် API Key များကို `.env` ဖိုင်မှသာ
ဖတ်ယူပြီး ကုဒ်ထဲတွင် ခက်ခဲစွာ မထည့်သွင်းထားပါ။
"""

from functools import lru_cache
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

# ဤဖိုင်၏ တည်နေရာမှ Backend မူလ folder ကို ရှာသည်။
BASE_DIR = Path(__file__).resolve().parents[2]


class Settings(BaseSettings):
    """ပတ်ဝန်းကျင် တန်ဖိုးများအတွက် Pydantic Settings မော်ဒယ်။"""

    app_name: str = "Kandawgyi Botanical Field Guide API"
    app_version: str = "1.0.0"
    api_prefix: str = "/api/v1"

    mongo_uri: str = "mongodb://localhost:27017"
    db_name: str = "kandawgyi_botanical"

    # Admin လုပ်ဆောင်ချက်များအတွက် လျှို့ဝှက် Key။
    api_key: str = "kandawgyi-secret-key-change-me"

    # Gemini AI Botanical Tour Guide (RAG) API Key။
    gemini_api_key: str = ""

    # "*" ဖြစ်ပါက အားလုံးကို ခွင့်ပြုမည်။ ထုတ်လုပ်ရေးတွင် သတ်မှတ် Domain များ ထည့်ပါ။
    cors_origins: str = "*"

    # Mobile App မှ ပြန်လည်ရယူနိုင်သော Model URL များအတွက် အခြေခံလိပ်စာ။
    public_base_url: str = "http://localhost:8000"

    # ပထမဆုံး စတင်ချိန်တွင် နမူနာဒေတာ ထည့်မလား။
    seed_on_startup: bool = True

    # NFR-01: 3D ဖိုင်တစ်ခုစီသည် 5 MB အောက် ဖြစ်ရမည်။
    max_model_size_mb: int = 5

    model_config = SettingsConfigDict(
        env_file=BASE_DIR / ".env",
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )

    @property
    def cors_origin_list(self) -> list[str]:
        """CORS အတွက် string ကို list အဖြစ် ပြောင်းပေးသည်။"""
        if self.cors_origins.strip() in {"", "*"}:
            return ["*"]
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    """Settings ကို တစ်ကြိမ်သာ ဖန်တီးပြီး ပြန်လည်အသုံးပြုစေသည်။"""
    return Settings()


settings = get_settings()
