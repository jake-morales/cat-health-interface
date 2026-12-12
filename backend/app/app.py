from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text

from app.db.database import Base, engine
from app.models import cat, cat_invite, cat_member, user, poop, photo  # noqa: F401 — registers models with Base metadata
from app.routers import auth, cats, invites, photos, poops, root

# Each gunicorn worker imports this module, so creation is serialised with a Postgres advisory
# lock; otherwise workers starting together on an empty database race and crash.
_CREATE_TABLES_LOCK_ID = 7_412_309
_ADDED_COLUMNS = [
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_x DOUBLE PRECISION",
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_y DOUBLE PRECISION",
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_width DOUBLE PRECISION",
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_height DOUBLE PRECISION",
]
# Cats created before cat_members existed have only owner_id: make that user their member.
# Cats that already have members are left alone.
_BACKFILL_CAT_MEMBERS = """
    INSERT INTO cat_members (cat_id, user_id, created_at)
    SELECT c.id, c.owner_id, now() FROM cats c
    WHERE NOT EXISTS (SELECT 1 FROM cat_members m WHERE m.cat_id = c.id)
"""
with engine.begin() as conn:
    conn.execute(text("SELECT pg_advisory_xact_lock(:id)"), {"id": _CREATE_TABLES_LOCK_ID})
    Base.metadata.create_all(bind=conn)
    # There's no migration tool yet, so columns added after a table was first created are
    # added here. Each statement must be safe to run on every start.
    for statement in _ADDED_COLUMNS:
        conn.execute(text(statement))
    conn.execute(text(_BACKFILL_CAT_MEMBERS))

app = FastAPI()

app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:5173"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(cats.router)
app.include_router(invites.router)
app.include_router(poops.router)
app.include_router(photos.router)
app.include_router(root.router)
