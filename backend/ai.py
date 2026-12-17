from functools import cache
from io import BytesIO
import json
from pathlib import Path
import re
from threading import Lock
from typing import Literal

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.concurrency import run_in_threadpool
import numpy as np
import onnxruntime as ort
from PIL import Image, ImageOps, UnidentifiedImageError
from pydantic import BaseModel

from bill_ocr import BillDraft, OcrText, parse_bill, plain
from energy import vietnam_today
from models import LoginSession


MODEL = "mobilenetv2-12-imagenet"
MODEL_DIR = Path(__file__).with_name("ml_assets")
APPLIANCE_CONFIG = MODEL_DIR / "appliance-model.json"
APPLIANCE_MODEL = MODEL_DIR / "ecowatt-appliances.onnx"
APPLIANCE_CLASSES = ("fan", "fridge", "other", "tv", "washer")
MAX_IMAGE_BYTES = 5 * 1024 * 1024
MAX_IMAGE_PIXELS = 16_000_000
_inference_lock = Lock()
_image_categories = {
    "n03271574": "fan",
    "n04070727": "fridge",
    "n04404412": "tv",
    "n04554684": "washer",
}
_label_patterns = {
    "ac": r"dieu hoa|may lanh|air conditioner|air conditioning",
    "fridge": r"tu lanh|tu dong|refrigerator|freezer",
    "fan": r"quat dien|quat may|electric fan|ceiling fan",
    "tv": r"tivi|ti vi|television|smart tv",
    "heater": r"binh nong lanh|may nuoc nong|binh nuoc nong|water heater",
    "washer": r"may giat|washing machine|automatic washer",
    "cooker": r"noi com dien|rice cooker",
}


class ApplianceSuggestion(BaseModel):
    category: Literal["ac", "fridge", "fan", "tv", "heater", "washer", "cooker"] | None = None
    method: str
    score: float | None = None


def suggest_from_label(text: str) -> ApplianceSuggestion:
    normalized = " ".join(plain(text).split())
    matches = [key for key, pattern in _label_patterns.items() if re.search(rf"\b(?:{pattern})\b", normalized)]
    return ApplianceSuggestion(category=matches[0] if len(matches) == 1 else None, method="label_keywords_v1")


@cache
def runtime():
    try:
        session = load_model(MODEL_DIR / "mobilenetv2-12.onnx")
        labels = (MODEL_DIR / "imagenet-synset.txt").read_text(encoding="utf-8").splitlines()
    except (OSError, ort.capi.onnxruntime_pybind11_state.Fail, ort.capi.onnxruntime_pybind11_state.NoSuchFile) as error:
        raise HTTPException(503, "Mô hình nhận diện hiện chưa sẵn sàng.") from error
    if len(labels) != 1000:
        raise HTTPException(503, "Danh sách nhãn của mô hình chưa sẵn sàng.")
    return session, [label.split()[0] for label in labels]


def load_model(path):
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    return ort.InferenceSession(str(path), sess_options=options, providers=["CPUExecutionProvider"])


@cache
def appliance_runtime():
    if not APPLIANCE_CONFIG.is_file() and not APPLIANCE_MODEL.is_file():
        return None
    try:
        config = json.loads(APPLIANCE_CONFIG.read_text(encoding="utf-8"))
        if tuple(config["classes"]) != APPLIANCE_CLASSES:
            raise ValueError("Unexpected class order")
        session = load_model(APPLIANCE_MODEL)
        if session.get_outputs()[0].shape[-1] != len(APPLIANCE_CLASSES):
            raise ValueError("Unexpected output shape")
        if not (0 < config["threshold"] <= 1 and 0 <= config["margin"] < 1):
            raise ValueError("Invalid recognition thresholds")
        return session, config
    except (OSError, TypeError, KeyError, ValueError, ort.capi.onnxruntime_pybind11_state.Fail,
            ort.capi.onnxruntime_pybind11_state.NoSuchFile) as error:
        raise HTTPException(503, "Mô hình nhận diện hiện chưa sẵn sàng.") from error


