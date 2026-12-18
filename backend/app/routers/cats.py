import uuid
from datetime import date, datetime

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from pydantic import BaseModel, field_validator
from pydantic_core import PydanticCustomError
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.access import get_member_cat, member_cat_ids
from app.db.database import get_db
from app.models.cat import Cat
from app.models.cat_invite import INVITE_PENDING, CatInvite
from app.models.cat_member import CatMember
from app.models.photo import Photo
from app.models.user import User
from app.routers.auth import EMAIL_PATTERN, get_current_user, normalize_email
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


class CatPhotoUpdate(BaseModel):
    # The photo the crop was made for, so it isn't applied to one another parent has since set.
    photo_id: uuid.UUID
    crop: PhotoCrop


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
    db.flush()
    db.add(CatMember(cat_id=cat.id, user_id=current_user))
    db.commit()
    db.refresh(cat)
    return cat


@router.get("/", response_model=list[CatRead])
def list_cats(
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return db.query(Cat).filter(Cat.id.in_(member_cat_ids(current_user))).all()


@router.patch("/{cat_id}", response_model=CatRead)
def update_cat(
    cat_id: uuid.UUID,
    body: CatUpdate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    cat = get_member_cat(cat_id, current_user, db)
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
    cat = get_member_cat(cat_id, current_user, db)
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
    tolerance = 0.01  # client rounding
    if not (0 <= x <= 100 and 0 <= y <= 100 and 0 < width <= 100 and 0 < height <= 100) or (
        x + width > 100 + tolerance or y + height > 100 + tolerance
    ):
        raise HTTPException(status_code=422, detail="Crop must be percentages that lie inside the photo")
    return x, y, width, height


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
    cat = get_member_cat(cat_id, current_user, db)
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


@router.patch("/{cat_id}/photo", response_model=CatRead)
def update_cat_photo(
    cat_id: uuid.UUID,
    body: CatPhotoUpdate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Change the area of the stored profile photo shown in the avatar."""
    crop = _validate_crop(body.crop.x, body.crop.y, body.crop.width, body.crop.height)
    cat = get_member_cat(cat_id, current_user, db)
    photo = cat.profile_photo
    if photo is None or photo.id != body.photo_id:
        raise HTTPException(
            status_code=409, detail="This cat's photo has changed since you opened it. Close this and try again."
        )
    photo.crop_x, photo.crop_y, photo.crop_width, photo.crop_height = crop
    db.commit()
    db.refresh(cat)
    return cat


@router.delete("/{cat_id}/photo", status_code=204)
def delete_cat_photo(
    cat_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    cat = get_member_cat(cat_id, current_user, db)
    photo = cat.profile_photo
    if photo is None:
        return
    filename = photo.filename
    db.delete(photo)
    db.commit()
    delete_photo_file(filename)


# --- Shared management: the parents who manage a cat, and invitations to add more ---

# Caps open invites per cat, so the invite endpoint can't be used to spam addresses.
MAX_PENDING_INVITES_PER_CAT = 20


class CatMemberRead(BaseModel):
    user_id: uuid.UUID
    email: str


class CatInviteCreate(BaseModel):
    email: str

    @field_validator("email")
    @classmethod
    def check_email(cls, value: str) -> str:
        value = normalize_email(value)
        if not EMAIL_PATTERN.match(value):
            raise PydanticCustomError("email", "Enter a valid email address")
        return value


class CatInviteRead(BaseModel):
    """An invite as the cat's managers see it."""

    id: uuid.UUID
    email: str
    status: str  # "pending" or "declined"
    invited_by: str | None  # inviter's email; None if that account no longer exists
    created_at: datetime
    responded_at: datetime | None


@router.get("/{cat_id}/members", response_model=list[CatMemberRead])
def list_cat_members(
    cat_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """The parents who manage the cat, earliest first."""
    get_member_cat(cat_id, current_user, db)
    rows = (
        db.query(User.id, User.email)
        .join(CatMember, CatMember.user_id == User.id)
        .filter(CatMember.cat_id == cat_id)
        .order_by(CatMember.created_at, User.email)
        .all()
    )
    return [CatMemberRead(user_id=user_id, email=email) for user_id, email in rows]


def _invite_reads(db: Session, invites: list[CatInvite]) -> list[CatInviteRead]:
    inviter_ids = {invite.inviter_id for invite in invites}
    emails = dict(db.query(User.id, User.email).filter(User.id.in_(inviter_ids)).all()) if inviter_ids else {}
    return [
        CatInviteRead(
            id=invite.id,
            email=invite.invitee_email,
            status=invite.status,
            invited_by=emails.get(invite.inviter_id),
            created_at=invite.created_at,
            responded_at=invite.responded_at,
        )
        for invite in invites
    ]


@router.get("/{cat_id}/invites", response_model=list[CatInviteRead])
def list_cat_invites(
    cat_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Pending and declined invites for the cat, newest first. Accepted ones become members."""
    get_member_cat(cat_id, current_user, db)
    invites = db.query(CatInvite).filter(CatInvite.cat_id == cat_id).order_by(CatInvite.created_at.desc()).all()
    return _invite_reads(db, invites)


@router.post("/{cat_id}/invites", response_model=CatInviteRead, status_code=201)
def invite_to_cat(
    cat_id: uuid.UUID,
    body: CatInviteCreate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Invite another parent, by email, to manage the cat.

    The response is the same whether or not an account exists for the email: accounts are
    never looked up here, so this can't be used to find out who is registered. If an
    account has that email (now or later), its owner sees the invite under GET /invites/.
    """
    get_member_cat(cat_id, current_user, db)
    # Members' emails are already visible to the caller (GET /members), so refusing them
    # reveals nothing new.
    already_member = (
        db.query(CatMember)
        .join(User, User.id == CatMember.user_id)
        .filter(CatMember.cat_id == cat_id, User.email == body.email)
        .first()
    )
    if already_member is not None:
        raise HTTPException(status_code=400, detail="That parent already manages this cat")

    existing = (
        db.query(CatInvite)
        .filter(CatInvite.cat_id == cat_id, CatInvite.invitee_email == body.email)
        .all()
    )
    pending = next((i for i in existing if i.status == INVITE_PENDING), None)
    if pending is not None:
        return _invite_reads(db, [pending])[0]
    pending_count = (
        db.query(CatInvite).filter(CatInvite.cat_id == cat_id, CatInvite.status == INVITE_PENDING).count()
    )
    if pending_count >= MAX_PENDING_INVITES_PER_CAT:
        raise HTTPException(
            status_code=400,
            detail=f"This cat has {MAX_PENDING_INVITES_PER_CAT} pending invites; revoke some first",
        )
    # Inviting again after a decline replaces the declined invite.
    for declined in existing:
        db.delete(declined)
    invite = CatInvite(cat_id=cat_id, inviter_id=current_user, invitee_email=body.email, status=INVITE_PENDING)
    db.add(invite)
    try:
        db.commit()
    except IntegrityError:
        # Another request created the same pending invite at the same moment.
        db.rollback()
        invite = (
            db.query(CatInvite)
            .filter(
                CatInvite.cat_id == cat_id,
                CatInvite.invitee_email == body.email,
                CatInvite.status == INVITE_PENDING,
            )
            .one()
        )
    db.refresh(invite)
    return _invite_reads(db, [invite])[0]


@router.delete("/{cat_id}/invites/{invite_id}", status_code=204)
def delete_cat_invite(
    cat_id: uuid.UUID,
    invite_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Revoke a pending invite, or dismiss a declined one."""
    get_member_cat(cat_id, current_user, db)
    invite = db.query(CatInvite).filter(CatInvite.id == invite_id, CatInvite.cat_id == cat_id).first()
    if invite is None:
        raise HTTPException(status_code=404, detail="Invite not found")
    db.delete(invite)
    db.commit()


@router.delete("/{cat_id}/members/{user_id}", status_code=204)
def remove_cat_member(
    cat_id: uuid.UUID,
    user_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Remove a parent from the cat. Any manager can remove any other, or themselves (leaving
    the cat). The last manager can't be removed: delete the cat instead."""
    get_member_cat(cat_id, current_user, db)
    # Lock the cat's member rows so two parents removing each other at once can't leave it
    # with none.
    members = db.query(CatMember).filter(CatMember.cat_id == cat_id).with_for_update().all()
    member = next((m for m in members if m.user_id == user_id), None)
    if member is None:
        raise HTTPException(status_code=404, detail="That parent doesn't manage this cat")
    if len(members) == 1:
        raise HTTPException(
            status_code=400, detail="A cat needs at least one parent; delete the cat instead"
        )
    db.delete(member)
    db.commit()
