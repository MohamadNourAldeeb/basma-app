from fastapi import UploadFile

from .config import get_settings
from .errors import ApiError

ALLOWED_CT = {"image/jpeg", "image/jpg", "image/png", "image/webp", "application/octet-stream", ""}


async def read_upload(file: UploadFile) -> bytes:
    """Read an uploaded file with a hard size cap. The declared content type is only a hint; bytes are sniffed later."""
    ct = (file.content_type or "").split(";")[0].strip().lower()
    if ct not in ALLOWED_CT:
        raise ApiError(415, "UNSUPPORTED_MEDIA_TYPE")
    limit = get_settings().max_upload_bytes
    data = await file.read(limit + 1)
    await file.close()
    if len(data) > limit:
        raise ApiError(413, "PAYLOAD_TOO_LARGE")
    return data
