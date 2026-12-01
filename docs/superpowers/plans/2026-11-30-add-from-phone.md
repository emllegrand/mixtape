# Adding a media item already on the phone: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add to a collection videos and sounds already on the phone, either moved into Mixtape, or left in place as "linked media items" that Mixtape never deletes.

**Architecture:** An `Item.linked` flag and two safeguards in `LibraryService` (`_relocate`, `deleteItem`). A Dart interface `LocalMedia` (copy, deletion of originals, thumbnail, access state), implemented on the Android side by a new `LocalMedia.kt` wired into `PlatformChannel`, with a test double. A Flutter picker screen (`lib/ui/add_local.dart`) fed by MediaStore. "Move" = copy (the file then belongs to Mixtape) then have Android delete the original.

**Tech Stack:** Flutter 3.50 (`material_ui`, Riverpod, go_router), pure Dart for `lib/core/`, Kotlin + MediaStore (Android 14+).

**Spec:** `docs/superpowers/specs/2026-11-30-add-from-phone-design.md`. Mockups: `docs/mockups/add/index.html` (screens 1A, 1C, 2A, 2B, 2D, 3A, 3B, 4A, 4B, 4C). Also read `CLAUDE.md` at the root and `app/README.md`.

## Global Constraints

- Tools outside the PATH: before any command, from `app/`, in PowerShell:
  `$env:ANDROID_HOME = "$env:USERPROFILE\dev\android-sdk"` if `app/README.md` asks for it, then `$env:Path = "$env:USERPROFILE\dev\flutter\bin;$env:USERPROFILE\dev\jdk\bin;$env:ANDROID_HOME\platform-tools;$env:Path"` (copy the exact block from `app/README.md`).
- Tests: `dart test` from `app/` (never `flutter test`: Smart App Control blocks it). The tests don't import Flutter: the tested logic lives in `lib/core/`.
- Analysis: `flutter analyze` from `app/`, zero warnings.
- Material comes from `package:material_ui/material_ui.dart`, never from `package:flutter/material.dart`.
- No hard-coded text in a screen: everything in `lib/l10n/strings.dart`, in French and English (`_t('fr', 'en')`). Vocabulary: "vidéo", "son", "média lié" / "linked", "Laisser à sa place" / "Leave in place", "Retirer de Mixtape" / "Remove from Mixtape", face B = "B-side".
- Amber (`amber` from `lib/app/theme.dart`): selection and the "Add" button. The collection's "+" is neutral.
- The screens read `state.shown` (library of the side being shown), not `state.library`. Nothing from a private collection (name, title, thumbnail) leaves the open hidden side, brief messages included.
- **A linked media item (`linked`) is never moved or deleted from the phone by Mixtape**, by any path.
- The original of a moved file is deleted only after all the files of the batch have been fully copied.
- No addition abandoned silently: every failure ends with a message on screen.
- Code and identifiers in English; comments, documentation and commit messages in French. End of each commit message:
  ```
  Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_01Sdt3qdpvVZXJp9JRPhWBof
  ```
- A Dart or Kotlin file is created with the write tool, not by heredoc (apostrophes passed through badly).
- Don't run a release build in tasks 1 to 7 (the PC is short of memory): `flutter analyze` and `dart test` are enough; task 4 does a single debug build. The release builds are in task 8.
- Nobody sees the phone's screen: never write that a screen "displays fine". Say "checked by analysis and build".

## Review Focus

1. **File picked then gone before "Add"** (deleted in the gallery in the meantime): it is counted as a failure, no media item is created, the rest of the batch goes through. → test task 2.
2. **Collection deleted while the picker screen is open**: nothing is copied or deleted, the report says zero added. → test task 2.
3. **Same file checked from "Recent" and from its folder**: a single selection, a single number. → test task 2 (`PickSelection`).
4. **Two files with the same name from two folders, moved into the same collection**: two distinct copies, neither overwrites the other. → check over the cable, task 4.
5. **Linked media item unreadable during playback** (permission revoked, file gone since the last check): playback moves on to the next one without getting stuck. → review of the player code, task 7.

---

### Task 1: `Item.linked` and the two safeguards

**Files:**
- Modify: `app/lib/core/models.dart` (class `Item`, class `Library`)
- Modify: `app/lib/core/library_service.dart` (`_relocate`, `deleteItem`, catch-up in `ingest()`)
- Test: `app/test/local_test.dart` (new; reuse `FakeDownloader`, `FakeMedia` and the `setUp` of `test/core_test.dart`, moving them into a new `app/test/fakes.dart` imported by both files)

