import uuid
from datetime import date

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.db.database import get_db
from app.models.cat import Cat
from app.models.photo import Photo
from app.routers.auth import get_current_user
from app.storage import add_photo, delete_photo_file, read_image_upload

router = APIRouter(prefix="/cats")


class CatCreate(BaseModel):
    name: str
    breed: str | None = None
    age: int | None = None
    birthday: date | None = None


class CatUpdate(BaseModel):
    name: str | None = None
    breed: str | None = None
    age: int | None = None
    birthday: date | None = None


class PhotoCrop(BaseModel):
    """Square area of the photo shown in the avatar, as percentages of its width/height."""

    x: float
    y: float
    width: float
    height: float


class CatRead(CatCreate):
    id: uuid.UUID
    photo_id: uuid.UUID | None = None
    photo_crop: PhotoCrop | None = None

    model_config = {"from_attributes": True}


@router.post("/", response_model=CatRead, status_code=201)
def add_cat(
    body: CatCreate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    cat = Cat(owner_id=current_user, **body.model_dump())
    db.add(cat)
    db.commit()
    db.refresh(cat)
    return cat


@router.get("/", response_model=list[CatRead])
def list_cats(
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return db.query(Cat).filter(Cat.owner_id == current_user).all()


@router.patch("/{cat_id}", response_model=CatRead)
def update_cat(
    cat_id: uuid.UUID,
    body: CatUpdate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    cat = db.query(Cat).filter(Cat.id == cat_id, Cat.owner_id == current_user).first()
    if cat is None:
        raise HTTPException(status_code=404, detail="Cat not found")
    for field, value in body.model_dump(exclude_unset=True).items():
        setattr(cat, field, value)
    db.commit()
    db.refresh(cat)
    return cat


@router.delete("/{cat_id}", status_code=204)
def delete_cat(
    cat_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    cat = db.query(Cat).filter(Cat.id == cat_id, Cat.owner_id == current_user).first()
    if cat is None:
        raise HTTPException(status_code=404, detail="Cat not found")
    # Photo rows go with the cat via ON DELETE CASCADE; their files have to be removed here.
    photo_files = [name for (name,) in db.query(Photo.filename).filter(Photo.cat_id == cat.id)]
    db.delete(cat)
    db.commit()
    for name in photo_files:
        delete_photo_file(name)


def _validate_crop(*values: float | None) -> tuple[float, float, float, float] | None:
    """All four crop values or none; each a percentage, and the area must lie inside the image."""
    if all(v is None for v in values):
        return None
    if any(v is None for v in values):
        raise HTTPException(status_code=422, detail="Give all of crop_x, crop_y, crop_width and crop_height, or none")
    x, y, width, height = values  # type: ignore[misc]
    tolerance = 0.01  # the browser's rounding
    if not (0 <= x <= 100 and 0 <= y <= 100 and 0 < width <= 100 and 0 < height <= 100) or (
        x + width > 100 + tolerance or y + height > 100 + tolerance
    ):
        raise HTTPException(status_code=422, detail="Crop must be percentages that lie inside the photo")
    return x, y, width, height


def _get_owned_cat(cat_id: uuid.UUID, current_user: uuid.UUID, db: Session) -> Cat:
    cat = db.query(Cat).filter(Cat.id == cat_id, Cat.owner_id == current_user).first()
    if cat is None:
        raise HTTPException(status_code=404, detail="Cat not found")
    return cat


@router.put("/{cat_id}/photo", response_model=CatRead)
def set_cat_photo(
    cat_id: uuid.UUID,
    file: UploadFile = File(...),
    crop_x: float | None = Form(None),
    crop_y: float | None = Form(None),
    crop_width: float | None = Form(None),
    crop_height: float | None = Form(None),
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Set or replace the cat's profile photo, optionally with the area to show in the avatar."""
    crop = _validate_crop(crop_x, crop_y, crop_width, crop_height)
    cat = _get_owned_cat(cat_id, current_user, db)
    image = read_image_upload(file)

    old = cat.profile_photo
    old_filename = old.filename if old else None
    if old is not None:
        db.delete(old)
        db.flush()  # the old row must be gone before the insert (one profile photo per cat)
    photo = add_photo(db, image, owner_id=current_user, cat_id=cat.id)
    if crop is not None:
        photo.crop_x, photo.crop_y, photo.crop_width, photo.crop_height = crop
    try:
        db.commit()
    except Exception:
        delete_photo_file(photo.filename)
        raise
    if old_filename:
        delete_photo_file(old_filename)
    db.refresh(cat)
    return cat


@router.delete("/{cat_id}/photo", status_code=204)
def delete_cat_photo(
    cat_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    cat = _get_owned_cat(cat_id, current_user, db)
    photo = cat.profile_photo
    if photo is None:
        return
    filename = photo.filename
    db.delete(photo)
    db.commit()
    delete_photo_file(filename)
