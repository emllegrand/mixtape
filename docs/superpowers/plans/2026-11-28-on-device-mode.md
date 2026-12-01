# Plan: everything on the phone

Design: `docs/superpowers/specs/2026-11-28-on-device-mode-design.md`. Carried out within the session, in verified steps.

## Contract between Dart and Kotlin

The app's private folder (`filesDir`):

- `library/collections/<id>.json`, `library/items/<id>.json`: written by Dart only.
- `jobs/<id>/request.json`, `state.json`, `result.json`: written by Kotlin, read and deleted by Dart.
- `thumbs/<id>.jpg`: written by Kotlin.

Channel `mixtape/platform`: `getShare`, `toast`, `finish`, `setShortcuts`, `enqueueDownload`, `cancelDownload`, `pendingDownloads`, `moveMedia`, `deleteMedia`, `ytdlpVersion`, `updateYtdlp`, `takeLaunchCollection`, `requestNotifications`.

## Steps

1. **Dart core** (`lib/core/`): `models.dart`, `links.dart`, `library_store.dart` (JSON files under a lock), `library_service.dart` (user actions, picking up results, duplicates, lost jobs) behind two interfaces (`Downloader`, `MediaFiles`). `dart test` tests with test doubles.
2. **Cleanup**: removal of `api.dart`, `ops.dart`, `store.dart`, `sync.dart`, `offline.dart`, `actions.dart`, `background.dart`, `platform/notifications.dart`, `ui/setup_screen.dart`, the related tests and the packages no longer needed.
3. **Kotlin**: `DownloadJobService` (user-initiated job, yt-dlp, retries, notification), `Downloads` (scheduling), `MediaFiles` (MediaStore), `Errors` (classification), wiring of the channel. `minSdk` 34, flavors `full` and `play`.
4. **Screens**: sharing with "Audio only", grid with progress, player on files, settings.
5. **Check on the Pixel**: sharing with the app closed, the three sites, audio only, rename, move, delete, failure and notification, screen-off playback.
6. **Documentation**: `CLAUDE.md`, `app/README.md`, checklist, GPL-3 licence.