**Interfaces:**
- Produces:
  - `Item.linked` (`bool`, JSON key `linked`, false by default, `copyWith` parameter).
  - `Item.isLocal` → `source == 'local'`.
  - `Library.usedBytes` doesn't count linked media items.
  - `Library.linkedCount(String collectionId) → int`.
  - `Library.isLinkedPath(String path, {String? exceptItemId}) → bool`: a linked media item (all collections, both sides) has this `mediaPath`.
  - `FakeMedia.moves` and `FakeMedia.deletes` (`List<String>`): paths received, to check that a link never goes through them.

- [ ] **Step 1: Failing tests** in `test/local_test.dart`. A helper `Item linkedItem(String collectionId, String path)` writes directly into the store an `Item(source: 'local', sourceUrl: '', sourceId: path, status: ready, mediaPath: path, linked: true)` and adds `path` to `media.files`. Tests:

```dart
test('a library without the linked field reads fine', () {
  expect(Item.fromJson({'id': 'a', 'collection_id': 'c'}).linked, isFalse);
});
test('linked survives toJson/fromJson and copyWith', ...); // linked: true on both sides
test('deleting a linked media item does not touch the file', () async {
  // deleteItem → media.deletes empty, media.files still contains the path, the item is gone
});
test('deleting a collection only deletes what is stored in Mixtape', () async {
  // 1 link + 1 ready download: media.deletes == [path of the download]
});
test('deleting a collection into another takes the link there without moving the file', ...);
test('rename, hide, move to the hidden side, move: never media.move for a link', () async {
  // renameCollection, setHideMedia(true), setPrivate(id, true), moveItem → media.moves empty,
  // setHideMedia and setPrivate return 0 failures, mediaPath unchanged
});
test('the ingest() catch-up leaves a link where it is', ...); // hideMedia true + new service → ingest → moves empty
test('a link whose file is gone becomes a missing failure', ...);
test('usedBytes ignores linked media items; linkedCount and isLinkedPath', ...);
```

- [ ] **Step 2:** `dart test test/local_test.dart` → failures (unknown `linked` field).
- [ ] **Step 3: Implement.** `_relocate` returns `true` straight away for a link. `deleteItem` adds `item.mediaPath` to the list of files to delete only if `item.linked` is false (the path of the job result is still deleted). The catch-up loop of `ingest()` skips links.
- [ ] **Step 4:** `dart test` (all) → green. `flutter analyze` → nothing.
- [ ] **Step 5: Commit** "Linked media: the flag and its safeguards".

### Task 2: `addLocal`, link or move

**Files:**
- Create: `app/lib/core/local_media.dart`
- Modify: `app/lib/core/library_service.dart`
- Modify: `app/test/fakes.dart` (add `FakeLocal`)
- Test: `app/test/local_test.dart`

**Interfaces:**
- Consumes: task 1.
- Produces, in `local_media.dart`:

```dart
/// A file on the phone, as MediaStore describes it.
class LocalFile {
  const LocalFile({required this.path, required this.audio, required this.name,
      this.title, this.artist, this.durationS, this.sizeBytes, this.addedAt = 0});
  final String path;      // real location
  final bool audio;
  final String name;      // file name, with extension
  final String? title;    // a sound's title, if known
  final String? artist;
  final double? durationS;
  final int? sizeBytes;
  final int addedAt;      // seconds, for sorting and grouping by date
  factory LocalFile.fromMap(Map<Object?, Object?> map);
}

enum MediaAccess { none, partial, full }

abstract interface class LocalMedia {
  /// Copies into the collection's folder. Returns the location of the copy, or null.
  Future<String?> copyIn(String path, {required bool audio, required String folder, required bool hidden});
  /// Has Android delete the originals (a single request). false if refused.
  Future<bool> deleteOriginals(List<String> paths);
  /// Writes the thumbnail into the thumbnails folder. null if the file has none.
  Future<String?> saveThumb(String path, {required bool audio, required String id});
  Future<MediaAccess> access({required bool audio});
}

class AddLocalReport {
  const AddLocalReport({this.collection, this.added = 0, this.duplicates = 0, this.failed = 0, this.originalsKept = 0});
  final Collection? collection;   // null: the collection no longer exists
  final int added, duplicates, failed, originalsKept;
}

/// The picker screen's selection: ordered, no duplicates (key: path).
class PickSelection {
  List<LocalFile> get files;          // in tap order
  int get length;
  int? rankOf(String path);           // 1, 2, 3… or null
  void toggle(LocalFile file);
}
```

