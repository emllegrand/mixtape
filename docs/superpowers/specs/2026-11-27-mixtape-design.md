# Mixtape — technical design (v1)

Date: 2026-11-27. Status: approved by the user on 2026-11-27 ("ok for everything"). Original batch order kept, deployment last. Phone: Pixel 11 Pro. The yt-dlp trial was run on a single link, at the user's request; its results are in the batch 1 plan (VP9 instead of H.264, about 13 MB per minute).

This document complements `mixtape-requirements.md`, which is authoritative on the need and the scope. It doesn't repeat the features: it settles the points left open and the technical choices. Everything marked "Claude's choice" is a proposal to correct, not a decision by the user.

## Deviations found during implementation

- Video in VP9, not H.264: Instagram only serves VP9 at 720p. About 13 MB per minute, not 5 to 15 MB per reel.
- Download worker: a thread, not an asyncio task. Same behaviour.
- App local database: JSON files, not drift (see the plan for batches 2 to 4).
- Server token: stored in the app's private storage, excluded from Android backups, and not in flutter_secure_storage. One less dependency to get working in the background task.
- Background task: sync every hour, permanently, not only while a reel is in progress.
- Duplicate discovered afterwards: a short message in the app if it is open, nothing otherwise.
- The 30-minute player trial on the phone (§3.3) was not done: no phone was plugged in. It is the first thing to check.

## 1. Intent

Listen while walking, phone in pocket and screen off, to Instagram reels saved in collections, with automatic back-to-back playback. Adding happens through Instagram's share menu, in two taps at most. The files live on the user's home server, which remains the source of truth.

- Goals: the five success criteria of the requirements document (§7).
- Non-goals: those of the requirements document (§4).
- What would be a failure even if everything "works": a reel lost without a notification; playback that stops with the screen off; any access at all to the Instagram account; a share that takes more than two taps; a server that needs heavy manual work every time Instagram changes.

## 2. Open points settled (Claude's choice, to approve)

| Point | Recommendation | Reason |
|---|---|---|
| Subdomain | `mixtape.<home domain>` | The name of the service. |
| App ID | `com.intee.mixtape` | Reversed domain. Can no longer change without reinstalling. |
| Video quality | 720p maximum (short side), MP4 H.264 + AAC | Playable everywhere without transcoding. About 5 to 15 MB per reel: 50 reels weigh less than 1 GB. Above 720p the gain is invisible on a phone. |
| Offline limit | No blocking cap. Space used shown per collection and in total, warning above 5 GB, copy on Wi-Fi only by default (adjustable). | At the expected volume, a hard cap would only serve to break an offline collection halfway. |
| Deleting a non-empty collection | Dialog with the number of reels and two choices: move the reels to another collection, or delete everything. On the server, everything deleted (reel or collection) goes to a trash purged after 30 days. No restore screen in v1: recovery is done by hand on the server. | Honours "I lose nothing" without adding a screen. |
| Installation | Release APK built on the PC, installed by `adb install` over USB. Signed with a single keystore, kept out of Git and backed up, so that updates install on top without losing data. | The simplest for a single phone. |

### 2.1 Other trade-offs (Claude's choice, to approve)

- **"Two taps at most".** Counted from the open Android share menu: one tap with a direct shortcut (the collection), two otherwise (Mixtape, then the collection). Instagram's own taps to reach this menu (Share button, then "Share to…") don't depend on Mixtape and are not counted. Android doesn't guarantee that direct shortcuts always show at the top: the two-tap path remains the safe path.
- **Accepted content.** One link gives one reel: reels and posts containing a single video. Carousels and photos are refused with the reason `unsupported`, reported as a failure.
- **Offline and Wi-Fi.** With the default setting, a reel added over 4G to an offline collection is only copied to the phone once back on Wi-Fi. It remains playable by streaming in the meantime.
- **Criterion for the yt-dlp trial (batch 1).** At least 5 real public links, from different accounts, downloaded without an account or cookies, twice in a row a few minutes apart. A single "login required" on a public reel means stop and report. The trial also notes after how many close-together downloads Instagram starts throttling, to set the pause between two downloads (catching up on the 50 reels).

## 3. Approaches considered

### 3.1 Server

- **Python + FastAPI (chosen).** yt-dlp is written in Python, the ecosystem is the same, SQLite is in the standard library. A single process, a single container.
- Node or Go: yt-dlp would remain an external binary with its embedded Python, for no gain. Rejected.

### 3.2 Telling the app that a download failed

- **The app polls the server (chosen).** An Android background task rereads the library state as long as some reels are unsettled, and shows a local notification on a final failure. No extra component. A delay of a few minutes to an hour, which doesn't matter here.
- Push (FCM, ntfy): immediate, but adds a third-party service or one more container, which the requirements document rules out.

