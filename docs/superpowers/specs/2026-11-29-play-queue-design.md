# Mixtape: the play queue and kept mixtapes

Design of 2026-11-29. Animated mockup: `docs/mockups/queue/index.html` (`node docs/serve.js`, then `http://localhost:8765/mockups/queue/`). The author has seen it and answered the three questions it left open; it is the reference for screens and gestures.

## Intent

Today, what plays is always a whole collection: "Play" plays it in order, "Shuffle" mixes it, tapping a video starts from that one. The author wants to be able, while listening, to **wander from collection to collection and add media (videos or audio-only items) to what comes next**, without interrupting playback.

What the author composes this way is a **queue of the moment**: it serves the current listening session and disappears when something else is started. If the author likes it, it can be **kept**: it becomes a collection on the home screen, playable again later in the same order.

## Goals

1. Add a media item to the queue from its menu (long press): "Play next" or "Add to queue".
2. Add several in a row with the "compose" mode: one tap adds, a second one removes, and the mode follows the author from one collection to another.
3. See at a glance what is in the queue: an amber number on the thumbnails, a "N up next" counter in the mini player.
4. Open the queue: see what is playing, what is waiting and what will come after; change the order, remove.
5. Keep the queue as a mixtape, without copying any file.

## Out of scope

- Adding a video to a kept mixtape without going through the queue ("Add to…" in the menu).
- Reordering or sorting a collection or a kept mixtape afterwards.
- Keeping the queue when the app is killed by Android: it lives in memory, like the player state today.
- Dragging a thumbnail to add it, or any gesture other than those of the mockup.
- Fixing swiping in the player (it is the neighbouring item's thumbnail that slides in, not its video).

## What would make this work a failure

- Playback that cuts out, skips or restarts from the beginning when something is added, removed or moved in the queue.
- Back-to-back playback with the screen off breaking: the next item must start without the app being on screen.
- The queue screen announcing one order and the player playing another, shuffle included.
- A video kept in a mixtape whose file is erased because it was deleted from its original collection.
- A video taking up its space twice on the phone because it is in two collections.
- A title, a name or a thumbnail from the hidden side leaking out of the hidden side (`CLAUDE.md` rule, unchanged).

## Constraints

- `CLAUDE.md` rules unchanged. In particular: the Android download code never reads the library; nothing in this work goes through it.
- Tests in pure Dart (`dart test`, `lib/core/` only): the playback order and the rules for kept mixtapes must live in `lib/core/` and be tested there.
- A single player (`media_kit`), driven by `MixtapeAudioHandler` (`lib/player/audio_handler.dart`), which feeds the notification, the lock screen and the headset buttons.
- Nobody but the author sees the screen: layout, gestures and playback are only checked by analysis and build. The list of what the author must look at is added to `docs/phone-checklist.md`.
- Identical in both flavors (`full`, `play`).
- Amber stays the only colour for primary actions; texts in French, "vidéo" and "son seul".

## Approaches considered

**Who holds the playback order**

1. *Chosen: the app.* A pure Dart model says at any moment what is playing, what is waiting and what follows. The player carries out this order; its shuffle mode is no longer used. The queue screen and the player cannot diverge, and everything can be tested without a phone.
2. *The player, as today.* The items are inserted into its list and shuffle is left to it. Less code, but `media_kit`'s shuffled order can't be read reliably: the queue screen would lie. Rejected.

**One video in two places** (the author's choice)

A. *Copy the files* into the kept mixtape's folder. Simple, but each kept video takes up its space twice and shows up twice in the gallery. Rejected.
B. *Chosen: a single file, referenced in several places.* The kept mixtape remembers the list of its videos and their order. The file stays in the folder of its "home" collection; if it is deleted from that one while another references it, it moves instead of being erased. More work (deletion, moves, hidden side), but no wasted space and no duplicate.

## Decided by the author

- The queue is the queue of the moment. **Tapping a video normally while a queue exists plays it right away and clears the queue.**
- The queue can be kept as a mixtape.
- A kept video **also stays in its original collection**. **Deleting it on one side only deletes it on that side.**
- The word "compose", the position of its button (top right of a collection) and the screens: **as in the mockup**, for now.
- Approach B for kept mixtapes.
- Two parts: first the queue, judged on screen, then "Keep as a mixtape".
- Mixing main side and hidden side in a single queue doesn't interest the author: no screen or setting for that. (The minimal safeguards below are my choices, so as not to break the project rule.)

Everything that follows and is not in this list is **my choice**, to correct if it doesn't fit.

---

## Part 1: the queue of the moment

### The three layers of what plays

- **Now playing**: the item that is playing.
- **The queue**: what the author added by hand, in order. An item appears in it at most once. It comes before everything else.
- **What follows**: the rest of the collection that was started (the "context"), in the collection's order or in a shuffled order. It loops, as today.

At the end of an item: if something is left in the queue, the first one leaves it and plays; otherwise what follows resumes where it stopped. A queue item that has played is no longer in it (its number disappears, the next ones close up).

**Never the same item twice in a row.** What follows skips an item of its context as long as it is in the queue, and also if it has already played from the queue during the current pass of the context. When the context loops, everything becomes playable again. Removing an item from the queue before it has played gives it back to what follows. The "Then" section of the sheet shows what follows, filtered this way (in the mockup, this list is frozen: don't rely on it).

**History is a thread walked in both directions.** "Previous" steps back one notch in what has been played; "Next" then moves forward again along that same thread, and only picks up the queue and then what follows once back at the end. Example: A1, then Q (queue), then A2; "Previous" replays Q, "Next" replays A2, "Next" again plays A3. Without a queue, this is today's behaviour. `neighbor(±1)` follows the same logic.

### Rules

| Gesture | Effect |
|---|---|
| "Add to queue" | At the end of the queue. Already in it: nothing changes, message "Already in the queue". |
| "Play next" | At the head of the queue. Already in it: it moves up to the head. |
| Tapping a thumbnail in compose mode | Not in the queue: at the end. Already in it: removed. |
| Tapping a video outside compose mode, "Play", "Shuffle", play or resume from the home screen | New context, **queue cleared**, without confirmation. Compose mode closes. |
| Next (player, mini player, headset, notification) | Like the end of an item. |
| Previous | After 3 seconds: back to the start of the item, as today. Otherwise: the item played just before, wherever it came from (see history above). The item left behind doesn't go back into the queue. |
| Player shuffle button | Shuffles or restores the order of **what follows** only. The queue keeps its order. |
| Repeat one | The current item repeats; the queue waits. |

- The two menu rows and the "compose" button only exist **if an item is loaded in the player** (playing or paused). Without playback in progress, there is no queue.
- Only a ready (downloaded) item can enter the queue. The current item is not added to it.
- If a queue item is deleted from the library or is no longer playable, it leaves the queue.
- The home screen's resume point ("last video listened to" in a collection) follows the context: an item played from the queue doesn't change it.
- Stopping the player (`stop`) clears the queue and closes compose mode.

### Screens (see the mockup)

- **A media item's menu** (`showItemMenu`, `lib/ui/collection_screen.dart`, and any other video menu in the app): "Play next" and "Add to queue" at the top, in amber. Short message after adding: "Added to the queue".
- **Collection**: "compose" button in the top bar. Mode active: it turns amber, each thumbnail that is not in the queue shows a dotted "+", tapping adds or removes. In both views (square, tall with titles). Outside the mode, the amber numbers stay on the queue's thumbnails.
- **Banner** "Tap the videos to add" + "Done", above the mini player, on every library screen while the mode is active. The home screen's recent videos follow the same rule as a collection's thumbnails. The rest (opening a collection, going back) behaves normally.
- **Mini player** (`lib/ui/mini_player.dart`): "N up next" badge when the queue is not empty. Tapping it opens the queue; tapping the rest of the bar opens the player, as today.
- **The queue**: a sheet that slides up from the bottom. "Now playing"; "Up next" (number, thumbnail, title, original collection, cross to remove, handle to drag; tapping a row plays it right away and takes it out of the queue); "Then · what follows in 'X'" (the next items of the context, dimmed, not editable). Empty queue: a sentence recalling the two ways to add. A discreet "Clear the queue" button.
- **Full-screen player** (`lib/ui/player_screen.dart`): a button that opens the same sheet.

### Hidden side, at a minimum

- What goes out to the system (notification, lock screen) is decided **item by item**: an item from the hidden side is neutral there ("Now playing", no thumbnail), whatever the context. Today it is one flag for the whole list.
- Screens read `state.shown`. In the queue sheet, a row whose item is not from the side being shown is veiled, as the mini player already is ("Now playing", no thumbnail or collection).

### Under the hood

- `lib/core/queue.dart` receives the model: context (IDs, current order, position), queue, history, and the operations of the table above. No dependency on Flutter or the player. Shuffling takes its random generator as a parameter, for the tests.
- `MixtapeAudioHandler` carries out this model: `media_kit`'s `setShuffle` stays false, `neighbor()` (the posters shown while swiping) and the queue published to `audio_service` are read from the model.
- The "compose mode" state and the queue are exposed to the screens through Riverpod, in memory.

**Left to the builder**: how to feed `media_kit`. Two options: keep its list aligned with the model (`add`, `remove`, `move`) or hand it the items as they come. Requirement: at the end of an item, the next one starts with the screen off, and no change to the queue touches the current item. Start with a throwaway trial on the Pixel of whichever option is chosen, before building on it.

### Tests and verification

- `dart test`: every row of the rules table, the context loop, shuffling that doesn't touch the queue, a deleted item leaving the queue.
- For the author to look at (to add to `docs/phone-checklist.md`): adding without the sound cutting out, back-to-back playback with the screen off over a queue of several items, drag to reorder, previous/next from the headset, notification for an item from the hidden side.

---

## Part 2: keep as a mixtape

### The model

- A video (`Item`) keeps **a home collection** (`collectionId`): its file is in that collection's folder. Nothing changes for the files of a video that isn't referenced anywhere.
- `Collection` gains an optional `order` field: the ordered list of the IDs of its videos. Absent for today's collections (their content stays "the attached videos, in the order they were added").
- When `order` exists, the content of the collection is: the videos of `order` that still exist, in that order, then the attached videos that are not in it (a share that arrived since), in the order they were added. A video in `order` attached elsewhere is **referenced**.
- `Library.itemsOf(collectionId)` returns this content. Screens, playback and duplicate detection at share time already go through it.
- A second accessor returns **only the attached videos**. Everything that touches files (`setPrivate`, `renameCollection`, `deleteCollection`, `setHideMedia`, the filing in `ingest`) goes through that one: the file of a referenced video never follows the collection that references it.

A kept mixtape is therefore an ordinary collection: it can be played, renamed, shared to, given a cover, moved to the hidden side. Nothing on screen tells a referenced video from an attached one. Its folder in the gallery only contains the videos attached to it (it may be empty).

### "Keep as a mixtape"

A button at the bottom of the queue sheet (hidden when the queue is empty). It asks for a name, prefilled "Mix of November 29" (today's date). The created collection references the items of the queue, in order; the current item is not part of it (as in the mockup). The queue doesn't change and playback continues. Short message: "Mixtape created".

### Rules

| Gesture, from collection C | Effect |
|---|---|
| Delete a video that C references | It leaves C. Nothing else changes. |
| Delete a video attached to C, referenced elsewhere | It leaves C. It attaches to the first collection that references it, and its file moves to that collection's folder. |
| Delete a video attached to C, referenced nowhere | As today: file and thumbnail erased. |
| Move to D a video attached to C | As today (the attachment and the file go to D). References elsewhere remain. If D already referenced it, it simply becomes attached there. |
| Move to D a video that C references | The reference goes from C to D. If D already contains it: refused, "already in the collection", as today. |
| Delete C | Its references disappear. Its attached videos referenced elsewhere attach to whoever references them; the others are deleted or moved, as today. |
| Rename a video | The title changes everywhere: it is the same video. |
| "Use as cover" | Applies to the collection you are in, referenced video included. |
| File gone from the phone | The video goes to failed everywhere it appears. |

- "Hide media", renaming a collection and the space used follow the home collection: unchanged. A referenced video is only counted once.
- The home screen's resume point remembers the collection that was **started**, not the item's home collection.
- Sides: a collection only references videos from its own side. "Keep" creates the mixtape on the side being shown and leaves out, without saying so, the items from the other side. When a collection changes side, the references that would cross the boundary (its own, and those that others make to its videos) are removed; no file is lost.
- Moving **one** video to a collection on the other side (a gesture that already exists in the menu) takes it over entirely: it attaches to the destination collection, its file follows, and all its references on the side it left are removed. This holds whether the video was attached or only referenced in the starting collection. It is the only exception to "deleting on one side only deletes on that side": hiding a video must hide it everywhere.

### Under the hood

- `LibraryService` (`lib/core/library_service.dart`): `deleteItem`, `moveItem`, `setCover` and `deleteCollection` must know **from which collection** the action is taken; `setPrivate` removes the references that cross the boundary. The screens pass the collection being shown.
- Old libraries: nothing to convert, `order` is absent.
- Left to the builder: the name of the field in the JSON, the exact shape of the signatures, the split into steps.

### Tests and verification

- `dart test`: every row of the table, the content of a collection with `order` (video gone, share arrived afterwards), changing sides, a duplicate when sharing to a mixtape that already references the video.
- Over the cable: after deleting a referenced video from its home collection, the file is in the mixtape's folder (`adb shell ls`), not erased.
- For the author to look at: keep a queue, play it again the next day, delete on one side then on the other.
