<div align="center">

<img src="docs/logos/mixtape.svg" width="140" height="140" alt="Mixtape logo">

# Mixtape

### Your favorite videos, as a mixtape.

Share a video from any app. Mixtape downloads it, files it in a playlist,<br>
and plays it back with the screen off, one after the other, even in the car.

[![Android 14+](https://img.shields.io/badge/Android-14%2B-3DDC84?logo=android&logoColor=white)](#install)
[![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)](#build-from-source)
[![Powered by yt-dlp](https://img.shields.io/badge/powered%20by-yt--dlp-ffb020)](https://github.com/yt-dlp/yt-dlp)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)](LICENSE)

</div>

## Why Mixtape

I had saved videos everywhere: a few playlists on Instagram, others on TikTok, more on YouTube. Each time I wanted to hear one, I had to open the right app, find the menu where it kept my saves and scroll down to the video. And most of them I listen to more than I watch, but the sound stopped as soon as the screen went off. I wanted all of it in one app, in playlists of my own that I could start in two taps and leave playing with the phone in my pocket. So I wrote Mixtape.

Downloader apps usually stop at the file: you end up with an MP4 somewhere in your gallery. Mixtape downloads from the same 1000+ sites, with the same engine (yt-dlp), and then plays what it downloaded. Every video goes into a playlist with a cover. Press play, lock the phone, and it moves on from one video to the next. I use it for music clips, talks and live sessions, and for the reels I saved and never watched again.

There is no account to create and no server: everything happens on your phone, without ads or tracking. The app is in English and French: it follows your phone's language unless you pick one in Settings.

## Screenshots

<div align="center">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/1.png" width="30%" alt="Home: your mixtapes">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/2.png" width="30%" alt="A playlist">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/3.png" width="30%" alt="The video player">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/4.png" width="30%" alt="Audio only, screen off">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/5.png" width="30%" alt="Share, pick a playlist">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/6.png" width="30%" alt="A mixtape received from a friend">
</div>

## Features

### Download

- Tap Share in Instagram, TikTok, YouTube or any other app, then pick Mixtape and a playlist. You don't have to copy the link or open the app.
- More than 1000 sites work, through [yt-dlp](https://github.com/yt-dlp/yt-dlp), which updates itself.
- You can keep only the sound of a video.
- Downloads keep running with the app closed and retry on their own. If a video can't be fetched, a notification tells you why.
- For videos only members can see, you can connect an Instagram, TikTok or Vimeo account. You sign in on the site's own page, so Mixtape never sees your password. It keeps only the session, on your phone, and uses it only when a download is refused without it.
- A Wi-Fi only setting spares your data plan.

### Listen

- Each playlist has a cover: one of its videos, or an image of your own. You can give an audio track its own picture too.
- Lock your phone and the playlist keeps playing, one video after the other.
- The home screen puts your last playlist up front, at the video you stopped on.
- In the player, tap to pause, double-tap to skip ten seconds and swipe to go to the next video. There is a shuffle mode and a repeat-one mode.
- Audio tracks get their own screen, with a round cover and a progress ring instead of a black screen.
- Your playlists show up in Android Auto.

### The hidden side - Privacy and your files

- The hidden side is a second set of playlists, locked behind your fingerprint. What you put there disappears from the home screen, the share menu, the gallery and the notifications. To open it, long-press the logo.
- A setting keeps your downloads out of the gallery and out of other apps.
- You can add videos and sounds that are already on your phone, either by moving them into Mixtape or by leaving them where they are and linking them. Mixtape never moves or deletes a linked file.

### Sending a mixtape

You can send a playlist to a friend through any messaging app. Mixtape writes a plain message with the links, in order. If your friend has Mixtape, they share that message to it and get the same playlist, downloaded in order. If not, they still get the links.

## Install

Get the latest APK from the [Releases](../../releases/latest) page.

Requirements: Android 14 or later, 64-bit phone (`arm64-v8a`).

> [!NOTE]
> Mixtape is young. It is used every day on a Pixel, but it hasn't met many other phones yet. If something breaks, please [open an issue](../../issues).

## Build from source

Mixtape is a Flutter app with a Kotlin side for downloads, which run as Android background jobs so they survive the app being closed.

You need Flutter 3.50, JDK 21 and the Android SDK. From `app/`:

```sh
flutter pub get
dart test             # core logic tests (pure Dart)
flutter analyze
flutter build apk --release --flavor full --no-tree-shake-icons --target-platform android-arm64
```

### Why two flavors

The app comes in two flavors, built from the same code. `full` is the app released here. `play` is the edition for Google Play, which has its own rules: no downloads from YouTube, and no code fetched from outside the store, so yt-dlp can't update itself there.

| | `full` | `play` |
|---|---|---|
| Sites | Every site yt-dlp supports | YouTube refused, checked twice: when the link is shared, and again once yt-dlp has recognized the site |
| yt-dlp | Checks for a new version once a day, and on demand in Settings | The version pinned in `app/android/app/ytdlp.properties`, downloaded and verified at build time, shipped in the APK |
| Connected accounts | Yes | Not in the APK at all |

Where the differences live:

- `app/android/app/build.gradle.kts`: the two flavors and their switches (`BLOCK_YOUTUBE`, `YTDLP_UPDATE`, `YTDLP_BUNDLED`).
- `app/android/app/src/full/`: the Android side of connected accounts. `src/play/` holds an empty stand-in with the same name.
- `app/lib/app/env.dart`: `isPlayFlavor`, and the `hasAccounts` constant, which lets the Dart compiler drop the accounts code from the `play` build.

Everything else is shared. If you want to fork Mixtape or contribute, work on `full`: whatever you change reaches both.

[`app/README.md`](app/README.md) explains how the code is organized and how Dart and Android talk to each other.

## Built with

- [yt-dlp](https://github.com/yt-dlp/yt-dlp), the engine behind every download
- [youtubedl-android](https://github.com/yausername/youtubedl-android), which brings yt-dlp, Python and FFmpeg to Android
- [Flutter](https://flutter.dev), [media_kit](https://github.com/media-kit/media-kit), [audio_service](https://github.com/ryanheise/audio_service), [Riverpod](https://riverpod.dev) and [go_router](https://pub.dev/packages/go_router)

The last screenshot shows open movies by the [Blender Foundation](https://studio.blender.org/films/) (*Cosmos Laundromat*, *Coffee Run*, *Agent 327*), released under Creative Commons Attribution licenses.

## License

Mixtape is free software, released under the [GNU General Public License v3.0](LICENSE).

Please download only what you have the right to keep, and respect the terms of the sites you use.