### 3.3 Player

- **A single video player that carries on as audio with the screen off: `media_kit` driven by `audio_service` (chosen, subject to a trial).** A single source of truth for the position and the play queue.
- `just_audio` for the sound + a muted `video_player` synchronized in the foreground: the most proven audio pair, but two players to synchronize and two streaming network feeds. Fallback solution.
- `video_player` alone with background playback: official package, but queue and background handling more home-made.

Batch 3 starts with a throwaway trial of the chosen option: 30 minutes of back-to-back playback with the screen locked, headset controls. If the trial fails, we switch to the fallback before writing the rest.

## 4. Architecture

```
Instagram --share--> Android app --HTTPS + token--> Server (home) --yt-dlp--> Instagram (public)
                      |  local database, pending queue     |  SQLite + one folder per collection
                      |  offline copies                    |
```

Repository: `server/`, `app/`, `docs/`, plus one `docker-compose.yml` for development and one for production.

### 4.1 Sync principle

- Collection and reel IDs are UUIDs generated by the app. Every creation can therefore be replayed without duplicates, which makes the offline queue trivial, including for a collection created without network.
- The app reads the server state through a full snapshot (`GET /api/library`, with ETag). A few hundred reels amount to about a hundred KB: no incremental sync in v1.
- The server always wins. The app's local database is a cache plus a queue of pending operations.

## 5. Server

### 5.1 Technical

- Python 3.13, FastAPI, uvicorn, SQLite (WAL mode). Image based on `python:3.13-slim` with ffmpeg.
- yt-dlp is called as a subprocess (not as a library) and installed in a volume, not in the image. It updates without rebuilding:
  - when the container starts;
  - once a day;
  - automatically after an extraction failure, before retrying;
  - on demand through `POST /api/admin/ytdlp/update`.
  The current version is exposed in `GET /api/health`.
- Downloads: an SQLite table serves as the queue, a single asyncio worker in the process, one download at a time with a short pause between two to stay discreet. On restart, interrupted downloads start again.
- Format requested from yt-dlp: best stream up to 720p, preferring H.264/AAC, MP4 output. Thumbnail provided by yt-dlp converted to JPEG; failing that, a frame extracted by ffmpeg at 1 second.

### 5.2 Storage

```
/data/
  mixtape.db
  collections/<collection-slug>/<source>-<id>.mp4
  collections/<collection-slug>/<source>-<id>.jpg
  .trash/<date>-<slug>/...
  yt-dlp/            (updated installation)
```

The folder carries the readable name of the collection and follows its renames. Moving a reel moves its files.

### 5.3 Data

`collections`: id, name, slug, created_at, updated_at.

