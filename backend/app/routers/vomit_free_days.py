import uuid
from datetime import date, datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.access import get_member_cat
from app.db.database import get_db
from app.models.vomit_free_day import VomitFreeDay
from app.routers.auth import get_current_user

router = APIRouter(prefix="/cats/{cat_id}/vomit-free-days")


@router.get("/", response_model=list[date])
def list_vomit_free_days(
    cat_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Days confirmed as having no vomit, newest first."""
    get_member_cat(cat_id, current_user, db)
    rows = db.query(VomitFreeDay.day).filter(VomitFreeDay.cat_id == cat_id).order_by(VomitFreeDay.day.desc())
    return [day for (day,) in rows]


@router.put("/{day}", status_code=204)
def add_vomit_free_day(
    cat_id: uuid.UUID,
    day: date,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Confirm the cat didn't vomit that day. Doing it again (or by another parent) is a no-op."""
    get_member_cat(cat_id, current_user, db)
    # The user's "today" can be up to 14 hours ahead of UTC.
    if day > (datetime.now(timezone.utc) + timedelta(hours=14)).date():
        raise HTTPException(status_code=400, detail="That day hasn't happened yet")
    db.execute(
        insert(VomitFreeDay).values(cat_id=cat_id, day=day, owner_id=current_user).on_conflict_do_nothing()
    )
    db.commit()


@router.delete("/{day}", status_code=204)
def delete_vomit_free_day(
    cat_id: uuid.UUID,
    day: date,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Put the day back to "not recorded"."""
    get_member_cat(cat_id, current_user, db)
    db.query(VomitFreeDay).filter(VomitFreeDay.cat_id == cat_id, VomitFreeDay.day == day).delete()
    db.commit()
