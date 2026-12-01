# Mixtape: everything on the phone

Design of 2026-11-28. Replaces, for the app, the design of 2026-11-27 (app + server on the server).

## Intent

Mixtape becomes a standalone app: you share a video from Instagram, TikTok, YouTube or any other site, the app downloads it itself on the phone, files it in a collection and plays it with the screen off, back to back. No more need for a server, so no more need for technical skills to use it.

Two audiences: the author (`full` flavor, YouTube included) and, eventually, everyone through Google Play (YouTube refused).

## Goals

- Sharing a link to Mixtape is enough: the video lands in the collection with no further tap, app open or closed.
- Choose, at each share, between the video and audio only.
- Find the files in a visible folder on the phone.
- Never lose a share silently: every failure ends in a notification.
- Keep what already works: collections, grid, screen-off player, back-to-back playback, rename, move, delete.

## Out of scope

- The server. The `server/` folder stays in the repository, as is and unused by the app. A backup sync to a server may come later; nothing is built for it now.
- Carrying over the videos currently on the development server (they are trials).
- Recovering the library after uninstalling: the files stay in the visible folder, but the reinstalled app doesn't pick them up.
- iOS, whole playlists, live streams, sites with protected content.
- Actually publishing on Google Play (listing, account, closed testing). Only the technical flavor is prepared.

## What would make this work a failure

- A share that disappears without a notification.
- Screen-off playback less reliable than today.
- A Play flavor that can, by some detour, download from YouTube.
- Dead server code left in the app.

## Constraints

- Android only, Flutter 3.50. `minSdk` goes from 29 to 34 (Android 14): it is the first version that offers "user-initiated data transfers", the only clean way to download for a long time with the app closed.
- yt-dlp embedded through `io.github.junkfood02.youtubedl-android` 0.18.1 (`library` and `ffmpeg`), validated by the throwaway trial on the `essai/ytdlp-telephone` branch: Instagram, TikTok and YouTube downloaded on a Pixel 11 Pro, Android 17.
- This library is under GPL-3: the distributed app is too, and its code must be published.
- It requires `android:extractNativeLibs="true"` and the legacy packaging of native libraries. It crashes if the code is shrunk without keep rules: write those rules, or failing that disable shrinking.
- Never an account, cookies or credentials for a site. Public links only.
- Smart App Control on the PC: tests in pure Dart (`dart test`), builds with `--no-tree-shake-icons`.
- The app will weigh about 107 MB on arm64 (48 MB more, 34 of them for FFmpeg).

## Approaches considered

1. **A "local server" behind the existing interface** (chosen on 2026-11-28, when a remote server was still an option). The app keeps its operations queue and its sync, and a second "server" runs them on the spot.
2. **The Python server run on the phone.** Rejected: dependencies missing from the embedded Python, process killed by Android in the background.
3. **A local library read and written directly by the screens.**

Since then, the server has left the scope. Approach 1 was only worthwhile to let two modes live side by side: without a server, it would leave in the app an operations queue, a snapshot and a sync that no longer sync anything. **So approach 3 is chosen**, which matches the request to clean up the code. What we keep from approach 1: IDs created by the phone (UUIDs), which will allow a backup to a server later without renaming anything.

## Overview

Two halves, with a clean boundary:

- **Dart** holds the library (collections, videos, titles, order), the screens and the player.
- **Kotlin** downloads: it receives a request, runs yt-dlp, files the file in the visible folder, retries on failure, and notifies if the failure is final.

They talk through files in the app's private folder, not through direct calls. Reason: downloading must work with the app closed, without a Dart engine.

### The library (Dart)

A `library/` folder in private storage:

- `collections/<id>.json`: name, dates.
- `items/<id>.json`: collection, original link, site, ID on the site, title, custom title or not, author, caption, duration, size, audio only or not, file location, thumbnail, state, failure reason, dates.

One file per object, written by atomic replacement. Two Dart engines can write at the same time (the app and the share screen), in the same process: a classic file lock doesn't keep them apart. Every change is therefore made under a lock taken by exclusively creating a file (`library/.lock`), broken if it is more than ten seconds old.

Each collection keeps the name of its visible folder (`folder`), computed on creation and on rename: forbidden characters replaced, 60 characters at most, suffix "(2)" if another folder already has that name, ignoring case.

