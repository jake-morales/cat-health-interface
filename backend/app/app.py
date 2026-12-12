from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text

from app.db.database import Base, engine
from app.models import cat, user, poop, photo  # noqa: F401 — registers models with Base metadata
from app.routers import auth, cats, photos, poops, root

# Each gunicorn worker imports this module, so creation is serialised with a Postgres advisory
# lock; otherwise workers starting together on an empty database race and crash.
_CREATE_TABLES_LOCK_ID = 7_412_309
_ADDED_COLUMNS = [
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_x DOUBLE PRECISION",
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_y DOUBLE PRECISION",
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_width DOUBLE PRECISION",
    "ALTER TABLE photos ADD COLUMN IF NOT EXISTS crop_height DOUBLE PRECISION",
]
# Login moved from usernames to emails: rename the column (and its index) on databases
# created before the switch, and give the one existing account its email. Runs once; on
# later starts (or a fresh database) the column check makes it a no-op.
_USERNAME_TO_EMAIL = """
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = current_schema() AND table_name = 'users' AND column_name = 'username'
    ) THEN
        ALTER TABLE users RENAME COLUMN username TO email;
        ALTER INDEX IF EXISTS ix_users_username RENAME TO ix_users_email;
        UPDATE users SET email = 'jake.h.morales@gmail.com' WHERE email = 'jakem';
        UPDATE users SET email = lower(trim(email));
    END IF;
END $$;
"""
with engine.begin() as conn:
    conn.execute(text("SELECT pg_advisory_xact_lock(:id)"), {"id": _CREATE_TABLES_LOCK_ID})
    conn.execute(text(_USERNAME_TO_EMAIL))
    Base.metadata.create_all(bind=conn)
    # There's no migration tool yet, so columns added after a table was first created are
    # added here. Each statement must be safe to run on every start.
    for statement in _ADDED_COLUMNS:
        conn.execute(text(statement))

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
app.include_router(poops.router)
app.include_router(photos.router)
app.include_router(root.router)
