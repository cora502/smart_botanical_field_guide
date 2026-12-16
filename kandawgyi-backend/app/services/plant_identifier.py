"""Few-Shot Plant Recognition Service using ONNX Runtime, Mean-Centering & Cosine Similarity."""

import io
import json
import logging
from pathlib import Path

import numpy as np
import onnxruntime as ort
from PIL import Image, UnidentifiedImageError

from app.config import BASE_DIR

logger = logging.getLogger(__name__)

AI_ASSETS_DIR = BASE_DIR / "ai_assets"
ONNX_MODEL_PATH = AI_ASSETS_DIR / "plant_embedder.onnx"
EMBEDDINGS_PATH = AI_ASSETS_DIR / "plant_embeddings.json"

IMAGE_SIZE = (224, 224)
IMAGENET_MEAN = np.array([0.485, 0.456, 0.406], dtype=np.float32)
IMAGENET_STD = np.array([0.229, 0.224, 0.225], dtype=np.float32)
SIMILARITY_THRESHOLD = 0.60
MARGIN_THRESHOLD = 0.05


def preprocess_image(image: Image.Image) -> np.ndarray:
    """Resize to 224x224, apply ImageNet normalization, and format as NCHW float32."""
    rgb = image.convert("RGB")
    resized = rgb.resize(IMAGE_SIZE, Image.Resampling.BILINEAR)
    arr = np.asarray(resized, dtype=np.float32) / 255.0
    normalized = (arr - IMAGENET_MEAN) / IMAGENET_STD
    chw = np.transpose(normalized, (2, 0, 1))
    return np.expand_dims(chw, axis=0).astype(np.float32)


def l2_normalize(vector: np.ndarray) -> np.ndarray:
    """L2-normalize a 1D embedding vector."""
    norm = float(np.linalg.norm(vector))
    if norm <= 0.0:
        return vector
    return vector / norm


def create_onnx_session(model_path: Path = ONNX_MODEL_PATH) -> ort.InferenceSession:
    """Create a lightweight CPU ONNX Runtime session suitable for 512MB RAM."""
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = 1
    opts.inter_op_num_threads = 1
    opts.enable_mem_pattern = False
    return ort.InferenceSession(
        str(model_path),
        sess_options=opts,
        providers=["CPUExecutionProvider"],
    )


def extract_raw_embedding(session: ort.InferenceSession, image: Image.Image) -> np.ndarray:
    """Run ONNX inference and return the raw 576-D embedding."""
    input_name = session.get_inputs()[0].name
    tensor = preprocess_image(image)
    outputs = session.run(None, {input_name: tensor})
    return np.asarray(outputs[0], dtype=np.float32).reshape(-1)


class PlantIdentifier:
    """In-memory ONNX plant recognizer loaded once at application startup."""

    def __init__(self) -> None:
        self._session: ort.InferenceSession | None = None
        self._mean_vector: np.ndarray | None = None
        self._plant_ids: list[str] = []
        self._embeddings_matrix: np.ndarray | None = None

    @property
    def is_ready(self) -> bool:
        return (
            self._session is not None
            and self._mean_vector is not None
            and self._embeddings_matrix is not None
            and len(self._plant_ids) > 0
        )

    def load(
        self,
        model_path: Path = ONNX_MODEL_PATH,
        embeddings_path: Path = EMBEDDINGS_PATH,
    ) -> None:
        """Load the ONNX model, global mean_vector, and centered L2-normalized embeddings."""
        if not model_path.exists():
            raise FileNotFoundError(f"ONNX model not found: {model_path}")
        if not embeddings_path.exists():
            raise FileNotFoundError(f"Embeddings file not found: {embeddings_path}")

        self._session = create_onnx_session(model_path)

        payload = json.loads(embeddings_path.read_text(encoding="utf-8"))
        if "mean_vector" not in payload or "embeddings" not in payload:
            raise ValueError("plant_embeddings.json must contain 'mean_vector' and 'embeddings'.")

        self._mean_vector = np.asarray(payload["mean_vector"], dtype=np.float32).reshape(-1)
        raw_embeddings: dict[str, list[list[float]]] = payload["embeddings"]

        plant_ids: list[str] = []
        vectors: list[np.ndarray] = []

        for plant_id, entries in raw_embeddings.items():
            for entry in entries:
                vec = np.asarray(entry, dtype=np.float32).reshape(-1)
                plant_ids.append(plant_id)
                vectors.append(l2_normalize(vec))

        if not vectors:
            raise ValueError("No plant embeddings found in plant_embeddings.json")

        self._plant_ids = plant_ids
        self._embeddings_matrix = np.vstack(vectors).astype(np.float32)
        logger.info(
            "Loaded ONNX plant identifier: %d centered embeddings across %d plants.",
            len(self._plant_ids),
            len(raw_embeddings),
        )

    def identify_bytes(
        self,
        image_bytes: bytes,
        threshold: float = SIMILARITY_THRESHOLD,
        margin: float = MARGIN_THRESHOLD,
    ) -> tuple[str | None, float]:
        """Identify a plant from raw image bytes using mean-centering and margin check.

        Returns `(plant_id, confidence)` when `confidence >= threshold` and
        `(top1_score - top2_score) >= margin` (when 2+ classes exist),
        otherwise `(None, confidence)`.
        """
        if (
            not self.is_ready
            or self._session is None
            or self._mean_vector is None
            or self._embeddings_matrix is None
        ):
            raise RuntimeError("Plant identifier is not loaded.")

        try:
            with Image.open(io.BytesIO(image_bytes)) as img:
                raw_vec = extract_raw_embedding(self._session, img)
        except (UnidentifiedImageError, OSError, ValueError) as exc:
            raise ValueError("Invalid or unsupported image file.") from exc

        centered_vec = l2_normalize(raw_vec - self._mean_vector)
        return self._match_embedding(centered_vec, threshold=threshold, margin=margin)

    def _match_embedding(
        self,
        query_vec: np.ndarray,
        threshold: float = SIMILARITY_THRESHOLD,
        margin: float = MARGIN_THRESHOLD,
    ) -> tuple[str | None, float]:
        """Match a centered, L2-normalized query vector against per-plant best scores."""
        if self._embeddings_matrix is None or not self._plant_ids:
            raise RuntimeError("Plant identifier is not loaded.")

        similarities = self._embeddings_matrix @ query_vec

        class_best: dict[str, float] = {}
        for plant_id, score in zip(self._plant_ids, similarities):
            score_f = float(score)
            if plant_id not in class_best or score_f > class_best[plant_id]:
                class_best[plant_id] = score_f

        ranked = sorted(class_best.items(), key=lambda item: item[1], reverse=True)
        top1_plant_id, top1_score = ranked[0]

        if top1_score < threshold:
            return None, top1_score

        if len(ranked) >= 2:
            top2_score = ranked[1][1]
            if (top1_score - top2_score) < margin:
                return None, top1_score

        return top1_plant_id, top1_score


plant_identifier = PlantIdentifier()
