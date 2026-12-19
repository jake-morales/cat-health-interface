"""Who may see and change a cat and everything attached to it (poops, vomits, medications, photos).

A user has access to a cat when they're one of its members (models/cat_member.py).
Every router checks access through these helpers rather than an owner_id column.
"""

import uuid

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models.cat import Cat
from app.models.cat_member import CatMember


def member_cat_ids(user_id: uuid.UUID):
    """Subquery of the ids of the cats the user manages, for `column.in_(...)` filters."""
    return select(CatMember.cat_id).where(CatMember.user_id == user_id)


def get_member_cat(cat_id: uuid.UUID, user_id: uuid.UUID, db: Session) -> Cat:
    """The cat, if the user manages it; a 404 otherwise (so other users' cats look absent)."""
    cat = db.query(Cat).filter(Cat.id == cat_id, Cat.id.in_(member_cat_ids(user_id))).first()
    if cat is None:
        raise HTTPException(status_code=404, detail="Cat not found")
    return cat
