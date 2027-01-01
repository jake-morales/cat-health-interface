import uuid
from datetime import datetime, timezone

from sqlalchemy import Boolean, Column, Date, DateTime, Float, ForeignKey, String
from sqlalchemy.dialects.postgresql import UUID

from app.db.database import Base


class Medication(Base):
    """A medication a cat takes once a day, or only on `once_on`, as its parents typed it in.

    When the cat stops taking it, `active` is turned off and its doses stay. Deleting the row
    deletes its doses too.
    """

    __tablename__ = "medications"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    cat_id = Column(UUID(as_uuid=True), ForeignKey("cats.id", ondelete="CASCADE"), nullable=False, index=True)
    owner_id = Column(UUID(as_uuid=True), nullable=False)  # who added it; access is via the cat
    name = Column(String, nullable=False)
    dosage = Column(Float, nullable=False)  # the usual amount per dose, in `unit`
    unit = Column(String, nullable=False)
    active = Column(Boolean, nullable=False, default=True)
    # Set for a medication given only on this day (where the parent is, not UTC) instead of daily,
    # such as one given every few weeks. It can't be changed later.
    once_on = Column(Date, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=lambda: datetime.now(timezone.utc))
