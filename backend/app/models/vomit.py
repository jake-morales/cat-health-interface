import uuid

from sqlalchemy import Column, DateTime, ForeignKey, Text
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.db.database import Base


class Vomit(Base):
    __tablename__ = "vomits"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    cat_id = Column(UUID(as_uuid=True), ForeignKey("cats.id", ondelete="CASCADE"), nullable=False, index=True)
    owner_id = Column(UUID(as_uuid=True), nullable=False, index=True)  # who logged it; access is via the cat
    timestamp = Column(DateTime(timezone=True), nullable=False)
    notes = Column(Text, nullable=True)

    # Reference photos (0 to MAX_VOMIT_PHOTOS), oldest first. Changed through /vomits/{id}/photos.
    photos = relationship(
        "Photo",
        primaryjoin="Vomit.id == Photo.vomit_id",
        order_by="Photo.created_at",
        viewonly=True,
        lazy="selectin",
    )

    @property
    def photo_ids(self) -> list[uuid.UUID]:
        return [photo.id for photo in self.photos]
