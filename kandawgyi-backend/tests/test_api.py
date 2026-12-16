"""Backend unit & integration tests (standard library unittest)."""

import io
import json
import unittest
from datetime import datetime, timedelta, timezone
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import AsyncMock, MagicMock, patch

from fastapi import HTTPException, UploadFile
from pydantic import ValidationError

from app.config import BASE_DIR, settings
from app.controllers import plant_controller
from app.main import admin_portal, app, qr_codes_gallery, root
from app.routes.plant_routes import require_api_key
from app.schemas.plant_schema import PlantCreate, SyncRequest, ZoneCreate
from scripts.generate_qr_codes import QR_DIR, QR_HTML_PATH, encode_qr


class SeedIntegrityTests(unittest.TestCase):
    """Verify bundled seed zones, 16 species, and .glb size limits (NFR-01)."""

    def test_seed_counts_and_zone_references(self) -> None:
        self.assertEqual(len(plant_controller.SEED_ZONES), 5)
        self.assertGreaterEqual(len(plant_controller.SEED_PLANTS), 15)
        self.assertLessEqual(len(plant_controller.SEED_PLANTS), 20)

        zone_ids = {z["zone_id"] for z in plant_controller.SEED_ZONES}
        plant_ids = set()
        for plant in plant_controller.SEED_PLANTS:
            self.assertIn(plant["zone_id"], zone_ids)
            self.assertNotIn(plant["plant_id"], plant_ids)
            plant_ids.add(plant["plant_id"])
            self.assertTrue(plant["model_url"].startswith("/static/models/"))

            model_path = BASE_DIR / plant["model_url"].lstrip("/")
            self.assertTrue(model_path.exists(), f"Missing model: {model_path}")
            self.assertGreater(model_path.stat().st_size, 0)

    def test_frontend_seed_json_matches_backend(self) -> None:
        frontend_seed = (
            BASE_DIR.parent / "kandawgyi" / "assets" / "data" / "seed_data.json"
        )
        self.assertTrue(frontend_seed.exists())
        payload = json.loads(frontend_seed.read_text(encoding="utf-8"))
        self.assertEqual(len(payload["zones"]), len(plant_controller.SEED_ZONES))
        self.assertEqual(len(payload["plants"]), len(plant_controller.SEED_PLANTS))


class SchemaValidationTests(unittest.TestCase):
    """Verify Pydantic input validation and timezone normalization (NFR-06)."""

    def test_invalid_plant_id_rejected(self) -> None:
        with self.assertRaises(ValidationError):
            PlantCreate(
                plant_id="bad id with spaces!",
                name_my="အပင်",
                name_en="Plant",
                scientific_name="Plantus",
                family="Plantaceae",
                zone_id="orchid",
            )

    def test_invalid_zone_hex_rejected(self) -> None:
        with self.assertRaises(ValidationError):
            ZoneCreate(
                zone_id="z1",
                name_my="ဇုန်",
                name_en="Zone",
                color_hex="green",
            )

    def test_sync_request_normalizes_naive_timestamp_to_utc(self) -> None:
        req = SyncRequest(last_sync=datetime(2026, 1, 1, 12, 0, 0))
        self.assertIsNotNone(req.last_sync)
        self.assertEqual(req.last_sync.tzinfo, timezone.utc)


