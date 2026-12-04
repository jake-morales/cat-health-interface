# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Cat Health Interface (CHI): an app for owners to log their cats' habits (currently poop logs; feedings and weight are planned). Monorepo with four independent projects, each with its own package manager and no shared code:

- `backend/` — Python 3.12 FastAPI + SQLAlchemy on PostgreSQL, managed with `uv`. Self-hosted on a single home server alongside Postgres.
- `frontend-web/` — React 19 + React Router v7 (SPA mode, `ssr: false`) + Tailwind v4, managed with `bun`.
- `frontend-mobile/` — Expo 54 / React Native with expo-router, managed with `npm`.
- `frontend-ios/` — native SwiftUI port of the mobile app (iOS 17+, `@Observable`, no dependencies), opened with `CHI.xcodeproj`.

There is no test suite in any project.

## Hosting

The app runs on a single self-hosted home server; AWS is not used. Don't add AWS dependencies (S3, SSM, RDS, etc.). Store all photos/uploaded images on the server's local filesystem, not in an object store; keep the upload directory outside the code checkout and make its path configurable.

## Commands

Backend (run from `backend/`):
```bash
uv sync
ENV=local uv run fastapi dev main.py      # http://127.0.0.1:8000, docs at /docs
```
Requires a reachable Postgres (defaults: `postgres:postgres@localhost:5432/postgres`; override with `DB_USER`, `DB_PASSWORD`, `DB_HOST`, `DB_PORT`, `DB_NAME`, `SECRET_KEY`).

Web (run from `frontend-web/`):
```bash
bun install
bun run dev         # http://localhost:5173
bun run typecheck   # react-router typegen && tsc
bun run build
```

iOS (needs a Mac with Xcode 16+): open `frontend-ios/CHI.xcodeproj`, set a signing team on the CHI target, run on a device or simulator. The project uses folder-synced groups, so files added under `frontend-ios/CHI/` are compiled without editing `project.pbxproj`. Step-by-step device setup is in `frontend-ios/README.md`.

Mobile (run from `frontend-mobile/`):
```bash
npm install
npx expo start
npm run lint        # expo lint
npx tsc --noEmit
```

## Backend architecture

