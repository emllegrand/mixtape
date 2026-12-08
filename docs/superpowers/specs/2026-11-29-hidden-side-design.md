# Mixtape: the hidden side (hidden collections)

Design of 2026-11-29. Mockups: `docs/mockups/hidden/index.html` (numbers quoted below).

## Intent

The author wants to be able to hide collections: they disappear from the app and only come back after a fingerprint. On mockups, the author chose the "hidden side" entry (03), then settled for the simplest: unlocking is the phone's own (04), fingerprint first, and the phone's passcode if the fingerprint doesn't work. Mixtape has no code of its own.

The idea: a cassette has two sides. The main side is today's app. The hidden side is the same home screen, flipped over, showing only the hidden collections. Nothing on the main side says that a hidden side exists.

The goal is **discretion**: someone holding the unlocked phone who opens Mixtape, the gallery or the share sheet, or looks at the lock screen, sees neither the hidden collections, nor their titles, nor their thumbnails. It is not a safe (see Out of scope).

## Goals

1. Move a collection to the hidden side, and back out, from its menu.
2. Enter the hidden side with a long press on the home screen logo, then the fingerprint; the home screen flips over.
3. Nothing to create or remember: the phone's fingerprint, with its passcode (or pattern, or password) as a fallback.
4. No trace of hidden collections outside the hidden side: home screen, recent videos, resume, mini player, download bar, Android's share shortcuts, notifications, lock screen, gallery, recent apps preview.
5. Sharing a video to a hidden collection from another app remains possible.
6. Playback of a hidden collection continues with the screen off and after the hidden side closes.

## Out of scope

- Encrypting the files. They are in hidden folders (`Movies/.Mixtape`, `Music/.Mixtape`): a file manager that shows hidden files, or a plugged-in PC, sees them.
- Hiding a single video: whole collections are hidden.
- A Mixtape-specific code (mockup 05), a decoy code, a fake screen.
- Protecting the hidden side from someone who knows the phone's passcode: they get in too.
- The "pull to reveal" gesture (mockup 02) and the visible padlock (01).

## What would make this work a failure

- A hidden collection's name, a title or a thumbnail that shows up on the main side, in a notification, on the lock screen, in Android's share sheet or in a short message ("Added to …").
- A share to the hidden side lost silently: the failure must always end in a notification (without a title) and stay visible in the collection.
- Playback stopping because the hidden side closes or the screen turns off.
- An element of the main side (settings row, counter, badge) that reveals that a hidden side exists, while it is closed. The only accepted exception: the "Hidden side" row in the share sheet (see Sharing).
- The hidden side left open after the app has left the screen.

## Constraints

- `CLAUDE.md` rules unchanged. In particular: the Android download code never reads the library. It learns that a request is private through a field of the request (`jobs/<id>/`), and in no other way.
- Android imposes its own sheet for the fingerprint; the app only draws what is around it.
- `MainActivity` extends `AudioServiceActivity` (not a `FragmentActivity`) and must keep doing so: same Flutter engine as the playback notification.
- Tests in pure Dart (`dart test`, `lib/core/` only): the logic that gets tested must live there.
- Nobody but the author sees the screen: the animation and the system sheet are only checked by analysis and build; files, notifications and sharing are checked over the cable.
- Identical in both flavors (`full`, `play`).

## Approaches considered

**Where the lock lives**

1. *Chosen: a flag per collection, a lock in memory.* `Collection` gains `isPrivate`. A "hidden side open" state lives in memory in the app (never written). Each screen filters according to this state. Simple, testable, and the library stays a single file.
2. *Two separate libraries* (a second file for the hidden side, encrypted with a Keystore key). More watertight, but doubles everything: filing, download pickup, duplicates, moves between sides. Out of proportion as long as the files themselves aren't encrypted.

**Fingerprint**

1. *Chosen: the system `BiometricPrompt` (`android.hardware.biometrics`, available since Android 9, the app requires Android 14)*, called from `PlatformChannel`. No dependency, no need for `FragmentActivity`.
2. *The `local_auth` package.* It requires a `FlutterFragmentActivity` and pulls in `androidx.biometric`; the base class of `MainActivity` would have to change. Rejected.

**Unlocking**

1. *Chosen: everything through the phone (04).* Fingerprint, with the phone's passcode as a fallback, in the system sheet. The author's choice, for simplicity: no code screen, nothing to store, nothing to forget.
2. *A Mixtape-specific code (05).* Proposed then rejected by the author: it needed a keypad, creating and changing the code, handling failed attempts and a forgotten code.

## Overview

```
Collection.isPrivate ──► screen filter (main side: public; hidden side: private)
                    ──► hidden folder forced for its files
                    ──► download request marked "private"
                    ──► excluded from share shortcuts

Lock (memory): closed at launch; opened by the fingerprint or the phone's passcode;
               closed again by the padlock or as soon as the app leaves the screen.
```