States of a video: `queued`, `downloading`, `ready`, `failed`. Duplicates no longer create an entry: see "Duplicates".

### Downloading (Kotlin)

One system job per video, of the "user-initiated data transfer" type (JobScheduler, Android 14), with a progress notification. It is always scheduled while a Mixtape screen is visible (share sheet or app), a condition required by Android; retries are then handled by the system. Downloads run one at a time, but a video waiting for a retry or for Wi-Fi doesn't block the next ones. If Android refuses this type of job, fall back on an ordinary job (ten minutes at most).

- **Request**: Dart asks Kotlin to schedule the job (link, audio only, collection folder); Kotlin writes `jobs/<id>/request.json`. Constraint: network available, or Wi-Fi only if the setting is on.
- **Work**: extracting the information, checks (a single video, not a live stream, site allowed by the flavor), download into a private working folder, then publishing into the visible folder.
- **Progress**: `jobs/<id>/state.json` (in progress, percentage). The open app shows it.
- **Result**: `jobs/<id>/result.json`, either success (location, site, ID, title, author, caption, duration, size, thumbnail) or failure (reason, message).
- **Pickup by Dart**: on opening, on returning to the foreground and every few seconds while the app is visible, Dart reads the results, updates the library under the lock and deletes the `jobs/<id>` folder. This is where changes that happened during the download are settled: video deleted (the file is deleted), moved or collection renamed (the file is moved), duplicate (the file is deleted and the entry removed). Kotlin never reads the library.
- **Lost jobs**: on opening, any pending video with no scheduled job and no result is rescheduled.
- **Deleting a video in progress**: the job is cancelled.

Requested format: 720p at most, MP4. Audio only: best audio track, converted to M4A. Thumbnail as JPEG, kept in private storage (it must not show up in the gallery).

Default title: the site's own if it has a real one, otherwise "author — start of the caption" (Instagram's case). Same rule as the current server.

### Failure reasons and retries

Taken from the server (`server/app/ytdlp.py`, to port to Kotlin with its tests):

| Reason | Examples | Next |
|---|---|---|
| `network` | timeout, truncated response, name not found | retries |
| `blocked` | login required, throttling, country | retries |
| `unavailable` | deleted, not found | immediate failure |
| `unsupported` | no video, several media, live stream, site refused, protected content | immediate failure |
| `storage` | not enough space | immediate failure |
| `unknown` | everything else | yt-dlp update then one retry (`full` flavor), immediate failure (Play flavor) |

No maximum duration or size. Retries: three, spaced by the system (increasing delay starting at one minute). The trial showed about one transient failure in three on a mobile connection: retries are essential.

Final failure: Kotlin shows a "Video not downloaded" notification with the reason in plain words; tapping it opens the collection. The video stays in the grid, marked as failed, with "Retry" and "Delete".

### Visible folder

- Videos: `Movies/Mixtape/<collection name>/`
- Sounds: `Music/Mixtape/<collection name>/`
- File name: `<site>-<id>.mp4` or `.m4a`.

Writing through MediaStore. Files created by this installation of the app belong to it: it reads, moves and deletes them without a permission or a question to the user. This is not true of files from a previous installation or from the other flavor: if the name is already taken, Android renames the new file ("name (1).mp4"). The recorded location is therefore always the one MediaStore returns, never a computed path.

- Renaming a collection renames its folder.
- Moving a video moves its file.
- Deleting a video deletes its file, after the confirmation already in place. No trash: the choice "move elsewhere or delete everything" is still offered for a non-empty collection.
- A file deleted by hand from another app: the video is marked as failed ("file not found") when the app notices, with "Retry" which downloads it again.

The videos show up in the phone's gallery. This is accepted: it is the price of the visible folder.

### Duplicates

Same video, same collection, same form (video or audio): the second share is ignored, with the message "Already in this collection". For Instagram, the ID can be read from the link, so the duplicate is seen at share time. For other sites, it is only known after the download: when picking up the result, Dart deletes the extra file and removes the entry. One download is wasted in this rare case, in exchange for a simple boundary.

The same video in two collections, or as video and as audio in the same one, is allowed.

### Sharing

The sheet on top of the source app stays the same, with an "Audio only" switch above the list. It is off every time it opens.

