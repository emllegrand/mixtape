# Play queue, part 1 (the queue of the moment) — implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** during playback, add media items to what comes next (long press or "compose" mode), see that queue, reorder it, without ever cutting the sound.

**Architecture:** a pure Dart model, `PlaySession` (`lib/core/queue.dart`), holds the order: current media item, queue, rest of the collection that was started, history. `MixtapeAudioHandler` carries it out by giving `media_kit` only two media items at a time, the current one and the next one; `media_kit`'s shuffle mode is no longer used. The screens read the queue through Riverpod.

**Tools:** Dart (`lib/core/` tested by `dart test`), Flutter 3.50 / Riverpod 3 / go_router, `media_kit` 1.2, `audio_service` 0.18. No new dependency.

**Design:** `docs/superpowers/specs/2026-11-29-play-queue-design.md`, "Part 1" section. Screen mockup: `docs/mockups/queue/index.html`. Part 2 ("Keep as a mixtape") will have its own plan.

## General constraints

- Commands from `app/`, tools in the PATH (see `app/README.md`): `flutter analyze`, `dart test`.
- Material comes from `package:material_ui/material_ui.dart`. The tests don't import Flutter and only cover `lib/core/`.
- `player.setShuffle(true)` is never called again: the order comes from `PlaySession`.
- Adding, removing or moving in the queue never touches the current media item (no `player.open`, no `seek`).
- Nothing from the hidden side leaves the open hidden side: the screens read `state.shown`; what goes out to the system is decided media item by media item.
- App text and commits in French, identifiers in English. "video", "audio only". Amber (`amber`, `onAmber` from `lib/app/theme.dart`) is the only colour for the main actions and for the queue numbers.
- Identical in the `full` and `play` flavors. Nothing goes through the Android download code.
- One commit per task, message in French, ending with the co-author lines used in the repository.
- Release build always with `--no-tree-shake-icons`. Don't restart a background job stopped by the PC unless the author asks for it.
- Nobody other than the author sees the screen: never write that a screen or a playback "works", only what the analysis, the tests, the build and the cable have shown.

## Points to watch during review

1. **Collection with a single media item, empty queue**: "Next" replays it, swiping in the player offers no neighbour. → test in task 1.
2. **The whole started collection has gone through the queue**: when the queue empties, the rest resumes (it doesn't spin idly, doesn't get stuck). → test in task 2.
3. **Media item deleted while it is in the queue, or while it is playing**: it leaves the queue; if it was playing, we move on to the next one. → `retain` test in task 2, wiring in task 4.
4. **Adding to the queue after going back** ("Previous" then adding): "Next" first retraces the path already taken, the queue comes after. → test in task 2.
5. **Reordering by dragging**: `ReorderableListView` gives a `newIndex` off by one when moving a row down; `move(from, to)` expects the final position. → test in task 2, conversion in task 5.

---

### Task 1: `PlaySession`, context and history

**Files:**
- Modify: `app/lib/core/queue.dart` (keep `PlayQueue` and `buildQueue`, add the class)
- Test: `app/test/queue_test.dart` (new)

**Interfaces:**
- Produces:

```dart
class PlaySession {
  /// [context]: identifiers of the started collection, in its order. Not empty.
  /// [start] absent: the first one, or a random media item if [shuffle].
  PlaySession({
    required List<String> context,
    String? start,
    String? contextId,
    bool shuffle = false,
    Random? random,
  });

  String? get contextId;      // the started collection
  String get current;
  bool get shuffled;
  bool get currentFromQueue;  // the current media item comes from the queue
  List<String> get upNext;    // the queue, unmodifiable
  List<String> get rest;      // the rest, see task 2

  String next();              // end of media item, or "Next"
  String? previous();         // null if there is nothing before
  String? peek(int delta);    // what next() (1) or previous() (-1) would play; null if nothing or if it is the current media item
}
```

