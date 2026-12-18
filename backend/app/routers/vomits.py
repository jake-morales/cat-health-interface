import uuid
from datetime import datetime

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.access import get_member_cat, member_cat_ids
from app.db.database import get_db
from app.models.photo import Photo
from app.models.vomit import Vomit
from app.notes import Notes
from app.routers.auth import get_current_user
from app.storage import add_photo, delete_photo_file, read_image_upload

MAX_VOMIT_PHOTOS = 5

router = APIRouter(prefix="/vomits")


class VomitCreate(BaseModel):
    cat_id: uuid.UUID
    timestamp: datetime
    notes: Notes = None


class VomitUpdate(BaseModel):
    timestamp: datetime | None = None
    notes: Notes = None


class VomitRead(VomitCreate):
    id: uuid.UUID
    photo_ids: list[uuid.UUID] = []

    model_config = {"from_attributes": True}


@router.post("/", response_model=VomitRead, status_code=201)
def add_vomit(
    body: VomitCreate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    get_member_cat(body.cat_id, current_user, db)
    # owner_id records who logged it; every manager of the cat can see and change it.
    vomit = Vomit(owner_id=current_user, **body.model_dump())
    db.add(vomit)
    db.commit()
    db.refresh(vomit)
    return vomit


@router.get("/", response_model=list[VomitRead])
def list_vomits(
    cat_id: uuid.UUID | None = None,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    query = db.query(Vomit).filter(Vomit.cat_id.in_(member_cat_ids(current_user)))
    if cat_id is not None:
        query = query.filter(Vomit.cat_id == cat_id)
    return query.order_by(Vomit.timestamp.desc()).all()


@router.patch("/{vomit_id}", response_model=VomitRead)
def update_vomit(
    vomit_id: uuid.UUID,
    body: VomitUpdate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    vomit = _get_owned_vomit(vomit_id, current_user, db)
    for field, value in body.model_dump(exclude_unset=True).items():
        setattr(vomit, field, value)
    db.commit()
    db.refresh(vomit)
    return vomit


@router.delete("/{vomit_id}", status_code=204)
def delete_vomit(
    vomit_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    vomit = _get_owned_vomit(vomit_id, current_user, db)
    # Photo rows go with the vomit via ON DELETE CASCADE; their files have to be removed here.
    photo_files = [photo.filename for photo in vomit.photos]
    db.delete(vomit)
    db.commit()
    for name in photo_files:
        delete_photo_file(name)


def _get_owned_vomit(vomit_id: uuid.UUID, current_user: uuid.UUID, db: Session) -> Vomit:
    """The vomit log, if the user manages its cat."""
    vomit = db.query(Vomit).filter(Vomit.id == vomit_id, Vomit.cat_id.in_(member_cat_ids(current_user))).first()
    if vomit is None:
        raise HTTPException(status_code=404, detail="Vomit not found")
    return vomit


@router.post("/{vomit_id}/photos", response_model=VomitRead, status_code=201)
def add_vomit_photos(
    vomit_id: uuid.UUID,
    files: list[UploadFile] = File(...),
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Attach one or more reference photos; a vomit log holds at most MAX_VOMIT_PHOTOS."""
    vomit = _get_owned_vomit(vomit_id, current_user, db)
    if len(vomit.photos) + len(files) > MAX_VOMIT_PHOTOS:
        raise HTTPException(
            status_code=400,
            detail=f"A vomit log can have at most {MAX_VOMIT_PHOTOS} photos ({len(vomit.photos)} already attached)",
        )
    # Validate every file before writing any, so a bad file doesn't leave a partial upload.
    images = [read_image_upload(f) for f in files]
    added = [add_photo(db, image, owner_id=current_user, cat_id=vomit.cat_id, vomit_id=vomit.id) for image in images]
    try:
        db.commit()
    except Exception:
        for photo in added:
            delete_photo_file(photo.filename)
        raise
    db.refresh(vomit)
    return vomit


@router.delete("/{vomit_id}/photos/{photo_id}", status_code=204)
def delete_vomit_photo(
    vomit_id: uuid.UUID,
    photo_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    photo = (
        db.query(Photo)
        .filter(Photo.id == photo_id, Photo.vomit_id == vomit_id, Photo.cat_id.in_(member_cat_ids(current_user)))
        .first()
    )
    if photo is None:
        raise HTTPException(status_code=404, detail="Photo not found")
    filename = photo.filename
    db.delete(photo)
    db.commit()
    delete_photo_file(filename)
