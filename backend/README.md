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

## Serve over Tailscale

From the repo root:

```bash
docker compose up -d --build backend
tailscale serve --bg 8000
```

The backend is now at `https://<machine>.<tailnet>.ts.net` (no port), reachable only from devices on your tailnet. `tailscale serve status` shows the exact address, and `<address>/health` should return `{"status":"ok"}`. In the iOS app, open **Server** on the login screen, choose **Dev** and enter the address.

- **First time:** Docker Compose needs a `.env` file (see [Run in production](#run-in-production)), and the tailnet needs MagicDNS and HTTPS certificates turned on, on the [DNS page](https://login.tailscale.com/admin/dns) of the Tailscale admin console.
- **After backend code changes:** run the first command again. `--build` rebuilds the image from the current code; without it the old image keeps running. The database starts too, because `backend` depends on it.
- **Tailscale keeps serving** after a restart, so the second command is only needed once. `tailscale serve reset` stops it (and clears everything else this computer serves).
- `fastapi dev` ([Run locally](#run-locally)) works in place of Docker, as long as it's on port 8000.
- Don't use `tailscale funnel`: it would put the backend on the public internet.

### Without Tailscale Serve

Docker Compose publishes port 8000 on all of the computer's network interfaces, so `http://<machine>:8000` also works over the tailnet (and from the local network). `fastapi dev` listens on localhost only; add `--host 0.0.0.0` for the same effect.

In the app, use the short machine name or the Tailscale IP address with `http://`. iOS blocks plain http to the full `.ts.net` name, even though it opens in Safari.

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