### Model (Dart, `lib/core/`)

- `Collection.isPrivate` (`bool`, JSON key `private`, false by default: existing libraries load without migration).
- `Library`: a way to get the collections and videos of one side. `recentCollections` serves the shortcuts and the share sheet: it needs a "public only" form.
- Last collection listened to: one per side, so that the main side's "Resume" never shows a hidden collection and the hidden side has its own resume.
- `LibraryService.setPrivate(collectionId, bool)`: changes the flag then moves the files (see Files). Returns the number of files that could not be moved, like `setHideMedia`.
- Creating a collection from the hidden side creates it private.

### Files

A file's expected location becomes: hidden if the "Hide media" setting is checked **or** if its collection is private. This affects every place that today reads `store.hideMedia` to decide on a location: `_enqueue`, `_relocate`, `_ingestOne`, the catch-up in `ingest()` (compare with the expected location of *each* video, no longer with the global setting) and `setHideMedia` (unchecking the setting doesn't bring the files of hidden collections back out). Moving a video between a public and a hidden collection changes its folder.

The mechanism itself (`MediaFiles.kt`, republishing through MediaStore on the way out) exists and doesn't change.

Thumbnails are already in the app's private storage: nothing to do.

### The lock

**State.** An in-memory Riverpod provider: closed / open. Closed at every launch. It closes again when the hidden side's padlock is tapped, and when the app leaves the screen (`AppLifecycleState.paused` or `hidden`; not `inactive`, which the fingerprint sheet itself triggers).

**Unlocking.** A single call on the Android side, in `PlatformChannel`: the system `BiometricPrompt` with, as allowed methods, strong biometrics **or** the phone's screen lock (`BIOMETRIC_STRONG | DEVICE_CREDENTIAL`). Title "Open the hidden side". The sheet offers the fingerprint and, if it doesn't work, the phone's passcode, pattern or password. Dart asks, Android answers yes or no. It is a simple gate: it is not tied to any key, and the app stores nothing. The share sheet runs in another Flutter engine: it goes through the same channel.

**Phone without a screen lock.** If the phone has neither a fingerprint nor a passcode, "Move to the hidden side" is refused with a sentence saying to set one up in Android's settings. If the screen lock is removed later while hidden collections exist, the hidden side stays closed and the long press shows the same sentence: the content waits, it is neither shown nor deleted.