Behaviour: the context loops. The history is a thread: `previous()` goes back one step, `next()` first moves forward again along the thread and only draws a new media item once at its end. The thread keeps at most 200 media items. `rest`: one round of the context starting from the context media item played last, without the current media item.

- [ ] **Step 1: write the tests**

```dart
import 'package:mixtape/core/queue.dart';
import 'package:test/test.dart';

PlaySession abc([String start = 'a']) =>
    PlaySession(context: ['a', 'b', 'c'], start: start, contextId: 'col');

void main() {
  group('session: context', () {
    test('starts at the tapped media item, the rest in order', () {
      final s = abc('b');
      expect(s.current, 'b');
      expect(s.rest, ['c', 'a']);
      expect(s.upNext, isEmpty);
      expect(s.contextId, 'col');
      expect(s.currentFromQueue, isFalse);
    });
    test('without a start, begins at the first one', () {
      expect(PlaySession(context: ['a', 'b']).current, 'a');
    });
    test('next moves forward and loops', () {
      final s = abc();
      expect([s.next(), s.next(), s.next()], ['b', 'c', 'a']);
    });
    test('peek announces next without changing anything', () {
      final s = abc();
      expect(s.peek(1), 'b');
      expect(s.current, 'a');
      expect(s.next(), 'b');
    });
    test('previous then next retrace the same path', () {
      final s = abc();
      s.next();
      s.next();
      expect(s.peek(-1), 'b');
      expect(s.previous(), 'b');
      expect(s.peek(1), 'c');
      expect(s.next(), 'c');
      expect(s.next(), 'a');
    });
    test('nothing before the first media item played', () {
      final s = abc();
      expect(s.peek(-1), isNull);
      expect(s.previous(), isNull);
      expect(s.current, 'a');
    });
    test('a single media item: it loops, with no neighbour', () {
      final s = PlaySession(context: ['a']);
      expect(s.peek(1), isNull);
      expect(s.next(), 'a');
      expect(s.rest, isEmpty);
    });
    test('empty context refused', () {
      expect(() => PlaySession(context: []), throwsArgumentError);
    });
  });
}
```

- [ ] **Step 2: run, see it fail.** `dart test test/queue_test.dart` → compilation failure (`PlaySession` unknown).
- [ ] **Step 3: write `PlaySession`** in `lib/core/queue.dart` with the interface above (`upNext` stays empty in this task, `shuffle` is handled in task 2). No Flutter import.
- [ ] **Step 4: run again.** `dart test test/queue_test.dart` → everything passes. `dart test` → nothing broken.
- [ ] **Step 5: commit** "Play queue: the model, context and history".

---

### Task 2: `PlaySession`, the queue, shuffling, vanished media items

**Files:**
- Modify: `app/lib/core/queue.dart`
- Test: `app/test/queue_test.dart`

**Interfaces:**
- Consumes: `PlaySession` from task 1.
- Produces, on `PlaySession`:

```dart
bool enqueue(String id);          // at the end; false if already in the queue or if it is the current media item
void playNext(String id);         // at the head; moves up if already there; no effect on the current media item
bool toggle(String id);           // compose: true = added, false = removed (or refused: current media item)
void remove(String id);
void move(int from, int to);      // indices in upNext; [to] is the final position
void clearQueue();
int rankOf(String id);            // rank in the queue starting from 1; 0 if not in it
String jumpTo(String id);         // plays a queue media item right away and takes it out
void setShuffled(bool value, {Random? random});
bool retain(bool Function(String id) keep);  // false if the current media item is no longer kept
```

Rules (design, "The three layers" and "Rules"):
- `next()` at the end of the thread: the head of the queue if it isn't empty, otherwise the rest.
- The rest skips a context media item while it is in the queue, and if it has played from the queue during the current round. When the context loops, this memory is cleared. `rest` applies the same filter (the part after the loop only excludes the queue).
- `setShuffled(true)` shuffles the whole context and puts the context media item played last at the head; `false` restores the collection's order, position kept. The queue doesn't move.
- `retain` removes from the queue, the context and the thread every media item not kept, except the current media item (the player decides what to do with it). If the context ends up empty, it is reduced to the current media item.

