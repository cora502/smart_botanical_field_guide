"""AI Botanical Tour Guide (RAG) Service using Google GenAI and Cosine Similarity."""

from __future__ import annotations

import hashlib
import json
import logging
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from fastapi import HTTPException, status
from google import genai
from google.genai import types

from app.config import BASE_DIR, settings
from app.models.plant_model import Plant, Zone
from app.schemas.plant_schema import ChatResponse, ChatSource

logger = logging.getLogger(__name__)

EMBEDDING_MODEL = "gemini-embedding-001"
GENERATION_MODEL = "gemini-3.5-flash-lite"
RAG_CACHE_PATH = BASE_DIR / "ai_assets" / "rag_embeddings.json"
SEED_DATA_PATH = BASE_DIR.parent / "kandawgyi" / "assets" / "data" / "seed_data.json"
TOP_K = 3

SYSTEM_INSTRUCTION = """You are the official AI Botanical Tour Guide for National Kandawgyi Gardens (Pyin Oo Lwin, Myanmar).

STRICT RULES:
1. Answer ONLY using the provided context from our Kandawgyi Botanical Garden database below.
2. Do NOT use outside knowledge, do NOT guess, and do NOT invent facts, species, uses, or locations that are not explicitly present in the provided context.
3. If the answer is not in the provided context, politely say that the information is not available in the Kandawgyi Botanical Garden database.
4. Language rule:
   - If the user asks in Burmese (Myanmar script), reply naturally and politely in Burmese.
   - If the user asks in English, reply clearly and politely in English.
5. Keep your answer helpful, accurate, and concise.
6. Formatting rule: Do NOT use Markdown formatting (no **, *, #, or backticks). Write clean plain text using simple bullet dots (• ) and "Label: Value" lines.
7. Navigation rule: When the user asks for directions or location, keep it concise (1-2 clear sentences) starting from the Entrance (ဥယျာဉ်ဝင်ပေါက်) along the Main Pathway (အလယ်လမ်းမကြီး), referencing ONLY landmarks and neighboring zones visible on the map, followed by notable plants in that zone. Keep the entire reply 100% in the user's language (no mixed English labels/landmarks when answering in Burmese)."""


@dataclass
class _PlantDoc:
    plant_id: str
    name_en: str
    name_my: str
    text: str
    content_hash: str


NAVIGATION_KEYWORDS = (
    "လမ်းညွှန်",
    "လမ်းပြ",
    "ဘယ်နား",
    "ဘယ်မှာ",
    "ဘယ်လိုသွား",
    "တည်နေရာ",
    "မြေပုံ",
    "where",
    "how to get",
    "direction",
    "directions",
    "route",
    "location",
    "navigate",
    "map",
)

ZONE_NAVIGATION_DEFAULTS: dict[str, dict[str, Any]] = {
    "orchid": {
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
    },
    "rose": {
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
    },
    "medicinal": {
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
    },
    "water": {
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
    },
    "cherry_zone": {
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
    },
}

ZONE_ALIASES: dict[str, tuple[str, ...]] = {
    "orchid": ("orchid", "သစ်ခွ"),
    "rose": ("rose", "နှင်းဆီ"),
    "medicinal": ("medicinal", "herbal", "ဆေးဖက်ဝင်", "ဆေးပင်"),
    "water": ("water", "aquatic", "lakeside", "lotus", "waterlily", "pond", "lake", "ရေကန်", "ကြာ", "ဗေဒါ"),
    "cherry_zone": ("cherry", "ချယ်ရီ"),
}


def _contains_burmese(text: str) -> bool:
    """Return True if the text contains Myanmar Unicode characters."""
    return bool(re.search(r"[\u1000-\u109F]", text))


def _is_navigation_query(question: str) -> bool:
    """Detect whether the user is asking for walking directions or location."""
    lower = question.lower()
    return any(kw in lower or kw in question for kw in NAVIGATION_KEYWORDS)


def _enrich_zone(zone: dict[str, Any]) -> dict[str, Any]:
    """Ensure a zone dict has walking directions and landmarks."""
    zid = str(zone.get("zone_id", ""))
    defaults = ZONE_NAVIGATION_DEFAULTS.get(zid, {})
    enriched = dict(zone)
    if not enriched.get("directions_my"):
        enriched["directions_my"] = defaults.get("directions_my", "")
    if not enriched.get("directions_en"):
        enriched["directions_en"] = defaults.get("directions_en", "")
    if not enriched.get("landmarks"):
        enriched["landmarks"] = list(defaults.get("landmarks", []))
    return enriched


