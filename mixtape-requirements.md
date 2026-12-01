# Mixtape — requirements (v1)

## 1. The need

I save Instagram reels into collections (music, things that feel good to listen to) and I want to listen to them while walking. In Instagram, that is impractical:

- the screen has to stay on, so I can't put the phone in my pocket;
- playback doesn't continue: at the end of a reel, it stays stuck on "replay" and I have to scroll by hand.

Mixtape is a personal Android app that fixes this: I share a reel from Instagram to Mixtape, it is downloaded and kept on my home server, and I listen to it in a real player, screen off, with automatic continuous playback.

Single user: me. No accounts, no multi-user, no publishing on the Play Store.

## 2. How it works

1. In Instagram, I tap "Share" on a reel and choose Mixtape.
2. Mixtape shows a small screen on top of Instagram with my collections. I tap a collection (or create one) and it is sent.
3. The server on the server receives the link, downloads the video and its thumbnail, and stores everything in the collection's folder.
4. In Mixtape, the collection is shown as a grid of thumbnails. I start continuous playback or tap a specific reel.

Mixtape never logs in to my Instagram account: it only receives links. This is a deliberate choice, so that my account is never put at any risk.

## 3. v1 features

### 3.1 Adding by sharing

- Mixtape appears in the Android share menu for Instagram links.
- A collection picker screen, with the option to create a new collection from that screen.
- Android direct share shortcuts: my collections appear directly in the share menu, to add in a single gesture.
- Sending must work even if the server is temporarily unreachable: the link is queued and sent again later.
- If a download fails (reel deleted, private account, blocking), I get a notification. No reel must ever be lost silently.
- A link already in the collection is not downloaded a second time.

### 3.2 Library

- List of collections, then a grid of thumbnails per collection, in the spirit of Instagram's saved posts.
- Under each thumbnail: the title (by default the account name and the start of the caption), which I can rename.
- The thumbnail is the reel's own, or failing that a frame extracted from the video.
- Visible state for a reel that is downloading or has failed.

### 3.3 Playback

- Playback with the screen off and the app in the background. This is the heart of the product.
- Automatic continuation at the end of each reel.
- Modes: continuous, shuffle, repeat one reel in a loop.
- Controls on the lock screen, in the notification and on the headset (play/pause, next, previous).
- Tapping a thumbnail starts that reel, then playback continues through the collection.
- The video is kept and shown when the app is in the foreground; with the screen off, only the sound plays.
- Standard audio behaviour: pause when the headset is unplugged or during a call.

### 3.4 Offline

- By default, playback is streamed from the server.
- For each collection, an "available offline" option: its reels are copied automatically to the phone, including those added later.
- A copied reel is played from the phone, without network.
- The server remains the source of truth: if I lose my phone, I lose nothing.

### 3.5 Management

- Delete a reel.
- Move a reel to another collection.
- Rename a reel.
- Create, rename and delete a collection.
- Reopen the original reel in Instagram (the original link is kept).

## 4. Out of scope for v1

- No automatic import of my existing Instagram collections: I have about fifty reels, I will share them again by hand.
- No login to my Instagram account, so no reels from private accounts.
- No sources other than Instagram. Don't do anything that would prevent it later, but don't build it.
- No iOS, no web version, no PWA.

## 5. Stack and architecture

A single Git repository, with one folder for the server and one folder for the app.

### 5.1 Android app

- Flutter (latest stable version), Android only.
- Riverpod for state, go_router for navigation, as in my other apps.
- The rest (background audio/video player, local database, share reception) is for Claude Code to choose, favouring maintained and widely used packages.

### 5.2 Server

- A service in a Docker container, deployed on my home server with docker compose.
- Downloading with yt-dlp, thumbnails with ffmpeg if needed.
- Language and framework chosen by Claude Code: aim for the simplest to maintain, with no extra building block (no n8n, no external message queue).
- Disk storage: one folder per collection, containing the videos and thumbnails. Metadata (title, original link, date added, state) in a lightweight SQLite-type database.
- yt-dlp breaks regularly when Instagram changes: plan for a simple update, without rebuilding everything by hand.

### 5.3 Hosting

- Exposed over HTTPS behind a reverse proxy, for use at home and away from home.
- The web services there sit behind a browser single sign-on, which the mobile app cannot get through. Mixtape's API must therefore have its own authentication (a secret token entered once in the app) and must not be placed behind it.

### 5.4 Development

- Development and testing on my Windows 11 PC (Docker Desktop for the server), then deployment on the home server.
- The server must therefore run identically locally and on the home server, with the configuration in a .env file that is not versioned.

## 6. Breakdown into batches

Each batch must be testable end to end before moving on to the next.

1. Server only: receive a link, download the video and the thumbnail, store by collection, expose the playback API. Testable on my PC with real reel links.
2. App, sharing and collections: share reception, collection choice, direct share shortcuts, queue if the server is unreachable.
3. Library and player: thumbnail grid, screen-off playback, playback modes, lock screen and headset controls.
4. Offline, management and failure notifications.
5. Deployment on the home server.

Batch 1 starts by checking the riskiest point of the project: that yt-dlp does fetch public reels without any login to an Instagram account. If it doesn't, stop and tell me before going any further.

## 7. Success criteria

- I share a reel from Instagram in two gestures at most, and it appears in the right collection.
- I start a collection, lock the phone, put it in my pocket: the reels play one after another without me touching anything.
- I skip to the next one from my headset.
- A collection marked offline plays in airplane mode.
- A download failure warns me with a notification.

## 8. Open points

To be decided during brainstorming, by giving me a recommendation rather than a list of options:

- Subdomain name and app identifier.
- Video quality to keep (trade-off between size and rendering).
- Space limit for offline copies on the phone.
- Behaviour when I delete a collection that contains reels.
- How to install the app on my phone (direct APK).
