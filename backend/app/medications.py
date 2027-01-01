"""Field types shared by a cat's medications and their logged doses."""

from typing import Annotated, Literal

from pydantic import Field, StringConstraints

MedicationName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
Dosage = Annotated[float, Field(gt=0, le=10_000)]  # the iOS app uses the same limits
DosageUnit = Literal["mg"]  # the only one supported for now
# How many days apart doses are due: 1 is daily, 14 every 2 weeks.
RepeatDays = Annotated[int, Field(ge=1, le=365)]  # the iOS app uses the same limits