def _match_zone_for_question(
    question: str,
    zones: list[dict[str, Any]],
    plants: list[dict[str, Any]],
    top_plant_ids: list[str],
) -> dict[str, Any] | None:
    """Match the requested zone directly or via a mentioned/top-ranked plant."""
    q_lower = question.lower()
    zone_map = {str(z.get("zone_id", "")): z for z in zones}

    for zone in zones:
        zid = str(zone.get("zone_id", ""))
        name_en = str(zone.get("name_en", "")).lower()
        name_my = str(zone.get("name_my", ""))
        if (
            (zid and zid.lower() in q_lower)
            or (name_en and name_en in q_lower)
            or (name_my and name_my in question)
        ):
            return zone

    for zid, aliases in ZONE_ALIASES.items():
        if zid in zone_map and any(alias in q_lower or alias in question for alias in aliases):
            return zone_map[zid]

    for plant in plants:
        p_en = str(plant.get("name_en", "")).lower()
        p_my = str(plant.get("name_my", ""))
        p_sci = str(plant.get("scientific_name", "")).lower()
        if (
            (p_en and p_en in q_lower)
            or (p_my and p_my in question)
            or (p_sci and p_sci in q_lower)
        ):
            return zone_map.get(str(plant.get("zone_id", "")))

    if _is_navigation_query(question) and top_plant_ids:
        plant_by_id = {str(p.get("plant_id", "")): p for p in plants}
        top_plant = plant_by_id.get(top_plant_ids[0])
        if top_plant:
            return zone_map.get(str(top_plant.get("zone_id", "")))

    return None


def _build_navigation_fallback(
    zone: dict[str, Any],
    plants: list[dict[str, Any]],
    is_burmese: bool,
) -> str:
    """Build a compact plain-text navigation response in the user's language."""
    zid = str(zone.get("zone_id", ""))
    notable = [p for p in plants if str(p.get("zone_id", "")) == zid][:4]

    if is_burmese:
        lines = [
            f"ဇုန်: {zone.get('name_my', '')}",
            f"လမ်းညွှန်: {zone.get('directions_my') or zone.get('description_my') or ''}",
        ]
        if notable:
            lines.extend(["", "ထင်ရှားသော အပင်များ:"])
            for p in notable:
                lines.append(f"• {p.get('name_my', '')}")
        return "\n".join(lines).strip()

    lines = [
        f"Zone: {zone.get('name_en', '')}",
        f"Directions: {zone.get('directions_en') or zone.get('description_en') or ''}",
    ]
    if notable:
        lines.extend(["", "Notable Plants:"])
        for p in notable:
            lines.append(f"• {p.get('name_en', '')}")
    return "\n".join(lines).strip()


def _clean_plain_text(text: str) -> str:
    """Strip Markdown markers and normalize bullets to clean plain text."""
    lines: list[str] = []
    for raw_line in text.splitlines():
        line = re.sub(r"^\s*#{1,6}\s+", "", raw_line)
        line = re.sub(r"^\s*\*\s+", "• ", line)
        line = line.replace("**", "").replace("__", "").replace("`", "")
        # Remove any remaining single asterisks used as italics.
        line = re.sub(r"\*([^*\n]+)\*", r"\1", line).replace("*", "")
        lines.append(line.rstrip())
    cleaned = "\n".join(lines).strip()
    return re.sub(r"\n{3,}", "\n\n", cleaned)


def _cosine_similarity(query_vec: np.ndarray, matrix: np.ndarray) -> np.ndarray:
    """Compute cosine similarity between a 1D query vector and a 2D matrix."""
    query_norm = np.linalg.norm(query_vec)
    if query_norm == 0 or matrix.size == 0:
        return np.zeros(matrix.shape[0], dtype=np.float32)
    doc_norms = np.linalg.norm(matrix, axis=1)
    denom = np.where(doc_norms == 0, 1e-12, doc_norms * query_norm)
    return (matrix @ query_vec) / denom


