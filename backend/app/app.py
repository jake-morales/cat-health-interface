from fastapi import FastAPI
from sqlalchemy import text

from app.db.database import Base, engine
from app.models import (  # noqa: F401 — registers models with Base metadata
    cat,
    cat_invite,
    cat_member,
    medication,
    medication_dose,
    photo,
    poop,
    user,
    vomit,
    vomit_free_day,
)
from app.routers import (
    auth,
    cats,
    invites,
    medication_doses,
    medications,
    photos,
    poops,
    root,
    vomit_free_days,
    vomits,
)

# Each gunicorn worker imports this module, so creation is serialised with a Postgres advisory
# lock; otherwise workers starting together on an empty database race and crash.
_CREATE_TABLES_LOCK_ID = 7_412_309
_SCHEMA_UPDATES = [
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_x DOUBLE PRECISION",
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_y DOUBLE PRECISION",
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_width DOUBLE PRECISION",
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_height DOUBLE PRECISION",
    "ALTER TABLE poops ADD COLUMN IF NOT EXISTS notes TEXT",
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS vomit_id UUID REFERENCES vomits (id) ON DELETE CASCADE",
    "CREATE INDEX IF NOT EXISTS ix_photos_vomit_id ON photos (vomit_id)",
    # Replaces the old "one photo without a poop per cat" index, which would also have limited
    # vomit photos to one per cat.
    "DROP INDEX IF EXISTS uq_photos_cat_profile",
    "CREATE UNIQUE INDEX IF NOT EXISTS uq_photos_profile_per_cat ON photos (cat_id)"
    " WHERE poop_id IS NULL AND vomit_id IS NULL",
    "ALTER TABLE medications ADD COLUMN IF NOT EXISTS every_days INTEGER NOT NULL DEFAULT 1",
    "ALTER TABLE medications ADD COLUMN IF NOT EXISTS starts_on DATE",
]
with engine.begin() as conn:
    conn.execute(text("SELECT pg_advisory_xact_lock(:id)"), {"id": _CREATE_TABLES_LOCK_ID})
    Base.metadata.create_all(bind=conn)
    # There's no migration tool yet, so columns (and their indexes) added after a table was
    # first created are added here. Each statement must be safe to run on every start.
    for statement in _SCHEMA_UPDATES:
        conn.execute(text(statement))

app = FastAPI()

app.include_router(auth.router)
app.include_router(cats.router)
app.include_router(invites.router)
app.include_router(poops.router)
app.include_router(vomits.router)
app.include_router(vomit_free_days.router)
app.include_router(medications.router)
app.include_router(medication_doses.router)
app.include_router(photos.router)
app.include_router(root.router)
