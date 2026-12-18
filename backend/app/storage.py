"""Photo files on the local filesystem, under UPLOAD_DIR/photos.

Uploads are re-encoded before they're stored: EXIF/XMP metadata (including GPS location) is
dropped, the EXIF rotation is applied to the pixels, and HEIC/HEIF photos are converted to JPEG
so every browser can show them. The colour profile is kept.
"""

import io
import uuid
from pathlib import Path

import pillow_heif
from fastapi import HTTPException, UploadFile
from PIL import Image, ImageOps, UnidentifiedImageError
from sqlalchemy.orm import Session

from app.config import UPLOAD_DIR
from app.models.photo import Photo

pillow_heif.register_heif_opener()

PHOTO_DIR: Path = UPLOAD_DIR / "photos"

MAX_PHOTO_BYTES = 15 * 1024 * 1024
# Decoded size limit, so a small file can't expand into a huge image in memory.
MAX_PHOTO_PIXELS = 100_000_000
JPEG_QUALITY = 90

SUPPORTED_TYPES_TEXT = "JPEG, PNG, GIF, WebP or HEIC"

# HEIF "ftyp" brands for still images (iPhone photos use heic).
_HEIF_BRANDS = {b"heic", b"heix", b"heim", b"heis", b"hevc", b"hevx", b"hevm", b"hevs", b"mif1", b"msf1"}

# Detected from the file's leading bytes; the client-supplied type and name are ignored.
_SIGNATURES: list[tuple[bytes, int, str]] = [
    # (magic bytes, offset, format)
    (b"\xff\xd8\xff", 0, "jpeg"),
    (b"\x89PNG\r\n\x1a\n", 0, "png"),
    (b"GIF87a", 0, "gif"),
    (b"GIF89a", 0, "gif"),
    (b"WEBP", 8, "webp"),
]


class ImageUpload:
    """A validated, cleaned image, in memory and not yet written to disk."""

    def __init__(self, data: bytes, content_type: str, ext: str):
        self.data = data
        self.content_type = content_type
        self.ext = ext


def detect_image_format(head: bytes) -> str | None:
    """Return "jpeg", "png", "gif", "webp" or "heif" for a supported image, else None."""
    if head[4:8] == b"ftyp" and head[8:12] in _HEIF_BRANDS:
        return "heif"
    for magic, offset, fmt in _SIGNATURES:
        if head[offset : offset + len(magic)] == magic:
            if fmt == "webp" and not head.startswith(b"RIFF"):
                continue
            return fmt
    return None


def _clean_image(data: bytes, fmt: str) -> ImageUpload:
    """Re-encode without metadata. Raises ValueError/OSError if the image can't be decoded."""
    if fmt == "gif":
        # GIFs carry no EXIF/GPS, and re-encoding animated GIFs can damage them.
        with Image.open(io.BytesIO(data)) as im:
            im.verify()
        return ImageUpload(data, "image/gif", ".gif")

    with Image.open(io.BytesIO(data)) as im:
        if im.width * im.height > MAX_PHOTO_PIXELS:
            raise HTTPException(status_code=413, detail="Image dimensions are too large")
        if getattr(im, "n_frames", 1) > 1 and fmt == "webp":
            raise ValueError("animated WebP is not supported")
        icc_profile = im.info.get("icc_profile")
        image = ImageOps.exif_transpose(im)
        image.load()

    image.info = {}  # drop EXIF, XMP, text chunks, etc.
    out = io.BytesIO()
    if fmt in ("jpeg", "heif"):
        if image.mode not in ("RGB", "L", "CMYK"):
            image = image.convert("RGB")
        image.save(out, "JPEG", quality=JPEG_QUALITY, icc_profile=icc_profile)
        return ImageUpload(out.getvalue(), "image/jpeg", ".jpg")
    if fmt == "png":
        image.save(out, "PNG", icc_profile=icc_profile)
        return ImageUpload(out.getvalue(), "image/png", ".png")
    image.save(out, "WEBP", quality=JPEG_QUALITY, icc_profile=icc_profile)
    return ImageUpload(out.getvalue(), "image/webp", ".webp")


def read_image_upload(upload: UploadFile) -> ImageUpload:
    """Read, validate and clean an uploaded image, raising 413/415 for bad files."""
    data = upload.file.read(MAX_PHOTO_BYTES + 1)
    name = upload.filename or "Photo"
    if len(data) > MAX_PHOTO_BYTES:
        raise HTTPException(status_code=413, detail=f"{name} is larger than {MAX_PHOTO_BYTES // (1024 * 1024)} MB")
    fmt = detect_image_format(data[:16])
    unsupported = HTTPException(status_code=415, detail=f"{name} is not a supported image (use {SUPPORTED_TYPES_TEXT})")
    if fmt is None:
        raise unsupported
    try:
        return _clean_image(data, fmt)
    except HTTPException as exc:
        raise HTTPException(status_code=exc.status_code, detail=f"{name}: {exc.detail}") from None
    except (UnidentifiedImageError, Image.DecompressionBombError, OSError, ValueError, SyntaxError):
        raise unsupported from None


PREVIEW_MAX_SIDE = 1600


def make_preview(upload: UploadFile) -> bytes:
    """A downscaled JPEG of the upload, for browsers that can't display the original (HEIC)."""
    image = Image.open(io.BytesIO(read_image_upload(upload).data))
    image.thumbnail((PREVIEW_MAX_SIDE, PREVIEW_MAX_SIDE))
    if image.mode not in ("RGB", "L"):
        image = image.convert("RGB")
    out = io.BytesIO()
    image.save(out, "JPEG", quality=85)
    return out.getvalue()


def photo_path(filename: str) -> Path:
    return PHOTO_DIR / filename


def add_photo(
    db: Session,
    image: ImageUpload,
    *,
    owner_id: uuid.UUID,
    cat_id: uuid.UUID,
    poop_id: uuid.UUID | None = None,
    vomit_id: uuid.UUID | None = None,
) -> Photo:
    """Write the file to disk and add its row to the session (the caller commits).
    If the commit fails, the caller must delete the file with delete_photo_file."""
    photo_id = uuid.uuid4()
    filename = f"{photo_id}{image.ext}"
    PHOTO_DIR.mkdir(parents=True, exist_ok=True)
    path = photo_path(filename)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_bytes(image.data)
    tmp.replace(path)

    photo = Photo(
        id=photo_id,
        owner_id=owner_id,
        cat_id=cat_id,
        poop_id=poop_id,
        vomit_id=vomit_id,
        filename=filename,
        content_type=image.content_type,
    )
    db.add(photo)
    return photo


def delete_photo_file(filename: str) -> None:
    photo_path(filename).unlink(missing_ok=True)
