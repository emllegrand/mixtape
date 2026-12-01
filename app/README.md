# Mixtape app (Android)

Flutter app, Android 14 and later. It receives links shared from Instagram, TikTok, YouTube or any other site, downloads the video (or the audio only) itself on the phone with a bundled yt-dlp, and plays the collections with the screen off.

There is no server. The repo's `server/` folder is no longer used by the app.

## Tools

- Flutter 3.50.1
- JDK 21 (Temurin)
- Android SDK (platforms, build-tools, adb)

If they are not on your PATH, for example installed under `%USERPROFILE%\dev`, in PowerShell, before any command:

```powershell
$env:JAVA_HOME = "$env:USERPROFILE\dev\jdk"
$env:ANDROID_HOME = "$env:USERPROFILE\dev\android-sdk"
$env:Path = "$env:USERPROFILE\dev\flutter\bin;$env:USERPROFILE\dev\jdk\bin;$env:ANDROID_HOME\platform-tools;$env:Path"
```

## Checking

```powershell
flutter analyze
dart test
```

`dart test` rather than `flutter test`: Windows application control (Smart App Control) can block Flutter's test executable. The tests cover the pure Dart logic (`lib/core/`). The Android code has no automated tests: it is checked on a phone, see `docs/phone-checklist.md`.

## The two flavors

| | `full` | `play` |
|---|---|---|
| Android id | `com.intee.mixtape` | `com.intee.mixtape.play` |
| YouTube | accepted | refused |
| yt-dlp updated by the app | yes | no |
| Connected accounts (Instagram, TikTok, Vimeo) | yes | absent from the APK |
| Use | APK handed out directly | Google Play, later |

Both install side by side on the same phone.

## Building

```powershell
# Build to install (optimized)
flutter build apk --release --flavor full --no-tree-shake-icons --target-platform android-arm64

# Google Play flavor
flutter build apk --release --flavor play --no-tree-shake-icons --target-platform android-arm64

# Development build: the only one whose private files adb can read
flutter build apk --debug --flavor full --target-platform android-arm64
```

Output: `build\app\outputs\flutter-apk\app-full-release.apk` (about 68 MB), `app-play-release.apk`, `app-full-debug.apk`.

`--no-tree-shake-icons` is required on this PC: Smart App Control blocks the Flutter tool that slims down icon fonts.

## Installing on the phone

1. On the phone: Settings → About phone → tap "Build number" seven times, then Settings → System → Developer options → turn on "USB debugging".
2. Plug the phone in over USB and accept the authorization prompt.
3. `adb install -r build\app\outputs\flutter-apk\app-full-release.apk`

Without a cable: copy the APK to the phone and open it (you will have to allow installing from that source).

The release and debug builds are signed with the same key: one installs over the other without uninstalling, so without losing the library.

## Signing key

`android\mixtape-release.jks` and `android\key.properties` sign the APK. They are not in Git. **Back them up**: without them, a future version can't be installed over the current one. The app would have to be uninstalled, which erases its library (the files stay in `Movies/Mixtape` and `Music/Mixtape`, but the reinstalled app doesn't pick them up).

## Code layout

- `lib/core/`: pure Dart logic, tested.
  - `models.dart`: collections, videos, folder names, titles.
  - `links.dart`: recognizing shared links.
  - `library_store.dart`: the library on disk, one JSON file per object, under a lock.
  - `library_service.dart`: the actions (add, rename, move, delete, retry) and picking up finished downloads. Also adds media already on the phone, moved into Mixtape or left in place (linked media items, which Mixtape never moves or deletes). Talks to Android through three interfaces, `Downloader`, `MediaFiles` and `LocalMedia`.
  - `local_media.dart`: files already on the phone (`LocalFile`, `LocalFolder`), the `LocalMedia` interface, the report of an add, and the logic of the picker screen (selection, groups by date, thumbnails).
  - `face_b_guard.dart`: when the hidden side closes around an Android dialog opened by the app (permission, delete approval).
