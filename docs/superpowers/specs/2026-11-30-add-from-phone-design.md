# Mixtape: adding a media item already on the phone

Design of 2026-11-30. Mockups: `docs/mockups/add/index.html` (numbers quoted below).

## Intent

Today, nothing gets into Mixtape other than through a shared link that is then downloaded. The author wants to be able to put in a video or a sound that is already on the phone (filmed, received, downloaded elsewhere), to listen to it in their collections like everything else.

After choosing the media, the author decides what happens to them:

- **Move into Mixtape**: the file leaves its folder for the collection's. It becomes a Mixtape media item like any other.
- **Leave in place**: Mixtape only keeps a link to the file. It is a **linked media item**.

The deletion rule, wanted by the author: Mixtape only deletes from the phone what it has stored in its own place (downloaded or moved). A linked media item only loses its link, whether that item alone or its whole collection is deleted.

## Goals

1. Add videos and sounds from the phone to a collection, several at once, from the collection (1A) or from the home screen (1C).
2. Pick them in a screen in Mixtape's colours: folders (2A), a folder's content (2B), sounds (2D).
3. Choose between moving and leaving in place, once for the whole selection (3A).
4. Recognize a linked media item in the collection (3B), and be able to move it into Mixtape later.
5. Delete without surprises: the dialog says what disappears from the phone and what stays on it (4A, 4B).
6. A linked media item whose file has disappeared stays visible and can be removed or found again (4C).
7. All of this on the hidden side too, links included (the author's decision).

## Out of scope

- Browsing all of storage like a file manager: only what MediaStore knows as a video or a sound is shown. A file in a hidden folder (name starting with a dot) doesn't appear.
- Adding a whole folder in one gesture, or following a folder (new files don't come in by themselves).
- Following a linked file that is moved or renamed elsewhere: it becomes "not found" (see 4C).
- Extracting the sound from a video on the phone ("audio only" stays specific to downloads).
- A "Remember this choice" checkbox (drawn in 3A): the question is asked at every add.
- SD card and USB drives: main storage only.

## What would make this work a failure

- A file the author left in place that Mixtape deletes from the phone, by whatever path: deleting the media item, the collection, renaming, "Hide media", moving to the hidden side, catch-up at launch.
- A file lost during a move: the original must only be deleted once its copy is complete and stored.
- An add abandoned silently: every failure (copy, Android refusal, permission) is shown on screen.
- On the main side, the picker screen giving away a hidden collection: a file linked from the hidden side must not show up there as "already in Mixtape".
- A deletion dialog that suggests a file stays when it goes, or the reverse.

## Constraints

- `CLAUDE.md` rules. The hidden side one ("its files are always in the `.Mixtape` folders") gets an exception, wanted by the author: linked media stay where they are. To be written into `CLAUDE.md` during implementation.
- A file created by another app doesn't belong to Mixtape: Android refuses to modify or delete it without the user's approval. `MediaFiles.move` and `delete` currently fail silently in that case.
- Reading other apps' videos and sounds requires the `READ_MEDIA_VIDEO` and `READ_MEDIA_AUDIO` permissions, which the app doesn't have today. On Android 14 and later, the user may grant only a selection of videos.
- `MainActivity` extends `AudioServiceActivity` and must keep doing so.
- Tests in pure Dart (`dart test`, `lib/core/` only): the logic that gets tested lives there.
- Texts in both languages, in `strings.dart`; amber keeps its roles (selection, "Add" button).
- Nobody but the author sees the screen.

## Approaches considered

**What "move" means**

1. *Chosen: copy into the collection's folder, then delete the original.* The copy is created by Mixtape, so it belongs to it: renaming the collection, hiding media, moving to the hidden side or deleting then work as for a download, without changing anything in the existing code. Deleting the original needs Android's approval (see "Android's approval"). Cost: the time of the copy and, during it, the space taken twice.
2. *Change the file's folder through MediaStore, with Android's approval.* Immediate, but the file stays the property of the other app: every later move or deletion would ask for approval again, including those the app does on its own (catch-up at launch). Rejected.

**The picker screen**

1. *Chosen: a Mixtape screen, fed by MediaStore.* It is what the author asked for (the app's look, folders, multiple selection) and the only way that gives the file's real location, needed for links and for moving.
2. *Android's photo picker.* No permission, but no design of our own, no folders and no real location: copies only. Rejected for `full`; kept in reserve for `play` (see "Flavors").
3. *Android's file picker (SAF).* Same design shortcoming, and its files can't be moved simply. Rejected.

**Recognizing a linked media item**

1. *Chosen: a `linked` flag on the video.* False by default: existing libraries load without migration. Every gesture that touches files checks it.
2. *Infer it from the location (outside the Mixtape folders).* Fragile: a file from an old installation or a failed move would look like links. Rejected.

## Overview

```
Picker screen (Dart) ──► list of chosen files (location, type, duration, title)
        │
        ├─ "Leave in place" ─► Item(source: local, linked: true, mediaPath: original location)
        │
        └─ "Move" ─► copy into the collection's folder (it belongs to Mixtape)
                     ─► Item(source: local, linked: false, mediaPath: location of the copy)
                     ─► deletion of the originals, with a single Android approval

Item.linked ──► never moved, never deleted from the phone by Mixtape
```

### Model (Dart, `lib/core/`)

- `Item.linked` (`bool`, JSON key `linked`, false by default).
- A media item from the phone has `source: 'local'`, `sourceUrl: ''` (it has no original link), `sourceId`: its location at the time it was added, `status: ready` from creation, `audioOnly` true for a sound.
- Title: for a sound, the title known to MediaStore, otherwise the file name without extension; `uploader`: a sound's artist if known. Duration and size come from MediaStore.
- Thumbnail: produced by Android when adding and stored with the others, in the app's private storage. It therefore no longer depends on the file, and nothing of it leaks out (hidden side).
- Duplicates: as for links, on `source` + `sourceId` + `audioOnly` within the same collection. The same file added twice to a collection is refused; it can be linked from several collections. A moved file also keeps its old location as `sourceId`: if its original stayed (see "Adding"), adding it again to the same collection is a duplicate.

### What `linked` changes in existing gestures

| Gesture | Linked media item |
|---|---|
| `deleteItem` | removes the video and its thumbnail; **doesn't call** `media.delete` |
| `deleteCollection` without a destination | same for each of its links |
| `deleteCollection` to another collection, `moveItem` | changes collection, the file doesn't move |
| `renameCollection`, `setHideMedia`, `setPrivate`, catch-up in `ingest()` | ignored: `_relocate` does nothing for a link |
| File gone (loop in `ingest()`) | as today: `failed` / `missing` |
| `retryItem` | not applicable (no link to download again): see 4C |

The safeguard is in a single place for moves (`_relocate`) and a single place for deletions (`deleteItem`), each covered by a test.

The space used count (Settings) doesn't count linked media: it isn't space taken by Mixtape.

### Adding (Dart, `LibraryService`)

- `addLocal(files, collectionId, {required bool move})`: creates the videos in the order of the selection, with consecutive dates (like `importMixtape`). Returns what was added, what was a duplicate, what failed.
- **Link**: nothing touches the file. Android provides the thumbnail.
- **Move**, for each file: copy to the collection's folder (hidden according to `_hidden(collection)`), create the video with the location of the copy, then note the original for deletion. Once all files are copied, a single request to delete the originals.
- **An original still linked elsewhere is never deleted.** Before the deletion request, any file pointed to by another linked media item, in any collection, on either side, is removed from the list. The copy is kept, and so is the original, and the final message counts it with the originals left in place, without saying why (the link may be on the hidden side). This is the first failure criterion: a file left in place doesn't disappear.
- If deleting the originals is refused (the user says no to Android): the copies stay in Mixtape, the originals stay where they are, and a message says so ("The originals were left in place"). Nothing is lost; the media are real Mixtape media, not links.
- If a copy fails (space, read): that video is not created, the partial copy is erased, the original is not touched, and the final message counts the failures.
- If the app is killed mid-copy: the original is intact; a partial copy may remain in the Mixtape folder with no associated video. Accepted for this version (see "Left to the implementer").
- **Converting a link** (a linked media item's menu → "Move into Mixtape"): the same path for a single file; the existing video keeps its identity, loses `linked` and takes the new location.

During the copy, the screen shows progress ("Moving 2 of 3"); this screen can't be left before the end.

### Android (`PlatformChannel`, a new file `LocalMedia.kt`)

New channel requests:

- State and request of the read permissions (`READ_MEDIA_VIDEO`, `READ_MEDIA_AUDIO`, and Android 14's partial access).
- List of folders containing videos, or sounds: name, relative location, count, four previews. "Recent" (everything, by date) is added at the top by Dart.
- Content of a folder, by descending date: ID, location, name, duration, size, date, and for a sound title and artist.
- Thumbnail of a file (`ContentResolver.loadThumbnail`), small for the picker screen, then large, written to the thumbnails folder, when adding. A sound without cover art has none: it shows like a media item without a thumbnail.
- Copy of a file into a collection's folder: same filing as `MediaFiles.publish` (visible folder through MediaStore, hidden folder by direct writing), but **without its fallback**: `publish` stores in the visible folder a file that the hidden folder refuses, which would put the copy from a hidden collection into the gallery. Here, a refused write is a copy failure. Returns the real location.
- Deleting the originals: `MediaStore.createDeleteRequest` for the whole list, launched from the activity; the answer (granted or refused) comes back to Dart.
- State of the permanent permission and opening of its settings screen (`full` only, see below).

Mixtape's own folders (`Movies/Mixtape`, `Music/Mixtape`) are excluded from the list: what is already in Mixtape isn't added to Mixtape.

### Android's approval

- With nothing more, deleting the originals brings up **one Android window per add**, whatever the number of files.
- `full` flavor: the `MANAGE_MEDIA` permission ("Media management", Android 12 and later) is declared in the `full` manifest. Mixtape offers to turn it on and opens the matching Android screen; once on, deleting the originals happens without a window. Refused or turned off, we fall back on the window at each add. Never asked again unprompted after a refusal; a row in Settings lets the user come back to it.
- `play` flavor: no `MANAGE_MEDIA`, the window at each move.

- The permanent permission only works with full access to videos and sounds; with partial access, the window will probably come back.
- The offer to turn on the permanent permission is made **after** the first completed move, for the following ones: no add waits on a trip through Android's settings.
- With this permission, Android may let Mixtape delete another app's file without asking anything. The Dart `linked` safeguard is therefore the only protection of a linked media item: `deleteItem` must never pass its location to `media.delete`.

This mechanism comes from Android's documentation and has not been tried on the Pixel: it is the first thing to check over the cable.

### Read permissions

- Requested the first time the picker screen opens: videos for the Videos tab, sounds for the Sounds tab.
- Refused: the screen explains it and offers to open the app's settings.
- Partial access (Android 14: "Select videos"): the manifest also declares `READ_MEDIA_VISUAL_USER_SELECTED`, so that the granted selection lasts. The screen shows only this selection, with a row to widen it.
- A linked media item needs access **as long as it is linked**: if the permission is withdrawn, or if partial access no longer covers its file, it becomes unplayable. It must not be marked "not found" for all that: the check for missing files only judges a link when access is full for its type (video or sound). Otherwise, the collection shows an "Allow access to videos" row and playback skips these media.

### Screens

**The "+" (1A, 1C).**

- Collection: a neutral round "+" button to the right of "Play" and "Shuffle"; once the cover has scrolled away, it is also in the top bar. It opens the picker screen for this collection.
- Home screen (main side as well as hidden side): the "+" in the header opens a sheet with two rows, "New playlist" and "Add from this phone". The second opens the picker screen; the collection is chosen after "Add", in a list of the collections of the side being shown (with "New playlist"), before question 3A.
- With no collection at all, the "Add from this phone" row first goes through creating a collection.

**The picker screen (2A, 2B, 2D).** Its own route (`/add`), new file `lib/ui/add_local.dart`.

- At the top: back, "Add to *collection*" (or "Add from this phone" when coming from the home screen). Two chips: Videos, Sounds.
- Videos: the list of folders (2A), "Recent" at the top. Tapping a folder shows its grid by date (2B): rounded thumbnails, duration, selection circle.
- Sounds: same list of folders, then the sounds as rows (2D): round thumbnail, title, duration and folder.
- Selection: tapping checks; amber ring and order number. It survives moving from one folder to another and from one tab to the other. The amber bottom button, "Add 3 videos" / "Add 2 sounds" / "Add 5 items", only appears with at least one choice.
- Already in the collection: greyed out, marked with the wave, not selectable. This only applies to the destination collection, so only when the screen was opened from a collection. Opened from the home screen, nothing is greyed out: duplicates are counted in the final message ("1 already in the playlist"). The screen therefore never says anything about other collections, or about the other side.
- Search (the magnifier in the mockups) and preview on long press are not part of this version.

**Move or leave (3A).** A sheet after "Add": "3 videos for Feel good", two cards, none preselected, no "Remember this choice" checkbox. Each card states its consequence on deletion. Tapping a card starts the add.

**In the collection (3B).** A chain link at the top left of a linked media item's thumbnail (square grid and tall grid). Under the collection's name, "· 3 linked" when there are any. Menu of a linked media item: "Move into Mixtape" and "Remove from Mixtape" instead of "Delete"; no "Share link" or "Open the original", for any media item from the phone.

**Deleting (4A, 4B).**

- Linked media item: "Remove from Mixtape?" — the file stays on the phone, in *folder*. "Remove" button.
- Media item stored in Mixtape (downloaded or moved): today's dialog.
- Collection: the message gives both counts when it is mixed ("5 videos stored in Mixtape will be deleted from the phone. 3 linked videos stay where they are."), a single sentence otherwise.

**File gone (4C).** The linked media item goes to the `missing` failure like any file that has disappeared; its thumbnail shows it. Its menu: "Find the file…" (the picker screen, a single file: it replaces the location and clears the failure) and "Remove from Mixtape". "Retry the download" is only offered for a media item that has an original link.

### Hidden side

- Adding from the phone exists on the hidden side, with both choices.
- "Move" stores the copy there in the `.Mixtape` folders, like any file of a hidden collection; the original is removed from the gallery.
- "Leave in place" is allowed there (the author's decision). The file stays visible in the gallery; the card says so on the hidden side ("They stay visible in the phone's gallery."). Nothing in Mixtape ties it to the hidden side: thumbnail in private storage, title masked in notifications as for any private playback.
- Moving a collection that contains links to the hidden side: the links stay where they are; the confirmation message points it out ("3 linked videos stay visible in the gallery").
- Picker screen opened on the main side: it only greys out what is already in the destination collection, which is public by definition; a file linked from a hidden collection is therefore not flagged there. Choosing it creates a second link; moving it keeps the original (see "Adding").
- The picker screen opened on the hidden side closes with it when the app leaves the screen. But the two windows it opens itself, the permission request and the deletion approval, send the app through `paused`: as for the fingerprint sheet, closing the hidden side is suspended during these two windows, from the opening of the picker screen until the final message, which doesn't name the collection. Android's settings screen (permanent permission, refused permission) is a real exit: the hidden side closes.

### Other places affected

- **Sending a mixtape**: a media item from the phone has no link, it isn't sent (that is already what the filter on `parseLink` does). The short message after sending says how many were left out.
- **Android Auto, player, play queue, cover**: a media item from the phone is a ready media item like any other; nothing to do.
- **Tutorial**: unchanged. It closes as soon as a media item exists on the main side, wherever it came from.

### Flavors

The feature is in both flavors; only `MANAGE_MEDIA` is specific to `full`.

Known risk for `play`: Google restricts `READ_MEDIA_VIDEO` to apps whose core is broad access to videos, and sends the others to its photo picker. If the listing is refused for that, the `play` flavor will have to go through that picker (no 2A/2B screen, copy only, no link) or lose adding videos. To settle before publication, not now; to add to the "before Google Play" list in `CLAUDE.md`. `READ_MEDIA_AUDIO` is not concerned.

## Decisions made by the designer (to correct if needed)

1. **"Move" copies then deletes the original**, so that the file belongs to Mixtape.
2. **If Android refuses to delete the originals**, the copies are kept and so are the originals; a message says so.
3. **Vocabulary**: "média lié", "Laisser à sa place", "Retirer de Mixtape". In English: "linked", "Leave in place", "Remove from Mixtape".
4. **No "Remember this choice"**: question 3A is asked at every add.
5. **No search or preview** in the picker screen for this version.
6. **Screens 3A, 3B, 4A, 4B, 4C** are taken from the mockups as is: the author chose 1A, 1C, 2A, 2B and 2D and didn't comment on the others.
7. **From the home screen, the collection is chosen after the files.**
8. **Only what is already in the destination collection is greyed out**; the same file can be linked from several collections.
9. **`MANAGE_MEDIA` in `full` only**, never in `play`.
10. **The feature is in both flavors**, with the `play` risk noted above.
11. **Linked media don't count** in the space used shown in Settings.
12. **Title of a media item from the phone**: file name without extension (or the sound's title), editable like the others.
13. **Moving a file that is linked elsewhere keeps the original**, so as not to break any other link.
14. **A link unplayable for lack of access is not "not found"**: it is only judged gone with full access.
15. **The permanent permission is offered after the first move**, not before.

## Left to the implementer

- The names of the channel methods and the split of `LocalMedia.kt`.
- Lazy loading and caching of the picker screen's thumbnails.
- The exact form of the progress during the copy.
- Cleaning up a partial copy left by an app killed along the way (possible: a temporary file renamed at the end).
- Detecting `MANAGE_MEDIA` (`MediaStore.canManageMedia`) and the intent that opens its setting.
- The exact texts, in both languages.

## Verification

- **Dart tests** (`lib/core/`): `addLocal` linked and moved (order, dates, duplicates, a failed copy, refused deletion, original still linked elsewhere never deleted); `deleteItem` and `deleteCollection` never call `media.delete` for a link, and call it for a moved one; `renameCollection`, `setHideMedia`, `setPrivate`, `moveItem` and the catch-up in `ingest()` never call `media.move` for a link; converting a link; a missing link marked `missing`, but not when the permission is lacking; "find" clears the failure; loading a library without the `linked` field; "already in the collection" limited to the destination collection; sending a mixtape without the media from the phone.
- **Over the cable**: push a test video into `/sdcard/DCIM/Camera`, add it; linked, it is still there after deleting the media item and then the collection; moved, it is under `Movies/Mixtape/<folder>/` and no longer in `DCIM/Camera`; on the hidden side, under `Movies/.Mixtape/<folder>/`. Check how `MANAGE_MEDIA` behaves (window or not).
- **On screen, by the author only**: the collection's "+" and the home screen's sheet, the picker screen, sheet 3A, the chain link, the dialogs, Android's windows.

## Order of work

1. Model and gestures: `Item.linked`, safeguards in `_relocate` and `deleteItem`, `addLocal`, conversion, "find"; all of `lib/core/`, with its tests.
2. Android: permissions, lists of folders and files, thumbnails, copy, deleting the originals, `MANAGE_MEDIA` in `full`.
3. Picker screen (folders, grid, sounds, selection).
4. The "+" buttons (collection, home screen sheet), choosing the collection from the home screen, sheet 3A, progress.
5. Collection: chain link, count, menus, deletion dialogs, file gone.
6. Hidden side: the card's text, the message when moving to the hidden side, closing suspended during Android's windows while adding.
7. Analysis, tests, build of both flavors, installation, checks over the cable; update of `CLAUDE.md` (hidden side rule, status, `play` risk) and of `docs/phone-checklist.md`.
