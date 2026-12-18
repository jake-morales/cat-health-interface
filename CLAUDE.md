# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Cat Health Interface (CHI): an app for owners to log their cats' habits (currently poop and vomit logs; feedings and weight are planned). Monorepo with three independent projects, each with its own toolchain and no shared code:

- `backend/` — Python 3.12 FastAPI + SQLAlchemy on PostgreSQL, managed with `uv`. Self-hosted on a single home server alongside Postgres.
- `frontend-web/` — React 19 + React Router v7 (SPA mode, `ssr: false`) + Tailwind v4, managed with `bun`.
- `frontend-ios/` — native SwiftUI iOS app (Xcode project `CHI.xcodeproj`, iOS 17+, no third-party dependencies); see `frontend-ios/README.md` for running it on a phone.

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

iOS (from repo root; or open `frontend-ios/CHI.xcodeproj` in Xcode and ⌘R):
```bash
xcodebuild -project frontend-ios/CHI.xcodeproj -scheme CHI -destination 'platform=iOS Simulator,name=iPhone 15 Pro' build
```

## Backend architecture

- `main.py` just re-exports `app.app:app` (gunicorn/fastapi entrypoint is `main:app`).
- Config (`app/config.py`) is read from environment variables at import time. `DB_*` default to a local Postgres; `SECRET_KEY` is required unless `ENV=local`, so forgetting both makes the app fail on import.
- **No migrations**: tables are created with `Base.metadata.create_all` in `app/app.py`. New models must be imported there to register them; schema changes to existing tables are not applied automatically.
- Auth (`routers/auth.py`): users log in with email + password (emails stored lower-cased and trimmed; `/register` takes `{email, password}`, `/token` takes the email in the OAuth2 form's `username` field). bcrypt passwords, HS256 JWT (30 min) with `sub` = user UUID. `/register` and `/token` both return `{access_token, token_type, user_id}`. `get_current_user` returns the user's `uuid.UUID` and is the dependency for every protected route.
- Access model (shared management, see `docs/shared-cats.md`): a cat can have several parents, all with equal access. The `cat_members` table (cat_id, user_id) decides access; `app/access.py` has `member_cat_ids(user)` (subquery for `.in_()` filters) and `get_member_cat(cat_id, user, db)` (404 if not a member). Cats are filtered with `Cat.id.in_(member_cat_ids(...))`, and poops, vomits and photos through their `cat_id`. `owner_id` on `cats`/`poops`/`vomits`/`photos` (no FK to users) only records who created the row, not who may access it. Creating a cat also adds its creator to `cat_members`. Poops and vomits FK to cats with `ON DELETE CASCADE`. New per-cat resources should carry `cat_id` and check access the same way.
- Invites (`models/cat_invite.py`): managed under `/cats/{id}/invites` (send, list, revoke/dismiss) and answered under `/invites/` (`routers/invites.py`: list mine, accept, decline). An invite stores `invitee_email`, never a looked-up user, and `POST /cats/{id}/invites` responds identically for any email, to prevent account enumeration. Keep it that way. Accepting deletes the invite and adds a member; declining sets `status='declined'`. Any parent can remove any parent (`DELETE /cats/{id}/members/{user_id}`) except the last one.
- Routers define Pydantic `XCreate` / `XUpdate` (all optional, applied with `model_dump(exclude_unset=True)`) / `XRead` (`from_attributes`) schemas inline. Collection routes use trailing slashes (`/cats/`, `/poops/`, `/vomits/`).
- Logs: `poops` has a timestamp, hardness and notes; `vomits` a timestamp and notes. Their routers mirror each other, so change both together. Notes are optional (`Notes` type in `app/notes.py`: trimmed, blank stored as NULL, max 2000 characters).
- No-vomit days (`vomit_free_days`, one row per cat and calendar day): a parent's confirmation that the cat didn't vomit, under `/cats/{id}/vomit-free-days/` (list), `PUT`/`DELETE …/{YYYY-MM-DD}`. No row and no vomit log means "not recorded"; never treat that as "no vomit". A vomit log on the same day wins; the apps decide that (`components/vomit-calendar.tsx`, `Views/VomitCalendar.swift`), since a log's day depends on the viewer's time zone.
- `/health` is unauthenticated and used by the Docker health check.
- Photos: one `photos` table (`models/photo.py`) for every kind. `poop_id` and `vomit_id` both NULL = the cat's profile photo (at most one per cat, partial unique index; a new kind of log photo must be added to that index and to `Cat.profile_photo`), set/removed via `PUT`/`DELETE /cats/{id}/photo`; `poop_id` set = a poop log reference photo (max 5, `MAX_POOP_PHOTOS`), via `POST /poops/{id}/photos` and `DELETE /poops/{id}/photos/{photo_id}`; `vomit_id` set = the same for a vomit log, under `/vomits/{id}/photos`. Read schemas expose `photo_id` / `photo_ids` through view-only relationships on `Cat`/`Poop`/`Vomit`. Files live in `UPLOAD_DIR/photos` (default `backend/uploads`, `/data/uploads` volume in Docker) named `<photo id><ext>`; type is detected from magic bytes (JPEG/PNG/GIF/WebP/HEIC, 15 MB max), never from the client. `app/storage.py` re-encodes every upload with Pillow before storing: EXIF rotation is applied, all metadata (EXIF/GPS/XMP) is dropped but the ICC colour profile kept, and HEIC/HEIF (via `pillow-heif`) is converted to JPEG since most browsers can't display it; GIFs are stored unchanged. Files are served only through the authenticated `GET /photos/{id}/file`, so the web app fetches them as blobs (`useAuthedImage` in `lib/photos.ts`) rather than plain `<img src>`. DB cascades delete photo rows, but files must be removed explicitly: deleting a cat, poop, vomit or photo does this in its router.
- Tables are created at import time under a Postgres advisory lock in `app/app.py`, because every gunicorn worker imports the app and unsynchronised `create_all` calls race on an empty database. There's no migration tool: a column added to an existing table must also be listed in `_SCHEMA_UPDATES` there (idempotent statements such as `ALTER TABLE … ADD COLUMN IF NOT EXISTS`), along with any index on it.
- Profile photo framing: the full photo is stored, plus `crop_x/crop_y/crop_width/crop_height` on its row (percentages of the stored image, from `react-easy-crop` in `components/photo-adjuster.tsx`, sent with `PUT /cats/{id}/photo`). `Cat.photo_crop` exposes it and `components/cropped-image.tsx` renders it with CSS. The adjuster shows HEIC via `POST /photos/preview` (a JPEG made from the same cleaned pixels, nothing stored), so the percentages match the stored JPEG.
- CORS only allows `http://localhost:5173` (the web dev server).

## Frontends

The web and iOS frontends implement the same features independently (duplicated logic, not shared). Web:
- `lib/auth.ts` — token + user_id storage in `localStorage`, plus `API_BASE`.
- `lib/cat-context.tsx` — `CatProvider`/`useCats()` fetches the user's cats and tracks the selected cat (persisted via `lib/selected-cat.ts`); on 401 it clears auth and redirects to login.
- `lib/cat-context.tsx` also loads the user's pending received invites (`receivedInvites`), used for the red count badge on the sidebar's Settings link. Sharing UI: `components/cat-sharing.tsx` (Managed by + the cat's Invites, in the cat edit form in Settings), `components/received-invites.tsx`, API calls in `lib/sharing.ts`.
- Poop and vomit pages share `lib/logs.ts`, `components/log-photos.tsx` and `components/notes-field.tsx`.
- New poop and vomit logs have a cat picker (`components/cat-field.tsx`; `LogCatPicker` on iOS), defaulting to the selected cat and hidden when there's only one. Saving for another cat makes it the selected cat. Editing a log can't change its cat.
- Pages call `fetch(`${API_BASE}/...`)` directly with a `Bearer` header.

`API_BASE` is hard-coded to `http://localhost:8000`; change it in `lib/auth.ts` when pointing at a different backend.

The SwiftUI app (`frontend-ios/CHI/`) mirrors this natively: `Core/APIClient.swift` makes every request (a 401 signs the `Session` out), `Core/Session.swift` keeps the token in the Keychain and a user-editable server URL (default `https://api.mychi.online`, changeable on the login screen) in UserDefaults, and `Core/CatStore.swift` is the equivalent of `cat-context`. It also supports cat profile photos and poop/vomit photos (uploads go without a crop; existing crops are honoured when displaying). The poop and vomit editors share their notes and photos sections (`Views/LogEditorSections.swift`) and can also take a photo in the app (`Views/CameraView.swift`, AVFoundation, one shot per open) with a flashlight toggle that stays lit while the camera is open; the torch choice is remembered in `@AppStorage("cameraTorchOn")`. The button is hidden where there's no back camera (e.g. the Simulator). Sharing lives in `Views/SharingViews.swift`: `CatSharingSections` (Managed by + the cat's Invites) in the cat editor sheet, and `ReceivedInvitesSection` at the top of the Cats tab (the iOS equivalent of the web's Settings → Cats). `CatStore.receivedInvites` drives the red badge on the Cats tab and is refreshed whenever the app comes to the foreground.

Web routes are declared in `frontend-web/app/routes.ts`; authenticated pages sit under the `routes/app-layout.tsx` layout (`/dashboard/*`), which guards on `isLoggedIn()` and wraps them in `CatProvider`. Web imports use the `~/` alias for `app/`.

## Deployment

`docker-compose.yml` (repo root) runs `db` (Postgres 17, data in the `postgres_data` volume, not published) and `backend` (photos in the `uploads` volume; (built from `backend/Dockerfile`; gunicorn with `WEB_CONCURRENCY` uvicorn workers on :8000). Secrets come from a root `.env` (template: `.env.example`); compose refuses to start without `DB_PASSWORD` and `SECRET_KEY`. The image installs with `uv sync --frozen`, so keep `uv.lock` in sync with `pyproject.toml`.