- [ ] **Step 1: add the tests**

```dart
  group('session: queue', () {
    test('add at the end, only once, never the current media item', () {
      final s = abc();
      expect(s.enqueue('x'), isTrue);
      expect(s.enqueue('y'), isTrue);
      expect(s.enqueue('x'), isFalse);
      expect(s.enqueue('a'), isFalse);
      expect(s.upNext, ['x', 'y']);
      expect([s.rankOf('x'), s.rankOf('y'), s.rankOf('z')], [1, 2, 0]);
    });
    test('play next puts at the head, or moves up', () {
      final s = abc()..enqueue('x')..enqueue('y');
      s.playNext('y');
      expect(s.upNext, ['y', 'x']);
      s.playNext('z');
      expect(s.upNext, ['z', 'y', 'x']);
    });
    test('compose: one tap adds, the next removes', () {
      final s = abc();
      expect(s.toggle('x'), isTrue);
      expect(s.toggle('x'), isFalse);
      expect(s.toggle('a'), isFalse);
      expect(s.upNext, isEmpty);
    });
    test('the queue goes first, then the rest resumes where it was', () {
      final s = abc()..enqueue('x');
      expect(s.peek(1), 'x');
      expect(s.next(), 'x');
      expect(s.currentFromQueue, isTrue);
      expect(s.upNext, isEmpty);
      expect(s.next(), 'b');
      expect(s.currentFromQueue, isFalse);
    });
    test('never the same one twice: skipped until the loop', () {
      final s = abc()..enqueue('b');
      expect(s.rest, ['c']);
      expect([s.next(), s.next(), s.next(), s.next()], ['b', 'c', 'a', 'b']);
    });
    test('removed from the queue before playing: given back to the rest', () {
      final s = abc()..enqueue('b')..remove('b');
      expect(s.rest, ['b', 'c']);
    });
    test('the whole context went through the queue: the rest resumes', () {
      final s = abc()..enqueue('b')..enqueue('c');
      expect([s.next(), s.next(), s.next(), s.next()], ['b', 'c', 'a', 'b']);
    });
    test('move to the final position', () {
      final s = abc()..enqueue('x')..enqueue('y')..enqueue('z');
      s.move(2, 0);
      expect(s.upNext, ['z', 'x', 'y']);
      s.move(0, 2);
      expect(s.upNext, ['x', 'y', 'z']);
    });
    test('play a queue row right away', () {
      final s = abc()..enqueue('x')..enqueue('y');
      expect(s.jumpTo('y'), 'y');
      expect(s.upNext, ['x']);
      expect(s.currentFromQueue, isTrue);
      expect(s.previous(), 'a');
    });
    test('previous puts nothing back into the queue', () {
      final s = abc()..enqueue('x');
      s.next();
      expect(s.previous(), 'a');
      expect(s.upNext, isEmpty);
      expect([s.next(), s.next()], ['x', 'b']);
    });
    test('adding after going back: the path already taken first', () {
      final s = abc();
      s.next();
      s.previous();
      s.enqueue('x');
      expect([s.next(), s.next()], ['b', 'x']);
    });
    test('clear', () {
      final s = abc()..enqueue('x')..clearQueue();
      expect(s.upNext, isEmpty);
      expect(s.next(), 'b');
    });
  });

  group('session: shuffle', () {
    const six = ['a', 'b', 'c', 'd', 'e', 'f'];
    test('shuffles the rest, not the queue, and can be undone', () {
      final s = PlaySession(context: six, start: 'c')..enqueue('x');
      s.setShuffled(true, random: Random(1));
      expect(s.shuffled, isTrue);
      expect(s.current, 'c');
      expect(s.upNext, ['x']);
      expect(s.rest.toSet(), {'a', 'b', 'd', 'e', 'f'});
      s.setShuffled(false);
      expect(s.rest, ['d', 'e', 'f', 'a', 'b']);
    });
    test('started in shuffle: a random start, the whole context', () {
      final s = PlaySession(context: six, shuffle: true, random: Random(1));
      expect(six, contains(s.current));
      expect({s.current, ...s.rest}, six.toSet());
    });
  });

  group('session: vanished media items', () {
    test('leave the queue and the rest', () {
      final s = abc()..enqueue('x')..enqueue('b');
      expect(s.retain((id) => id != 'x' && id != 'c'), isTrue);
      expect(s.upNext, ['b']);
      expect(s.rest, isEmpty);
    });
    test('the current media item vanishing is reported', () {
      final s = abc();
      expect(s.retain((id) => id != 'a'), isFalse);
      expect(s.next(), 'b');
    });
    test('vanished from the history: previous skips it', () {
      final s = abc();
      s.next();
      s.next();
      s.retain((id) => id != 'b');
      expect(s.previous(), 'a');
    });
  });
```

