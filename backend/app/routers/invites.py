"""Invitations addressed to the current user: other parents asking them to help manage a cat.

The managers' side (sending, listing, revoking, dismissing) lives under /cats/{id}/invites.
"""

import uuid
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.db.database import get_db
from app.models.cat import Cat
from app.models.cat_invite import INVITE_DECLINED, INVITE_PENDING, CatInvite
from app.models.cat_member import CatMember
from app.models.user import User
from app.routers.auth import get_current_user

router = APIRouter(prefix="/invites")


class ReceivedInviteRead(BaseModel):
    id: uuid.UUID
    cat_id: uuid.UUID
    cat_name: str
    invited_by: str | None  # inviter's email; None if that account no longer exists
    created_at: datetime


def _current_email(current_user: uuid.UUID, db: Session) -> str:
    user = db.get(User, current_user)
    if user is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="User not found")
    return user.email


def _get_received_invite(invite_id: uuid.UUID, current_user: uuid.UUID, db: Session) -> CatInvite:
    invite = (
        db.query(CatInvite)
        .filter(
            CatInvite.id == invite_id,
            CatInvite.invitee_email == _current_email(current_user, db),
            CatInvite.status == INVITE_PENDING,
        )
        .first()
    )
    if invite is None:
        raise HTTPException(status_code=404, detail="Invite not found")
    return invite


@router.get("/", response_model=list[ReceivedInviteRead])
def list_received_invites(
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Pending invites addressed to the current user's email, newest first."""
    email = _current_email(current_user, db)
    rows = (
        db.query(CatInvite, Cat.name, User.email)
        .join(Cat, Cat.id == CatInvite.cat_id)
        .outerjoin(User, User.id == CatInvite.inviter_id)
        .filter(CatInvite.invitee_email == email, CatInvite.status == INVITE_PENDING)
        .order_by(CatInvite.created_at.desc())
        .all()
    )
    return [
        ReceivedInviteRead(
            id=invite.id,
            cat_id=invite.cat_id,
            cat_name=cat_name,
            invited_by=inviter_email,
            created_at=invite.created_at,
        )
        for invite, cat_name, inviter_email in rows
    ]


@router.post("/{invite_id}/accept", status_code=204)
def accept_invite(
    invite_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Become one of the cat's managers. The invite is used up."""
    invite = _get_received_invite(invite_id, current_user, db)
    already = db.get(CatMember, (invite.cat_id, current_user))
    if already is None:
        db.add(CatMember(cat_id=invite.cat_id, user_id=current_user))
    db.delete(invite)
    db.commit()


@router.post("/{invite_id}/decline", status_code=204)
def decline_invite(
    invite_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Turn the invite down. The cat's managers see it as declined until they dismiss it."""
    invite = _get_received_invite(invite_id, current_user, db)
    invite.status = INVITE_DECLINED
    invite.responded_at = datetime.now(timezone.utc)
    db.commit()