- `main.py` just re-exports `app.app:app` (gunicorn/fastapi entrypoint is `main:app`).
- Config (`app/config.py`) is read from environment variables at import time. `DB_*` default to a local Postgres; `SECRET_KEY` is required unless `ENV=local`, so forgetting both makes the app fail on import.
- **No migrations**: tables are created with `Base.metadata.create_all` in `app/app.py`. New models must be imported there to register them; schema changes to existing tables are not applied automatically.
- Auth (`routers/auth.py`): bcrypt passwords, HS256 JWT (30 min) with `sub` = user UUID. `/register` and `/token` (OAuth2 form) both return `{access_token, token_type, user_id}`. `get_current_user` returns the user's `uuid.UUID` and is the dependency for every protected route.
- Ownership model: `cats` and `poops` rows carry `owner_id` (no FK to users); every query filters by `owner_id == current_user`. Poops FK to cats with `ON DELETE CASCADE`. Follow this pattern for new resources.
- Routers define Pydantic `XCreate` / `XUpdate` (all optional, applied with `model_dump(exclude_unset=True)`) / `XRead` (`from_attributes`) schemas inline. Collection routes use trailing slashes (`/cats/`, `/poops/`).
- `/health` is unauthenticated and used by the Docker health check.
- Photos: one `photos` table (`models/photo.py`) for both kinds. `poop_id` NULL = the cat's profile photo (at most one per cat, partial unique index), set/removed via `PUT`/`DELETE /cats/{id}/photo`; `poop_id` set = a poop log reference photo (max 5, `MAX_POOP_PHOTOS`), via `POST /poops/{id}/photos` and `DELETE /poops/{id}/photos/{photo_id}`. Read schemas expose `photo_id` / `photo_ids` through view-only relationships on `Cat`/`Poop`. Files live in `UPLOAD_DIR/photos` (default `backend/uploads`, `/data/uploads` volume in Docker) named `<photo id><ext>`; type is detected from magic bytes (JPEG/PNG/GIF/WebP/HEIC, 15 MB max), never from the client. `app/storage.py` re-encodes every upload with Pillow before storing: EXIF rotation is applied, all metadata (EXIF/GPS/XMP) is dropped but the ICC colour profile kept, and HEIC/HEIF (via `pillow-heif`) is converted to JPEG since most browsers can't display it; GIFs are stored unchanged. Files are served only through the authenticated `GET /photos/{id}/file`, so the web app fetches them as blobs (`useAuthedImage` in `lib/photos.ts`) rather than plain `<img src>`. DB cascades delete photo rows, but files must be removed explicitly: deleting a cat, poop or photo does this in its router.
- Tables are created at import time under a Postgres advisory lock in `app/app.py`, because every gunicorn worker imports the app and unsynchronised `create_all` calls race on an empty database. There's no migration tool: a column added to an existing table must also be listed in `_ADDED_COLUMNS` there (idempotent `ALTER TABLE … ADD COLUMN IF NOT EXISTS`).
- Profile photo framing: the full photo is stored, plus `crop_x/crop_y/crop_width/crop_height` on its row (percentages of the stored image, from `react-easy-crop` in `components/photo-adjuster.tsx`, sent with `PUT /cats/{id}/photo`). `Cat.photo_crop` exposes it and `components/cropped-image.tsx` renders it with CSS. The adjuster shows HEIC via `POST /photos/preview` (a JPEG made from the same cleaned pixels, nothing stored), so the percentages match the stored JPEG.
- CORS only allows `http://localhost:5173` (the web dev server).

## Frontends

Both frontends implement the same features independently (duplicated logic, not shared):
- `lib/auth.ts` — token + user_id storage (web: `localStorage`; mobile: `AsyncStorage` with an in-memory cache, so `loadAuthFromStorage()` must run before `getToken()`), plus `API_BASE`.
- `lib/cat-context.tsx` — `CatProvider`/`useCats()` fetches the user's cats and tracks the selected cat (persisted via `lib/selected-cat.ts`); on 401 it clears auth and redirects to login.
- Pages call `fetch(`${API_BASE}/...`)` directly with a `Bearer` header.

`API_BASE` is hard-coded: web points at `http://localhost:8000`, mobile at the production host `https://mychi.online`. Change it in `lib/auth.ts` when pointing at a different backend.

The iOS app mirrors the mobile app's features natively: `Core/APIClient.swift` (`APIClient.baseURL`, also `https://mychi.online`; a 401 signs the user out), `Core/AuthSession.swift` (token in the Keychain), and `Core/CatStore.swift` (cats + selected cat, the equivalent of `cat-context`). Screens are in `Screens/`, and shared styling (the same Tailwind indigo/gray palette) is in `UI/`.

Web routes are declared in `frontend-web/app/routes.ts`; authenticated pages sit under the `routes/app-layout.tsx` layout (`/dashboard/*`), which guards on `isLoggedIn()` and wraps them in `CatProvider`. Mobile uses expo-router file routes with authenticated screens in `app/(app)/`. Web imports use the `~/` alias for `app/`.

## Deployment

`docker-compose.yml` (repo root) runs `db` (Postgres 17, data in the `postgres_data` volume, not published) and `backend` (photos in the `uploads` volume; (built from `backend/Dockerfile`; gunicorn with `WEB_CONCURRENCY` uvicorn workers on :8000). Secrets come from a root `.env` (template: `.env.example`); compose refuses to start without `DB_PASSWORD` and `SECRET_KEY`. The image installs with `uv sync --frozen`, so keep `uv.lock` in sync with `pyproject.toml`.