(add `import 'dart:math';` at the top of the test file)

- [ ] **Step 2: run, see it fail.** `dart test test/queue_test.dart` → unknown methods.
- [ ] **Step 3: write the methods** in `PlaySession`.
- [ ] **Step 4: run again.** `dart test` → everything passes.
- [ ] **Step 5: commit** "Play queue: the queue, shuffling, vanished media items".

---

### Task 3: the player carries out `PlaySession`

After this task the app behaves as before (no screen for the queue yet), but the order comes from the model. **This is the test on the Pixel that the design asks for: don't start task 4 before the author's feedback.**

**Files:**
- Modify: `app/lib/player/audio_handler.dart`, `app/lib/ui/play.dart`, `app/lib/ui/player_screen.dart` (swiping: lines that call `_handler.player.next()` / `.previous()`), `app/lib/app/providers.dart` (`_notePlayed`)

**Interfaces:**
- Consumes: `PlaySession` (tasks 1 and 2), `buildQueue` (existing).
- Produces, on `MixtapeAudioHandler`:

```dart
/// What the player needs to know about a media item when loading or announcing it.
class MediaInfo {
  const MediaInfo({required this.item, required this.source, this.album, this.private = false});
  final Item item;
  final MediaSource source;
  final String? album;   // name of the media item's collection
  final bool private;    // hidden side media item: neutral for the system
}
typedef MediaDescriber = MediaInfo? Function(String id);  // null: media item vanished or not ready

Future<void> start(PlaySession session, {required MediaDescriber describe});  // replaces playQueue
PlaySession? get session;                 // null if nothing is loaded
Stream<void> get sessionChanges;          // emitted after any change to the model (media item, queue, shuffle, stop)

bool enqueue(String id);
void playNext(String id);
bool toggleQueued(String id);
void removeQueued(String id);
void moveQueued(int from, int to);
void clearQueue();
Future<void> playQueued(String id);       // jumpTo
Future<void> goPrevious();                // goes back along the thread, without the 3-second rule
Future<void> retain(bool Function(String id) keep);
```

`playQueue`, `items`, `_items`, `_collectionName`, `_private`, `_sources` go away. `currentItem`, `neighbor`, `seekBy`, `mode`, `modeStream`, `setMode`, `videoController` keep their signature.

