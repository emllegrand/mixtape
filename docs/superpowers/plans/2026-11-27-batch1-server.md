# Batch 1 — Mixtape server: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Docker service that receives a reel link, downloads the video and thumbnail with yt-dlp, stores them by collection and exposes the API described in the design.

**Architecture:** A single FastAPI process. SQLite serves as the database and as the download queue; a single worker (thread) takes one reel at a time and calls yt-dlp as a subprocess. yt-dlp is installed in the data volume so it can update itself without rebuilding the image.

**Tech Stack:** Python 3.13, FastAPI, uvicorn, sqlite3 (stdlib), yt-dlp (subprocess), ffmpeg/ffprobe, pytest + httpx, Docker Compose.

**Spec:** `docs/superpowers/specs/2026-11-27-mixtape-design.md` (§5), requirements in `mixtape-requirements.md`.

## Result of the preliminary test (done on 2026-11-27)

The reel `https://www.instagram.com/reel/DeMht9wtI1-/?cnvx=…` was downloaded twice in a row without an account or cookies (yt-dlp 2026.11.23, `python:3.13-slim` container + ffmpeg). Findings the plan must follow:

- Warning "Instagram API is not granting access", harmless: yt-dlp falls back to another method.
- The 720p streams are VP9 (no H.264 in DASH). We keep VP9 in an MP4 container: playable on Android, no transcoding.
- 24 MB for 110 s, about 13 MB per minute: heavier than the design's estimate.
- `duration` missing from the metadata: the duration is read with ffprobe.
- `title` is "Video by <account>": unusable, the title is built from `uploader` and `description`.

## Global Constraints

- No login to Instagram: never any cookies, credentials or `--cookies*` / `--username` option.
- Every route requires `Authorization: Bearer <MIXTAPE_TOKEN>`, except `GET /api/health`.
- Configuration through environment variables read from `.env` (not versioned); `.env.example` versioned.
- Data under `MIXTAPE_DATA_DIR` (default `/data`): `mixtape.db`, `collections/<slug>/`, `.trash/`, `yt-dlp/`.
- One download at a time, a pause of `MIXTAPE_DOWNLOAD_PAUSE_S` (default 5) between two.
- Format: `-S res:720` (adjustable through `MIXTAPE_FORMAT_SORT`), MP4 output, JPEG thumbnail.
- Retries: `network`/`blocked` retried after 60 s, 600 s, 3600 s; `unknown`: yt-dlp update then a single new attempt; `unavailable`/`unsupported`: immediate failure; ambiguous case classified as `blocked`.
- Trash purged after 30 days.
- Tests run in the container: `docker compose run --rm server pytest`. No automated test touches the network.

## Review Focus

- Link with tracking parameters (`?cnvx=…`, `?igsh=…`) or of the form `/reels/`, `/p/`, `/share/reel/`: same reel recognised, no duplicate. → Task 2.
- Same link shared twice with two different UUIDs: a single download. → Task 4.
- Collection renamed, or reel moved or deleted, while it is downloading: the file lands in the right place or is thrown away, never orphaned. → Task 5.
- Container restarted in the middle of a download: the reel starts again, it doesn't stay stuck in `downloading`. → Task 5.
- Two collections whose names give the same folder ("Été", "ete", empty name or emoji-only name): no overwriting. → Task 3.

---

### Task 1: Skeleton, configuration, container

**Files:** `server/Dockerfile`, `server/entrypoint.sh`, `server/requirements.txt`, `server/pytest.ini`, `server/app/__init__.py`, `server/app/config.py`, `docker-compose.yml`, `.env.example`, `server/tests/test_config.py`.

**Interfaces — Produces:**
- `config.Settings` (frozen dataclass): `token: str`, `data_dir: Path`, `format_sort: str`, `download_pause_s: float`, `trash_days: int`, `ytdlp_dir: Path`; properties `db_path`, `collections_dir`, `trash_dir`.
- `config.load_settings(env: Mapping[str, str] = os.environ) -> Settings`; raises `RuntimeError` if `MIXTAPE_TOKEN` is empty or shorter than 16 characters.

- [ ] Test: `load_settings({})` raises; correct default values with a valid token.
- [ ] Implement, build the image, `docker compose run --rm server pytest` passes.
- [ ] `entrypoint.sh`: `pip install --upgrade --target $ytdlp_dir yt-dlp` (failure tolerated if a version already exists), then `uvicorn app.main:create_app --factory`.
- [ ] Commit.

### Task 2: Link recognition

**Files:** `server/app/sources.py`, `server/tests/test_sources.py`.

**Interfaces — Produces:**
- `sources.SourceRef(source: str, source_id: str | None, url: str)`.
- `sources.parse_url(text: str) -> SourceRef | None`: extracts the first link in the text; hosts `instagram.com`, `www.instagram.com`, `instagr.am`; paths `/reel/<code>`, `/reels/<code>`, `/p/<code>`, `/tv/<code>`, also prefixed with `/<account>/`; `/share/...` gives `source_id=None`; any other host or path gives `None`.

- [ ] Tests: the link from the preliminary test gives `("instagram", "DeMht9wtI1-")`; `/reels/X/`, `/p/X`, `/compte/reel/X/?igsh=a`; text "Regarde https://…"; `/share/reel/abc` → id `None`; `youtube.com`, profile `instagram.com/compte/`, empty string → `None`.
- [ ] Implement, tests green, commit.

### Task 3: Database, storage, library operations

