import uuid
from datetime import datetime

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.access import get_member_cat, member_cat_ids
from app.db.database import get_db
from app.models.photo import Photo
from app.models.poop import Poop
from app.notes import Notes
from app.routers.auth import get_current_user
from app.storage import add_photo, delete_photo_file, read_image_upload

MAX_POOP_PHOTOS = 5

router = APIRouter(prefix="/poops")


class PoopCreate(BaseModel):
    cat_id: uuid.UUID
    timestamp: datetime
    hardness: int
    notes: Notes = None


class PoopUpdate(BaseModel):
    timestamp: datetime | None = None
    hardness: int | None = None
    notes: Notes = None


class PoopRead(PoopCreate):
    id: uuid.UUID
    photo_ids: list[uuid.UUID] = []

    model_config = {"from_attributes": True}


@router.post("/", response_model=PoopRead, status_code=201)
def add_poop(
    body: PoopCreate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    get_member_cat(body.cat_id, current_user, db)
    # owner_id records who logged it; every manager of the cat can see and change it.
    poop = Poop(owner_id=current_user, **body.model_dump())
    db.add(poop)
    db.commit()
    db.refresh(poop)
    return poop


@router.get("/", response_model=list[PoopRead])
def list_poops(
    cat_id: uuid.UUID | None = None,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    query = db.query(Poop).filter(Poop.cat_id.in_(member_cat_ids(current_user)))
    if cat_id is not None:
        query = query.filter(Poop.cat_id == cat_id)
    return query.order_by(Poop.timestamp.desc()).all()


@router.patch("/{poop_id}", response_model=PoopRead)
def update_poop(
    poop_id: uuid.UUID,
    body: PoopUpdate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    poop = _get_owned_poop(poop_id, current_user, db)
    for field, value in body.model_dump(exclude_unset=True).items():
        setattr(poop, field, value)
    db.commit()
    db.refresh(poop)
    return poop


@router.delete("/{poop_id}", status_code=204)
def delete_poop(
    poop_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    poop = _get_owned_poop(poop_id, current_user, db)
    # Photo rows go with the poop via ON DELETE CASCADE; their files have to be removed here.
    photo_files = [photo.filename for photo in poop.photos]
    db.delete(poop)
    db.commit()
    for name in photo_files:
        delete_photo_file(name)


def _get_owned_poop(poop_id: uuid.UUID, current_user: uuid.UUID, db: Session) -> Poop:
    """The poop log, if the user manages its cat."""
    poop = db.query(Poop).filter(Poop.id == poop_id, Poop.cat_id.in_(member_cat_ids(current_user))).first()
    if poop is None:
        raise HTTPException(status_code=404, detail="Poop not found")
    return poop


@router.post("/{poop_id}/photos", response_model=PoopRead, status_code=201)
def add_poop_photos(
    poop_id: uuid.UUID,
    files: list[UploadFile] = File(...),
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Attach one or more reference photos; a poop log holds at most MAX_POOP_PHOTOS."""
    poop = _get_owned_poop(poop_id, current_user, db)
    if len(poop.photos) + len(files) > MAX_POOP_PHOTOS:
        raise HTTPException(
            status_code=400,
            detail=f"A poop log can have at most {MAX_POOP_PHOTOS} photos ({len(poop.photos)} already attached)",
        )
    # Validate every file before writing any, so a bad file doesn't leave a partial upload.
    images = [read_image_upload(f) for f in files]
    added = [add_photo(db, image, owner_id=current_user, cat_id=poop.cat_id, poop_id=poop.id) for image in images]
    try:
        db.commit()
    except Exception:
        for photo in added:
            delete_photo_file(photo.filename)
        raise
    db.refresh(poop)
    return poop


@router.delete("/{poop_id}/photos/{photo_id}", status_code=204)
def delete_poop_photo(
    poop_id: uuid.UUID,
    photo_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    photo = (
        db.query(Photo)
        .filter(Photo.id == photo_id, Photo.poop_id == poop_id, Photo.cat_id.in_(member_cat_ids(current_user)))
        .first()
    )
    if photo is None:
        raise HTTPException(status_code=404, detail="Photo not found")
    filename = photo.filename
    db.delete(photo)
    db.commit()
    delete_photo_file(filename)
