import uuid

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from fastapi.responses import FileResponse, Response
from sqlalchemy.orm import Session

from app.access import member_cat_ids
from app.db.database import get_db
from app.models.photo import Photo
from app.routers.auth import get_current_user
from app.storage import make_preview, photo_path

router = APIRouter(prefix="/photos")


@router.get("/{photo_id}/file")
def get_photo_file(
    photo_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Serve a cat profile photo or poop/vomit log photo. Uploads go through /cats, /poops and /vomits."""
    photo = db.query(Photo).filter(Photo.id == photo_id, Photo.cat_id.in_(member_cat_ids(current_user))).first()
    if photo is None:
        raise HTTPException(status_code=404, detail="Photo not found")
    path = photo_path(photo.filename)
    if not path.is_file():
        raise HTTPException(status_code=404, detail="Photo file missing")
    # Photo files never change (a new upload gets a new id), so they can be cached.
    return FileResponse(path, media_type=photo.content_type, headers={"Cache-Control": "private, max-age=86400"})


@router.post("/preview")
def preview_photo(
    file: UploadFile = File(...),
    _current_user: uuid.UUID = Depends(get_current_user),
):
    """Return a JPEG preview of an image without storing it. The web app uses this to show
    HEIC photos in the photo adjuster, since most browsers can't display HEIC."""
    return Response(make_preview(file), media_type="image/jpeg", headers={"Cache-Control": "no-store"})