**Files:** `server/app/db.py`, `server/app/storage.py`, `server/app/library.py`, `server/tests/test_library.py`, `server/tests/test_storage.py`.

**Interfaces — Produces:**
- `db.connect(path) -> sqlite3.Connection` (WAL, `row_factory=Row`, foreign keys); `db.init(conn)` creates `collections` and `items` as in design §5.3, plus `items.duplicate_of`, `items.video_file`, `items.thumb_file`.
- `storage.slugify(name: str) -> str` (lowercase ASCII, hyphens; `collection` if empty); `storage.Storage(settings)` with `collection_dir(slug)`, `rename_collection(old, new)`, `move_item_files(item, old_slug, new_slug)`, `trash_item_files(item, slug)`, `trash_collection(slug)`, `purge_trash(now)`.
- `library.Library(conn, storage)`: `snapshot() -> dict`, `put_collection(id, name) -> dict`, `delete_collection(id, move_to=None)`, `put_item(id, url, collection_id) -> tuple[dict, bool]` (the boolean says "created"), `patch_item(id, title=None, collection_id=None) -> dict`, `delete_item(id)`, `retry_item(id) -> dict`, `get_item(id) -> dict`.
- Errors: `library.NotFound`, `library.Conflict`, `library.Unsupported`.

- [ ] Library tests: collection creation is replayable; renaming renames the folder; two names with the same slug get `ete` and `ete-2`; `put_item` replayable; same reel with another UUID returns the existing one and `False`; non-Instagram link raises `Unsupported`; unknown collection raises `NotFound`; moving to a collection that already contains the reel raises `Conflict`; a renamed title keeps `title_is_custom=1`; deleting a collection with `move_to` moves, without `move_to` empties everything.
- [ ] Storage tests: `slugify("Été 🌞 !")=="ete"`, `slugify("🎵")=="collection"`; dated trash; purge only of folders older than 30 days.
- [ ] Implement, tests green, commit.

### Task 4: yt-dlp wrapper

**Files:** `server/app/ytdlp.py`, `server/tests/test_ytdlp.py`.

**Interfaces — Produces:**
- `ytdlp.DownloadResult(source_id, uploader, caption, duration_s, video_path, thumb_path, size_bytes)`.
- `ytdlp.DownloadError(code: str, message: str)` with `code` among `unavailable|blocked|unsupported|network|unknown`.
- `ytdlp.classify(stderr: str) -> str`.
- `ytdlp.YtDlp(settings, run=subprocess.run)`: `fetch(url, workdir, basename) -> DownloadResult`, `update() -> str`, `version() -> str | None`.

`fetch` works in two stages: `-J` for the metadata (a playlist with several entries, or no video entry, gives `unsupported`; a playlist with a single entry is accepted), then download through `--load-info-json`. Thumbnail: yt-dlp's, otherwise `ffmpeg -ss 1 -frames:v 1`. Duration: `ffprobe`.

- [ ] `classify` tests: "rate-limit reached or login required" → `blocked`; "HTTP Error 404" → `unavailable`; "There is no video in this post" → `unsupported`; "timed out" → `network`; unknown text → `unknown`; message mixing "private" and "login required" → `blocked`.
- [ ] `fetch` tests with a fake `run`: success, carousel refused, fallback thumbnail, no cookie option in the commands.
- [ ] Implement, tests green, commit.

### Task 5: Worker

**Files:** `server/app/worker.py`, `server/tests/test_worker.py`.

**Interfaces — Consumes:** `Library`, `Storage`, `YtDlp`. **Produces:** `worker.Worker(settings, conn_factory, ytdlp, clock=time.time)` with `recover()`, `process_next() -> bool`, `run_forever(stop: threading.Event)`.

- [ ] Tests with a fake yt-dlp: success → `ready`, files in the collection's folder, title "account — caption" truncated to 60; `blocked` → `queued` with `next_attempt_at` at +60 then +600 then +3600, then `failed`; `unknown` → `update()` called once then a new attempt then `failed`; `unavailable` → `failed` directly; identifier discovered afterwards and already present → `duplicate` with `duplicate_of`, without a file; reel deleted during the download → files thrown away; reel moved during the download → files in the new collection; `recover()` puts `downloading` back to `queued`.
- [ ] Implement, tests green, commit.

### Task 6: HTTP API

**Files:** `server/app/main.py`, `server/tests/test_api.py`.

**Interfaces — Produces:** `main.create_app(settings=None, ytdlp=None, start_worker=True) -> FastAPI` and the routes of design §5.5.

- [ ] Tests (TestClient, worker stopped): 401 without a token or with a wrong one; `/api/health` open, detailed only with a token; `/api/library` returns an `ETag` and answers 304 to `If-None-Match`; `PUT` collection then `PUT` item → 201, replayed → 200; unsupported link → 422; `/media` of a reel that isn't ready → 409; `/media` with `Range: bytes=0-9` → 206 and 10 bytes; `DELETE` item then missing from the snapshot; conflicting move → 409.
- [ ] Implement, tests green, commit.

### Task 7: Real end to end and documentation

**Files:** `server/scripts/smoke.sh`, `server/README.md`, `CLAUDE.md` (Commands section), `docker-compose.prod.yml`.

- [ ] `docker compose up -d`, then through the API: create a collection, add the link from the preliminary test, wait for `ready`, read the video by range and the thumbnail, add the same link again (duplicate), delete, check the trash.
- [ ] Write the production compose file (behind the reverse proxy, no single sign-on) and the README (start, test, update yt-dlp, deploy).
- [ ] Commit.
