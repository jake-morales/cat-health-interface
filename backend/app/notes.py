"""The optional free-text notes on poop, vomit and medication logs."""

from typing import Annotated

from pydantic import AfterValidator, Field

MAX_NOTES_LENGTH = 2000


def _clean(value: str | None) -> str | None:
    """Trim, and store blank notes as NULL so "no notes" has one representation."""
    return (value or "").strip() or None


Notes = Annotated[str | None, Field(max_length=MAX_NOTES_LENGTH), AfterValidator(_clean)]