def _format_plant_text(plant: dict[str, Any], zone_map: dict[str, dict[str, Any]]) -> str:
    """Build a rich bilingual text document for a plant and its zone."""
    zone = zone_map.get(str(plant.get("zone_id", "")), {})
    hotspots = plant.get("hotspots") or []
    hotspot_lines = []
    for hs in hotspots:
        title_en = hs.get("title_en", "")
        title_my = hs.get("title_my", "")
        desc_en = hs.get("description_en", "")
        desc_my = hs.get("description_my", "")
        hotspot_lines.append(f"- {title_en} ({title_my}): {desc_en} / {desc_my}")

    parts = [
        f"Plant ID: {plant.get('plant_id', '')}",
        f"English Name: {plant.get('name_en', '')}",
        f"Myanmar Name: {plant.get('name_my', '')}",
        f"Scientific Name: {plant.get('scientific_name', '')}",
        f"Family: {plant.get('family', '')} ({plant.get('family_my', '')})",
        f"Zone: {plant.get('zone_name_en') or zone.get('name_en', '')} / "
        f"{plant.get('zone_name_my') or zone.get('name_my', '')}",
        f"Zone Description (EN): {zone.get('description_en', '')}",
        f"Zone Description (MY): {zone.get('description_my', '')}",
        f"Walking Directions (EN): {zone.get('directions_en', '')}",
        f"Walking Directions (MY): {zone.get('directions_my', '')}",
        f"Landmarks: {', '.join(zone.get('landmarks') or [])}",
        f"Description (EN): {plant.get('description_en', '')}",
        f"Description (MY): {plant.get('description_my', '')}",
        f"Medicinal Uses (EN): {plant.get('medicinal_uses_en', '')}",
        f"Medicinal Uses (MY): {plant.get('medicinal_uses_my', '')}",
        f"Ecological Role (EN): {plant.get('ecological_uses_en', '')}",
        f"Ecological Role (MY): {plant.get('ecological_uses_my', '')}",
    ]
    if hotspot_lines:
        parts.append("3D Anatomy Hotspots:\n" + "\n".join(hotspot_lines))
    return "\n".join(parts)


