<div align="center">

<img src="docs/logos/mixtape.svg" width="140" height="140" alt="Mixtape logo">

# Mixtape

### Your favorite videos, as a mixtape.

Share a video from any app. Mixtape downloads it, files it in a playlist,<br>
and plays it back with the screen off, one after the other, even in the car.

[![Android 14+](https://img.shields.io/badge/Android-14%2B-3DDC84?logo=android&logoColor=white)](#-download)
[![Flutter](https://img.shields.io/badge/Flutter-3.50-02569B?logo=flutter&logoColor=white)](#-build-from-source)
[![Powered by yt-dlp](https://img.shields.io/badge/powered%20by-yt--dlp-ffb020)](https://github.com/yt-dlp/yt-dlp)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue)](LICENSE)

</div>

## 🎧 Why Mixtape

Most downloader apps stop at the file. You get an MP4 somewhere in your gallery, and the rest is up to you.

Mixtape goes all the way. It downloads from the same 1000+ sites, with the same engine, and then it does what you actually wanted: it **plays**. Every video lands in a playlist with a cover. Press play, lock your phone, and it keeps going from one video to the next. Music clips, talks, live sessions, the reels you saved and never watched again: they become something you listen to.

No sign-up, no server, no ads, no tracking. Everything happens on your phone.

## 📱 Screenshots

<div align="center">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/1.png" width="30%" alt="Home: your mixtapes">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/2.png" width="30%" alt="A playlist">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/3.png" width="30%" alt="The video player">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/4.png" width="30%" alt="Audio only, screen off">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/5.png" width="30%" alt="Share, pick a playlist">
  <img src="fastlane/metadata/android/en-US/images/phoneScreenshots/6.png" width="30%" alt="A mixtape received from a friend">
</div>

## ✨ Features

### ⬇️ Download

- **Share, and you're done.** Tap Share in Instagram, TikTok, YouTube or any other app, pick Mixtape, pick a playlist. No copy-paste, no need to open the app.
- **1000+ sites**, through [yt-dlp](https://github.com/yt-dlp/yt-dlp), which keeps itself up to date.
- **Audio only** when you only want the sound.
- **Downloads keep running with the app closed**, retry on their own, and never fail silently: if a video can't be fetched, you get a notification and the reason.
- **Connected accounts** for Instagram, TikTok and Vimeo, for videos only members can see. You sign in on the site's own page: Mixtape never sees your password, keeps only the session on your phone, and uses it only when a download is refused without it.
- **Wi-Fi only** if you want to spare your data plan.

### ▶️ Listen

- **Playlists with covers**: pick any video as the cover, or your own image.
- **Screen off, back to back.** Lock your phone, the playlist keeps playing, one video after the other.
- **Pick up where you left off**: the home screen puts your last playlist up front, at the video you stopped on.
- **A player made for it**: tap to pause, double-tap to skip ten seconds, swipe to the next video. Shuffle and repeat one.
- **A scene of its own for audio**: a round cover and a progress ring instead of a black screen.
- **Android Auto**: your playlists are in the car.

### 🔒 Keep it yours

- **The hidden side.** Some playlists are nobody's business. Move them to the hidden side: they disappear from the home screen, the share menu, the gallery and the notifications. Long-press the logo and use your fingerprint to open it.
- **Hide from the gallery**: keep your downloads out of the gallery and other apps altogether.
- **Add what's already on your phone**: move videos and sounds into Mixtape, or leave them where they are and just link them. A linked file is never moved or deleted.

### 💌 Share the love

- **Send a mixtape to a friend.** Mixtape sends the list of links in a plain message, through any messaging app. If your friend has Mixtape, it rebuilds the playlist and downloads it, in the same order. If not, it's still a list of links.
- **English and French**, following your phone or your choice.

## ⬇ Download

Get the latest APK from the [**Releases**](../../releases/latest) page.

Requirements: Android 14 or later, 64-bit phone (`arm64-v8a`).

> [!NOTE]
> Mixtape is young. It is used every day on a Pixel, but it hasn't met many other phones yet. If something breaks, please [open an issue](../../issues).

## 🛠 Build from source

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

## 🧱 Built with

- [yt-dlp](https://github.com/yt-dlp/yt-dlp), the engine behind every download
- [youtubedl-android](https://github.com/yausername/youtubedl-android), which brings yt-dlp, Python and FFmpeg to Android
- [Flutter](https://flutter.dev), [media_kit](https://github.com/media-kit/media-kit), [audio_service](https://github.com/ryanheise/audio_service), [Riverpod](https://riverpod.dev) and [go_router](https://pub.dev/packages/go_router)

The screenshots show open movies by the [Blender Foundation](https://studio.blender.org/films/) (*Cosmos Laundromat*, *Spring*, *Sintel*, *Tears of Steel*, *Big Buck Bunny*, *Elephants Dream*, *Coffee Run*, *Wing It!*, *Agent 327*), released under Creative Commons Attribution licenses.

## 📃 License

Mixtape is free software, released under the [GNU General Public License v3.0](LICENSE).

Please download only what you have the right to keep, and respect the terms of the sites you use.
