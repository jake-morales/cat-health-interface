from datetime import datetime, timezone

from sqlalchemy import Column, DateTime, ForeignKey
from sqlalchemy.dialects.postgresql import UUID

from app.db.database import Base


class CatMember(Base):
    """A parent who manages a cat. Every manager has the same access: the cat's details,
    photos and logs. The cat's creator is a member too (cats.owner_id only records who
    created it)."""

    __tablename__ = "cat_members"

    cat_id = Column(UUID(as_uuid=True), ForeignKey("cats.id", ondelete="CASCADE"), primary_key=True)
    # No FK to users, as for owner_id elsewhere.
    user_id = Column(UUID(as_uuid=True), primary_key=True, index=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=lambda: datetime.now(timezone.utc))
