"""The medications each cat takes, typed in by its parents."""

import uuid
from datetime import date

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.access import get_member_cat, member_cat_ids
from app.db.database import get_db
from app.medications import Dosage, DosageUnit, MedicationName
from app.models.medication import Medication
from app.routers.auth import get_current_user

router = APIRouter(prefix="/medications")


class MedicationCreate(BaseModel):
    cat_id: uuid.UUID
    name: MedicationName
    dosage: Dosage
    unit: DosageUnit = "mg"
    active: bool = True
    once_on: date | None = None  # only given that day, instead of daily


class MedicationUpdate(BaseModel):
    # Fields may be left out but not null, so these types don't include None.
    name: MedicationName = None
    dosage: Dosage = None
    unit: DosageUnit = None
    active: bool = None


class MedicationRead(MedicationCreate):
    id: uuid.UUID

    model_config = {"from_attributes": True}


@router.post("/", response_model=MedicationRead, status_code=201)
def add_medication(
    body: MedicationCreate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    get_member_cat(body.cat_id, current_user, db)
    medication = Medication(owner_id=current_user, **body.model_dump())
    db.add(medication)
    db.commit()
    db.refresh(medication)
    return medication


@router.get("/", response_model=list[MedicationRead])
def list_medications(
    cat_id: uuid.UUID | None = None,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Oldest first, including ones the cat no longer takes."""
    query = db.query(Medication).filter(Medication.cat_id.in_(member_cat_ids(current_user)))
    if cat_id is not None:
        query = query.filter(Medication.cat_id == cat_id)
    return query.order_by(Medication.created_at).all()


@router.patch("/{medication_id}", response_model=MedicationRead)
def update_medication(
    medication_id: uuid.UUID,
    body: MedicationUpdate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Doses already logged keep the amount they were logged with."""
    medication = get_member_medication(medication_id, current_user, db)
    for field, value in body.model_dump(exclude_unset=True).items():
        setattr(medication, field, value)
    db.commit()
    db.refresh(medication)
    return medication


@router.delete("/{medication_id}", status_code=204)
def delete_medication(
    medication_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Also deletes its doses (ON DELETE CASCADE). To keep them, set active to false instead."""
    medication = get_member_medication(medication_id, current_user, db)
    db.delete(medication)
    db.commit()


def get_member_medication(medication_id: uuid.UUID, current_user: uuid.UUID, db: Session) -> Medication:
    """The medication, if the user manages its cat."""
    medication = (
        db.query(Medication)
        .filter(Medication.id == medication_id, Medication.cat_id.in_(member_cat_ids(current_user)))
        .first()
    )
    if medication is None:
        raise HTTPException(status_code=404, detail="Medication not found")
    return medication
