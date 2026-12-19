"""The supported medications, and which of them each cat takes."""

import uuid

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from app.access import get_member_cat
from app.db.database import get_db
from app.medications import MEDICATIONS, Medication
from app.models.cat_medication import CatMedication
from app.routers.auth import get_current_user

router = APIRouter()


@router.get("/medications/", response_model=list[Medication])
def list_medications(current_user: uuid.UUID = Depends(get_current_user)):
    return list(MEDICATIONS.values())


@router.get("/cats/{cat_id}/medications/", response_model=list[str])
def list_cat_medications(
    cat_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Codes of the medications the cat takes daily."""
    get_member_cat(cat_id, current_user, db)
    rows = (
        db.query(CatMedication.medication)
        .filter(CatMedication.cat_id == cat_id)
        .order_by(CatMedication.created_at)
    )
    return [code for (code,) in rows]


@router.put("/cats/{cat_id}/medications/{medication}", status_code=204)
def add_cat_medication(
    cat_id: uuid.UUID,
    medication: str,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Record that the cat takes this daily. Doing it again (or by another parent) is a no-op."""
    get_member_cat(cat_id, current_user, db)
    if medication not in MEDICATIONS:
        raise HTTPException(status_code=404, detail="Medication not found")
    db.execute(
        insert(CatMedication)
        .values(cat_id=cat_id, medication=medication, owner_id=current_user)
        .on_conflict_do_nothing()
    )
    db.commit()


@router.delete("/cats/{cat_id}/medications/{medication}", status_code=204)
def delete_cat_medication(
    cat_id: uuid.UUID,
    medication: str,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """The cat no longer takes this. Doses already logged are kept."""
    get_member_cat(cat_id, current_user, db)
    db.query(CatMedication).filter(
        CatMedication.cat_id == cat_id, CatMedication.medication == medication
    ).delete()
    db.commit()
