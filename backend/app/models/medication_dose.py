import uuid

from sqlalchemy import Column, DateTime, Float, ForeignKey, String, Text
from sqlalchemy.dialects.postgresql import UUID

from app.db.database import Base


class MedicationDose(Base):
    __tablename__ = "medication_doses"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    cat_id = Column(UUID(as_uuid=True), ForeignKey("cats.id", ondelete="CASCADE"), nullable=False, index=True)
    medication_id = Column(
        UUID(as_uuid=True), ForeignKey("medications.id", ondelete="CASCADE"), nullable=False, index=True
    )
    owner_id = Column(UUID(as_uuid=True), nullable=False, index=True)  # who logged it; access is via the cat
    timestamp = Column(DateTime(timezone=True), nullable=False)
    # The amount given. Kept on the dose so changing the medication's dosage doesn't rewrite history.
    dosage = Column(Float, nullable=False)
    unit = Column(String, nullable=False)
    notes = Column(Text, nullable=True)