**Decisions:**
- `media_kit` only receives **two media items**: `[current, session.peek(1)]` (only one if `peek(1)` is null). `Media.extras['id']` carries the identifier, as it does today.
- Playlist mode: `PlaylistMode.single` in "repeat one"; `PlaylistMode.loop` when there is only one media item (it loops on itself); `PlaylistMode.none` otherwise.
- On each `player.stream.playlist` event, read the identifier at `playlist.index`. If it is `session.current`: nothing. If it is the announced next one: `session.next()`, then `player.remove(0)` and `player.add(...)` of the new `peek(1)`. This is the only place where the model moves forward "on its own".
- Change to the queue or to shuffling: if `peek(1)` has changed, replace **only** the second media item (`player.remove(1)` then `player.add`). Never `player.open`.
- `skipToNext`: `player.next()` (the catch-up above does the rest). `skipToPrevious`: 3-second rule unchanged, otherwise `goPrevious()`. `goPrevious`, `playQueued`, `start`: update the model then `player.open(Playlist([...]), play: true)`.
- `setMode`: `shuffle` ↔ `session.setShuffled`, then resync the second media item.
- `neighbor(delta)`: `describe(session.peek(delta))?.item`.
- A media item that `describe` returns as null when it is loaded is removed from the model (`retain`) and we take the next one.
- `retain`: applies `session.retain`; if the current media item is no longer kept, move on to the next one, or `stop()` if there is none.
- `_mediaItem`: neutral title, artist, album and thumbnail **if `info.private`**, media item by media item (existing `neutralTitle`).
- Queue published to `audio_service` (`queue.add`): the current media item then `upNext`. `skipToQueueItem(i)`: `i == 0` no effect, otherwise `playQueued`.
- `_onError`: the "the whole queue fails" threshold becomes the size of the context plus that of the queue.
- `stop()`: sets `session` to null and emits.
- `play.dart`: `_start` builds `PlaySession(context: ids from buildQueue, start: startId, contextId: collection.id, shuffle: shuffle)` and a `describe` that reads `ref.read(libraryProvider).library` (ready item, `mediaPath`, thumbnail, name and side of its collection). The mode switch around starting (shuffle requested, or back to continuous when a specific video is tapped) is kept.
- `player_screen.dart`: swiping calls `_handler.skipToNext()` and `_handler.goPrevious()`.
- `providers.dart`, `_notePlayed`: record nothing if `player.session?.currentFromQueue` is true.

- [ ] **Step 1: rewrite `audio_handler.dart`** according to the decisions above.
- [ ] **Step 2: adapt `play.dart`, `player_screen.dart`, `providers.dart`.**
- [ ] **Step 3: check.** `flutter analyze` → no issues. `dart test` → everything passes.
- [ ] **Step 4: build.** `flutter build apk --release --flavor full --no-tree-shake-icons --target-platform android-arm64` → APK produced.
- [ ] **Step 5: deliver to the author.** If `adb devices` sees the Pixel: `adb install -r build\app\outputs\flutter-apk\app-full-release.apk`. Otherwise, upload the APK where the author can download it from the phone.
- [ ] **Step 6: commit** "Player: the playback order comes from the app, two media items at a time".
- [ ] **Step 7: stop and ask the author** to try: play a collection and let three media items play one after another with the screen off; next and previous (buttons, headset, notification); swipe in the player; "Shuffle" then back to the order; "repeat one"; a collection with a single video. If screen-off continuous playback breaks, go back to them before going further: the fallback is to load the next media item at the end of each one.

---

### Task 4: the queue in the app state, and the two menu rows

**Files:**
- Create: `app/lib/app/queue_providers.dart`
- Modify: `app/lib/ui/collection_screen.dart` (`showItemMenu`), `app/lib/ui/play.dart`

**Interfaces:**
- Consumes: the `MixtapeAudioHandler` interface (task 3), `libraryProvider`, `playerProvider`.
- Produces:

```dart
class QueueState {
  const QueueState({this.loaded = false, this.current, this.contextId, this.upNext = const [], this.rest = const []});
  final bool loaded;          // a media item is loaded in the player
  final String? current;
  final String? contextId;
  final List<String> upNext;
  final List<String> rest;
  int rankOf(String id);      // 1…n, 0 if not in it
  bool canAdd(Item item);     // loaded, item ready, not the current media item
}

final queueProvider = NotifierProvider<QueueController, QueueState>(QueueController.new);
class QueueController extends Notifier<QueueState> {
  bool add(Item item);        // "Add to queue"
  void playNext(Item item);   // "Play next"
  bool toggle(Item item);     // compose
  void remove(String id);
  void move(int from, int to);
  void clear();
  Future<void> play(String id);
}

final composeProvider = NotifierProvider<ComposeController, bool>(ComposeController.new);
class ComposeController extends Notifier<bool> { void open(); void close(); }
```

