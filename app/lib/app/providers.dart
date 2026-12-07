/// App state (Riverpod).
library;

import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/download_batch.dart';
import '../core/face_b_guard.dart';
import '../core/library_service.dart';
import '../core/local_media.dart';
import '../core/mixtape_share.dart';
import '../core/models.dart';
import '../player/audio_handler.dart';
import 'env.dart';
import '../l10n/strings.dart';

/// Provided at startup, in main().
final serviceProvider =
    Provider<LibraryService>((ref) => throw UnimplementedError('serviceProvider'));
final playerProvider =
    Provider<MixtapeAudioHandler>((ref) => throw UnimplementedError('playerProvider'));

class LibraryState {
  const LibraryState({
    this.library = Library.empty,
    this.wifiOnly = false,
    this.squareGrid = true,
    this.lastCollectionId,
    this.lastItemIds = const {},
    this.download,
    this.hideMedia = false,
    this.faceB = false,
    this.faceBScreenshots = false,
    this.tutorialSeen = false,
    this.controlsHideSeconds = 3,
  });

  /// The whole library, both sides. Screens display [shown].
  final Library library;

  /// The hidden side is open: the app shows the hidden playlists, and only
  /// them. In memory only: closed at every launch.
  final bool faceB;

  /// Screenshots allowed while the hidden side is open.
  final bool faceBScreenshots;

  /// The tutorial on the empty home screen has already been closed.
  final bool tutorialSeen;

  /// Seconds of video playback before the player hides its controls; 0: never.
  final int controlsHideSeconds;

  /// The library of the side shown.
  Library get shown => library.face(private: faceB);

  /// Is there at least one hidden playlist?
  bool get hasFaceB => library.collections.any((c) => c.isPrivate);

  /// The collections a video can be put into: all of them when the hidden
  /// side is open, only the main-side ones otherwise.
  List<Collection> get destinations => faceB ? library.collections : shown.collections;

  /// Media stored in hidden folders, invisible in the gallery.
  final bool hideMedia;

  /// The current series of downloads, or null if there is none.
  final DownloadStatus? download;
  final bool wifiOnly;

  /// Square thumbnails without titles, or tall ones with titles.
  final bool squareGrid;

  /// Last collection played on the side shown.
  final String? lastCollectionId;

  /// Last video played in each collection.
  final Map<String, String> lastItemIds;

  LibraryState withLibrary(Library library, DownloadStatus? download) => LibraryState(
        library: library,
        wifiOnly: wifiOnly,
        squareGrid: squareGrid,
        lastCollectionId: lastCollectionId,
        lastItemIds: lastItemIds,
        download: download,
        hideMedia: hideMedia,
        faceB: faceB,
        faceBScreenshots: faceBScreenshots,
        tutorialSeen: tutorialSeen,
        controlsHideSeconds: controlsHideSeconds,
      );
}

class LibraryController extends Notifier<LibraryState> {
  Timer? _timer;
  Future<void>? _refreshing;
  final _batch = DownloadBatch();

  /// Hidden side open. Never written to disk.
  bool _faceB = false;

  /// The system unlock sheet is on screen.
  bool _unlocking = false;

  /// Android windows opened by the app (permission, deletion consent). An
  /// exit during one of them closes the hidden side when it ends: always for
  /// a dialog, and for a window that can cover the screen if the app has not
  /// come back (see [FaceBGuard]).
  late final _windows = FaceBGuard(
    close: () {
      if (_faceB && !_unlocking) _close(keepSecure: true);
    },
    resumed: () => WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
  );

  /// Snackbars to show the user (e.g. "already in the playlist").
  final notices = StreamController<String>.broadcast();

  LibraryService get _service => ref.read(serviceProvider);

