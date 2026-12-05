"""MongoDB ချိတ်ဆက်မှုနှင့် Beanie ODM စတင်ခြင်း။

Motor AsyncIOMotorClient ကို အသုံးပြု၍ Asynchronous ချိတ်ဆက်မှု
တည်ဆောက်ပြီး Beanie မှတစ်ဆင့် Document မော်ဒယ်များကို
Register လုပ်ပါသည်။
"""

import logging

from beanie import init_beanie
from motor.motor_asyncio import AsyncIOMotorClient, AsyncIOMotorDatabase

from app.config import settings
from app.models.plant_model import Plant, Zone

logger = logging.getLogger(__name__)

# စနစ်တစ်ခုလုံးအတွက် တစ်ခုတည်းသော Mongo Client နှင့် Database။
_client: AsyncIOMotorClient | None = None
_database: AsyncIOMotorDatabase | None = None


async def connect_to_mongo() -> None:
    """MongoDB သို့ ချိတ်ဆက်ပြီး Beanie Document များကို စတင်သည်။"""
    global _client, _database

    logger.info("MongoDB သို့ ချိတ်ဆက်နေသည်...")
    _client = AsyncIOMotorClient(
        settings.mongo_uri,
        serverSelectionTimeoutMS=8000,
        uuidRepresentation="standard",
    )
    # ချိတ်ဆက်မှု မှန်ကန်ကြောင်း ကြိုတင်စစ်ဆေးသည်။
    await _client.admin.command("ping")

    _database = _client[settings.db_name]
    await init_beanie(database=_database, document_models=[Zone, Plant])
    logger.info("MongoDB ချိတ်ဆက်မှု အောင်မြင်သည် (DB: %s)", settings.db_name)


async def close_mongo_connection() -> None:
    """Server ပိတ်ချိန်တွင် ချိတ်ဆက်မှုကို သန့်ရှင်းစွာ ပိတ်သည်။"""
    global _client, _database

    if _client is not None:
        _client.close()
        logger.info("MongoDB ချိတ်ဆက်မှုကို ပိတ်လိုက်သည်။")
    _client = None
    _database = None


def get_database() -> AsyncIOMotorDatabase:
    """လက်ရှိ Database ကို ပြန်ပေးသည်။ မချိတ်ဆက်ရသေးပါက အမှားပြသည်။"""
    if _database is None:
        raise RuntimeError("MongoDB မချိတ်ဆက်ရသေးပါ။ connect_to_mongo() ကို အရင်ခေါ်ပါ။")
    return _database