**Decisions:**
- `QueueController.build` listens to `handler.sessionChanges` and rebuilds the state from `handler.session`.
- It also listens to `libraryProvider`: on every library change, `handler.retain((id) => library.item(id)?.isReady ?? false)`.
- `composeProvider` goes back to false when `loaded` becomes false and when `contextId` or the starting media item changes through a new start: `play.dart` calls `close()` in `_start`.
- Menu of a media item: if `queue.canAdd(item)`, two rows at the top (before "Retry", "Use as cover"…), icon and text in `amber`: `Icons.playlist_play` "Play next", `Icons.playlist_add` "Add to queue".
- Brief messages (`showNotice`): "Playing next", "Added to the queue", "Already in the queue".

- [ ] **Step 1: write `queue_providers.dart`.**
- [ ] **Step 2: add the two rows to `showItemMenu`** and their messages; `close()` of compose mode in `play.dart`.
- [ ] **Step 3: check.** `flutter analyze`, `dart test`.
- [ ] **Step 4: commit** "Play queue: play next and add to queue from a video's menu".

---

### Task 5: the "Play queue" sheet

**Files:**
- Create: `app/lib/ui/queue_sheet.dart`
- Modify: `app/lib/ui/player_screen.dart` (button)

**Interfaces:**
- Consumes: `queueProvider`, `libraryProvider` (`state.shown`, `state.library`), `Thumbnail` from `lib/ui/thumbnail.dart`, `PlayingWave` from `lib/ui/wave.dart`.
- Produces: `Future<void> showQueueSheet(BuildContext context)`.

**Decisions (see the mockup, steps 13 to 15):**
- `showModalBottomSheet`, `isScrollControlled: true`, handle, height 85% of the screen. Title "Play queue".
- "Now playing" section: the wave, the thumbnail, the title, the collection's name.
- "Up next · added by you" section: `ReorderableListView`; each row: number in an `amber` circle, thumbnail, title, original collection, cross ("Remove from queue"), handle (`ReorderableDragStartListener`). Tapping the row: `play(id)`. Dragging: `move(oldIndex, newIndex > oldIndex ? newIndex - 1 : newIndex)`.
- Empty queue: instead of the rows, "Nothing in the queue. Long-press a video, or use the compose button at the top of a playlist."
- "Then · the rest of "*name of the started collection*"" section: the first 10 of `rest`, at 50% opacity, with no action. Section absent if `rest` is empty.
- At the bottom, a "Clear queue" text button, absent if the queue is empty.
- A media item that is not in `state.shown` (hidden side seen from the main side): veiled row, title `MixtapeAudioHandler.neutralTitle`, neither thumbnail nor collection. If the started collection is not in `state.shown`, the header of the last section is "Then · the rest".
- The sheet rebuilds with `queueProvider`: a media item that finishes while it is open updates it.
- Full-screen player: an `Icons.queue_music` button, tooltip "Play queue", next to the existing share button; it opens the sheet.

- [ ] **Step 1: write `queue_sheet.dart`.**
- [ ] **Step 2: add the button to the player.**
- [ ] **Step 3: check.** `flutter analyze`, `dart test`.
- [ ] **Step 4: commit** "Play queue: the sheet, from the player".

---

### Task 6: the mini player announces the queue, the compose mode banner

**Files:**
- Modify: `app/lib/ui/mini_player.dart`, `app/lib/ui/collection_screen.dart` and `app/lib/ui/collections_screen.dart` (`bottomNavigationBar`)

**Interfaces:**
- Consumes: `queueProvider`, `composeProvider`, `showQueueSheet`.
- Produces: `class LibraryBottomBar extends ConsumerWidget` (in `mini_player.dart`): the compose mode banner above `MiniPlayer`. `MiniPlayer` and `MiniPlayer.height` keep their meaning (`PlayerRise` uses them).

