from datetime import datetime, timezone

from sqlalchemy import Column, Date, DateTime, ForeignKey
from sqlalchemy.dialects.postgresql import UUID

from app.db.database import Base


class VomitFreeDay(Base):
    """A day on which a parent confirmed the cat didn't vomit. At most one row per cat and day.

    A day with no row here and no vomit log is "not recorded", which isn't the same as no vomit.
    If the day also has a vomit log, the log wins: the apps show the day as vomited. That's
    decided in the apps because which day a log falls on depends on the viewer's time zone.
    """

    __tablename__ = "vomit_free_days"

    cat_id = Column(UUID(as_uuid=True), ForeignKey("cats.id", ondelete="CASCADE"), primary_key=True)
    day = Column(Date, primary_key=True)  # calendar day where the parent is, not UTC
    owner_id = Column(UUID(as_uuid=True), nullable=False)  # who confirmed it; access is via the cat
    created_at = Column(DateTime(timezone=True), nullable=False, default=lambda: datetime.now(timezone.utc))