class AuthAndRoutesTests(unittest.IsolatedAsyncioTestCase):
    """Verify API key guard, routes, and controller error handling."""

    async def test_require_api_key_accepts_x_api_key_and_bearer(self) -> None:
        with patch.object(settings, "api_key", "secret-123"):
            await require_api_key(x_api_key="secret-123", authorization=None)
            await require_api_key(x_api_key=None, authorization="Bearer secret-123")

            with self.assertRaises(HTTPException) as ctx:
                await require_api_key(x_api_key="wrong", authorization=None)
            self.assertEqual(ctx.exception.status_code, 401)

    async def test_root_and_admin_portal_exist(self) -> None:
        info = await root()
        self.assertEqual(info["admin"], "/admin")
        self.assertEqual(info["qr_codes"], "/qr-codes")
        self.assertEqual(info["docs"], "/docs")
        resp = await admin_portal()
        self.assertTrue(Path(resp.path).exists())
        qr_resp = await qr_codes_gallery()
        self.assertTrue(Path(qr_resp.path).exists())
        self.assertTrue(QR_HTML_PATH.exists())
        self.assertEqual(len(list(QR_DIR.glob("*.svg"))), 17)
        mat = encode_qr("orchid_01")
        self.assertEqual(len(mat), 21)
        # Top-left finder pattern center (3,3) and dark module (13,8)
        self.assertEqual(mat[3][3], 1)
        self.assertEqual(mat[13][8], 1)

    async def test_get_plant_by_qr_empty_and_not_found(self) -> None:
        with self.assertRaises(HTTPException) as empty_ctx:
            await plant_controller.get_plant_by_qr("   ")
        self.assertEqual(empty_ctx.exception.status_code, 400)

        with patch.object(
            plant_controller.Plant, "find_one", new=AsyncMock(return_value=None)
        ):
            with self.assertRaises(HTTPException) as not_found_ctx:
                await plant_controller.get_plant_by_qr("invalid_99")
            self.assertEqual(not_found_ctx.exception.status_code, 404)
            self.assertEqual(not_found_ctx.exception.detail, "Invalid Plant QR Code")

    async def test_sync_data_delta_separates_deleted_and_active(self) -> None:
        now = datetime.now(timezone.utc)
        active_doc = SimpleNamespace(
            id="p1",
            plant_id="orchid_01",
            qr_code="orchid_01",
            name_my="ရွှေသစ်ခွ",
            name_en="Golden Dendrobium",
            scientific_name="Dendrobium chrysotoxum",
            family="Orchidaceae",
            family_my="သစ်ခွမျိုးရင်း",
            zone_id="orchid",
            zone_name_my="သစ်ခွဥယျာဉ်",
            zone_name_en="Orchid Garden",
            description_my="",
            description_en="",
            medicinal_uses_my="",
            medicinal_uses_en="",
            ecological_uses_my="",
            ecological_uses_en="",
            image_url=None,
            model_url="/static/models/orchid.glb",
            model_size_mb=0.08,
            hotspots=[],
            created_at=now,
            updated_at=now,
            is_deleted=False,
        )
        deleted_doc = SimpleNamespace(
            plant_id="orchid_99",
            is_deleted=True,
        )
        zone_doc = SimpleNamespace(
            model_dump=lambda: {
                "id": "z1",
                "zone_id": "orchid",
                "name_my": "သစ်ခွဥယျာဉ်",
                "name_en": "Orchid Garden",
                "description_my": "",
                "description_en": "",
                "icon": "local_florist",
                "color_hex": "#8E44AD",
                "order": 1,
                "map_x": 0.24,
                "map_y": 0.28,
                "latitude": None,
                "longitude": None,
                "created_at": now,
                "updated_at": now,
            },
            zone_id="orchid",
        )

        plant_query = MagicMock()
        plant_query.sort.return_value.to_list = AsyncMock(
            return_value=[active_doc, deleted_doc]
        )
        zone_query = MagicMock()
        zone_query.sort.return_value.to_list = AsyncMock(return_value=[zone_doc])

        class _SortField:
            def __init__(self, name: str) -> None:
                self.name = name

            def __pos__(self) -> str:
                return f"+{self.name}"

        with (
            patch.object(
                plant_controller.Plant,
                "updated_at",
                new=_SortField("updated_at"),
                create=True,
            ),
            patch.object(
                plant_controller.Zone,
                "order",
                new=_SortField("order"),
                create=True,
            ),
            patch.object(
                plant_controller.Plant, "find", return_value=plant_query
            ),
            patch.object(
                plant_controller.Zone, "find", return_value=zone_query
            ),
            patch.object(
                plant_controller,
                "_zone_plant_counts",
                new=AsyncMock(return_value={"orchid": 4}),
            ),
        ):
            res = await plant_controller.sync_data(
                SyncRequest(last_sync=now - timedelta(hours=1))
            )

        self.assertFalse(res.full_sync)
        self.assertEqual(len(res.plants), 1)
        self.assertEqual(res.plants[0].plant_id, "orchid_01")
        self.assertEqual(res.deleted_plant_ids, ["orchid_99"])
        self.assertEqual(len(res.zones), 1)
        self.assertEqual(res.zones[0].plant_count, 4)
        self.assertEqual(res.total_changes, 3)

    async def test_upload_model_rejects_non_glb_and_oversized(self) -> None:
        fake_plant = MagicMock()
        fake_plant.plant_id = "orchid_01"
        fake_plant.model_url = "/static/models/orchid.glb"

        with patch.object(
            plant_controller,
            "_get_plant_or_404",
            new=AsyncMock(return_value=fake_plant),
        ):
            bad_ext = UploadFile(filename="plant.obj", file=io.BytesIO(b"123"))
            with self.assertRaises(HTTPException) as ext_ctx:
                await plant_controller.upload_plant_model("orchid_01", bad_ext)
            self.assertEqual(ext_ctx.exception.status_code, 400)

            oversized_bytes = b"0" * (settings.max_model_size_mb * 1024 * 1024 + 1)
            big_file = UploadFile(
                filename="huge.glb", file=io.BytesIO(oversized_bytes)
            )
            with self.assertRaises(HTTPException) as size_ctx:
                await plant_controller.upload_plant_model("orchid_01", big_file)
            self.assertEqual(size_ctx.exception.status_code, 413)


