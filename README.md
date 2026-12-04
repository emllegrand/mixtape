<p align="center">
  <img src="docs/readme/banner.svg" width="100%" alt="Mixtape: your favorite videos, as a mixtape">
</p>

<p align="center">
  Share a video from any app. Mixtape downloads it, files it in a playlist,<br>
  and plays it back with the screen off, one after the other, even in the car.
</p>

<p align="center">
  <a href="../../releases/latest"><img src="docs/readme/download-button.svg" height="56" alt="Download the APK"></a>
</p>

<p align="center">
  <a href="#install"><img src="https://img.shields.io/badge/Android-14%2B-3DDC84?logo=android&logoColor=white" alt="Android 14+"></a>
  <a href="https://github.com/yt-dlp/yt-dlp"><img src="https://img.shields.io/badge/powered%20by-yt--dlp-ffb020" alt="Powered by yt-dlp"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue" alt="License: GPL-3.0"></a>
</p>

<p align="center">
  <img src="docs/readme/hero.png" width="92%" alt="A playlist, the home screen and the audio player">
</p>

Mixtape is a free, open-source Android app that saves videos from Instagram, TikTok, YouTube and 1000+ other sites into playlists on your phone. It plays them back to back, offline and with the screen off, as videos or as sound only. Everything is downloaded on the phone itself: no server, no account, no ads. Website: [mymixtape.app](https://mymixtape.app/) ([en français](https://mymixtape.app/fr/)).

## Why Mixtape

I had saved videos everywhere: a few playlists on Instagram, others on TikTok, more on YouTube. Each time I wanted to hear one, I had to open the right app, find the menu where it kept my saves and scroll down to the video. And most of them I listen to more than I watch, but the sound stopped as soon as the screen went off. I wanted all of it in one app, in playlists of my own that I could start in two taps and leave playing with the phone in my pocket. So I wrote Mixtape.

Downloader apps usually stop at the file: you end up with an MP4 somewhere in your gallery. Mixtape downloads from the same 1000+ sites, with the same engine (yt-dlp), and then plays what it downloaded. There is no account to create and no server: everything happens on your phone, without ads or tracking.

## How it works

<table>
  <tr>
    <td width="40%" valign="top">
      <img src="docs/readme/demo.webp" alt="A reel shared from Instagram to a playlist, downloaded, then still playing with the phone locked">
    </td>
    <td valign="middle">
      <h3>1. Share</h3>
      In Instagram, TikTok, YouTube or any other app, tap Share and pick a playlist: Mixtape puts them right in the share menu.
      <h3>2. It downloads</h3>
      In the background, even with the app closed. The video, or just its sound, lands straight in the playlist you picked.
      <h3>3. Lock the phone</h3>
      Press play and put the phone away. The playlist keeps going, one video after the other.
    </td>
  </tr>
</table>

## Features

### Download

- More than 1000 sites work, through [yt-dlp](https://github.com/yt-dlp/yt-dlp), which updates itself.
- You can keep only the sound of a video.
- For videos only members can see, you can connect an Instagram, TikTok or Vimeo account. You sign in on the site's own page, so Mixtape never sees your password. It keeps only the session, on your phone, and uses it only when a download is refused without it.
- A Wi-Fi only setting spares your data plan.

### Listen

- Each playlist has a cover: one of its videos, or an image of your own. You can give an audio track its own picture too.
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

Get the latest APK from the [Releases](../../releases/latest) page. You need Android 14 or later on a 64-bit phone (`arm64-v8a`). The app is in English and French.

Mixtape doesn't update itself. To be told about new versions, add this repository to [Obtainium](https://obtainium.imranr.dev), which installs and updates apps straight from their GitHub releases. You can also paste `https://github.com/emllegrand/mixtape` into Obtainium's "Add app" screen.

<p>
  <a href="https://apps.obtainium.imranr.dev/redirect?r=obtainium://app/%7B%22id%22%3A%22com.intee.mixtape%22%2C%22url%22%3A%22https%3A%2F%2Fgithub.com%2Femllegrand%2Fmixtape%22%2C%22author%22%3A%22emllegrand%22%2C%22name%22%3A%22Mixtape%22%7D"><img src="docs/readme/badge-obtainium.png" height="56" alt="Get it on Obtainium"></a>
  <br>
  <sub>The Obtainium badge only works on an Android phone with <a href="https://obtainium.imranr.dev">Obtainium</a> installed: tap it there.</sub>
</p>

> [!NOTE]
> Mixtape is young. It is used every day on a Pixel, but it hasn't met many other phones yet. If something breaks, please [open an issue](../../issues).

<details>
<summary><b>Build from source</b></summary>

<br>

Mixtape is a Flutter app with a Kotlin side for downloads, which run as Android background jobs so they survive the app being closed.

You need Flutter 3.50, JDK 21 and the Android SDK. From `app/`:

```sh
flutter pub get
dart test             # core logic tests (pure Dart)
flutter analyze
flutter build apk --release --flavor full --no-tree-shake-icons --target-platform android-arm64
```

[`app/README.md`](app/README.md) explains how the code is organized and how Dart and Android talk to each other.

</details>

<details>
<summary><b>Why two flavors</b></summary>

<br>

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

Everything else is shared: work on `full`, and whatever you change reaches both.

</details>

## Built with

[yt-dlp](https://github.com/yt-dlp/yt-dlp) for every download, [youtubedl-android](https://github.com/yausername/youtubedl-android) to bring it to Android with Python and FFmpeg, and [Flutter](https://flutter.dev), [media_kit](https://github.com/media-kit/media-kit), [audio_service](https://github.com/ryanheise/audio_service), [Riverpod](https://riverpod.dev) and [go_router](https://pub.dev/packages/go_router) for the app.

I built Mixtape with [Claude Code](https://www.anthropic.com/claude-code), Anthropic's AI coding tool. I decided what the app does and how it looks, and tested every version on my phone; Claude Code wrote most of the code. The design notes and plans it worked from are in [`docs/superpowers`](docs/superpowers).
## License

Mixtape is free software, released under the [GNU General Public License v3.0](LICENSE). Please download only what you have the right to keep, and respect the terms of the sites you use.