Direct share shortcuts (a collection in Android's top row) don't show the sheet: they add as video. For audio only, go through the Mixtape icon.

On confirming, the share screen writes the pending video into the library, writes the request, schedules the job, shows "Added to …" and closes. If the link is refused outright (not a public link, YouTube in the Play flavor), the message says so right away and nothing is created.

### Player

Unchanged, except for three details: it plays files on the phone rather than a stream; an audio-only item shows its thumbnail as a cover; "Open the original" opens the original link.

### Settings

- "Download on Wi-Fi only", off by default.
- yt-dlp version, and "Update" (`full` flavor).
- Space used.

Removed: server address, token, "Available offline", the first-launch screen.

### Updating yt-dlp

- **`full` flavor**: at most once a day, at the start of a download job; and once more after an `unknown` failure. Manual button in Settings.
- **Play flavor**: never. yt-dlp is the one shipped in the app.

## The two flavors

Same code, two Android flavors:

| | `full` | `play` |
|---|---|---|
| App ID | `com.intee.mixtape` | `com.intee.mixtape.play` |
| YouTube | accepted | refused |
| yt-dlp update | yes | no |
| Distribution | direct APK | Google Play, later |

In the Play flavor, YouTube is refused in two places: at share time, on the domain name (`youtube.com`, `youtu.be`, `youtube-nocookie.com` and their subdomains), and in the job, on the site recognized by yt-dlp after extraction, so that a disguised link doesn't get through.

## Cleaning up the app

Removed: the server's HTTP client, the operations queue and the snapshot, the sync, the offline copies, the server settings screen, the integration test against the server, the permission for cleartext HTTP, and the packages no longer used (`dio`, `cached_network_image`, and `connectivity_plus`, `workmanager`, `flutter_local_notifications` if nothing calls them any more).

The Kotlin code (sharing, shortcuts, and now downloading) stays in the app and is wired by hand to both engines (app and share), as today. There is no longer a Dart background-task engine.

Documentation: `CLAUDE.md`, `app/README.md` and the list of checks on the phone are rewritten for this mode. The rules "the server is the source of truth" and "the API has its own token" leave `CLAUDE.md`.

## Decisions made by the designer (to correct if needed)

- Approach 3 rather than 1, for the reason given above.
- `server/` kept as is in the repository.
- No trash on the phone.
- Direct share shortcuts: always as video.
- "Audio only" switch off every time it opens.
- Wi-Fi only: off by default.
- Failure notifications shown by Kotlin, not by Dart.
- `minSdk` 34, "user-initiated" jobs rather than WorkManager, deduplication on the Dart side: decisions made after the independent review of 2026-11-28, which found three technical errors in the first version (foreground service refused in the background, file lock ineffective within a single process, file ownership limited to the installation).
- The app currently installed on the Pixel will be replaced; its trial data is lost.

## Left to the implementer

- The exact split of Dart and Kotlin files, the names, the precise shape of the JSON files.
- The mechanics of the lock and of picking up results.
- The code-shrinking rules for the embedded library.
- The details of the progress notification.

## Order of work

1. Local library in Dart, with its tests, and cleanup of everything that talks to the server.
2. Kotlin download plugin: job, yt-dlp, visible folder, retries, failure notification. First thing to check on the Pixel: a share with the app closed goes through.
3. Wiring: sharing with "Audio only", grid, player, settings.
4. The two flavors, code-shrinking rules, GPL-3 license in the repository.

Each step is checked on the Pixel before the next.

## Found during implementation (2026-11-28)

- Android accepts the "user-initiated" job even with the phone locked, when it is scheduled by the share screen. The fallback on an ordinary job was not needed during the trials.
- Code shrinking works with the rules in `app/android/app/proguard-rules.pro`: no need to disable it.
- The APK weighs 68 MB, not 107: native libraries are compressed in it, which embedded yt-dlp requires anyway.
- Duration is missing from Instagram's information: it is read from the downloaded file.
- The failure notification opens the collection thanks to its ID, added to the download request.
- A non-existent Instagram link is classed "refused by the site" and not "deleted": without an account, Instagram answers the same thing in both cases. It is therefore retried three times before failing.
- Not done: playback and the screens were not looked at, as the phone was locked during implementation.
