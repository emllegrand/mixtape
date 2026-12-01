# Public README (English): design

Date: 2026-11-30. Short: what was decided with the author.

## Why

The app is under GPL-3: anyone who receives the APK must be able to get the code. The
repository will become public on GitHub, and developers will read it. The README must make
people want to install and try the app, describe its features, and show what sets Mixtape
apart from the other download apps built on yt-dlp.

## The author's decisions

- In English. Layout inspired by the two reference apps of the genre: centered header
  (logo, name, tagline, badges), screenshots in a grid of three, features as a list, then
  download, credits, license.
- The angle: Mixtape downloads **and** plays. It downloads from the same sites as the
  others (same engine, yt-dlp), then goes all the way to listening: playlists, screen off,
  back-to-back playback, Android Auto, hidden side.
- Competing apps are **never named**. Say "other apps" when needed.
- The face B is called "hidden side" in English.
- Nice screenshots, in English, taken on the Pixel.

## My choices (to correct if needed)

- Don't promise "downloads just as well": the others have settings Mixtape doesn't have
  (format, quality, whole playlists, yt-dlp commands). We say "same engine, same
  sites", which is true.
- Screenshots: a copy of the app under another ID (`com.intee.mixtape.demo`),
  empty library, filled with free films from the Blender Foundation (CC BY, credited
  in the README), status bar in demo mode. The author's library is not touched.
- Screenshot location: `fastlane/metadata/android/en-US/images/phoneScreenshots/`,
  the location F-Droid and IzzyOnDroid read, for later use.
- The README is at the root of the repository (`README.md`). Download links point
  to the GitHub releases of the future public repository, whose address is still to be set.
- No badges that don't exist yet (F-Droid, Play): license, Android 14+, release.

## Outside this work

- What becomes public in the repository (history, internal documents in French,
  `server/`): to decide before opening the repository.
- The Google Play listing.