def image_tensor(content: bytes) -> np.ndarray:
    try:
        with Image.open(BytesIO(content), formats=("JPEG", "PNG", "WEBP")) as opened:
            if opened.width * opened.height > MAX_IMAGE_PIXELS or getattr(opened, "is_animated", False):
                raise HTTPException(422, "Chọn ảnh tĩnh tối đa 16 megapixel.")
            image = ImageOps.exif_transpose(opened).convert("RGB")
            scale = 256 / min(image.size)
            # Cap extreme aspect ratios before resizing a pathological narrow image.
            if max(image.size) * scale > 4096:
                raise HTTPException(422, "Tỷ lệ ảnh quá dài. Hãy cắt gọn vùng thiết bị.")
            image = image.resize(tuple(round(value * scale) for value in image.size), Image.Resampling.BILINEAR)
            left = (image.width - 224) // 2
            top = (image.height - 224) // 2
            pixels = np.asarray(image.crop((left, top, left + 224, top + 224)), dtype=np.float32) / 255
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError, ValueError) as error:
        raise HTTPException(422, "Chọn ảnh JPEG, PNG hoặc WebP hợp lệ.") from error
    mean = np.array([0.485, 0.456, 0.406], dtype=np.float32)
    std = np.array([0.229, 0.224, 0.225], dtype=np.float32)
    return np.ascontiguousarray(((pixels - mean) / std).transpose(2, 0, 1)[None, ...])


def imagenet_suggestion(logits, labels) -> ApplianceSuggestion:
    probabilities = np.exp(logits - logits.max())
    probabilities /= probabilities.sum()
    second, best = np.argsort(probabilities)[-2:]
    category = _image_categories.get(labels[best])
    score = float(probabilities[best])
    if category is None or score < .30 or score - float(probabilities[second]) < .08:
        return ApplianceSuggestion(method=MODEL)
    return ApplianceSuggestion(category=category, method=MODEL, score=round(score, 4))


def recognize(content: bytes) -> ApplianceSuggestion:
    if not _inference_lock.acquire(blocking=False):
        raise HTTPException(503, "Máy chủ đang đọc ảnh khác. Hãy thử lại.")
    try:
        tensor = image_tensor(content)
        trained = appliance_runtime()
        if trained is not None:
            model, config = trained
            logits = model.run(None, {model.get_inputs()[0].name: tensor})[0][0]
            probabilities = np.exp(logits - logits.max())
            probabilities /= probabilities.sum()
            second, best = np.argsort(probabilities)[-2:]
            category = APPLIANCE_CLASSES[best]
            score = float(probabilities[best])
            method = config["method"]
            if category == "other" or score < config["threshold"] or score - probabilities[second] < config["margin"]:
                return ApplianceSuggestion(method=method)
            return ApplianceSuggestion(category=category, method=method, score=round(score, 4))
        model, labels = runtime()
        logits = model.run(None, {model.get_inputs()[0].name: tensor})[0][0]
        return imagenet_suggestion(logits, labels)
    finally:
        _inference_lock.release()


def ai_router(authenticated):
    router = APIRouter(prefix="/api/v1/ai", tags=["Đọc hóa đơn và nhận diện thiết bị"])

    @router.post("/parse-bill", response_model=BillDraft)
    def bill(data: OcrText, _: LoginSession = Depends(authenticated)):
        return parse_bill(data.text, vietnam_today())

    @router.post("/suggest-appliance-from-label", response_model=ApplianceSuggestion)
    def label(data: OcrText, _: LoginSession = Depends(authenticated)):
        return suggest_from_label(data.text)

    @router.post("/recognize-appliance", response_model=ApplianceSuggestion)
    async def appliance(request: Request, _: LoginSession = Depends(authenticated)):
        content = bytearray()
        async for chunk in request.stream():
            if len(content) + len(chunk) > MAX_IMAGE_BYTES:
                raise HTTPException(413, "Ảnh vượt quá 5 MB. Hãy chọn ảnh nhỏ hơn.")
            content.extend(chunk)
        return await run_in_threadpool(recognize, bytes(content))

    return router
