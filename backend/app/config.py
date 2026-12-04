"""App config, read from the process environment.

DB_* variables default to a local Postgres. SECRET_KEY must be set, except when ENV=local,
where a fixed development key is used.
"""

import os
from pathlib import Path

_DEV_SECRET_KEY = "dev-secret-change-in-production"


def _secret_key() -> str:
    value = os.environ.get("SECRET_KEY", "").strip()
    if value:
        return value
    if os.environ.get("ENV", "").strip().lower() == "local":
        return _DEV_SECRET_KEY
    raise RuntimeError("SECRET_KEY is not set (set ENV=local to use a development key).")


DB_USER: str = os.environ.get("DB_USER", "postgres")
DB_PASSWORD: str = os.environ.get("DB_PASSWORD", "postgres")
DB_HOST: str = os.environ.get("DB_HOST", "localhost")
DB_PORT: int = int(os.environ.get("DB_PORT", "5432"))
DB_NAME: str = os.environ.get("DB_NAME", "postgres")
SECRET_KEY: str = _secret_key()

DATABASE_URL: str = f"postgresql://{DB_USER}:{DB_PASSWORD}@{DB_HOST}:{DB_PORT}/{DB_NAME}"

# Where uploaded photos are stored on disk. Keep it outside the code checkout on the server.
UPLOAD_DIR: Path = Path(
    os.environ.get("UPLOAD_DIR", Path(__file__).resolve().parent.parent / "uploads")
).resolve()
