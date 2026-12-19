"""The medications the app supports. Add one here and the iOS app offers it, with no app update.

Codes are stored on assignments and doses, so never rename or remove one that has been used.
"""

from pydantic import BaseModel


class Medication(BaseModel):
    code: str
    name: str
    strength_mg: float  # per tablet


MEDICATIONS = {
    medication.code: medication
    for medication in [
        Medication(code="prednisone_5mg", name="Prednisone", strength_mg=5),
    ]
}
