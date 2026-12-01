# Hidden side (hidden collections) — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** private collections, invisible as long as the "hidden side" has not been opened with the phone's fingerprint or passcode.

**Architecture:** an `isPrivate` flag per collection, and an in-memory lock in `LibraryController`. The screens read the library *of the side being shown* (`state.shown`); everything that leaves the app (shortcuts, notifications, playback) is filtered or made neutral. Unlocking uses the system sheet (`BiometricPrompt`, strong biometrics or the phone's screen lock), called through the existing channel.

**Tools:** Dart (`lib/core/` tested by `dart test`), Flutter 3.50 / Riverpod / go_router, Kotlin (`PlatformChannel`), no new dependency.

**Design:** `docs/superpowers/specs/2026-11-29-hidden-side-design.md`. Mockups: `docs/mockups/hidden/index.html` (03 back, 04, 07, 08, 09).

## General constraints

- Commands from `app/`, tools in the PATH (see `app/README.md`): `flutter analyze`, `dart test`.
- Material comes from `package:material_ui/material_ui.dart`. The tests don't import Flutter.
- The Android download code never reads the library: it learns that a request is private from the request's `private` field.
- A file's location is the one returned by `MediaFiles.move`, never computed.
- `MainActivity` remains an `AudioServiceActivity`.
- App text and commits in French, identifiers in English. "video", "audio only". Amber (`amber`) keeps its roles.
- Name in the app: "Hidden side", "PRIVATE" badge. Background of the hidden side: `Color(0xFF0D0E12)`.
- No private collection name, title or thumbnail outside the open hidden side.
- Identical in the `full` and `play` flavors.
- One commit per task, message in French, ending with the co-author line used in the repository.

## Points to watch during review

1. **Move refused** (MediaStore says no) during "Move to the hidden side": the flag stays set, the number of failures is announced, and the catch-up in `ingest()` tries again at the next launch. → test in task 2.
2. **Share shortcut still cached** carrying the identifier of a collection that has become private: nothing is added without going through the sheet. → test in task 1 (`shareTarget`).
3. **Resume**: a collection moved to the hidden side while it was "the last one played" must no longer be featured on the main side. → test in task 1.
4. **Phone without a screen lock**: "Move to the hidden side" refused with a sentence; an existing hidden side never opened. → task 4, checked by reading the code (not testable here).
5. **System sheet cancelled**, or app going through `paused` while it is shown: we stay on the main side, with no error message, and the request is not cancelled by the closing rule. → task 4, by reading the code.

---

### Task 1: the model and the two sides

**Files:**
- Modify: `app/lib/core/models.dart`, `app/lib/core/library_store.dart`
- Tests: `app/test/core_test.dart` (new group `hidden side: model`)

**Interfaces produced:**
- `Collection.isPrivate` (`bool`, default `false`, JSON key `private`), `copyWith({bool? isPrivate})`.
- `Library face({required bool private})`: the collections of that side and only their videos, orders kept.
- `bool Library.isPrivateItem(String itemId)`: false if the video or its collection is unknown.
- `Collection? Library.shareTarget(String? id)`: the collection if it exists **and** is public, otherwise `null`.
- `String addedMessage(AddOutcome outcome, Collection collection)` in `library_service.dart` (where `AddOutcome` lives): the current texts of `share_app.dart`, but "Ajouté à la face B" / "Déjà dans la face B" for a private collection.
- `LibraryStore`: `String? lastCollectionOf({required bool private})` (keys `last_collection` and `last_private_collection`), `setLastItem(String collectionId, String itemId, {required bool private})`, `bool faceBScreenshots` (key `face_b_screenshots`, default `false`). The old `lastCollection` goes away.

- [ ] **Step 1: write the failing tests**

```dart
group('hidden side: model', () {
  test('a library without the private field reads as public', () {
    final c = Collection.fromJson({'id': 'a', 'name': 'Zik'});
    expect(c.isPrivate, isFalse);
    expect(Collection.fromJson(c.copyWith(isPrivate: true).toJson()).isPrivate, isTrue);
  });

  test('each side only sees its collections and their videos', () async {
    final a = service.createCollection('Zik');
    final b = service.createCollection('Secret');
    final ia = await add(reel, a);
    final ib = await add(tiktok, b);
    store.putCollection(service.read().collection(b.id)!.copyWith(isPrivate: true));
    final library = service.read();
    expect(library.face(private: false).collections.map((c) => c.id), [a.id]);
    expect(library.face(private: false).items.map((i) => i.id), [ia.id]);
    expect(library.face(private: true).items.map((i) => i.id), [ib.id]);
    expect(library.isPrivateItem(ib.id), isTrue);
    expect(library.isPrivateItem('inconnue'), isFalse);
  });

  test('a shortcut to a private collection no longer points to anything', () {
    final b = service.createCollection('Secret');
    store.putCollection(b.copyWith(isPrivate: true));
    expect(service.read().shareTarget(b.id), isNull);
    expect(service.read().shareTarget(null), isNull);
    expect(service.read().shareTarget(service.createCollection('Zik').id), isNotNull);
  });

  test('resume is recorded per side', () {
    store.setLastItem('a', 'i1', private: false);
    store.setLastItem('b', 'i2', private: true);
    expect(store.lastCollectionOf(private: false), 'a');
    expect(store.lastCollectionOf(private: true), 'b');
    expect(store.lastItems, {'a': 'i1', 'b': 'i2'});
  });

  test('the message after a share does not name a private collection', () {
    final b = service.createCollection('Secret').copyWith(isPrivate: true);
    expect(addedMessage(AddOutcome.added, b), 'Ajouté à la face B');
    expect(addedMessage(AddOutcome.duplicate, b), 'Déjà dans la face B');
    expect(addedMessage(AddOutcome.added, service.createCollection('Zik')), 'Ajouté à Zik');
  });
});
```

(`add` is the existing helper in the test file.)

- [ ] **Step 2:** `dart test` → the five tests fail to compile.
- [ ] **Step 3:** write the model, the `Library` methods, `addedMessage` and the store settings. Adapt the callers of `lastCollection` / `setLastItem` in `providers.dart` as minimally as possible (`private: false`) so everything compiles; task 4 finishes them.
- [ ] **Step 4:** `dart test` → everything passes. `flutter analyze` → no issues.
- [ ] **Step 5:** commit "Hidden side: private collections in the model, one library per side".

---

### Task 2: files and downloads of private collections

**Files:**
- Modify: `app/lib/core/library_service.dart`, `app/lib/platform/bridge.dart` (signature only)
- Tests: `app/test/core_test.dart` (group `hidden side: files`), `FakeDownloader` (add `private` to what it records)

**Interfaces:**
- Consumes: `Collection.isPrivate` (task 1).
- Produces:
  - `Downloader.enqueue(..., required bool private)`.
  - `Collection LibraryService.createCollection(String name, {bool private = false})`.
  - `Future<int> LibraryService.setPrivate(String collectionId, bool private)`: sets the flag, moves the collection's files, returns the number of files not moved.
  - A single rule, private to the service: a file is expected to be hidden if `store.hideMedia || collection.isPrivate`. It replaces every read of `store.hideMedia` that decides a location: `_enqueue`, `_relocate`, `_ingestOne`, the catch-up in `ingest()` (video-by-video comparison), `setHideMedia`.

- [ ] **Step 1: failing tests**

```dart
group('hidden side: files', () {
  test('moving to the hidden side hides the files, moving out publishes them again', () async {
    final c = service.createCollection('Musique');
    final item = await add(tiktok, c);
    finish(item.id, source: 'tiktok', sourceId: '7300');
    await service.ingest();

    expect(await service.setPrivate(c.id, true), 0);
    expect(service.read().collection(c.id)!.isPrivate, isTrue);
    expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
    await service.ingest(); // not taken as missing, not brought back out by the catch-up
    expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');

    expect(await service.setPrivate(c.id, false), 0);
    expect(service.read().item(item.id)!.mediaPath, '/media/Mixtape/Musique/tiktok-7300.mp4');
  });

  test('unchecking "Hide media" does not bring a private collection back out', () async {
    final c = service.createCollection('Musique');
    final item = await add(tiktok, c);
    finish(item.id, source: 'tiktok', sourceId: '7300');
    await service.ingest();
    await service.setHideMedia(true);
    await service.setPrivate(c.id, true);
    expect(await service.setHideMedia(false), 0);
    expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
  });

  test('a download to a private collection is requested hidden and private', () async {
    final c = service.createCollection('Secret', private: true);
    await add(reel, c);
    expect(downloader.enqueued.last['hidden'], isTrue);
    expect(downloader.enqueued.last['private'], isTrue);
    await add(tiktok, service.createCollection('Zik'));
    expect(downloader.enqueued.last['private'], isFalse);
  });

  test('a file that arrived visible in a collection that became private is hidden when stored', () async {
    final c = service.createCollection('Musique');
    final item = await add(tiktok, c);
    await service.setPrivate(c.id, true);
    finish(item.id, source: 'tiktok', sourceId: '7300'); // written with hidden: false
    await service.ingest();
    expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
  });

  test('moving a video from one side to the other changes its folder', () async {
    final a = service.createCollection('A');
    final b = service.createCollection('B', private: true);
    final item = await add(reel, a);
    finish(item.id, folder: 'A', source: 'instagram', sourceId: 'DeMht9wtI1-');
    await service.ingest();
    expect(await service.moveItem(item.id, b.id), isTrue);
    expect(service.read().item(item.id)!.mediaPath, '/media/.Mixtape/B/instagram-DeMht9wtI1-.mp4');
  });

  test('a refused move is counted, and retried at the next launch', () async {
    final c = service.createCollection('Musique');
    final item = await add(tiktok, c);
    finish(item.id, source: 'tiktok', sourceId: '7300');
    await service.ingest();
    media.failMoves = true;
    expect(await service.setPrivate(c.id, true), 1);
    expect(service.read().collection(c.id)!.isPrivate, isTrue);

    media.failMoves = false;
    final next = LibraryService(
      store: store, downloader: downloader, media: media,
      exists: (path) => media.files.contains(path),
    );
    await next.ingest();
    expect(next.read().item(item.id)!.mediaPath, '/media/.Mixtape/Musique/tiktok-7300.mp4');
  });
});
```

- [ ] **Step 2:** `dart test` → compilation failures (`setPrivate`, `private:`).
- [ ] **Step 3:** write the location rule, `setPrivate`, the `createCollection` parameter, `private` in `_enqueue`. `PlatformBridge.enqueue` passes `'private': private` to `enqueueDownload`.
- [ ] **Step 4:** `dart test` → everything passes, including the existing `hide media` group. `flutter analyze` clean.
- [ ] **Step 5:** commit "Hidden side: a private collection's files go to the hidden folders".

---

### Task 3: Android — unlocking, protected screen, neutral notifications

**Files:**
- Create: `app/android/app/src/main/kotlin/com/intee/mixtape/Lock.kt`
- Modify: `PlatformChannel.kt`, `Downloads.kt`, `DownloadJobService.kt`, `AndroidManifest.xml` (permission `android.permission.USE_BIOMETRIC`), `app/lib/platform/bridge.dart`

**Interfaces produced (Dart, `PlatformBridge`):**
- `Future<bool> canUnlock()`: the phone has a screen lock (`KeyguardManager.isDeviceSecure`). `false` if the channel doesn't answer.
- `Future<bool> unlockFaceB()`: shows the system sheet, returns `true` only if authentication succeeded (cancellation, error, silent channel → `false`).
- `Future<void> setSecure(bool secure)`: sets or clears `WindowManager.LayoutParams.FLAG_SECURE` on the activity's window.

**On the Kotlin side:**
- `Lock.unlock(activity: Activity, done: (Boolean) -> Unit)`: `android.hardware.biometrics.BiometricPrompt.Builder(activity)` (the system class, not `androidx.biometric`), title "Open the hidden side", `setAllowedAuthenticators(BIOMETRIC_STRONG or DEVICE_CREDENTIAL)`, no negative button (forbidden with `DEVICE_CREDENTIAL`), `authenticate(CancellationSignal(), activity.mainExecutor, callback)`. `done` is called only once: `true` on `onAuthenticationSucceeded`, `false` on `onAuthenticationError`. `onAuthenticationFailed` (finger not recognised) ends nothing: the sheet stays open.
- `Downloads.schedule(..., private: Boolean)` writes `"private"` into the request. `DownloadJobService` reads it with `request.optBoolean("private")`: if true, the title passed to `progressNotification` / `updateProgress` is always `null`, and `notifyFailure` receives `what = ""` (the big notification then shows only the reason, with no empty line).

- [ ] **Step 1:** write `Lock.kt` and the three channel methods (`canUnlock`, `unlockFaceB`, `setSecure`), `private` in `enqueueDownload`.
- [ ] **Step 2:** make the notifications of private jobs neutral.
- [ ] **Step 3:** add the three methods to `PlatformBridge` with the fallbacks above.
- [ ] **Step 4:** `flutter analyze` clean; `flutter build apk --debug --flavor full --target-platform android-arm64` succeeds (this is the only check of the Kotlin at this stage).
- [ ] **Step 5:** commit "Hidden side: unlocking with the phone, protected screen, notifications without a title".

---

### Task 4: the lock in the app state

**Files:**
- Modify: `app/lib/app/providers.dart`, `app/lib/main.dart`

**Interfaces:**
- Consumes: tasks 1 to 3.
- Produces, in `LibraryState`:
  - `bool faceB` (lock open; in memory, false at launch, kept by `withLibrary`).
  - `Library get shown` → `library.face(private: faceB)`. **All screens read `shown`**; `library` (the whole one) is only used for the current playback, the routes and the destination lists.
  - `bool get hasFaceB` → at least one private collection.
  - `lastCollectionId` becomes the one of the side being shown (`store.lastCollectionOf(private: faceB)`).
  - `bool faceBScreenshots`.
- Produces, in `LibraryController`:
  - `Future<bool> unlock()`: already open → `true`. Otherwise `bridge.unlockFaceB()`; if yes, `faceB = true` and `bridge.setSecure(!faceBScreenshots)`. An internal "request in progress" flag is raised during the call.
  - `void lock()`: `faceB = false`, `bridge.setSecure(false)`. No effect if a request is in progress or if the lock is already closed.
  - `Future<String?> setPrivate(String collectionId, bool private)`: returns a message to show, or `null`. Towards the hidden side: if `!await bridge.canUnlock()` → "Set up a screen lock in the phone's settings first."; if `!await unlock()` → `null` without changing anything; otherwise `service.setPrivate`, and if there are failures: "N file(s) couldn't be moved.". Towards the main side: requires the lock to be open.
  - `String createCollection(String name)` creates a private one when `faceB`.
  - `void setFaceBScreenshots(bool value)`: writes the setting and calls `bridge.setSecure` again.
  - `_notePlayed` calls `setLastItem(..., private: library.isPrivateItem(itemId))`.
  - Both calls to `bridge.setShortcuts` receive `state.library.face(private: false).recentCollections`.
- In `main.dart`:
  - `didChangeAppLifecycleState`: on `paused` or `hidden`, `lock()`. Nothing on `inactive`.
  - When `faceB` goes from true to false (listening to `libraryProvider`): close any open sheet or dialog then `_router.go('/')`.
  - Router `redirect`: `/c/:id` of a private collection with the lock closed → `/`.
  - `_openFromNotification`: private collection → `await unlock()` first; refused → we stay on the home screen.

- [ ] **Step 1:** extend `LibraryState` and `_read()`.
- [ ] **Step 2:** write `unlock`, `lock`, `setPrivate`, `setFaceBScreenshots`; adapt `createCollection`, `_notePlayed`, the shortcuts.
- [ ] **Step 3:** closing on lifecycle change, route guard, opening from a notification.
- [ ] **Step 4:** replace `state.library` with `state.shown` in `home_page.dart` (`HomeData.library`), `collections_screen.dart` (empty screen, list of "others" in `deleteCollectionFlow`), `collection_screen.dart` (list offered by "Move") and `settings_screen.dart` (space used). The download bar on the main side must only count `shown.items`: pass `shown.items` to `_batch.update` in `_read()` and `_pollProgress`.
- [ ] **Step 5:** `flutter analyze` clean, `dart test` green. Re-read points 4 and 5 of "Points to watch" by hand.
- [ ] **Step 6:** commit "Hidden side: in-memory lock, closed as soon as the app leaves the screen".

---

### Task 5: the flipped home screen and the menus

**Files:**
- Modify: `app/lib/ui/home_page.dart`, `app/lib/ui/collections_screen.dart`, `app/lib/ui/collection_screen.dart`, `app/lib/ui/settings_screen.dart`
- Create: `app/lib/ui/flip.dart`

**Interfaces:**
- Consumes: `state.faceB`, `state.shown`, `state.hasFaceB`, `unlock()`, `lock()`, `setPrivate()` (task 4).
- Produces: `FaceFlip({required bool back, required Widget child})` in `flip.dart`: when `back` changes, the child turns around its vertical axis (600 ms, `Curves.easeInOutCubic`, perspective `Matrix4.identity()..setEntry(3, 2, 0.0012)`); halfway through, the displayed content becomes the new side's, not mirrored.

**On screen (mockup 03, back):**
- `CollectionsScreen` wraps its body in `FaceFlip(back: state.faceB)` and takes the `0xFF0D0E12` background on the hidden side.
- Main side header: `MixtapeLogo` gets a long press → if `state.hasFaceB`, `unlock()`; otherwise nothing, neither haptic feedback nor message. If `state.hasFaceB` but `!await bridge.canUnlock()` (screen lock removed since): `showNotice` "Set up a screen lock in the phone's settings first.", and the hidden side stays closed.
- Hidden side header: mirrored logo (`Transform.flip(flipX: true)`), title "Hidden side", "PRIVATE" badge (amber outline, amber text, 10 px, letter-spaced), ＋, settings and padlock buttons (`Icons.lock_outline`, amber, tooltip "Close the hidden side") which calls `lock()`.
- Back on the hidden side home screen (`PopScope`): `lock()` instead of leaving.
- Hidden side with no collection (the last one was deleted or moved back to the main side): the hidden side header stays, with the text "The hidden side is empty."; never the main side's "No playlist yet" screen.
- Main side with only private collections: the usual empty screen. Its `AppBar` gets the same long press on the "Mixtape" title.
- Collection menu (`showCollectionMenu` and the ⋮ menu of `collection_screen.dart`): an `Icons.lock_outline` row "Move to the hidden side", subtitle "Disappears from the home screen, sharing and the gallery"; for a private collection, `Icons.lock_open` "Move out of the hidden side". After a successful move to the hidden side from the collection screen: go back to the home screen (`context.go('/')`), which is then flipped. The message returned by `setPrivate` goes through `showNotice`.
- First time (no private collection before the action): `confirm` with the title "Move to the hidden side?" and the message "The playlist leaves the home screen, sharing and the gallery. To find it again: long-press the logo, then use your fingerprint or the phone's passcode."
- Settings: a "Hidden side" section visible only if `state.faceB`, with the switch "Allow screenshots on the hidden side".
- Destination lists (`pickCollection` to move a video or to empty a deleted collection): `state.library.collections` if `faceB`, otherwise `state.shown.collections`, the starting collection excluded.

- [ ] **Step 1:** `flip.dart`.
- [ ] **Step 2:** headers of both sides, long press, padlock, back button, empty states.
- [ ] **Step 3:** menu rows, first-time confirmation, destination lists.
- [ ] **Step 4:** "Hidden side" section of the settings.
- [ ] **Step 5:** `flutter analyze` clean, `dart test` green.
- [ ] **Step 6:** commit "Hidden side: the home screen flips, collections move there from their menu".

---

### Task 6: neutral playback

**Files:**
- Modify: `app/lib/player/audio_handler.dart`, `app/lib/ui/play.dart`, `app/lib/ui/mini_player.dart`, `app/lib/ui/player_screen.dart`, `app/lib/ui/collection_screen.dart` (link sharing)

**Interfaces:**
- `MixtapeAudioHandler.playQueue(..., bool private = false)`. When `private`, each `MediaItem` of the queue and of `mediaItem` keeps its `id` and duration but carries `title: 'Lecture en cours'`, `artist: null`, `album: null`, `artUri: null`, including in later updates (`_mediaItem` is the only place that builds them).
- `playCollection` (in `play.dart`) passes `private: collection.isPrivate`.

**On screen:**
- `MiniPlayer` and `PlayerScreen` no longer show `media.title` / `media.album`: they find the video by `media.id` in `ref.watch(libraryProvider).library` and show `item.displayTitle` and its collection's name.
- Exception: private video and lock closed → `MiniPlayer` shows "Now playing" alone; tapping it calls `unlock()` then, if granted, opens `/player`. The pause and next buttons work without unlocking.
- "Share link" for a private video (menu and player): `bridge.shareLink(url)` without `title`.

- [ ] **Step 1:** neutral `playQueue` and `_mediaItem`; `playCollection`.
- [ ] **Step 2:** mini player and player read the library; lock-closed case.
- [ ] **Step 3:** link sharing without a title.
- [ ] **Step 4:** `flutter analyze` clean, `dart test` green.
- [ ] **Step 5:** commit "Hidden side: nothing leaves the app while a private collection is playing".

---

### Task 7: sharing to the hidden side

**Files:**
- Modify: `app/lib/share/share_app.dart`

**Interfaces consumed:** `Library.shareTarget`, `Library.face`, `addedMessage`, `createCollection(name, private:)`, `bridge.unlockFaceB()`.

**Behaviour (mockup 08):**
- Direct shortcut: `service.read().shareTarget(shared.shortcutId)` replaces the current lookup; a private collection therefore leads to the sheet.
- Both calls to `setShortcuts` receive `face(private: false).recentCollections`.
- The brief message comes from `addedMessage`.
- The sheet lists `face(private: false).recentCollections`. If a private collection exists, a last, separate row: `Icons.lock_outline` in amber, "Hidden side", subtitle "Fingerprint or phone passcode". Tapping it calls `bridge.unlockFaceB()`; granted → the list becomes that of the private collections (title "Add to the hidden side…") and "New playlist" creates a private collection; refused → nothing changes.
- Library with no public collection but with private ones: the sheet shows the "Hidden side" row and "New playlist", not the creation field straight away.

- [ ] **Step 1:** shortcut target, public shortcuts, message.
- [ ] **Step 2:** "Hidden side" row and private list after unlocking.
- [ ] **Step 3:** `flutter analyze` clean, `dart test` green.
- [ ] **Step 4:** commit "Hidden side: sharing to a private collection, after unlocking".

---

### Task 8: build, install, check over the cable, document

**Files:**
- Modify: `CLAUDE.md` (rule "nothing from a private collection leaves the hidden side"; state of the day), `docs/phone-checklist.md`, `app/README.md` if the channel is described there.

- [ ] **Step 1:** `flutter analyze` then `dart test`: clean.
- [ ] **Step 2:** `flutter build apk --release --flavor full --no-tree-shake-icons --target-platform android-arm64`, then `adb install -r build\app\outputs\flutter-apk\app-full-release.apk`.
- [ ] **Step 3:** over the cable, with a collection the author has moved to the hidden side:
  - `adb shell ls /sdcard/Movies/.Mixtape/` contains its folder; `adb shell ls /sdcard/Movies/Mixtape/` no longer does.
  - Simulated share with that collection's identifier (command from `CLAUDE.md`): no video added without going through the sheet.
  - During a private download then a private playback: `adb shell dumpsys notification --noredact` contains neither the video's title nor the collection's name.
- [ ] **Step 4:** update the three documents; in `docs/phone-checklist.md`, list what only the author can judge: long press, system sheet, flip, hidden side, closing when leaving the app, neutral mini player, "Hidden side" row in sharing, blocked screenshots.
- [ ] **Step 5:** commit "Hidden side: documentation and checks".
