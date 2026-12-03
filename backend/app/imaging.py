"""Safe image intake: magic-byte check, bounded decode, re-encode (strips EXIF/metadata), atomic storage."""
import os

os.environ.setdefault("OPENCV_IO_MAX_IMAGE_PIXELS", str(50_000_000))  # refuse decompression bombs

import secrets  # noqa: E402
from pathlib import Path  # noqa: E402

import cv2  # noqa: E402
import numpy as np  # noqa: E402

from .config import get_settings  # noqa: E402
from .errors import ApiError  # noqa: E402

MIN_SIDE = 64
DETECT_MAX_SIDE = 1280
MAX_PIXELS = 50_000_000


def sniff(data: bytes) -> str | None:
    if data[:3] == b"\xff\xd8\xff":
        return "jpeg"
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return "png"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "webp"
    return None


def decode_image(data: bytes) -> np.ndarray:
    """Decode an uploaded image to BGR. Raises ApiError for anything that is not a sane JPEG/PNG/WebP."""
    if not data:
        raise ApiError(422, "INVALID_IMAGE")
    if sniff(data) is None:
        raise ApiError(415, "UNSUPPORTED_MEDIA_TYPE")
    buf = np.frombuffer(data, dtype=np.uint8)
    try:
        img = cv2.imdecode(buf, cv2.IMREAD_COLOR)  # applies EXIF orientation, drops alpha & metadata
    except cv2.error:
        img = None
    if img is None or img.ndim != 3 or img.shape[2] != 3:
        raise ApiError(422, "INVALID_IMAGE")
    h, w = img.shape[:2]
    if min(h, w) < MIN_SIDE or h * w > MAX_PIXELS:
        raise ApiError(422, "INVALID_IMAGE")
    return img


def limit_side(img: np.ndarray, max_side: int) -> np.ndarray:
    h, w = img.shape[:2]
    scale = max_side / max(h, w)
    if scale >= 1:
        return img
    return cv2.resize(img, (round(w * scale), round(h * scale)), interpolation=cv2.INTER_AREA)


def face_thumbnail(img: np.ndarray, bbox, size: int = 256) -> np.ndarray:
    h, w = img.shape[:2]
    x1, y1, x2, y2 = bbox
    cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
    half = max(x2 - x1, y2 - y1) * 0.9
    l, t = int(max(cx - half, 0)), int(max(cy - half, 0))
    r, b = int(min(cx + half, w)), int(min(cy + half, h))
    crop = img[t:b, l:r]
    if crop.size == 0:
        crop = img
    side = min(crop.shape[:2])
    crop = crop[:side, :side] if crop.shape[0] != crop.shape[1] else crop
    return cv2.resize(crop, (size, size), interpolation=cv2.INTER_AREA)


def _encode_jpeg(img: np.ndarray, quality: int = 90) -> bytes:
    ok, enc = cv2.imencode(".jpg", img, [cv2.IMWRITE_JPEG_QUALITY, quality])
    if not ok:
        raise ApiError(422, "INVALID_IMAGE")
    return enc.tobytes()


def media_dir() -> Path:
    p = Path(get_settings().media_root)
    p.mkdir(parents=True, exist_ok=True)
    return p


def _atomic_write(path: Path, data: bytes) -> None:
    tmp = path.with_suffix(".tmp-" + secrets.token_hex(4))
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "wb") as f:
        f.write(data)
    os.replace(tmp, path)


def store_photo(img: np.ndarray, bbox) -> str:
    """Store a re-encoded copy and a face thumbnail under random names. Returns the base file name."""
    name = secrets.token_hex(16)
    d = media_dir()
    _atomic_write(d / f"{name}.jpg", _encode_jpeg(limit_side(img, get_settings().stored_image_max_side)))
    _atomic_write(d / f"{name}_t.jpg", _encode_jpeg(face_thumbnail(img, bbox), 85))
    return name


def photo_path(file_name: str, thumb: bool = False) -> Path:
    if not file_name.isalnum():  # names are generated hex; defensive against path tricks
        raise ApiError(404, "NOT_FOUND")
    return media_dir() / (f"{file_name}_t.jpg" if thumb else f"{file_name}.jpg")


def delete_photo_files(file_name: str) -> None:
    for thumb in (False, True):
        try:
            photo_path(file_name, thumb).unlink(missing_ok=True)
        except (OSError, ApiError):
            pass