**Decisions:**
- `MiniPlayer`: between the title and the pause button, an "N up next" badge (`amber` border and text, transparent background) when `upNext` isn't empty. Tapping it opens `showQueueSheet`; the rest of the bar opens the player as it does today. Veiled bar (hidden side media item, side closed): no badge.
- Banner, visible when `composeProvider` is true: `Icons.playlist_add` icon, "Tap the videos to add", filled `amber` "Done" button (`close()`). `amber` border, rounded corners, as in the mockup.
- Both library screens pass `bottomNavigationBar: const LibraryBottomBar()`.

- [ ] **Step 1: write the badge and `LibraryBottomBar`.**
- [ ] **Step 2: wire both screens.**
- [ ] **Step 3: check.** `flutter analyze`, `dart test`.
- [ ] **Step 4: commit** "Play queue: counter in the mini player, compose mode banner".

---

### Task 7: compose, in a collection and on the home screen

**Files:**
- Modify: `app/lib/ui/collection_screen.dart` (top bar, `_ReelTile`, `onTap`), `app/lib/ui/home_page.dart` (recent videos, around line 675)

**Interfaces:**
- Consumes: `queueProvider`, `composeProvider`.
- Produces: `_ReelTile` receives `rank` (`int`, 0 = not in the queue) and `composing` (`bool`).

**Decisions:**
- Top bar of a collection: an `Icons.playlist_add` `_RoundButton`, tooltip "Compose the queue", before the thumbnails button, **present only if `queue.loaded`**. Active mode: `amber` background, `onAmber` icon; tapping again closes the mode.
- Thumbnail, top left: `rank > 0` → `amber` circle of 24 with the rank in `onAmber`, bold, **in compose mode and outside it**; otherwise, in compose mode and if `queue.canAdd(item)` → circle of 24 in white dashes with "+". In both views (square, tall).
- Tapping a thumbnail in compose mode: `toggle(item)` if `canAdd` or if it is already in the queue; otherwise nothing (video not ready, current media item). A long press always opens the menu. Outside compose mode: today's behaviour.
- Recent videos on the home screen: same rule on tap, same mark on the thumbnail.
- "Play", "Shuffle", the home screen play buttons and resume stay as they are: they start playback, so they clear the queue and close the mode (task 4).

- [ ] **Step 1: button and thumbnails of `collection_screen.dart`.**
- [ ] **Step 2: recent videos of `home_page.dart`.**
- [ ] **Step 3: check.** `flutter analyze`, `dart test`.
- [ ] **Step 4: commit** "Play queue: compose mode".

---

### Task 8: deliver and record

**Files:**
- Modify: `docs/phone-checklist.md`, `CLAUDE.md` ("State" section), `app/README.md` if the code layout is described there file by file

- [ ] **Step 1: add to `docs/phone-checklist.md`** a "Play queue" section: adding through the menu without cutting the sound; "Play next"; compose mode from one collection to another, numbers closing up; "N up next" and opening the sheet; drag to reorder, cross, tap a row, "Clear queue"; screen-off continuous playback over a queue of several media items; previous and next on the headset; tapping a video clears the queue; neutral notification for a hidden side media item added from the hidden side.
- [ ] **Step 2: update `CLAUDE.md`**: a line in "Installed … but not yet judged on screen", and the mention that the playback order comes from `PlaySession` (`lib/core/queue.dart`), `media_kit` only receiving two media items.
- [ ] **Step 3: check and build.** `flutter analyze`, `dart test`, then the release build from task 3.
- [ ] **Step 4: deliver** over the cable or through a release, as in task 3.
- [ ] **Step 5: commit** "Play queue: what remains to be looked at on the phone".
- [ ] **Step 6: report to the author**: what was checked (analysis, tests, build, installation) and what wasn't (everything that is seen or heard).