  @override
  LibraryState build() {
    // While the app is on screen, check regularly how the downloads are
    // doing. If some are running: progress twice a second, and every two
    // seconds the storing of those that have finished. Otherwise, one pass
    // every ten seconds (a share may have arrived from another app).
    var ticks = 0;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
      ticks++;
      final busy = state.library.items.any((i) => i.isInProgress);
      if (ticks % (busy ? 4 : 20) == 0) {
        refresh();
      } else if (busy) {
        _pollProgress();
      }
    });
    ref.onDispose(() => _timer?.cancel());
    // Every change of video in the player is recorded.
    final played = ref.read(playerProvider).mediaItem.listen((media) {
      if (media != null) Future.microtask(() => _notePlayed(media.id));
    });
    ref.onDispose(played.cancel);
    Future.microtask(refresh);
    return _read();
  }

  LibraryState _read() {
    final library = _service.read();
    return LibraryState(
      library: library,
      wifiOnly: _service.store.wifiOnly,
      squareGrid: _service.store.squareGrid,
      lastCollectionId: _service.store.lastCollectionOf(private: _faceB),
      lastItemIds: _service.store.lastItems,
      // The download bar only talks about the side shown.
      download: _batch.update(library.face(private: _faceB).items),
      hideMedia: _service.store.hideMedia,
      faceB: _faceB,
      faceBScreenshots: _service.store.faceBScreenshots,
      tutorialSeen: _service.store.tutorialSeen,
      controlsHideSeconds: _service.store.controlsHideSeconds,
    );
  }

  /// Only re-reads the progress of running downloads: a few small files,
  /// without going through the whole library again.
  void _pollProgress() {
    final library = state.library;
    var changed = false;
    final items = <Item>[];
    for (final item in library.items) {
      final progress = item.isInProgress ? _service.store.jobProgress(item.id) : null;
      if (progress != null && progress != item.progress) {
        changed = true;
        items.add(item.copyWith(status: ItemStatus.downloading, progress: progress));
      } else {
        items.add(item);
      }
    }
    if (!changed) return;
    final updated = Library(collections: library.collections, items: items);
    state = state.withLibrary(updated, _batch.update(updated.face(private: _faceB).items));
  }

  /// Stores the finished downloads, then reads the library again.
  Future<void> refresh() => _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<void> _refresh() async {
    try {
      final report = await _service.ingest();
      if (report.duplicates > 0) {
        notices.add(tr.alreadyInCollection(report.duplicates));
      }
    } on Object {
      // Unreadable file, system job unavailable: try again on the next pass.
    }
    state = _read();
    _publishShortcuts();
  }

  /// Android only offers the main-side collections for direct sharing.
  void _publishShortcuts() => unawaited(bridge.setShortcuts(state.library));

  // ---- hidden side ---------------------------------------------------------

  /// Opens the hidden side: fingerprint, otherwise the phone's PIN. Returns
  /// false if the person gives up or if the phone has no screen lock.
  Future<bool> unlock() async {
    if (_faceB) return true;
    if (_unlocking) return false;
    _unlocking = true;
    try {
      if (!await bridge.unlockFaceB()) return false;
      _faceB = true;
      await bridge.setSecure(!_service.store.faceBScreenshots);
      state = _read();
      return true;
    } finally {
      _unlocking = false;
    }
  }

  /// Closes the hidden side. No effect while the unlock sheet is on screen:
  /// it sends the app to the background for a moment.
  /// During a window of [duringSystemWindow], the closing waits for the
  /// window to end ([closePending]).
  ///
  /// [keepSecure]: the app leaves the screen while its last frame is still
  /// the hidden side. The screen stays protected (black preview in recent
  /// apps) until [releaseSecure], on return.
  void lock({bool keepSecure = false}) {
    if (!_faceB || _unlocking || !_windows.mayClose()) return;
    _close(keepSecure: keepSecure);
  }

  /// The app is closed (swiped away from recent apps): the hidden side
  /// closes, even if an Android window is still waiting for its answer.
  void lockOnExit() => _windows.detach();

  void _close({required bool keepSecure}) {
    _faceB = false;
    if (!keepSecure) unawaited(bridge.setSecure(false));
    state = _read();
  }

  /// The hidden side does not close during [window]: an Android window
  /// opened by the app, of kind [kind] (media access request:
  /// [SystemWindowKind.fullScreen]; deletion consent:
  /// [SystemWindowKind.dialog]), which is not an exit from the app. Reentrant.
  Future<T> duringSystemWindow<T>(SystemWindowKind kind, Future<T> Function() window) =>
      _windows.during(kind, window);

  /// The request to delete the originals: a dialog.
  Future<T> _deleteWindow<T>(Future<T> Function() window) =>
      duringSystemWindow(SystemWindowKind.dialog, window);

  /// The app left the screen during an Android window, with the hidden side
  /// open: the closing waits for the window to end. Until then, nothing of
  /// the hidden side may be seen (curtain).
  bool get closePending => _windows.pending;

  /// Completes when no closing is waiting any more (see [closePending]).
  Future<void> get closeSettled => _windows.settled;

  /// Lifts the screen protection if the hidden side is indeed closed.
  void releaseSecure() {
    if (!_faceB) unawaited(bridge.setSecure(false));
  }

  static String get noScreenLock => tr.noScreenLock;

  /// Moves the collection to the hidden side, or back to the main side.
  /// What goes wrong (no screen lock, files left in place) is announced
  /// through [notices]: the screen the action came from has often gone in
  /// the meantime, since the home screen flips over.
  Future<void> setPrivate(String collectionId, bool private) async {
    if (private && !await bridge.canUnlock()) return notices.add(noScreenLock);
    if (!await unlock()) return;
    if (private) {
      // Before touching the files: Android forgets its shortcut right away.
      final library = state.library;
      unawaited(bridge.setShortcuts(Library(
        items: library.items,
        collections: [
          for (final c in library.collections)
            c.id == collectionId ? c.copyWith(isPrivate: true) : c,
        ],
      )));
    }
    // The play queue points to the old locations: stop it if it is playing a
    // video of this collection.
    final player = ref.read(playerProvider);
    final playing = player.mediaItem.value?.id;
    if (playing != null && state.library.item(playing)?.collectionId == collectionId) {
      await player.stop();
    }
    var failures = 0;
    try {
      failures = await _service.setPrivate(collectionId, private);
    } finally {
      state = _read();
      _publishShortcuts();
    }
    // Linked media do not move: they stay in the gallery.
    final linked = private ? state.library.linkedCount(collectionId) : 0;
    final message = [
      if (failures > 0) tr.filesNotMoved(failures),
      if (linked > 0) tr.linkedStayVisible(linked),
    ].join(' ');
    if (message.isNotEmpty) notices.add(message);
  }

  void setFaceBScreenshots(bool value) {
    _service.store.faceBScreenshots = value;
    if (_faceB) unawaited(bridge.setSecure(!value));
    state = _read();
  }

  Future<void> _after(Future<void> action) async {
    try {
      await action;
    } finally {
      state = _read();
    }
  }

  /// A collection created from the hidden side is born hidden.
  String createCollection(String name) {
    final id = _service.createCollection(name, private: _faceB).id;
    state = _read();
    _publishShortcuts();
    return id;
  }

  /// Creates a collection from a received mixtape, on the side shown.
  /// Returns null if none of its links could be added.
  Future<ImportedMixtape?> importMixtape(SharedMixtape mixtape, {String? name}) async {
    try {
      return await _service.importMixtape(mixtape, name: name, private: _faceB);
    } finally {
      state = _read();
      _publishShortcuts();
    }
  }

  Future<void> renameCollection(String id, String name) =>
      _after(_service.renameCollection(id, name));

  Future<void> deleteCollection(String id, {String? moveTo}) =>
      _after(_service.deleteCollection(id, moveTo: moveTo));

  void setCover(String itemId) {
    _service.setCover(itemId);
    state = _read();
  }

  /// "Choose an image...": Android's photo picker, then the image set on the
  /// media item [itemId] or, without it, on the collection [collectionId].
  /// The picker covers the screen: the hidden side stays open during it.
  /// Returns null if nothing was chosen, true if the image is set, false if
  /// it could not be read or set.
  Future<bool?> chooseImage({String? itemId, String? collectionId}) async {
    final owner = itemId ?? collectionId;
    if (owner == null) return false;
    final String? path;
    try {
      path = await duringSystemWindow(
        SystemWindowKind.fullScreen,
        () => bridge.pickImage(_service.imageTarget(owner)),
      );
    } on Object {
      return false;
    }
    if (path == null) return null;
    try {
      return itemId != null
          ? _service.setItemImage(itemId, path)
          : _service.setCollectionImage(owner, path);
    } finally {
      state = _read();
    }
  }

  /// "Remove the image" of the media item [itemId] or the collection [collectionId].
  void removeImage({String? itemId, String? collectionId}) {
    if (itemId != null) {
      _service.setItemImage(itemId, null);
    } else if (collectionId != null) {
      _service.setCollectionImage(collectionId, null);
    }
    state = _read();
  }

  void renameItem(String id, String title) {
    _service.renameItem(id, title);
    state = _read();
  }

  /// Returns false if the video is already in the target collection.
  Future<bool> moveItem(Item item, String collectionId) async {
    try {
      return await _service.moveItem(item.id, collectionId);
    } finally {
      state = _read();
    }
  }

  /// Adds phone files (see [LibraryService.addLocal]). The hidden side stays
  /// open during Android's deletion request, and only during it: leaving the
  /// app during the copies closes it.
  /// Never throws: an unexpected failure returns a report without a
  /// collection, which [addLocalMessage] reports as "couldn't be added".
  Future<AddLocalReport> addLocal(
    List<LocalFile> files,
    String collectionId, {
    required bool move,
    void Function(int done, int total)? onProgress,
  }) async {
    try {
      return await _service.addLocal(
        files,
        collectionId,
        move: move,
        onProgress: onProgress,
        systemWindow: _deleteWindow,
      );
    } on Object {
      return const AddLocalReport();
    } finally {
      state = _read();
    }
  }

  /// "Move into Mixtape" a linked media item (see [LibraryService.moveLinkedIn]).
  /// As with [addLocal], the hidden side only stays open during Android's
  /// deletion request. An unexpected failure counts as [ConvertOutcome.failed].
  Future<ConvertOutcome> moveLinkedIn(String itemId) async {
    try {
      return await _service.moveLinkedIn(itemId, systemWindow: _deleteWindow);
    } on Object {
      return ConvertOutcome.failed;
    } finally {
      state = _read();
    }
  }

  /// "Find the file...". false if the link was not changed: no longer a
  /// link, or file already in the collection. An unexpected failure counts as false.
  Future<bool> relink(String itemId, LocalFile file) async {
    try {
      return await _service.relink(itemId, file);
    } on Object {
      return false;
    } finally {
      state = _read();
    }
  }

  Future<void> deleteItem(String id) => _after(_service.deleteItem(id));

  Future<void> retryItem(String id) => _after(_service.retryItem(id));

  /// Remembers where playback is: the home screen will offer to resume at this video.
  void _notePlayed(String itemId) {
    final item = state.library.item(itemId);
    if (item == null) return;
    if (state.lastCollectionId == item.collectionId &&
        state.lastItemIds[item.collectionId] == itemId) {
      return;
    }
    _service.store.setLastItem(
      item.collectionId,
      itemId,
      private: state.library.isPrivateItem(itemId),
    );
    state = _read();
  }

  void setTutorialSeen() {
    _service.store.tutorialSeen = true;
    state = _read();
  }

  void setControlsHideSeconds(int value) {
    _service.store.controlsHideSeconds = value;
    state = _read();
  }

  void setSquareGrid(bool value) {
    _service.store.squareGrid = value;
    state = _read();
  }

  /// Puts the media into the hidden folders, or takes them out. Returns the
  /// number of files that could not be moved.
  Future<int> setHideMedia(bool value) async {
    try {
      return await _service.setHideMedia(value);
    } finally {
      state = _read();
    }
  }

  void setWifiOnly(bool value) {
    _service.store.wifiOnly = value;
    state = _read();
  }
}

final libraryProvider = NotifierProvider<LibraryController, LibraryState>(LibraryController.new);