`items`: id, collection_id, source (`instagram`), source_id (the reel's code), source_url (original link as shared), title, title_is_custom, uploader, caption, duration_s, status, error_code, error_message, attempts, next_attempt_at, size_bytes, created_at, updated_at.

- `status`: `queued`, `downloading`, `ready`, `failed`, `duplicate`.
- `error_code`: `unavailable` (deleted or private), `blocked` (login required or throttling), `unsupported` (carousel, photo), `network`, `unknown`. Without an account, Instagram often answers "login required" both for a private reel and for a block: any ambiguous case is classed `blocked`, and therefore retried.
- Default title: "account — start of the caption" (60 characters). A renamed title is never overwritten.
- Duplicates: uniqueness of (`collection_id`, `source`, `source_id`). Two cases:
  - the code can be read from the link: the `PUT` answers right away with the existing reel, nothing is created, the app drops its local ID;
  - the code is only known after yt-dlp (share link with a redirect): the created reel goes to the final state `duplicate`, with `duplicate_of`, without a file. The app shows a discreet message ("already in the collection"), not a failure notification, then deletes it.
- Moving a reel to a collection that already contains it is refused (409); the app says so.
- The `source` column and the split "recognize a link / download" are the only work done for other sources later. In v1, a non-Instagram link is refused.

### 5.4 Failures and retries

- `network` and `blocked`: up to 3 attempts (after 1 min, 10 min, 1 h).
- Extraction failure: update yt-dlp, then one more attempt.
- `unavailable` and `unsupported` (unambiguous cases only): immediate failure.
- In the end the reel goes to `failed` with its reason. It stays visible in the collection, with "retry" and "delete".

### 5.5 API

All routes require `Authorization: Bearer <token>` (token in `.env`, constant-time comparison), except `GET /api/health` without details.

| Route | Role |
|---|---|
| `GET /api/health` | Status, yt-dlp version |
| `GET /api/library` | Snapshot: collections and reels, with ETag |
| `PUT /api/collections/{id}` | Create or rename (replayable) |
| `DELETE /api/collections/{id}?move_to={id}` | Delete; first moves the reels if `move_to` |
| `PUT /api/items/{id}` | Add a link `{url, collection_id}` (replayable, returns the existing one if duplicate) |
| `PATCH /api/items/{id}` | Rename, move |
| `DELETE /api/items/{id}` | Delete (trash) |
| `POST /api/items/{id}/retry` | Retry a failure |
| `GET /api/items/{id}/media` | Video, with partial requests (Range) |
| `GET /api/items/{id}/thumbnail` | Thumbnail |
| `POST /api/admin/ytdlp/update` | Update yt-dlp |

### 5.6 Configuration and deployment

- `.env`: token, data path, maximum quality, host name. A versioned `.env.example`.
- Development: `docker compose up` on the PC, data in a local folder, port published locally.
- Production: on the home server, behind its reverse proxy with HTTPS and security headers, without the browser single sign-on.
- Tests: pytest run in the container, yt-dlp replaced by a fake. A separate script tests real links on demand.

## 6. Android app

### 6.1 Packages (Claude's choice)

Flutter stable, Riverpod, go_router (imposed). Proposed: `drift` (local database), `dio` (HTTP), `workmanager` (background tasks), `flutter_local_notifications`, `flutter_secure_storage` (token), `audio_service` + `media_kit` (player, see §3.3). The builder may replace a package with a better-maintained equivalent when writing the code.

### 6.2 Sharing

- A small native part in Kotlin, because no Flutter package cleanly covers both needs:
  - a translucent activity dedicated to sharing, which shows the collections sheet on top of Instagram without opening the whole app;
  - direct share shortcuts (Sharing Shortcuts), published from the collections, most recently used first.
- With a direct shortcut, the collection is known: the link goes out without a screen, with a simple confirmation message. This is the "single tap" path.
- The link is extracted from the shared text, written to the local queue, then sent by a background task with a network constraint and retries. The sheet closes right away, without waiting for the server.
- The sheet's list of collections comes from the local cache: it works without network.

### 6.3 Tracking and notifications

- After a send, and as long as some reels are `queued` or `downloading`, a background task rereads `/api/library` (frequently at first, then about every hour).
- Switch to `failed`: a local notification with the title or the link and the reason. Tapping the notification opens the collection.
- A link that could not be handed to the server after 24 h also triggers a notification. It stays in the queue.

### 6.4 Screens

- First launch: server address and token, with a connection test.
- Collections → grid of thumbnails (title below, status badge for in progress or failed, offline mark) → player.
- Player: video, title, play/pause, previous, next, toggle continuous / shuffle / loop on one reel. Persistent mini player at the bottom of the other screens.
- Long press on a thumbnail: rename, move, delete, open in Instagram, retry.
- Settings: server and token, copy on Wi-Fi only, space used, yt-dlp version and update button.

The visual details are left to the builder, in the spirit of Instagram's saved posts (3-column grid, vertical thumbnails).

### 6.5 Playback

- The play queue is the collection, starting from the tapped reel. End of the collection in continuous mode: starts over from the beginning.
- Source of a reel: the local file if it exists, otherwise the server stream with the token in a header.
- Only `ready` reels are in the queue. An unplayable reel (network down) is skipped after a short delay rather than blocking back-to-back playback.
- Pause when the headset is unplugged and during a call, resume following standard Android behaviour.

### 6.6 Offline

- Per collection, an "available offline" switch. A background task copies the missing `ready` reels and deletes the copies of reels removed or moved out of the collection.
- Copies in the app's private storage. Turning the option off deletes the collection's copies.
- The local cache of the library and the thumbnails remain viewable without network.

## 7. Batches

Those of the requirements document (§6), one implementation plan per batch, written just before tackling it.

Proposed change of order (to approve): do the deployment on the server right after batch 1, instead of keeping it for the end. Without it, during batches 2 to 4 the phone can only reach the PC, over HTTP and on the home Wi-Fi: no trial while walking outside is possible, even though that is the intended use. If the original order is kept, the app allows cleartext HTTP in its development build only.

The phone model and its Android version are to be specified before batch 2: they set the minimum targeted version and the battery-saving settings to check for background playback.

- Batch 1: starts with the yt-dlp trial without an account, in Docker, on real links provided by the user, copied from Instagram's Share button (they have a particular form that must be tested as is). On failure: stop and report.
- Batch 2: prerequisite, install Flutter and the Android SDK on the PC (absent today).
- Batch 3: starts with the player trial (§3.3).

## 8. Left to the builder

Internal code structure, exact schema of the app's local database, visual details, fine package choices, precise cadence of background tasks, exact shape of the JSON responses.
