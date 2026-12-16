"""Build mean-centered, L2-normalized 576-D plant embeddings from plant_photos/."""

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

BASE_DIR = Path(__file__).resolve().parent
if str(BASE_DIR) not in sys.path:
    sys.path.insert(0, str(BASE_DIR))

from app.services.plant_identifier import (  # noqa: E402
    EMBEDDINGS_PATH,
    ONNX_MODEL_PATH,
    create_onnx_session,
    extract_raw_embedding,
    l2_normalize,
)

PLANT_PHOTOS_DIR = BASE_DIR / "plant_photos"
IMAGE_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp", ".avif", ".bmp"}


def build_embeddings(
    photos_dir: Path = PLANT_PHOTOS_DIR,
    model_path: Path = ONNX_MODEL_PATH,
    output_path: Path = EMBEDDINGS_PATH,
) -> dict:
    """Read all plant folders, mean-center raw embeddings, L2-normalize, and save JSON."""
    if not photos_dir.exists():
        raise FileNotFoundError(f"plant_photos directory not found: {photos_dir}")
    if not model_path.exists():
        raise FileNotFoundError(f"ONNX model not found: {model_path}")

    session = create_onnx_session(model_path)
    raw_by_plant: dict[str, list[np.ndarray]] = {}
    all_raw: list[np.ndarray] = []

    for plant_dir in sorted(p for p in photos_dir.iterdir() if p.is_dir()):
        plant_id = plant_dir.name
        vectors: list[np.ndarray] = []

        for image_path in sorted(plant_dir.iterdir()):
            if not image_path.is_file() or image_path.suffix.lower() not in IMAGE_EXTENSIONS:
                continue
            with Image.open(image_path) as img:
                raw_vec = extract_raw_embedding(session, img)
            vectors.append(raw_vec)
            all_raw.append(raw_vec)
            print(f"Extracted raw {len(raw_vec)}-D embedding for {plant_id}/{image_path.name}")

        if vectors:
            raw_by_plant[plant_id] = vectors

    if not all_raw:
        raise ValueError(f"No valid images found in {photos_dir}")

    mean_vector = np.mean(np.vstack(all_raw), axis=0).astype(np.float32)

    centered_embeddings: dict[str, list[list[float]]] = {}
    for plant_id, vectors in raw_by_plant.items():
        centered_embeddings[plant_id] = [
            l2_normalize(vec - mean_vector).tolist() for vec in vectors
        ]

    payload = {
        "mean_vector": mean_vector.tolist(),
        "embeddings": centered_embeddings,
    }

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(
        json.dumps(payload, indent=2) + "\n",
        encoding="utf-8",
    )
    print(
        f"Saved mean_vector and centered embeddings for {len(centered_embeddings)} plants "
        f"({len(all_raw)} images) to {output_path}"
    )
    return payload


if __name__ == "__main__":
    build_embeddings()