class PlantIdentifyTests(unittest.IsolatedAsyncioTestCase):
    """Verify ONNX few-shot plant identification and /api/v1/identify controller."""

    async def test_identify_real_photo_and_threshold_fallback(self) -> None:
        from app.services.plant_identifier import plant_identifier

        if not plant_identifier.is_ready:
            plant_identifier.load()

        sample_photo = BASE_DIR / "plant_photos" / "orchid_03" / "orchid1.webp"
        photo_bytes = sample_photo.read_bytes()

        fake_plant = SimpleNamespace(
            id="65f000000000000000000001",
            plant_id="orchid_03",
            qr_code="orchid_03",
            name_my="ကတ္တလီယာသစ်ခွ",
            name_en="Cattleya Orchid",
            scientific_name="Cattleya labiata",
            family="Orchidaceae",
            family_my="သစ်ခွမျိုးရင်း",
            zone_id="orchid",
            zone_name_my="သစ်ခွဥယျာဉ်",
            zone_name_en="Orchid Garden",
            description_my="",
            description_en="",
            medicinal_uses_my="",
            medicinal_uses_en="",
            ecological_uses_my="",
            ecological_uses_en="",
            image_url=None,
            model_url="/static/models/orchid_03-1796878935.glb",
            model_size_mb=2.22,
            hotspots=[],
            created_at=datetime.now(timezone.utc),
            updated_at=datetime.now(timezone.utc),
            is_deleted=False,
        )

        upload = UploadFile(filename="orchid1.webp", file=io.BytesIO(photo_bytes))
        with patch.object(
            plant_controller,
            "get_plant",
            new=AsyncMock(return_value=fake_plant),
        ) as mock_get:
            res = await plant_controller.identify_plant_from_image(upload)

        self.assertTrue(res.recognized)
        self.assertGreaterEqual(res.confidence, 0.95)
        self.assertIsNotNone(res.plant)
        self.assertEqual(res.plant.plant_id, "orchid_03")
        self.assertEqual(res.plant.model_url, "/static/models/orchid_03-1796878935.glb")
        mock_get.assert_awaited_once_with("orchid_03")

        # Below threshold (0.45) returns Plant not recognized
        upload_low = UploadFile(filename="unknown.webp", file=io.BytesIO(photo_bytes))
        with patch.object(
            plant_identifier,
            "identify_bytes",
            return_value=(None, 0.40),
        ):
            low_res = await plant_controller.identify_plant_from_image(upload_low)

        self.assertFalse(low_res.recognized)
        self.assertEqual(low_res.message, "Plant not recognized")
        self.assertIsNone(low_res.plant)
        self.assertAlmostEqual(low_res.confidence, 0.40, places=4)

        # Margin check: top-1 >= 0.45 but (top1 - top2) < 0.05 returns (None, top1)
        import numpy as np
        from app.services.plant_identifier import PlantIdentifier, l2_normalize

        temp_identifier = PlantIdentifier()
        temp_identifier._plant_ids = ["orchid_03", "rose_02"]
        v1 = np.zeros(4, dtype=np.float32)
        v1[0] = 1.0
        v2 = l2_normalize(np.array([0.99, 0.14, 0.0, 0.0], dtype=np.float32))
        temp_identifier._embeddings_matrix = np.vstack([v1, v2])
        query = l2_normalize(np.array([0.60, 0.05, 0.798, 0.0], dtype=np.float32))
        # top1 ~= 0.60, top2 ~= 0.60*0.99 + 0.05*0.14 = 0.601 -> margin < 0.05
        matched_id, matched_score = temp_identifier._match_embedding(
            query, threshold=0.45, margin=0.05
        )
        self.assertIsNone(matched_id)
        self.assertGreaterEqual(matched_score, 0.45)

        # Empty file rejected with 400
        empty_upload = UploadFile(filename="empty.jpg", file=io.BytesIO(b""))
        with self.assertRaises(HTTPException) as empty_ctx:
            await plant_controller.identify_plant_from_image(empty_upload)
        self.assertEqual(empty_ctx.exception.status_code, 400)