**During the system sheet.** It can send the app through `inactive`, or even `paused` (the phone's passcode screen). An unlock request in progress must not be cancelled by the closing rule: we only close if the lock was open, and the sheet's result opens it when it returns.

### Entering, leaving

- **Entering**: long press on the home screen logo, then the system sheet; the home screen flips around its vertical axis (≈ 600 ms) and shows the hidden side. Since 2026-12-08 this works even when no hidden collection exists: a hidden playlist can be created there and filled from the phone, and the sheet no longer tells whether hidden collections exist (it used to do nothing when there were none).
- **Moving a collection to the hidden side**: a collection's menu → "Move to the hidden side". Lock closed, the system sheet is requested first; lock open, nothing is requested. The collection is moved, then the home screen flips to the hidden side to show where it went. The very first time, a sentence explains what the hidden side is and how to get back to it (long press on the logo).
- The "Move to the hidden side" row stays visible in the menu of every collection on the main side: it says the feature exists, not that it is in use.
- **Hidden side** (back of mockup 03): the same home screen, fed only with the hidden collections. Colder background (`#0D0E12`), mirrored logo, title "Hidden side" with the "PRIVATE" badge, buttons ＋, settings, padlock. Amber keeps its roles.
- **Leaving**: the padlock, back from the hidden side's home screen, or leaving the app. The home screen flips the other way. If a hidden collection's screen or the full-screen player is open when the lock closes, we return to the main side's home screen.
- A route to a hidden collection (`/c/:id`, link from a failure notification) asks for unlocking when the lock is closed.

### Menus

- Menu of a public collection: "Move to the hidden side" (07). Menu of a hidden collection: "Move out of the hidden side".
- Moving a video, or choosing where the videos of a deleted collection go: the list shows all collections when the hidden side is open, only the public ones otherwise.

### Playback

- Lock open, everything plays as today.
- When the current video belongs to a hidden collection, what leaves the app is neutral: the notification and the lock screen show "Mixtape" / "Now playing", with no artist, no album, no thumbnail (09). The buttons stay.
- Lock closed again during such playback: the sound continues, and so does back-to-back playback. On the main side, the mini player shows "Now playing" without a thumbnail; tapping it asks for unlocking, then opens the player.
- The queue passed to the system (audio_service) is neutral too, not only the current video.
- The resume point recorded by `_notePlayed` goes into the slot of the right side.
- "Share link" to the original stays possible for a hidden video, but without its title (empty `EXTRA_TITLE`: Android's sheet is outside the app). Opening this sheet makes the app leave the screen: the hidden side closes, as for any exit.
- On the main side, the home screen counter and the space used shown in Settings don't count hidden videos.

### Downloads and notifications

- The request written to `jobs/<id>/` gains `"private": true` when the collection is private (and `hidden` is true).
- Private job: the progress notification has no video title; the failure notification says "Video not downloaded" and the reason, without title or link. Tapping it opens the app, which asks for unlocking and then shows the collection.
- On the main side, the home screen's download bar and the failure badge ignore hidden videos; on the hidden side, they count only those.
- If a collection changes side during a download, filing on arrival corrects the location (already handled by `_ingestOne`); the notification in progress may keep its old dressing, which is accepted.

### Sharing (08)

- `setShortcuts` only receives public collections: Android never again shows a hidden collection in its sheet.
- A share arriving with the ID of a hidden collection (old shortcut still cached) is not sent directly: the sheet is shown.
- Mixtape's sheet: the public collections, then, if at least one hidden collection exists, a "Hidden side" row. Tapping it opens the system sheet, then lists the hidden collections. "New playlist" then creates a hidden collection.
- Short message after a private add: "Added to the hidden side" or "Already in the hidden side", without the name.

### Settings

A "Hidden side" section, shown only when the lock is open:

- Allow screenshots on the hidden side (unchecked by default).

### Preview and screenshots

While the lock is open, the window carries `FLAG_SECURE`: black preview in recent apps, screenshots blocked. The setting above lifts it (the author works with screenshots).

## Decisions made by the designer (to correct if needed)

1. **"Face B"** is the name of the feature in the app ("Hidden side" in English). The badge says "PRIVATE".
2. **Entry by long press on the logo** only; not the "pull" gesture of mockup 02.
3. **No setting for the unlock method**: always the fingerprint, with the phone's passcode as a fallback. Mockup 06 is dropped.
4. **Phone without a screen lock**: the hidden side is refused, then stays closed if the lock is removed; nothing is deleted.
5. **Whoever knows the phone's passcode gets into the hidden side.** It is the price of simplicity, accepted by the author.
6. **Closing as soon as the app leaves the screen**, with no setting. Playback continues.
7. **Titles always masked outside the app** for the hidden side, with no setting (mockup 06 offered one).
8. **The "Hidden side" row in the share sheet** is kept: it gives away the existence of a hidden side to whoever shares to Mixtape, but without it one would have to copy the link and go through the app.
9. **Screenshots blocked on the hidden side** by default, with a setting to allow them.
10. **No encryption** of the files.
11. Collections created on the hidden side are born private.
12. **The "Move to the hidden side" row stays in the menu of every collection**, even with the lock closed: one can guess that the feature exists, not that it is used.
13. **No reset**: no more code to forget, so nothing to erase.
14. **Sharing a hidden video's link closes the hidden side** (the app leaves the screen); no exception for exits the app itself causes.

## Left to the implementer

- The details of the Riverpod providers and of the widget split (the hidden side's home screen reuses `home_page.dart`).
- How to implement the flip (3D transform of the home screen, or a route transition).
- Detecting a phone without a screen lock (`BiometricManager.canAuthenticate` or `KeyguardManager.isDeviceSecure`).
- The exact texts, following the conventions ("vidéo", "son seul", in French).
- The names of the new methods on the channel between Dart and Android.

## Verification

- **Dart tests** (`lib/core/`): filtering by side; expected location (global setting × private collection) for download, catch-up, moves between sides and `setHideMedia`; shortcuts without hidden collections; resume per side; loading a library without the `private` field.
- **Over the cable**: after "Move to the hidden side", the files are under `/sdcard/Movies/.Mixtape/<folder>/` and no longer under `Movies/Mixtape`; `adb shell dumpsys notification` contains neither title nor name during a private download, a private failure and private playback; a simulated share with the ID of a hidden collection adds nothing without going through the sheet.
- **On screen, by the author only**: long press, system sheet, flip, hidden side, closing when leaving the app, neutral mini player, the "Hidden side" row in sharing.

## Order of work

1. Model, filters, file locations, resume per side: all of `lib/core/`, with its tests.
2. Android: unlocking through the system sheet, `FLAG_SECURE`, `private` download request and neutral notifications.
3. In-memory lock and its closing when the app leaves the screen.
4. Hidden side home screen, flip, long press, "Move to the hidden side" / "Move out of the hidden side" menus, guarded routes.
5. Neutral playback (notification, mini player on the main side).
6. Sharing: filtered shortcuts, "Hidden side" row.
7. Setting for screenshots on the hidden side.
8. Analysis, tests, release build, installation, checks over the cable; update of `CLAUDE.md` and `docs/phone-checklist.md`.