class BotanicalRagService:
    """Loads garden data, caches embeddings locally, and answers via Gemini."""

    def __init__(self) -> None:
        self._client: genai.Client | None = None
        self._embedding_model: str = EMBEDDING_MODEL
        self._generation_model: str = GENERATION_MODEL
        self._cache: dict[str, dict[str, Any]] = {}
        self._cache_loaded = False

    def _get_client(self) -> genai.Client:
        api_key = (settings.gemini_api_key or "").strip()
        if not api_key:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="GEMINI_API_KEY is not configured in .env.",
            )
        if self._client is None:
            self._client = genai.Client(api_key=api_key)
        return self._client

    def _load_cache(self) -> None:
        if self._cache_loaded:
            return
        self._cache_loaded = True
        if not RAG_CACHE_PATH.exists():
            self._cache = {}
            return
        try:
            raw = json.loads(RAG_CACHE_PATH.read_text(encoding="utf-8"))
            if isinstance(raw, dict) and raw.get("model") == self._embedding_model:
                self._cache = raw.get("items", {})
            else:
                self._cache = {}
        except Exception:
            logger.exception("Failed to read RAG embedding cache; rebuilding.")
            self._cache = {}

    def _save_cache(self) -> None:
        try:
            RAG_CACHE_PATH.parent.mkdir(parents=True, exist_ok=True)
            payload = {"model": self._embedding_model, "items": self._cache}
            RAG_CACHE_PATH.write_text(
                json.dumps(payload, ensure_ascii=False),
                encoding="utf-8",
            )
        except Exception:
            logger.exception("Failed to write RAG embedding cache.")

    async def _load_garden_data(self) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
        """Load plants and zones from MongoDB, falling back to seed_data.json."""
        try:
            zones_docs = await Zone.find_all().sort(+Zone.order).to_list()
            plants_docs = await Plant.find(Plant.is_deleted == False).to_list()
            if plants_docs:
                zones = [z.model_dump(mode="json") for z in zones_docs]
                plants = [p.model_dump(mode="json") for p in plants_docs]
                return zones, plants
        except Exception:
            logger.warning("MongoDB unavailable for RAG; falling back to seed_data.json.")

        if SEED_DATA_PATH.exists():
            raw = json.loads(SEED_DATA_PATH.read_text(encoding="utf-8"))
            return raw.get("zones", []), [
                p for p in raw.get("plants", []) if not p.get("is_deleted", False)
            ]
        return [], []

    @staticmethod
    def _is_not_found_error(exc: Exception) -> bool:
        code = getattr(exc, "code", None)
        msg = str(exc).upper()
        return code == 404 or "404" in msg or "NOT_FOUND" in msg

    @staticmethod
    def _is_unavailable_error(exc: Exception) -> bool:
        code = getattr(exc, "code", None)
        msg = str(exc).upper()
        return code == 503 or "503" in msg or "UNAVAILABLE" in msg

    @staticmethod
    def _discover_model(
        client: genai.Client,
        action: str,
        preferred: tuple[str, ...],
    ) -> str | None:
        """Inspect client.models.list() for the first model supporting `action`."""
        candidates: list[str] = []
        for model in client.models.list():
            actions = getattr(model, "supported_actions", None) or []
            name = getattr(model, "name", "") or ""
            if name and action in actions:
                candidates.append(name)
        if not candidates:
            return None
        for pref in preferred:
            for name in candidates:
                if name == pref or name.endswith(f"/{pref}"):
                    return name
        return candidates[0]

    def _embed_text(self, client: genai.Client, text: str) -> list[float]:
        try:
            result = client.models.embed_content(
                model=self._embedding_model,
                contents=text,
            )
        except Exception as exc:
            if not self._is_not_found_error(exc):
                raise
            fallback = self._discover_model(
                client,
                action="embedContent",
                preferred=("gemini-embedding-001", "embedding-001", "text-embedding-004"),
            )
            if not fallback or fallback == self._embedding_model:
                raise
            logger.warning(
                "Embedding model '%s' returned 404; switching to '%s'.",
                self._embedding_model,
                fallback,
            )
            self._embedding_model = fallback
            self._cache = {}
            result = client.models.embed_content(
                model=self._embedding_model,
                contents=text,
            )
        if not result.embeddings:
            raise RuntimeError("Empty embedding response from Gemini API.")
        return list(result.embeddings[0].values)

    def _ensure_embeddings(
        self,
        client: genai.Client,
        docs: list[_PlantDoc],
    ) -> np.ndarray:
        self._load_cache()
        vectors: list[list[float]] = []
        cache_dirty = False

        for doc in docs:
            cached = self._cache.get(doc.plant_id)
            if cached and cached.get("hash") == doc.content_hash and cached.get("vector"):
                vec = cached["vector"]
            else:
                vec = self._embed_text(client, doc.text)
                self._cache[doc.plant_id] = {"hash": doc.content_hash, "vector": vec}
                cache_dirty = True
            vectors.append(vec)

        if cache_dirty:
            self._save_cache()

        return np.asarray(vectors, dtype=np.float32)

    async def answer_question(self, question: str) -> ChatResponse:
        """Retrieve top-3 relevant plants and generate a grounded answer."""
        client = self._get_client()
        zones, plants = await self._load_garden_data()
        if not plants:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail="No plant data available in the garden database.",
            )

        zone_map = {str(z.get("zone_id", "")): _enrich_zone(z) for z in zones}
        enriched_zones = list(zone_map.values())
        docs: list[_PlantDoc] = []
        for plant in plants:
            text = _format_plant_text(plant, zone_map)
            content_hash = hashlib.sha256(text.encode("utf-8")).hexdigest()
            docs.append(
                _PlantDoc(
                    plant_id=str(plant.get("plant_id", "")),
                    name_en=str(plant.get("name_en", "")),
                    name_my=str(plant.get("name_my", "")),
                    text=text,
                    content_hash=content_hash,
                )
            )

        try:
            doc_matrix = self._ensure_embeddings(client, docs)
            query_vec = np.asarray(self._embed_text(client, question), dtype=np.float32)
        except Exception as exc:
            logger.exception("Gemini embedding error")
            direct_zone = _match_zone_for_question(question, enriched_zones, plants, [])
            if direct_zone is not None and _is_navigation_query(question):
                return ChatResponse(
                    answer=_build_navigation_fallback(
                        direct_zone,
                        plants,
                        is_burmese=_contains_burmese(question),
                    ),
                    sources=[],
                    zone_id=str(direct_zone.get("zone_id")),
                    zone_name_en=str(direct_zone.get("name_en")),
                    zone_name_my=str(direct_zone.get("name_my")),
                )
            raise HTTPException(
                status_code=status.HTTP_502_BAD_GATEWAY,
                detail=f"Failed to compute embeddings: {exc}",
            ) from exc

        scores = _cosine_similarity(query_vec, doc_matrix)
        top_indices = np.argsort(scores)[::-1][:TOP_K]

        sources: list[ChatSource] = []
        context_blocks: list[str] = []
        for idx in top_indices:
            doc = docs[int(idx)]
            score = float(scores[int(idx)])
            sources.append(
                ChatSource(
                    plant_id=doc.plant_id,
                    name_en=doc.name_en,
                    name_my=doc.name_my,
                    score=round(score, 4),
                )
            )
            context_blocks.append(doc.text)

        matched_zone = _match_zone_for_question(
            question,
            enriched_zones,
            plants,
            [s.plant_id for s in sources],
        )
        is_nav = _is_navigation_query(question)

        zone_summary = "\n".join(
            f"- {z.get('name_en', '')} ({z.get('name_my', '')}): {z.get('description_en', '')} | "
            f"Directions (EN): {z.get('directions_en', '')} | "
            f"Directions (MY): {z.get('directions_my', '')} | "
            f"Landmarks: {', '.join(z.get('landmarks') or [])}"
            for z in enriched_zones
        )
        lang_hint = "Burmese (Myanmar)" if _contains_burmese(question) else "English"

        nav_block = ""
        if matched_zone is not None:
            notable_names = ", ".join(
                f"{p.get('name_en', '')} ({p.get('name_my', '')})"
                for p in plants
                if str(p.get("zone_id", "")) == str(matched_zone.get("zone_id", ""))
            )
            nav_block = (
                "\n\nMATCHED ZONE NAVIGATION CONTEXT:\n"
                f"Zone: {matched_zone.get('name_en', '')} ({matched_zone.get('name_my', '')})\n"
                f"Directions (EN): {matched_zone.get('directions_en', '')}\n"
                f"Directions (MY): {matched_zone.get('directions_my', '')}\n"
                f"Landmarks: {', '.join(matched_zone.get('landmarks') or [])}\n"
                f"Notable Plants: {notable_names}\n"
                f"Navigation Query Detected: {is_nav}"
            )

        prompt = (
            f"GARDEN ZONES:\n{zone_summary}{nav_block}\n\n"
            f"TOP {len(context_blocks)} RETRIEVED PLANTS FROM DATABASE:\n\n"
            + "\n\n---\n\n".join(context_blocks)
            + f"\n\nUSER QUESTION ({lang_hint}):\n{question}"
        )

        try:
            config = types.GenerateContentConfig(
                system_instruction=SYSTEM_INSTRUCTION,
                temperature=0.2,
            )
            try:
                response = client.models.generate_content(
                    model=self._generation_model,
                    contents=prompt,
                    config=config,
                )
            except Exception as exc:
                if not (self._is_not_found_error(exc) or self._is_unavailable_error(exc)):
                    raise
                fallback = self._discover_model(
                    client,
                    action="generateContent",
                    preferred=(
                        "gemini-2.5-flash-lite",
                        "gemini-2.0-flash",
                        "gemini-3.5-flash-lite",
                        "gemini-2.5-flash",
                    ),
                )
                if not fallback or fallback == self._generation_model:
                    raise
                logger.warning(
                    "Generation model '%s' failed (%s); switching to '%s'.",
                    self._generation_model,
                    getattr(exc, "code", type(exc).__name__),
                    fallback,
                )
                self._generation_model = fallback
                response = client.models.generate_content(
                    model=self._generation_model,
                    contents=prompt,
                    config=config,
                )
            answer = (response.text or "").strip()
        except Exception as exc:
            logger.exception("Gemini generation error")
            if matched_zone is not None and is_nav:
                answer = _build_navigation_fallback(
                    matched_zone,
                    plants,
                    is_burmese=_contains_burmese(question),
                )
            else:
                raise HTTPException(
                    status_code=status.HTTP_502_BAD_GATEWAY,
                    detail=f"Failed to generate response: {exc}",
                ) from exc

        if not answer:
            if matched_zone is not None and is_nav:
                answer = _build_navigation_fallback(
                    matched_zone,
                    plants,
                    is_burmese=_contains_burmese(question),
                )
            else:
                answer = (
                    "တောင်းပန်ပါတယ်၊ ဤအချက်အလက်ကို ကန်တော်ကြီးဥယျာဉ် ဒေတာဘေ့စ်တွင် မတွေ့ရှိပါ။"
                    if _contains_burmese(question)
                    else "Sorry, that information is not available in the Kandawgyi Botanical Garden database."
                )
        else:
            answer = _clean_plain_text(answer)

        return ChatResponse(
            answer=answer,
            sources=sources,
            zone_id=str(matched_zone.get("zone_id")) if matched_zone else None,
            zone_name_en=str(matched_zone.get("name_en")) if matched_zone else None,
            zone_name_my=str(matched_zone.get("name_my")) if matched_zone else None,
        )


botanical_rag = BotanicalRagService()