- Produces, in `LibraryService`: constructor parameter `LocalMedia? local` (downloads don't need it; `addLocal` throws `StateError` without it) and

```dart
Future<AddLocalReport> addLocal(List<LocalFile> files, String collectionId,
    {required bool move, void Function(int done, int total)? onProgress});
```

Rules of `addLocal` (spec, "Adding"):
- Collection missing → `AddLocalReport()` (collection null), nothing else.
- Per file, in order: duplicate (`_twin` on `source: 'local'`, `sourceId: file.path`, `audioOnly: file.audio`) → `duplicates`; file missing (`_exists`) → `failed`; otherwise thumbnail (`saveThumb`, before any deletion), then link (`mediaPath = file.path`, `linked: true`) or copy (`copyIn` with `folder: collection.folder`, `hidden: _hidden(collection)`; null → `failed`, thumbnail removed, no item).
- Item created: `status: ready`, `sourceUrl: ''`, `autoTitle` and `title` = `file.title` or the name without extension, `uploader: file.artist`, duration, size, `createdAt` = first clock reading + rank (like `importMixtape`). The collection's `usedAt` updated once.
- After the loop, if `move`: originals to delete = those copied, minus those for which `store.read().isLinkedPath(path)` is true. Non-empty list → `deleteOriginals`; `false` → `originalsKept` = number copied; otherwise `originalsKept` = number removed from the list.
- `onProgress(done, total)` after each file.

- [ ] **Step 1: `FakeLocal`** in `fakes.dart`: shares the `files` set of `FakeMedia`; `copyIn` adds `/media/${hidden ? '.Mixtape' : 'Mixtape'}/$folder/<name>` (null if `failCopies` contains the path); `deleteOriginals` records the list in `deleteRequests` and removes the files if `grantDelete` (true by default); `saveThumb` returns `/thumbs/$id.jpg`; `access` returns `accessLevel` (`full` by default).
- [ ] **Step 2: Failing tests**:

```dart
test('link: the file does not move, the media items follow the chosen order', ...);
// 3 files → added 3, linked true, mediaPath == path, increasing createdAt, copyIn never called, deleteRequests empty
test('move: copy into the collection folder then a single deletion request', ...);
// added 2, linked false, mediaPath under /media/Mixtape/<folder>/, deleteRequests == [[a, b]], originalsKept 0
test('moving to a private collection copies into the hidden folder', ...); // /media/.Mixtape/
test('deletion refused: copies kept, originals kept', ...); // grantDelete false → originalsKept 2, originals still in files
test('an original linked elsewhere is never deleted', ...);
// a linked in collection X, then moved into Y: deleteRequests does not contain a, originalsKept 1, X's link is not missing after ingest()
test('the same file twice in a collection is a duplicate; linked in two collections, it is not', ...);
test('after a move whose original stayed, adding it again is a duplicate', ...);
test('failed copy: no media item, original intact, the others go through', ...); // failed 1, added 1, deleteRequests == [[other]]
test('file gone before adding: counted as a failure', ...);            // Review Focus 1
test('collection deleted in the meantime: nothing copied or deleted', ...); // Review Focus 2
test('title: the sound\'s own, otherwise the name without extension', ...);
test('PickSelection: tap order, tapping again unchecks, the same path only once', ...); // Review Focus 3
```

- [ ] **Step 3:** `dart test test/local_test.dart` → failures. **Step 4:** implement. **Step 5:** `dart test` and `flutter analyze` → green.
- [ ] **Step 6: Commit** "Add from the phone: link or move (core)".

### Task 3: convert, find again, partial access, sending a mixtape

**Files:**
- Modify: `app/lib/core/library_service.dart`, `app/lib/core/models.dart`, `app/lib/core/mixtape_share.dart`
- Test: `app/test/local_test.dart`, `app/test/mixtape_share_test.dart`

**Interfaces:**
- Consumes: tasks 1 and 2.
- Produces:

```dart
enum ConvertOutcome { moved, originalKept, failed }
/// Menu of a linked media item → "Move into Mixtape". The item keeps its id.
Future<ConvertOutcome> moveLinkedIn(String itemId);          // LibraryService
/// "Find the file…": new location, failure cleared. false if the item is not a link.
bool relink(String itemId, LocalFile file);                   // LibraryService
/// What the collection deletion dialog will say.
({int stored, int linked}) deletionCounts(String collectionId); // Library
/// Ready media items of [items] that sending a mixtape leaves out (no original link).
int leftOut(List<Item> items);                                // mixtape_share.dart
```

- `moveLinkedIn`: copy, then `linked: false`, `mediaPath` = copy; the original is deleted unless `isLinkedPath(path, exceptItemId: itemId)` (→ `originalKept`) or Android refuses (→ `originalKept`). Copy impossible → `failed`, the item stays a link.
- `relink`: `mediaPath` and `sourceId` = `file.path`, `status: ready`, error cleared, duration and size updated; the old thumbnail is kept.
- Vanished files in `ingest()`: a link is only judged if `local == null` or `await local.access(audio: item.audioOnly) == MediaAccess.full` (one access read per type and per pass, not per item).
- `retryItem` does nothing for an `isLocal` item.

- [ ] **Step 1: Failing tests**:

```dart
test('converting a link: same id, no longer linked, file in the collection folder, original deleted', ...);
test('converting a link still linked elsewhere keeps the original', ...);   // ConvertOutcome.originalKept
test('converting: copy impossible, the link stays', ...);              // ConvertOutcome.failed
test('partial or no access: an unreadable link is not marked missing', ...); // accessLevel partial then none
test('full access: it is', ...);
test('finding again clears the failure and takes the new location', ...);
test('retryItem ignores a media item from the phone', ...);                    // downloader.enqueued empty
test('deletionCounts separates stored and linked', ...);                      // (stored: 5, linked: 3)
test('leftOut counts the media items without an original link; they are not in the message', ...);
```

- [ ] **Step 2 to 4:** failure, implementation, `dart test` + `flutter analyze` green.
- [ ] **Step 5: Commit** "Linked media: convert, find again, partial access".

### Task 4: Android — MediaStore, copy, deletion of originals, permissions

**Files:**
- Create: `app/android/app/src/main/kotlin/com/intee/mixtape/LocalMedia.kt`
- Modify: `app/android/app/src/main/kotlin/com/intee/mixtape/PlatformChannel.kt`, `MainActivity.kt`, `MediaFiles.kt` (extract from `publish` a function without fallback, see below)
- Modify: `app/android/app/src/main/AndroidManifest.xml` (`READ_MEDIA_VIDEO`, `READ_MEDIA_AUDIO`, `READ_MEDIA_VISUAL_USER_SELECTED`), `app/android/app/src/full/AndroidManifest.xml` (`MANAGE_MEDIA`, with `tools:ignore="ProtectedPermissions"` if lint asks for it)
- Modify: `app/lib/platform/bridge.dart` (`PlatformBridge implements Downloader, MediaFiles, LocalMedia`), `app/lib/app/env.dart` (`local: bridge`; `const hasManageMedia = appFlavor != 'play';`)

**Interfaces:**
- Consumes: `LocalMedia`, `LocalFile`, `MediaAccess` (task 2).
- Produces — methods of the `mixtape/platform` channel and their counterparts in `PlatformBridge`:

| Channel | Arguments | Response | `PlatformBridge` |
|---|---|---|---|
| `mediaAccess` | `audio` | `"none"`, `"partial"`, `"full"` | `Future<MediaAccess> access({required bool audio})` |
| `requestMediaAccess` | `audio` | same, after Android's dialog | `Future<MediaAccess> requestAccess({required bool audio})` |
| `localFolders` | `audio` | list of `{id, name, path, count, covers: [paths, 4 at most]}`, the most recently fed first | `Future<List<LocalFolder>> localFolders({required bool audio})` |
| `localFiles` | `audio`, `bucket` (null: everything) | list of `{path, name, title, artist, durationS, sizeBytes, addedAt}`, most recent first | `Future<List<LocalFile>> localFiles({required bool audio, String? bucket})` |
| `localThumb` | `path`, `audio`, `size` (px) | JPEG bytes or null | `Future<Uint8List?> localThumb(String path, {required bool audio, int size = 256})` |
| `saveLocalThumb` | `path`, `audio`, `id` | path `filesDir/thumbs/<id>.jpg` or null | `saveThumb` |
| `copyLocal` | `path`, `audio`, `folder`, `hidden` | location or null | `copyIn` |
| `deleteOriginals` | `paths` | bool | `deleteOriginals` |
| `canManageMedia` | — | bool | `Future<bool> canManageMedia()` |
| `openManageMedia` | — | null | `Future<void> openManageMedia()` |
| `openAppSettings` | — | null | `Future<void> openAppSettings()` |

`LocalFolder` (in `local_media.dart`): `id`, `name`, `path`, `count`, `covers` (`List<String>`), `LocalFolder.fromMap`.

Decisions:
- MediaStore queries on `VOLUME_EXTERNAL_PRIMARY`, off the main thread (existing `background { }`). Exclude `RELATIVE_PATH LIKE 'Movies/Mixtape/%'` and `'Music/Mixtape/%'`. Folders grouped by `BUCKET_ID`. Sounds: `IS_MUSIC` not required (voice memos count).
- Access: `full` if the permission for the type is granted; for videos, `partial` if only `READ_MEDIA_VISUAL_USER_SELECTED` is; sounds have no partial access.
- `copyLocal`: same placement as `MediaFiles.publish`, **without fallback** to the visible folder when `hidden` is true: a refused write returns null and deletes the partial copy. Extract the common body of `publish` rather than duplicating it; `publish` keeps its behaviour for downloads. The copy reads the original by its path (`File(path)`).
- `deleteOriginals`: URI of each path (like `MediaFiles.find`), then `MediaStore.createDeleteRequest` launched by `activity.startIntentSenderForResult`; `MainActivity.onActivityResult` returns the answer to the channel. A path unknown to MediaStore is ignored. Empty list after resolution → `true`.
- `requestMediaAccess`: `activity.requestPermissions`, answer through `MainActivity.onRequestPermissionsResult`. Request codes distinct from the notifications one (1).
- `saveLocalThumb`: `ContentResolver.loadThumbnail(uri, Size(640, 640), null)` → JPEG quality 85; any exception (sound without artwork) → null.
- `openManageMedia`: `Settings.ACTION_REQUEST_MANAGE_MEDIA` with `package:`; `canManageMedia`: `MediaStore.canManageMedia(context)`.
- The share screen (`ShareActivity`) calls none of these methods; those that require `MainActivity` answer with an error elsewhere.

- [ ] **Step 1:** write `LocalMedia.kt`, wire the channel, the two manifests, `MainActivity`, `bridge.dart`, `env.dart`.
- [ ] **Step 2:** `flutter analyze` and `dart test` → green.
- [ ] **Step 3:** `flutter build apk --debug --flavor full --target-platform android-arm64` → "Built". (Restart if Gradle freezes; no release build here.)
- [ ] **Step 4: Over the cable, if `adb devices` shows the Pixel** (otherwise write it in the report and move on): `adb install -r build\app\outputs\flutter-apk\app-full-debug.apk`, then `adb shell dumpsys package com.intee.mixtape | findstr /i "READ_MEDIA MANAGE_MEDIA"` shows the four requested permissions.
- [ ] **Step 5: Commit** "Android: read, copy and have the phone's media deleted".

### Task 5: the picker screen (2A, 2B, 2D)

**Files:**
- Create: `app/lib/ui/add_local.dart`
- Modify: `app/lib/main.dart` (route), `app/lib/l10n/strings.dart`
- Test: `app/test/l10n_test.dart` if this file already checks that every text exists in both languages (follow its usage)

**Interfaces:**
- Consumes: `bridge.access`, `requestAccess`, `localFolders`, `localFiles`, `localThumb`, `openAppSettings` (task 4); `PickSelection`, `LocalFile`, `LocalFolder` (task 2).
- Produces:

```dart
/// Opens the picker screen. [collectionId]: destination collection if it is
/// known (its name as title, its files greyed out). [single]: a single file,
/// returned as soon as it is tapped ("Find the file…"), of type [audio].
Future<List<LocalFile>?> pickLocalFiles(BuildContext context,
    {String? collectionId, bool single = false, bool? audio});
```
go_router route `/add` (query parameters `c`, `single`, `audio`), which `pickLocalFiles` pushes and whose result it awaits.

Screen decisions (mockups 2A, 2B, 2D; colours and radii taken from `collection_screen.dart`):
- Header: back, title "Add to *name*" (`collectionId` known) or "Add from this phone". No magnifier. Two chips "Videos" / "Sounds" (active: dark amber background, amber text), absent in `single` mode.
- Level 1: list of folders (2×2 mosaic of `covers`, name, location, count, chevron), "Récents" / "Recent" at the top (`bucket: null`, previews of the four most recent files, total count).
- Level 2: videos in a grid of 3, grouped "Today", "This week", then by month; rounded thumbnail (12), duration at the bottom right, selection circle at the top right. Sounds as rows: round thumbnail, title, "duration · folder", circle on the right. Android's back returns to level 1 without losing the selection.
- Selection: `PickSelection` held by the whole screen (both tabs, all folders). Selected: inner amber ring of 3 px and `rankOf` number in an amber circle.
- Greyed out (opacity 0.32, logo wave at the top left, not selectable): the files whose path is the `sourceId` of an `isLocal` media item of the `collectionId` collection. Nothing is greyed out without `collectionId`.
- Bottom button, amber, visible with at least one choice: "Add 3 videos" / "Add 2 sounds" / "Add 5 items" (mixed); it returns `selection.files`.
- Access: when a tab opens, `access` then `requestAccess` if `none` and never asked during this opening. Still `none` → explanatory text and an "Open settings" button (`openAppSettings`). `partial` → a line above the list, "Mixtape can only see some of your videos.", with "Allow all" (`requestAccess`).
- Thumbnails: `localThumb` on demand, bounded in-memory cache (200 entries), at most 4 requests at a time.
- Empty folder or tab: a sentence ("No videos on this phone.", "No sounds…").

Texts to add to `strings.dart` ("Add from the phone" section): `addFromPhone` "Ajouter depuis le téléphone" / "Add from this phone"; `addToName(name)` "Ajouter à $name" / "Add to $name"; `tabVideos` "Vidéos" / "Videos"; `tabSounds` "Sons" / "Sounds"; `recentFolder` "Récents" / "Recent"; `allFolders` "Tous les dossiers" / "All folders"; `today`, `thisWeek`; `addCount` (the three forms above, "Add 3 videos" / "Add 2 sounds" / "Add 5 items"); `noLocalVideos`, `noLocalSounds`; `mediaAccessNeeded` "Mixtape a besoin d'accéder aux vidéos et aux sons du téléphone pour vous les proposer." / "Mixtape needs access to this phone's videos and sounds to show them here."; `openSettings` "Ouvrir les réglages" / "Open settings"; `partialAccess` "Mixtape ne voit qu'une partie de vos vidéos." / "Mixtape can only see some of your videos."; `allowAll` "Tout autoriser" / "Allow all".

- [ ] **Step 1:** texts, screen, route. **Step 2:** `flutter analyze`, `dart test` → green.
- [ ] **Step 3: Commit** "Picker screen for the phone's media".

### Task 6: the "+" buttons, move or leave, the addition

**Files:**
- Modify: `app/lib/ui/add_local.dart` (the flow), `app/lib/ui/collection_screen.dart` (button 1A), `app/lib/ui/home_page.dart` (sheet 1C), `app/lib/ui/collections_screen.dart` if its "new collection" button goes through the same function, `app/lib/app/providers.dart`, `app/lib/ui/settings_screen.dart`, `app/lib/core/library_store.dart`, `app/lib/l10n/strings.dart`
- Test: `app/test/local_test.dart` (final message)

**Interfaces:**
- Consumes: `pickLocalFiles` (task 5), `LibraryService.addLocal`, `AddLocalReport` (task 2), `bridge.canManageMedia`, `openManageMedia`, `hasManageMedia` (task 4), existing `pickCollection` and `newCollection`.
- Produces:

```dart
/// The whole flow: choice of files, of the collection if [collectionId]
/// is null, "move or leave", addition with progress, final message.
Future<void> addFromPhone(BuildContext context, WidgetRef ref, {String? collectionId}); // add_local.dart

// LibraryController (providers.dart)
Future<AddLocalReport> addLocal(List<LocalFile> files, String collectionId,
    {required bool move, void Function(int done, int total)? onProgress});
/// The hidden side doesn't close during [window] (Android window opened by the app).
Future<T> duringSystemWindow<T>(Future<T> Function() window);

// lib/core/library_service.dart, next to addedMessage (pure Dart, tested)
String addLocalMessage(AddLocalReport report);

// LibraryStore
bool get manageMediaOffered; set manageMediaOffered(bool value); // prefs "manage_media_offered"
```

Decisions:
- **1A**: in the cover header, a neutral `_RoundButton` (card background, `Icons.add` icon, tooltip `tr.addFromPhone`) to the right of "Play" and "Shuffle"; the same one in the top bar once the cover header has scrolled away, next to the play button. It calls `addFromPhone(collectionId: id)`.
- **1C**: the "+" in the home screen header (both sides) opens a sheet with two rows: "New playlist" (current behaviour) and "Add from this phone" (subtitle "Une vidéo ou un son déjà enregistré ici" / "A video or sound already saved here"). With no collection at all on the side being shown, the second one first creates a collection (`newCollection`), then continues to it.
- From the home screen: after choosing the files, `pickCollection` on the collections of `state.shown`.
- **3A**: sheet "3 vidéos pour *nom*" (or "2 sons…", "5 médias…") / "Où doivent-elles vivre ?", two cards with no preselection, no checkbox:
  - "Déplacer dans Mixtape" — "Elles quittent leur dossier pour celui de la collection. Les supprimer de Mixtape les supprime du téléphone."
  - "Laisser à leur place" — "Mixtape garde seulement un lien. Les retirer de Mixtape ne supprime rien." Private collection: add "Elles restent visibles dans la galerie du téléphone."
  - On the hidden side, the title names the collection no differently than what the open hidden side already shows (we are in it): the name is allowed in the sheet, **not** in the final brief message.
  - English: "Move into Mixtape" — "They leave their folder for the collection's. Deleting them from Mixtape deletes them from the phone."; "Leave in place" — "Mixtape only keeps a link. Removing them from Mixtape deletes nothing."; "They stay visible in the phone's gallery."; "Where should they live?"
- Progress: non-dismissible dialog "Déplacement 2 sur 3" / "Moving 2 of 3" (for a link: no dialog, it is immediate).
- `LibraryController.addLocal` calls the service inside `duringSystemWindow` (Android's deletion request opens there), then refreshes the state. `pickLocalFiles` likewise wraps `requestAccess`. `duringSystemWindow` relies on the `_unlocking` mechanism: `lock()` has no effect while a window is in progress (counter).
- `addLocalMessage` (one sentence per non-zero count, joined by a space; `where` = `tr.theFaceB` for a private collection, its name otherwise):
  - added: the existing singular `tr.addedTo(where)` if `added == 1`, otherwise "3 médias ajoutés à $where" / "3 items added to $where";
  - `duplicates`: "1 déjà dans la collection" / "1 already in the collection";
  - `failed`: "1 n'a pas pu être ajouté" / "1 could not be added" (plurals: "2 n'ont pas pu être ajoutés");
  - `originalsKept`: "1 original est resté à sa place" / "1 original was left in place" (plural: "2 originaux sont restés à leur place");
  - collection null: `tr.couldNotAdd`.
  Shown by `showNotice`.
- **Permanent approval** (`hasManageMedia` only): after an `addLocal(move: true)` that added something, if `!store.manageMediaOffered && !await bridge.canManageMedia()`: dialog "Déplacer sans confirmation ?" / "Android demande votre accord à chaque déplacement. Vous pouvez autoriser Mixtape à gérer les médias une fois pour toutes." buttons "Plus tard" / "Autoriser" (→ `openManageMedia`). `manageMediaOffered = true` in both cases. Never offered when the hidden side is open (the settings screen would close it in the middle of a gesture): it will be at the next move on the main side.
  English: "Move without confirmation?" / "Android asks for your approval on every move. You can let Mixtape manage media once and for all." / "Later" / "Allow".
- Settings (`hasManageMedia` only): a row "Déplacer sans confirmation" / "Move without confirmation", subtitle "Autorisé" / "Non autorisé" ("Allowed" / "Not allowed"), which opens `openManageMedia`; read again on returning to the app.

- [ ] **Step 1: Failing tests** for `addLocalMessage`: simple addition on the main side (collection name), on the hidden side (never the name: `contains(collection.name)` false), each count, collection null; and in English with `tearDown(() => useLanguage('fr'))`.
- [ ] **Step 2:** implement the message, the controller, the flow, the two entry points, the settings.
- [ ] **Step 3:** `dart test`, `flutter analyze` → green.
- [ ] **Step 4: Commit** "Add from the phone: the entry points and the move / leave choice".

### Task 7: the collection — link badge, menus, deletions, vanished file, hidden side

**Files:**
- Modify: `app/lib/ui/collection_screen.dart`, `app/lib/ui/collections_screen.dart` (`deleteCollectionFlow`), `app/lib/ui/dialogs.dart` (`askDeleteCollection`), `app/lib/ui/player_screen.dart` (share button), `app/lib/app/providers.dart`, `app/lib/l10n/strings.dart`
- Read: the playback handler (`lib/`: look for `MixtapeAudioHandler`) for point 5 of Review Focus
- Test: `app/test/local_test.dart` (text of the collection dialog)

**Interfaces:**
- Consumes: `Item.linked`, `Item.isLocal`, `Library.linkedCount`, `Library.deletionCounts`, `moveLinkedIn`, `relink`, `leftOut` (tasks 1 and 3), `pickLocalFiles(single: true)` (task 5), `bridge.access` / `requestAccess` (task 4).
- Produces:

```dart
// lib/core/library_service.dart (pure Dart, tested)
String deleteCollectionMessage(({int stored, int linked}) counts);
// LibraryController
Future<ConvertOutcome> moveLinkedIn(String itemId);
Future<void> relink(String itemId, LocalFile file);
```

Decisions:
- **3B**: `_ReelTile` carries a link badge (`Icons.link`, 12 px, amber, on a rounded black square at 62%, top left) when `item.linked`, in both grids. Under the collection's name: "8 vidéos · 21 min · 3 liées" / "· 3 linked" when `linkedCount > 0`.
- **Menu of a media item** (`showItemMenu`): for a `linked` one, "Déplacer dans Mixtape" / "Move into Mixtape" (→ `moveLinkedIn`, progress, then message: `moved` nothing more, `originalKept` "The original was left in place", `failed` `tr.couldNotAdd`) and "Remove from Mixtape" instead of "Delete". For any `isLocal`: no "Share link", no "Open the original", no "Retry the download". The player's share button is already conditioned on `sourceUrl.isNotEmpty`: check.
- **4A**: confirmation for a link — title "Retirer de Mixtape ?" / "Remove from Mixtape?", text "Le fichier reste sur le téléphone, dans $dossier." / "The file stays on the phone, in $folder." (`$dossier`: name of the file's parent folder), button "Retirer" / "Remove". The other media items keep the current dialog.
- **4B**: `deleteCollectionMessage` — `linked == 0`: current text; mixed: "5 vidéos rangées dans Mixtape seront supprimées du téléphone. 3 vidéos liées restent à leur place : seul leur lien disparaît."; `stored == 0`: "Ses 3 vidéos liées restent à leur place : seul leur lien disparaît." English: "5 videos stored in Mixtape will be deleted from the phone. 3 linked videos stay where they are: only their link is removed." / "Its 3 linked videos stay where they are: only their link is removed." (singulars agreed). Shown by `askDeleteCollection`.
- **4C**: an `isLocal` with a `missing` failure: its menu offers "Retrouver le fichier…" / "Find the file…" (`pickLocalFiles(single: true, audio: item.audioOnly)` → `relink`) and "Remove from Mixtape", not "Retry the download". Sheet subtitle: existing `tr.errorLabel('missing')`.
- **Missing access**: at the top of the grid of a collection that has links whose type doesn't have `full` access, a line "Autoriser l'accès aux vidéos pour lire les médias liés" / "Allow access to videos to play linked media" ("aux sons" / "to sounds" depending on the type); tapping it calls `requestAccess` inside `duringSystemWindow`.
- **Move to the hidden side** (`LibraryController.setPrivate`): if the collection has links, add to the message emitted on `notices`: "3 vidéos liées restent visibles dans la galerie." / "3 linked videos stay visible in the gallery."
- **Send a mixtape**: after sending, if `leftOut(items) > 0`, message "2 médias du téléphone n'ont pas été envoyés." / "2 items from this phone were not sent."
- **Playback (Review Focus 5)**: read how the playback handler deals with an unreadable file. If it gets stuck or loops on the error, make it move on to the next media item (only once per media item, with no infinite loop if they all fail); if it already does, write it in the report with the line of code.

- [ ] **Step 1: Failing tests** for `deleteCollectionMessage` (three cases, singular and plural, English with a return to French).
- [ ] **Step 2:** implement. **Step 3:** `dart test`, `flutter analyze` → green.
- [ ] **Step 4: Commit** "Collection: linked media, deletions, vanished file".

### Task 8: build, cable, documentation

**Files:**
- Modify: `CLAUDE.md` (root), `docs/phone-checklist.md`

- [ ] **Step 1:** `flutter analyze` → nothing; `dart test` → all green.
- [ ] **Step 2:** `flutter build apk --release --flavor full --no-tree-shake-icons --target-platform android-arm64`, then the same with `--flavor play`. (The `llvm-strip … libpython.zip.so` message is harmless.)
- [ ] **Step 3: Check of the `play` flavor** (command from `CLAUDE.md`): none of the strings `AccountLoginActivity`, `accountLogin`, `accounts/login`, `sessionid`, `Connected accounts` in the `play` APK. Also check that `MANAGE_MEDIA` is not in its manifest (`aapt dump permissions` from the SDK, or `apkanalyzer manifest permissions`).
- [ ] **Step 4: Over the cable, if `adb devices` shows the Pixel**; otherwise record each point as "to check" in `docs/phone-checklist.md`:
  - `adb install -r build\app\outputs\flutter-apk\app-full-release.apk`; the app starts (`adb shell monkey -p com.intee.mixtape 1`, no crash in `adb logcat -d -s flutter AndroidRuntime`).
  - Push two test videos with the same name into two folders (`adb push essai.mp4 /sdcard/DCIM/Camera/essai.mp4` and `/sdcard/Download/essai.mp4`, then `adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/…` for each). The rest (link, move, delete, hidden side, `MANAGE_MEDIA` window, name collision — Review Focus 4) needs the screen: write it as a list of tests in `docs/phone-checklist.md`, with the `adb shell ls` command that confirms each result.
- [ ] **Step 5: `CLAUDE.md`**: in "Rules", the hidden side exception ("… always in the `.Mixtape` folders, except linked media items, which stay where the user left them") and a new rule ("A linked media item is never moved or deleted from the phone by Mixtape: see `linked` in `library_service.dart`"); in "Where to find what", the design and this plan; in "State", the paragraph of the day (done, built, not seen on screen); in "To do", the `READ_MEDIA_VIDEO` risk for Google Play and `MANAGE_MEDIA` never tried.
- [ ] **Step 6: Commit** "Add from the phone: documentation and checks".