class BotanicalRagTests(unittest.IsolatedAsyncioTestCase):
    """Verify catalog query detection, full-catalog system context, and uncapped catalog retrieval."""

    def test_catalog_query_keywords_burmese_and_english(self) -> None:
        from app.services.botanical_rag import _is_catalog_query

        positive_queries = [
            "ဘာပင်တွေရှိလဲ",
            "ဘာအပင်တွေရှိလဲ",
            "ဘယ်အပင်တွေရှိလဲ",
            "အပင်တွေပြပါ",
            "အားလုံးပြပါ",
            "ဘယ်နှစ်ပင်ရှိလဲ",
            "စာရင်းပြပါ",
            "what plants are here",
            "list",
            "all plants",
            "how many",
        ]
        for query in positive_queries:
            with self.subTest(query=query):
                self.assertTrue(_is_catalog_query(query))

        self.assertFalse(_is_catalog_query("specialist orchid care"))

    async def test_answer_question_catalog_uncapped_and_system_context_always_present(self) -> None:
        import numpy as np
        from app.services.botanical_rag import BotanicalRagService, TOP_K

        service = BotanicalRagService()
        zones = [
            {
                "zone_id": "orchid",
                "name_en": "Orchid Garden",
                "name_my": "သစ်ခွဥယျာဉ်",
                "description_en": "Orchid zone",
            }
        ]
        plants = [
            {
                "plant_id": f"plant_{i}",
                "name_en": f"Plant {i}",
                "name_my": f"အပင် {i}",
                "scientific_name": f"Species {i}",
                "zone_id": "orchid",
            }
            for i in range(5)
        ]

        captured_calls: list[dict] = []

        def fake_generate_content(*, model, contents, config):
            captured_calls.append({"model": model, "contents": contents, "config": config})
            return SimpleNamespace(text="• Plant 0\n• Plant 1\n• Plant 2\n• Plant 3\n• Plant 4")

        fake_client = SimpleNamespace(
            models=SimpleNamespace(generate_content=fake_generate_content)
        )

        with (
            patch.object(service, "_get_client", return_value=fake_client),
            patch.object(service, "_load_garden_data", new=AsyncMock(return_value=(zones, plants))),
            patch.object(
                service,
                "_ensure_embeddings",
                return_value=np.eye(5, dtype=np.float32),
            ),
            patch.object(
                service,
                "_embed_text",
                return_value=[1.0, 0.0, 0.0, 0.0, 0.0],
            ),
        ):
            catalog_res = await service.answer_question("ဘာပင်တွေရှိလဲ")
            specific_res = await service.answer_question("Tell me about Plant 0")

        self.assertEqual(len(catalog_res.sources), 5)
        self.assertIn("ALL 5 PLANTS FROM DATABASE:", captured_calls[0]["contents"])
        self.assertIn("COMPLETE GARDEN PLANT CATALOG:", captured_calls[0]["config"].system_instruction)
        self.assertIn("TOTAL PLANTS IN DATABASE: 5", captured_calls[0]["config"].system_instruction)
        self.assertIn("အပင် 4 / Plant 4 (Species 4)", captured_calls[0]["config"].system_instruction)

        self.assertEqual(len(specific_res.sources), TOP_K)
        self.assertIn("TOP 3 RETRIEVED PLANTS FROM DATABASE:", captured_calls[1]["contents"])
        self.assertIn("COMPLETE GARDEN PLANT CATALOG:", captured_calls[1]["config"].system_instruction)
        self.assertIn("အပင် 4 / Plant 4 (Species 4)", captured_calls[1]["config"].system_instruction)


if __name__ == "__main__":
    unittest.main()
