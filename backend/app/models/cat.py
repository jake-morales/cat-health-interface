import uuid

from sqlalchemy import Column, Integer, String, Date
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import relationship

from app.db.database import Base


class Cat(Base):
    __tablename__ = "cats"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    owner_id = Column(UUID(as_uuid=True), nullable=False, index=True)  # who created it; access is via cat_members
    name = Column(String, nullable=False)
    breed = Column(String, nullable=True)
    age = Column(Integer, nullable=True)
    birthday = Column(Date, nullable=True)

    # The cat's profile photo: its photo row with no poop_id or vomit_id. Changed through /cats/{id}/photo.
    profile_photo = relationship(
        "Photo",
        primaryjoin="and_(Cat.id == Photo.cat_id, Photo.poop_id.is_(None), Photo.vomit_id.is_(None))",
        uselist=False,
        viewonly=True,
        lazy="selectin",
    )

    @property
    def photo_id(self) -> uuid.UUID | None:
        return self.profile_photo.id if self.profile_photo else None

    @property
    def photo_crop(self) -> dict[str, float] | None:
        photo = self.profile_photo
        if photo is None or photo.crop_x is None:
            return None
        return {"x": photo.crop_x, "y": photo.crop_y, "width": photo.crop_width, "height": photo.crop_height}
