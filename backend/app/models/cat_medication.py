from datetime import datetime, timezone

from sqlalchemy import Column, DateTime, ForeignKey, String
from sqlalchemy.dialects.postgresql import UUID

from app.db.database import Base


class CatMedication(Base):
    """A medication the cat currently takes, once a day. Removing it keeps the doses logged."""

    __tablename__ = "cat_medications"

    cat_id = Column(UUID(as_uuid=True), ForeignKey("cats.id", ondelete="CASCADE"), primary_key=True)
    medication = Column(String, primary_key=True)  # a code from app/medications.py
    owner_id = Column(UUID(as_uuid=True), nullable=False)  # who added it; access is via the cat
    created_at = Column(DateTime(timezone=True), nullable=False, default=lambda: datetime.now(timezone.utc))