- `lib/app/`: opening the library, Riverpod state.
- `lib/platform/bridge.dart`: `mixtape/platform` channel to the Android code.
- `lib/l10n/strings.dart`: all the texts, in French and English. The app follows the phone's language. Pure Dart, so usable from `lib/core/`.
- `lib/core/accounts.dart`: when to offer to sign in to a site for a failed video.
- `lib/share/`: the share sheet, with the "Audio only" switch. It runs in its own Flutter engine (`ShareActivity`).
- `lib/player/`: player (media_kit) driven by audio_service.
- `lib/ui/`: screens. For adding from the phone: `add_local.dart` (the screen for picking videos and sounds, by folder) and `add_flow.dart` (the flow, from picking the files to the final message, with the "Move into Mixtape" or "Leave in place" choice).
- `android/app/src/main/kotlin/`:
  - `DownloadJobService.kt`: downloads a video, app open or closed.
  - `Downloads.kt`: scheduling downloads, notifications.
  - `YtDlp.kt`: bundled yt-dlp, error classification.
  - `MediaFiles.kt`: visible folder, through MediaStore; hidden folder (`Movies/.Mixtape`) when the "Hide media from the gallery" setting is checked. Only moves and deletes what is in the `Mixtape` and `.Mixtape` folders.
  - `LocalMedia.kt`: videos and sounds already on the phone. Access (media read permissions, Android 14 partial access), folders and files read from MediaStore, thumbnails, copy into a collection's folder, and deleting the originals through Android's confirmation dialog (or without it with "Media management", `full` flavor). Never reads the library.
  - `Lock.kt`: the door to the hidden side, that is the system unlock sheet (fingerprint, otherwise the phone passcode).
  - `Restore.kt`: restores a library staged in `files/restore/` (records, thumbnails, media files), for example when moving from an install under another application ID. Runs at startup, only into an empty library; the media files are published again so that this install owns them.
  - `PlatformChannel.kt`, `ShareActivity.kt`, `Shortcuts.kt`, `MainActivity.kt`.
- `android/app/src/full/`: connected accounts, which only the `full` flavor contains. `Accounts.kt` (list of sites, session files) and `AccountLoginActivity.kt` (the site's login page, in a WebView). `android/app/src/play/kotlin/…/Accounts.kt` is its empty counterpart.
- `android/app/src/main/res/values/strings.xml` and `values-fr/strings.xml`: the texts of the Android code (notifications, unlock sheet).

## How Dart and Android talk

Through files in the app's private folder, so that downloading works with the app closed, without a Dart engine:

- `library/`: the library. Written by Dart only.
- `jobs/<id>/`: `request.json` (the request), `state.json` (the progress), `result.json` (the result). Written by Android. Dart reads the result, updates the library and deletes the folder, when the app opens then every two seconds while a download is running.
- `thumbs/<id>.jpg`: thumbnails, written by Android.

And through the `mixtape/platform` channel for what happens with the app open. For adding from the phone (`LocalMedia.kt`):

- `mediaAccess`, `requestMediaAccess`: access to videos or sounds (`full`, `partial`, `none`), and the Android dialog that asks for it.
- `localFolders`, `localFiles`: the phone's folders that contain media, then the files of a folder, excluding Mixtape's folders.
- `localThumb`, `saveLocalThumb`: a thumbnail for the picker screen, or written to `thumbs/<id>.jpg` for the added media item.
- `copyLocal`: copies a file into the collection's folder; the original is not touched.
- `deleteOriginals`: a single request to Android for the batch's originals, once all the copies are stored. Answers yes only if all of them are really gone.
- `canManageMedia`, `openManageMedia`, `openAppSettings`: Android's "Media management" permission, and Mixtape's page in the settings to restore a refused access.

## Following a download

```powershell
adb logcat -s MixtapeDownload
```

Each download writes its scheduling, its start, its success or its failure with the reason there. It is the only way to see what is going on in a release build.

With the debug build, you can also read the app's files:

```powershell
adb shell run-as com.intee.mixtape ls -R files/library files/jobs
```

Don't try to make the release build "debuggable" for this: the optimized Dart engine crashes at startup.

## License

The app bundles `youtubedl-android`, under GPL-3. It is therefore itself under GPL-3 (`LICENSE` file at the root): any distribution of the APK requires publishing the corresponding source code.
