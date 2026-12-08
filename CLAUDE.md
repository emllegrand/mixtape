# Mixtape

Android app for listening, screen off and back to back, to videos shared from Instagram, TikTok, Vimeo, YouTube or any site yt-dlp can read. The app downloads on the phone itself: there is no server. It is in French and English.

Two flavors of the same code: `full` (every site, connected accounts, yt-dlp updates itself; released as an APK on GitHub) and `play` (the Google Play edition: YouTube refused, no account sign-in, yt-dlp pinned to the version shipped in the APK, and no access to all the phone's videos: they are added through Android's photo picker and always copied in, see `PickedVideos.kt` and `hasVideoLibrary`). The README explains them ("Why two flavors"). There is no separate repo for Google Play: GPL-3 requires publishing the code of the `play` flavor anyway.

If a `CLAUDE.local.md` exists next to this file, it holds the maintainer's own setup and working notes: read it too.

## Where to find what

- `README.md`: the public presentation (design: `docs/superpowers/specs/2026-11-30-readme-design.md`). Never name competing apps in it. Its screenshots are in `fastlane/metadata/android/en-US/images/phoneScreenshots/`, all 1080×2226 without status or gesture bar; screenshot 6 shows Blender films, which must be credited wherever it appears. Its banner, download button and hero image are in `docs/readme/`; the hero image is made from screenshots 1, 2 and 4 by `docs/readme/hero.ps1` (run it again when they change). `docs/readme/badge-obtainium.png` is Obtainium's official badge (from its GPL-3 repo, padding trimmed); its link carries the app ID and the repo URL, to update if either changes. `docs/readme/demo.webp` is the looping demo in "How it works": a screen recording edited with FFmpeg (contacts blurred, status bar cropped), 320 px wide, 12 fps; keep it under about 5 MB.
- `site/`: the website (mymixtape.app), in English and French, for GitHub Pages: the home page, and the Install, Privacy and Questions pages (`/install/`, `/privacy/`, `/faq/`; `/fr/installer/`, `/fr/confidentialite/`, `/fr/faq/`). `node site/build.js` builds it into `site/dist` (git-ignored); `.github/workflows/pages.yml` does the same and deploys it. The home page's text is in `site/strings.js`, the other pages' in `site/pages.js` (keep both languages in step; the FAQ questions marked `home` also show on the home page), the look in `site/style.css`. The Archivo font is served from `site/assets/` (SIL Open Font License): the site loads nothing from Google. `site/screens.js` draws the two screens there is no screenshot for: the hidden side (never screenshot a real one) and a car's screen. The build also writes `404.html`, `robots.txt`, `sitemap.xml`, `llms.txt` and the Schema.org data in each page's head, all from the same texts, plus the IndexNow key file (`indexNowKey` in `site/build.js`): after each deploy, the workflow tells Bing and the other IndexNow engines that the pages changed. Visits are counted with GoatCounter (`stats` in `site/build.js`): no cookies, so no consent banner; the footer says so, and the download buttons are counted as the events `download-top`, `download-bottom` and `download-install`. Never add a tracker that needs consent. The download link, version, date, APK size and SHA-256 are in `release` at the top of `site/build.js`: update them at each release (`gh release view <tag> --json assets` gives the digest). The Install page also lists the signing certificate (`signing`, never changes) and the APK's permissions (in `pages.js`): check them against the APK when the manifest changes (`aapt dump permissions`). `node site/build.js --preview` makes the home page with both languages, to show before publishing.
- `app/`: the Flutter app, Android 14 and later. `app/README.md` describes the tools, how the code is organized and how Dart and Android talk to each other.
- `docs/superpowers/specs/2026-11-28-on-device-mode-design.md`: the current design. It is the reference for the architecture, not for the screens, which have changed since.
- `docs/superpowers/specs/2026-11-29-hidden-side-design.md`: the design of hidden playlists (the "hidden side", `face B` in French and in some identifiers).
- `docs/superpowers/specs/2026-11-30-connected-accounts-design.md`: the design of connected accounts, `full` flavor only.
- `docs/superpowers/specs/2026-11-29-play-queue-design.md` and `docs/superpowers/plans/2026-11-29-play-queue-part-1.md`: the play queue, design and plan.
- `docs/superpowers/specs/2026-11-30-add-from-phone-design.md` and `docs/superpowers/plans/2026-11-30-add-from-phone.md`: adding media already on the phone (moved into Mixtape or left in place, "linked"), design and plan.
- `docs/phone-checklist.md`: what has been checked on a real phone and what is left to try.
- `docs/logos/`, `docs/mockups/`: logo ideas and screen mockups in HTML. `docs/logos/mixtape.svg` is the chosen logo. Chosen among the mockups: `collection` no. 1 (cover), `launch` no. 1 (the wave rises), `tutorial` no. 2 ter A (caption inside the film, dark veil), `site-features` no. 3 (on the landing page: a line to drag between the home screen and the hidden side, and the phone plugged into the car's screen), `site-definition` no. 3 (on the landing page: a "What is Mixtape?" row opening the dark section, before "Why"), `site-h1` no. 2 (on the landing page: a bold line saying what the app is is the H1, above the slogan, which stays the big display text).
- `server/`: an old server (Python, FastAPI, Docker). **Unused by the app since 2026-11-28**, kept for a possible future backup feature. Do not connect it to the app without the maintainer's decision.
- `mixtape-requirements.md`, `docs/superpowers/specs/2026-11-27-mixtape-design.md`: the original need and the first design (app + server). Outdated for the architecture, useful for the intent.

## Rules not to break

- Mixtape signs in to an account only if the user connected it themselves in Settings → "Connected accounts", for the sites listed in `Accounts.kt` (Instagram, TikTok, Vimeo), and in the `full` flavor only. It never sees a username or password: only the session cookies are kept, in the app's private folder (`files/accounts/`), and they never leave it (no log, no Git). The session is used only if the download without an account was refused.
- The `play` flavor contains nothing of connected accounts: no screen, no code, no text. The Android code is in `android/app/src/full/`, the Dart code behind the `hasAccounts` constant. Never add a way to turn it on remotely. Check the APK after any change to this part (see "Commands").
- No share may be lost silently: every failure ends in a notification and stays visible in the app.
- The Android download code never reads the library: it receives a request and writes a result, which Dart files away. This boundary goes through files (`jobs/<id>/`), not direct calls, so that downloads work with the app closed.
- The location of a file in the visible folders (`Movies/Mixtape`, `Music/Mixtape`) is always the one MediaStore returns, never a computed path. Only exception: with the "Hide media from the gallery" setting, files go to `Movies/.Mixtape` and `Music/.Mixtape`, which MediaStore does not index; the app writes there directly (see `MediaFiles.kt`). A file that comes back out is republished through MediaStore.
- Nothing from a hidden playlist leaves the open hidden side: not its name, a title or a thumbnail, whether on the main side, in a notification, on the lock screen, in Android's share shortcuts or in a toast. Screens read `state.shown` (the library of the side on display), not `state.library`. Its files are always in the `.Mixtape` folders, except linked media, which stay where the user left them. Mixtape has no code of its own: the hidden side opens through the phone's unlock sheet.
- A linked media item (`linked`) is never moved or deleted from the phone by Mixtape, by any path: removing a link or deleting its playlist only deletes the link; moving the playlist to the hidden side, renaming it or turning on "Hide media from the gallery" does not touch the file. See `linked` in `library_service.dart`. A file is deleted from its original location only at the user's request ("Move into Mixtape"), and after the whole batch has been copied.
- The `play` flavor never downloads from YouTube and never updates yt-dlp. Both YouTube checks must stay: at share time, on the domain name; in the job, on the site yt-dlp recognized.
- The yt-dlp of the `play` flavor is the one shipped in the APK: its version and hash are in `android/app/ytdlp.properties`, the build downloads and verifies it (`FetchYtDlp` in `build.gradle.kts`), and `YtDlp.refreshBundled` refreshes the phone's copy after an app update. Changing it means editing that file and publishing on Google Play: if a site breaks, a new release is needed. The `full` flavor does not use that file, it updates itself.
- The GPL notice and the link to the source code are in Settings → About (`lib/ui/about_screen.dart`, `sourceCodeUrl`), with the link to the website's privacy page (`privacyPolicyUrl` in `strings.dart`), which Google Play requires inside the app. Keep them in both flavors.
- No secrets in Git (no `.env`, no Android keystore, no `key.properties`).
- The app is under GPL-3, because it embeds `youtubedl-android`. Distributing the APK requires publishing the source code.
- Out of scope: iOS, whole playlists from a site, live streams, DRM-protected sites.

## Commands

From `app/`, with Flutter, JDK 21 and the Android SDK on the PATH (see `app/README.md`):

- Analyze: `flutter analyze`
- Tests: `dart test`
- APK to install: `flutter build apk --release --flavor full --no-tree-shake-icons --target-platform android-arm64`
- Google Play flavor: same command with `--flavor play`
- Development build: `flutter build apk --debug --flavor full --target-platform android-arm64`
- Install: `adb install -r build\app\outputs\flutter-apk\app-full-release.apk`
- Mockups and logos: `node docs/serve.js` from the root, then `http://localhost:8765`
- Check the `play` flavor: after building it, search the APK (`classes.dex`, `lib/arm64-v8a/libapp.so`, `resources.arsc`) for the strings `AccountLoginActivity`, `accountLogin`, `accounts/login`, `sessionid`, `Connected accounts`. None may be there; all are in the `full` APK. Also check that `MANAGE_MEDIA` is not in the `play` manifest (`aapt dump permissions app-play-release.apk`, in the SDK's `build-tools`): it is only in `full`.

After every change to the app: analyze, tests, release build of both flavors.

## Pitfalls

- Flutter 3.50: Material comes from the `material_ui` package (`import 'package:material_ui/material_ui.dart'`), no more `package:flutter/material.dart`.
- Tests are pure Dart, run with `dart test` (never import Flutter in them, which limits tests to `lib/core/`): on Windows, Smart App Control can block `flutter_tester.exe`. For the same reason (`font-subset.exe`), release builds use `--no-tree-shake-icons`.
- A release build made "debuggable" crashes the Dart engine at startup. To read the app's private files through adb, install the debug build: with the same signing key, it installs on top without losing the library.
- Swiping the app away from recent apps does not stop the Dart engine: `AudioServiceActivity` keeps it alive for the player. So `main()` does not run again on reopening, and widget state survives. Whatever must happen "on opening" is triggered by going through `AppLifecycleState.detached` then `resumed` (see `_closed` in `lib/main.dart`).
- Tests assume French: `tr` (in `lib/l10n/strings.dart`) is in French as long as `useLanguage` has not been called. A test that switches to English must switch back to French at the end (`tearDown`).
- A flavor-dependent constant (`hasAccounts`) does remove the Dart code from the `play` APK; a plain `if (isPlayFlavor)` around a text is not enough to remove the text. For a `strings.dart` text specific to `full`, see `_accounts` in that file.
- The message `llvm-strip … libpython.zip.so: not recognized as a valid object file` during release builds is harmless: these are yt-dlp archives disguised as libraries.
- In the Claude Code terminal, an inline script (`node -e`, heredoc) containing apostrophes or backticks is often passed incorrectly. Write the script to a file, then run it. Same for a Dart or Kotlin file: create it with the write tool.

## Checking on a phone over the cable

- Simulate a share to a playlist: `adb shell am start -n com.intee.mixtape/.ShareActivity -a android.intent.action.SEND -t text/plain --es android.intent.extra.TEXT "<link>" --es android.intent.extra.shortcut.ID <collection id>`
- Follow a download: `adb logcat -s MixtapeDownload`
- See the files produced: `adb shell ls /sdcard/Movies/Mixtape/*/`
- Screenshots (`adb shell screencap -p /sdcard/c.png`, then `adb pull`) and simulated taps (`adb shell input tap x y`) let you go through the screens.

Anything not checked on a phone (layout, animations, playback) is verified only by analysis and the build. Say so as such in reports, stating what was seen and what was not, without claiming to have seen it.

## Conventions

- Everything in the repo is in English: code, comments, test names, log messages, documentation and commit messages. The only French is the app's own French text (see below).
- The app is in French and English: it follows the phone's language (French if the phone is in French, English otherwise), unless a language is chosen in Settings → "Language" (setting `language`, which notifications follow too). Every text shown to the user is written in both languages, in `app/lib/l10n/strings.dart` (accessed through `tr.`), or, for Android code, in `res/values/strings.xml` (English) and `res/values-fr/strings.xml`. Never hard-code text in a screen.
- In English: the private side is the "hidden side" ("Hidden side" at the start of a sentence; never "B-side", which doesn't say "private" in English, nor "A-side"), audio only = "audio only", playlist = "playlist". In French: « face B », « son seul », « playlist » (feminine).
- In the app, say "video" and not "reel", "audio only" for sound, and "playlist" and not "collection". Code and documentation keep `collection` (identifiers, JSON files, designs): only user-facing text says "playlist".
- The logo's amber (`amber` in `lib/app/theme.dart`) is the color of primary actions: play buttons, progress, floating buttons. Don't introduce another one for these roles.
- For a visual choice, propose mockups in `docs/mockups/` rather than deciding alone.
