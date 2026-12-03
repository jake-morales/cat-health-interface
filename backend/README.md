# Backend

## Run locally

1. **PostgreSQL** — Have a server reachable from your machine (for example the official Postgres image with default user/database `postgres`). Use `export` below if your connection details differ from the defaults.

2. **Install dependencies** — From this directory:

   ```bash
   uv sync
   ```

3. **Configuration** — Export variables in your shell so the process sees them (see [Configuration](#configuration)). For local development, set `ENV=local` so a development JWT key is used:

   ```bash
   export ENV=local
   ```

   Optionally override database settings (otherwise built-in defaults apply):

   ```bash
   export DB_USER=postgres
   export DB_PASSWORD=password
   export DB_HOST=localhost
   export DB_PORT=5432
   export DB_NAME=postgres
   ```

4. **Start the API** — After exporting variables in the **same shell session**, run the server. With the virtual environment activated:

   ```bash
   fastapi dev main.py
   ```

   Or via uv without activating the venv:

   ```bash
   uv run fastapi dev main.py
   ```

   Minimal example (exports then command):

   ```bash
   export ENV=local
   fastapi dev main.py
   ```

The server listens at `http://127.0.0.1:8000`. Interactive docs: `http://127.0.0.1:8000/docs`.

## Activate the virtual environment

```bash
source .venv/bin/activate
```

Or use `uv run` so you do not need to activate:

```bash
uv run <command>
```

## Configuration

Configuration is read from the process **environment** only (no `.env` file).

| Variable | Default |
| --- | --- |
| `DB_USER` | `postgres` |
| `DB_PASSWORD` | `postgres` |
| `DB_HOST` | `localhost` |
| `DB_PORT` | `5432` |
| `DB_NAME` | `postgres` |
| `SECRET_KEY` | required, unless `ENV=local` (then a fixed development key is used) |

Do **not** set `ENV=local` on the server; set a real `SECRET_KEY` there instead.

## Run in production

The server runs the backend and Postgres with Docker Compose (`docker-compose.yml` in the repo root). From the repo root:

```bash
cp .env.example .env   # then set DB_PASSWORD and SECRET_KEY
docker compose up -d --build
```

The API is published on port 8000 (`BACKEND_PORT` in `.env` changes it). Postgres is only reachable from the backend container, and its data lives in the `postgres_data` volume. To deploy new code, pull and re-run `docker compose up -d --build`.
