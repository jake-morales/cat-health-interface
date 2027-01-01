import uuid
from datetime import datetime, timezone

from sqlalchemy import Boolean, Column, Date, DateTime, Float, ForeignKey, Integer, String
from sqlalchemy.dialects.postgresql import UUID

from app.db.database import Base


class Medication(Base):
    """A medication a cat takes daily or every few days, as its parents typed it in.

    It's due on `starts_on` and every `every_days` days after it. A dose given late doesn't move
    the schedule. Which days are due is decided in the app, since a day depends on the viewer's
    time zone.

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
    every_days = Column(Integer, nullable=False, default=1, server_default="1")  # 1 = daily
    starts_on = Column(Date, nullable=True)  # a calendar day where the parents are; set unless daily
    created_at = Column(DateTime(timezone=True), nullable=False, default=lambda: datetime.now(timezone.utc))
