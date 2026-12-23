"""Safe image upload validation helpers (no OpenCV required for Day 1)."""

from pathlib import Path

from fastapi import HTTPException, UploadFile, status

from app.schemas.navigation import FrameInfo

ALLOWED_CONTENT_TYPES = {
    "image/jpeg",
    "image/jpg",
    "image/png",
    "image/webp",
}

ALLOWED_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp"}

_PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
_JPEG_SIGNATURE = b"\xff\xd8\xff"


def _detect_image_format(data: bytes) -> str | None:
    """Identify image format from magic bytes rather than trusting MIME/extension."""
    if data.startswith(_JPEG_SIGNATURE):
        return "jpeg"
    if data.startswith(_PNG_SIGNATURE):
        return "png"
    if len(data) >= 12 and data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "webp"
    return None


async def read_and_validate_image(
    upload: UploadFile,
    max_size_bytes: int,
) -> tuple[bytes, FrameInfo]:
    """Read an uploaded camera frame and verify type, magic bytes, and size."""
    raw_name = (upload.filename or "frame.jpg").replace("\\", "/")
    safe_filename = Path(raw_name).name or "frame.jpg"
    content_type = (upload.content_type or "").lower()
    extension = Path(safe_filename).suffix.lower()

    type_ok = content_type in ALLOWED_CONTENT_TYPES
    ext_ok = extension in ALLOWED_EXTENSIONS
    if not (type_ok or (content_type in {"", "application/octet-stream"} and ext_ok)):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                f"Unsupported image type '{content_type or 'unknown'}' "
                f"for file '{safe_filename}'. Use JPEG, PNG, or WebP."
            ),
        )

    data = await upload.read(max_size_bytes + 1)
    if not data:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded image file is empty.",
        )

    if len(data) > max_size_bytes:
        max_mb = max_size_bytes / (1024 * 1024)
        raise HTTPException(
            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
            detail=f"Image exceeds maximum allowed size of {max_mb:g} MB.",
        )

    detected_format = _detect_image_format(data)
    if detected_format is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                f"File '{safe_filename}' does not contain valid JPEG, PNG, "
                "or WebP image data."
            ),
        )

    resolved_content_type = (
        f"image/{detected_format}"
        if content_type in {"", "application/octet-stream"}
        else content_type
    )
    frame_info = FrameInfo(
        filename=safe_filename,
        content_type=resolved_content_type,
        size_bytes=len(data),
    )
    return data, frame_info
