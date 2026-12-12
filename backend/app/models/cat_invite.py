import uuid
from datetime import datetime, timezone

from sqlalchemy import Column, DateTime, ForeignKey, Index, String
from sqlalchemy.dialects.postgresql import UUID

from app.db.database import Base

INVITE_PENDING = "pending"
INVITE_DECLINED = "declined"


class CatInvite(Base):
    """An invitation for another parent to manage a cat.

    It is addressed to an email, not a user: whether an account exists for that email is
    never checked when inviting, so the inviter can't tell (no user enumeration). A user
    sees the pending invites addressed to their email. Accepting deletes the invite and
    adds a cat_members row; declining keeps it, with status 'declined', until a manager
    dismisses it.
    """

    __tablename__ = "cat_invites"

    id = Column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    cat_id = Column(UUID(as_uuid=True), ForeignKey("cats.id", ondelete="CASCADE"), nullable=False, index=True)
    inviter_id = Column(UUID(as_uuid=True), nullable=False)
    invitee_email = Column(String, nullable=False, index=True)  # normalised like users.email
    status = Column(String, nullable=False, default=INVITE_PENDING)
    created_at = Column(DateTime(timezone=True), nullable=False, default=lambda: datetime.now(timezone.utc))
    responded_at = Column(DateTime(timezone=True), nullable=True)

    __table_args__ = (
        # One open invite per email per cat.
        Index(
            "uq_cat_invites_pending",
            "cat_id",
            "invitee_email",
            unique=True,
            postgresql_where=(status == INVITE_PENDING),
        ),
    )
