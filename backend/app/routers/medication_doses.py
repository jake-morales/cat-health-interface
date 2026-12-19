import uuid
from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy.orm import Session

from app.access import member_cat_ids
from app.db.database import get_db
from app.medications import Dosage, DosageUnit
from app.models.medication_dose import MedicationDose
from app.notes import Notes
from app.routers.auth import get_current_user
from app.routers.medications import get_member_medication

router = APIRouter(prefix="/medication-doses")


class MedicationDoseCreate(BaseModel):
    medication_id: uuid.UUID  # also decides which cat the dose is for
    timestamp: datetime
    dosage: Dosage
    unit: DosageUnit = "mg"
    notes: Notes = None


class MedicationDoseUpdate(BaseModel):
    # Only notes may be null; the others may just be left out.
    timestamp: datetime = None
    dosage: Dosage = None
    unit: DosageUnit = None
    notes: Notes = None


class MedicationDoseRead(MedicationDoseCreate):
    id: uuid.UUID
    cat_id: uuid.UUID

    model_config = {"from_attributes": True}


@router.post("/", response_model=MedicationDoseRead, status_code=201)
def add_medication_dose(
    body: MedicationDoseCreate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    # Needn't be active: another parent may have just turned it off, and a dose that was given
    # should still be recorded.
    medication = get_member_medication(body.medication_id, current_user, db)
    # owner_id records who logged it; every manager of the cat can see and change it.
    dose = MedicationDose(owner_id=current_user, cat_id=medication.cat_id, **body.model_dump())
    db.add(dose)
    db.commit()
    db.refresh(dose)
    return dose


@router.get("/", response_model=list[MedicationDoseRead])
def list_medication_doses(
    cat_id: uuid.UUID | None = None,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    query = db.query(MedicationDose).filter(MedicationDose.cat_id.in_(member_cat_ids(current_user)))
    if cat_id is not None:
        query = query.filter(MedicationDose.cat_id == cat_id)
    return query.order_by(MedicationDose.timestamp.desc()).all()


@router.patch("/{dose_id}", response_model=MedicationDoseRead)
def update_medication_dose(
    dose_id: uuid.UUID,
    body: MedicationDoseUpdate,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    dose = _get_member_dose(dose_id, current_user, db)
    for field, value in body.model_dump(exclude_unset=True).items():
        setattr(dose, field, value)
    db.commit()
    db.refresh(dose)
    return dose


@router.delete("/{dose_id}", status_code=204)
def delete_medication_dose(
    dose_id: uuid.UUID,
    current_user: uuid.UUID = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    dose = _get_member_dose(dose_id, current_user, db)
    db.delete(dose)
    db.commit()


def _get_member_dose(dose_id: uuid.UUID, current_user: uuid.UUID, db: Session) -> MedicationDose:
    """The dose, if the user manages its cat."""
    dose = (
        db.query(MedicationDose)
        .filter(MedicationDose.id == dose_id, MedicationDose.cat_id.in_(member_cat_ids(current_user)))
        .first()
    )
    if dose is None:
        raise HTTPException(status_code=404, detail="Dose not found")
    return dose
