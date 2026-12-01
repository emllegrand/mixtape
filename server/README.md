# Mixtape server

Receives video links (Instagram, TikTok, YouTube and any site yt-dlp can read), downloads them with yt-dlp, files them by collection and serves them to the app.

## Run locally

```sh
cp .env.example .env        # then fill in MIXTAPE_TOKEN
docker compose up -d --build
curl http://localhost:8000/api/health
```

The data goes into `./data`: `mixtape.db`, `collections/<collection>/`, `.trash/`, `yt-dlp/`.

## Test

```sh
docker compose build server
docker compose run --rm server pytest
```

The tests never touch the network. For a real end-to-end run (real requests to Instagram), with the server running:

```sh
docker compose exec server sh scripts/smoke.sh "https://www.instagram.com/reel/XXXX/"
```

## yt-dlp

yt-dlp lives in the data volume, not in the image. It updates itself:

- when the container starts (so `docker compose restart server` is enough);
- once a day;
- on its own after an extraction failure, before trying again;
- on demand: `curl -X POST -H "Authorization: Bearer $MIXTAPE_TOKEN" http://localhost:8000/api/admin/ytdlp/update`.

The version in use shows in `GET /api/health` (with the token).

## API

Every route requires `Authorization: Bearer <token>`, except `GET /api/health`.

| Route | Purpose |
|---|---|
| `GET /api/health` | Status; with the token: yt-dlp version and counters |
| `GET /api/library` | Collections and reels, with `ETag` |
| `PUT /api/collections/{id}` `{name}` | Create or rename |
| `DELETE /api/collections/{id}?move_to={id}` | Delete, moving the reels first if `move_to` |
| `PUT /api/items/{id}` `{url, collection_id}` | Add a link (201 created, 200 already there or duplicate) |
| `PATCH /api/items/{id}` `{title?, collection_id?}` | Rename, move (409 if already present in the destination) |
| `DELETE /api/items/{id}` | Delete (trash) |
| `POST /api/items/{id}/retry` | Retry a failure |
| `GET /api/items/{id}/media` | MP4 video, range requests accepted |
| `GET /api/items/{id}/thumbnail` | JPEG thumbnail |
| `POST /api/admin/ytdlp/update` | Update yt-dlp |

Ids are UUIDs chosen by the app: any creation can be replayed without creating a duplicate. Dates are in milliseconds since 1970.

States of a reel: `queued`, `downloading`, `ready`, `failed`, `duplicate`. Failure reasons: `unavailable`, `blocked`, `unsupported`, `network`, `unknown`.
