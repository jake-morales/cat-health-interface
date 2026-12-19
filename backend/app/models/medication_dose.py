import uuid

from sqlalchemy import Column, DateTime, Float, ForeignKey, String, Text
from sqlalchemy.dialects.postgresql import UUID

from app.db.database import Base


class MedicationDose(Base):
    __tablename__ = "medication_doses"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    cat_id = Column(UUID(as_uuid=True), ForeignKey("cats.id", ondelete="CASCADE"), nullable=False, index=True)
    owner_id = Column(UUID(as_uuid=True), nullable=False, index=True)  # who logged it; access is via the cat
    medication = Column(String, nullable=False)  # a code from app/medications.py
    timestamp = Column(DateTime(timezone=True), nullable=False)
    tablets = Column(Float, nullable=False)  # in quarters, which a float holds exactly
    notes = Column(Text, nullable=True)
