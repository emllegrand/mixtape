/// Actions on the library, and picking up finished downloads.
///
/// Pure Dart: downloading and the files of the visible folder go through two
/// interfaces, implemented by the Android code and replaced by fakes in tests.
library;

import 'dart:io';

import 'package:uuid/uuid.dart';

import 'library_store.dart';
import 'links.dart';
import 'local_media.dart';
import 'mixtape_share.dart';
import 'models.dart';
import '../l10n/strings.dart';

/// Schedules and cancels downloads (Android system jobs).
abstract interface class Downloader {
  Future<void> enqueue({
    required String id,
    required String url,
    required bool audioOnly,
    required String folder,
    required String collectionId,
    required bool wifiOnly,
    required bool hidden,

    /// Collection of the hidden side: notifications must say nothing about it.
    required bool private,
  });

  Future<void> cancel(String id);

  /// IDs of the downloads scheduled or running.
  Future<Set<String>> pending();
}

/// Files of the visible folder (`Movies/Mixtape`, `Music/Mixtape`) or, with
/// the "Hide media from the gallery" setting, of its hidden twin (`Movies/.Mixtape`...).
abstract interface class MediaFiles {
  /// Puts the file in a collection's folder, hidden if [hidden].
  /// Returns its location (unchanged if it was already there), or null if
  /// the move failed.
  Future<String?> move(
    String path, {
    required bool audioOnly,
    required String folder,
    required bool hidden,
  });

  Future<void> delete(String path);
}

/// Wraps an Android window opened by the app (the request to delete the
/// originals), which is not an exit from the app: the app keeps the hidden
/// side open during it. It only wraps that request, never the copies:
/// leaving the app during a copy does close the hidden side.
typedef SystemWindow = Future<T> Function<T>(Future<T> Function() window);

/// What "Move into Mixtape" did to a linked media item.
enum ConvertOutcome { moved, originalKept, failed }

enum AddOutcome { added, duplicate, refused, youtubeBlocked, noCollection }

/// Snackbar after a share. A hidden playlist is never named in it.
String addedMessage(AddOutcome outcome, Collection collection) {
  final where = collection.isPrivate ? tr.theFaceB : collection.name;
  return switch (outcome) {
    AddOutcome.added => tr.addedTo(where),
    AddOutcome.duplicate => tr.alreadyIn(where),
    AddOutcome.youtubeBlocked => tr.youtubeUnsupported,
    AddOutcome.refused || AddOutcome.noCollection => tr.couldNotAdd,
  };
}

/// Snackbar after adding from the phone: one sentence per non-zero count.
/// When there are several sentences, each ends with a period. A hidden
/// playlist is never named in it.
String addLocalMessage(AddLocalReport report) {
  final collection = report.collection;
  if (collection == null) return tr.couldNotAdd;
  final where = collection.isPrivate ? tr.theFaceB : collection.name;
  final parts = [
    if (report.added == 1) tr.addedTo(where),
    if (report.added > 1) tr.itemsAddedTo(report.added, where),
    if (report.duplicates > 0) tr.alreadyInTheCollection(report.duplicates),
    if (report.failed > 0) tr.couldNotBeAdded(report.failed),
    if (report.originalsKept > 0) tr.originalsLeftInPlace(report.originalsKept),
  ];
  if (parts.isEmpty) return tr.couldNotAdd;
  if (parts.length == 1) return parts.single;
  return parts.map((part) => '$part.').join(' ');
}

/// Text of the deletion dialog of a collection (mockup 4B): what leaves the
/// phone with it, and the linked media, which stay there.
///
/// [withMoveChoice]: the dialog also offers "Move the videos
/// elsewhere", which deletes nothing. The counts are then presented as the
/// consequence of "Delete everything" only.
String deleteCollectionMessage(({int stored, int linked}) counts, {bool withMoveChoice = false}) {
  final (:stored, :linked) = counts;
  if (linked == 0) return tr.collectionContains(stored);
  final text = stored == 0
      ? tr.itsLinkedStayInPlace(linked)
      : '${tr.storedWillBeDeleted(stored)} ${tr.linkedStayInPlace(linked)}';
  return withMoveChoice ? tr.ifDeleteAll(text) : text;
}

/// What importing a received mixtape gave.
class ImportedMixtape {
  const ImportedMixtape(this.collection, {required this.added, this.skipped = 0});

  final Collection collection;

  /// Videos queued for download.
  final int added;

  /// Links refused or duplicated.
  final int skipped;

  /// Snackbar. A hidden playlist is never named in it.
  String get message => collection.isPrivate
      ? tr.mixtapeCreatedFaceB(added)
      : tr.mixtapeCreated(collection.name, added);
}

class IngestReport {
  const IngestReport({this.changed = false, this.duplicates = 0});

  /// Something changed in the library.
  final bool changed;

  /// Downloads that turned out to be duplicates.
  final int duplicates;
}

class LibraryService {
  LibraryService({
    required this.store,
    required this.downloader,
    required this.media,
    this.blockYoutube = false,
    this.local,
    bool Function(String path)? exists,
  }) : _exists = exists ?? ((path) => File(path).existsSync());

  final LibraryStore store;
  final Downloader downloader;
  final MediaFiles media;

  /// Phone files to add. Downloads do not need it.
  final LocalMedia? local;

  /// Google Play flavor: YouTube refused as soon as it is shared.
  final bool blockYoutube;
  final bool Function(String path) _exists;

  static const _uuid = Uuid();

  /// File moves in progress: between the moment a file changes place and the
  /// moment the library knows it, it must not be taken for missing.
  int _relocating = 0;
  bool _placesChecked = false;

  Library read() => store.read();

  /// Puts all media into the hidden folders, or takes them out.
  /// Returns the number of files that could not be moved. Future downloads
  /// follow the setting.
  Future<int> setHideMedia(bool hidden) async {
    store.hideMedia = hidden;
    final library = store.read();
    var failures = 0;
    for (final item in library.items) {
      final collection = library.collection(item.collectionId);
      if (item.mediaPath == null || collection == null) continue;
      if (!await _relocate(item.id, collection)) failures++;
    }
    return failures;
  }

  /// Moves the collection to the hidden side, or back out. Its files go into
  /// the hidden folders (or come back, depending on the setting). Returns the
  /// number of files that could not be moved.
  Future<int> setPrivate(String collectionId, bool private) async {
    final collection = store.locked(() {
      final current = store.read().collection(collectionId);
      if (current == null) return null;
      final updated = current.copyWith(isPrivate: private, updatedAt: store.clock());
      store.putCollection(updated);
      return updated;
    });
    if (collection == null) return 0;
    var failures = 0;
    for (final item in store.read().itemsOf(collectionId)) {
      if (!await _relocate(item.id, collection)) failures++;
    }
    return failures;
  }

  /// Should this collection's files be in the hidden folders?
  bool _hidden(Collection collection) => store.hideMedia || collection.isPrivate;

  // ---- collections -------------------------------------------------------

  Collection createCollection(String name, {bool private = false}) {
    final clean = name.trim();
    if (clean.isEmpty) throw ArgumentError('empty collection name');
    return store.locked(() {
      final now = store.clock();
      final collection = Collection(
        id: _uuid.v4(),
        name: clean,
        folder: folderName(clean, store.read().collections.map((c) => c.folder)),
        createdAt: now,
        updatedAt: now,
        usedAt: now,
        isPrivate: private,
      );
      store.putCollection(collection);
      return collection;
    });
  }

  /// Renames the collection and its visible folder.
  Future<void> renameCollection(String id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final renamed = store.locked(() {
      final library = store.read();
      final current = library.collection(id);
      if (current == null) return null;
      final others = [
        for (final c in library.collections)
          if (c.id != id) c.folder,
      ];
      final updated = current.copyWith(
        name: clean,
        folder: folderName(clean, others),
        updatedAt: store.clock(),
      );
      store.putCollection(updated);
      return updated.folder == current.folder ? null : updated;
    });
    if (renamed == null) return;
    for (final item in store.read().itemsOf(id)) {
      await _relocate(item.id, renamed);
    }
  }

  /// Deletes the collection. Its videos go to [moveTo], or are deleted.
  Future<void> deleteCollection(String id, {String? moveTo}) async {
    final library = store.read();
    if (library.collection(id) == null) return;
    final target = moveTo == null ? null : library.collection(moveTo);
    for (final item in library.itemsOf(id)) {
      // A video already present in the target is not kept twice.
      if (target == null || !await moveItem(item.id, target.id)) await deleteItem(item.id);
    }
    final image = store.locked(() {
      final image = store.read().collection(id)?.imagePath;
      store.removeCollection(id);
      return image;
    });
    store.removeThumb(image);
  }

  // ---- chosen pictures ---------------------------------------------------

  /// New location, in `thumbs/`, for a chosen picture. A new name for each
  /// choice: the old picture does not come back from the screens' cache.
  String imageTarget(String ownerId) =>
      '${store.thumbsDir.path}/image-$ownerId-${store.clock()}.jpg';

  /// Sets the picture [path] (already written in `thumbs/`) on the media
  /// item, or removes it if [path] is null. The replaced picture is deleted.
  /// The media file is never touched. false if the media item has gone in
  /// the meantime: the new picture is then deleted.
  bool setItemImage(String itemId, String? path) => store.locked(() {
        final item = store.read().item(itemId);
        if (item == null) {
          store.removeThumb(path);
          return false;
        }
        if (item.imagePath != path) store.removeThumb(item.imagePath);
        store.putItem(item.copyWith(
          imagePath: path,
          clearImage: path == null,
          updatedAt: store.clock(),
        ));
        return true;
      });

  /// Sets the picture [path] on the collection, or removes it if [path] is
  /// null. A picture that is set becomes the cover: the media item chosen
  /// as the cover until then no longer is.
  bool setCollectionImage(String collectionId, String? path) => store.locked(() {
        final collection = store.read().collection(collectionId);
        if (collection == null) {
          store.removeThumb(path);
          return false;
        }
        if (collection.imagePath != path) store.removeThumb(collection.imagePath);
        store.putCollection(collection.copyWith(
          imagePath: path,
          clearImage: path == null,
          clearCover: path != null,
          updatedAt: store.clock(),
        ));
        return true;
      });

  // ---- videos ------------------------------------------------------------

  /// Creates a collection from a received mixtape and starts its downloads,
  /// in the order of the message. Returns null if no link could be added
  /// (YouTube in the Google Play flavor): nothing is created.
  Future<ImportedMixtape?> importMixtape(
    SharedMixtape mixtape, {
    String? name,
    bool private = false,
  }) async {
    final wanted = (name ?? mixtape.name ?? '').trim();
    final collection = createCollection(wanted.isEmpty ? tr.receivedMixtape : wanted, private: private);
    // Consecutive dates: the library sorts by date added.
    final first = store.clock();
    var added = 0;
    for (final (index, entry) in mixtape.entries.indexed) {
      final outcome = await addLink(
        entry.url,
        collection.id,
        audioOnly: entry.audioOnly,
        at: first + index,
      );
      if (outcome == AddOutcome.added) added++;
    }
    if (added == 0) {
      store.locked(() => store.removeCollection(collection.id));
      return null;
    }
    return ImportedMixtape(collection, added: added, skipped: mixtape.entries.length - added);
  }

  /// Adds a shared link and starts its download. [at] forces its date added
  /// (importing a mixtape, to keep its order).
  Future<AddOutcome> addLink(
    String url,
    String collectionId, {
    bool audioOnly = false,
    int? at,
  }) async {
    final ref = parseLink(url);
    if (ref == null) return AddOutcome.refused;
    if (blockYoutube && isYoutube(url)) return AddOutcome.youtubeBlocked;

    final (outcome, item, target) = store.locked<(AddOutcome, Item?, Collection?)>(() {
      final library = store.read();
      final collection = library.collection(collectionId);
      if (collection == null) return (AddOutcome.noCollection, null, null);
      final now = at ?? store.clock();
      store.putCollection(collection.copyWith(usedAt: now));
      if (ref.sourceId != null &&
          _twin(library, collectionId, ref.source, ref.sourceId!, audioOnly, null) != null) {
        return (AddOutcome.duplicate, null, null);
      }
      final item = Item(
        id: _uuid.v4(),
        collectionId: collectionId,
        sourceUrl: ref.url,
        source: ref.source,
        sourceId: ref.sourceId,
        audioOnly: audioOnly,
        status: ItemStatus.queued,
        createdAt: now,
        updatedAt: now,
      );
      store.putItem(item);
      return (AddOutcome.added, item, collection);
    });
    if (item != null) await _enqueue(item, target!);
    return outcome;
  }

  /// Adds phone files to the collection, in the given order: linked (they
  /// stay where they are) or, if [move], copied into the collection's folder
  /// and then their originals deleted in a single request, once all the
  /// copies are done. An original linked elsewhere is never deleted. A file
  /// [LocalFile.picked] in Android's photo picker is always copied, and its
  /// original (which Mixtape can't see) is neither deleted nor counted as kept.
  Future<AddLocalReport> addLocal(
    List<LocalFile> files,
    String collectionId, {
    required bool move,
    void Function(int done, int total)? onProgress,
    SystemWindow? systemWindow,
  }) async {
    final source = local;
    if (source == null) throw StateError('LibraryService without LocalMedia');
    final start = store.locked(() {
      final collection = store.read().collection(collectionId);
      if (collection == null) return null;
      final first = store.clock();
      store.putCollection(collection.copyWith(usedAt: first));
      return (collection, first);
    });
    if (start == null) return const AddLocalReport();
    final (collection, first) = start;

    var duplicates = 0, failed = 0;
    // What was stored: the original, the item created and the location of its copy.
    final stored = <({String original, String id, String path, bool picked})>[];
    for (final (index, file) in files.indexed) {
      final (outcome, item) = await _addOneLocal(source, file, collection, first + index, move || file.picked);
      switch (outcome) {
        case _Local.stored:
          stored.add((original: file.path, id: item!.id, path: item.mediaPath!, picked: file.picked));
        case _Local.duplicate:
          duplicates++;
        case _Local.failed:
          failed++;
      }
      onProgress?.call(index + 1, files.length);
    }

    // The library may have changed during the batch (collection or media item
    // deleted): only what is still there is counted, and has its original deleted.
    final library = store.read();
    final kept = [
      for (final s in stored)
        if (library.item(s.id)?.mediaPath == s.path) s,
    ];
    failed += stored.length - kept.length;

    var originalsKept = 0;
    final moved = [for (final s in kept) if (!s.picked) s];
    if (move && moved.isNotEmpty) {
      // A copy deleted since (gallery, cleanup): its original stays, as it is
      // then the only copy left.
      final deletable = [
        for (final s in moved)
          if (!library.isLinkedPath(s.original) && _exists(s.path)) s.original,
      ];
      if (deletable.isNotEmpty) {
        // A request that throws counts as a refusal: the copies are stored,
        // the originals stay.
        bool granted;
        try {
          granted = await _inWindow(systemWindow, () => source.deleteOriginals(deletable));
        } catch (_) {
          granted = false;
        }
        originalsKept = granted ? moved.length - deletable.length : moved.length;
      } else {
        originalsKept = moved.length;
      }
    }
    final added = kept.length;
    return AddLocalReport(
      collection: store.read().collection(collectionId) ?? collection,
      added: added,
      duplicates: duplicates,
      failed: failed,
      originalsKept: originalsKept,
    );
  }

  Future<(_Local, Item?)> _addOneLocal(
    LocalMedia source,
    LocalFile file,
    Collection collection,
    int at,
    bool move,
  ) async {
    final library = store.read();
    if (library.collection(collection.id) == null) return (_Local.failed, null);
    if (_twin(library, collection.id, 'local', file.path, file.audio, null) != null) {
      return (_Local.duplicate, null);
    }
    if (!_exists(file.path)) return (_Local.failed, null);

    final id = _uuid.v4();
    // The thumbnail is made before any deletion: afterwards, there is no file.
    final thumb = await source.saveThumb(file.path, audio: file.audio, id: id);
    var path = file.path;
    if (move) {
      final copy = await source.copyIn(
        file.path,
        audio: file.audio,
        folder: collection.folder,
        hidden: _hidden(collection),
      );
      if (copy == null) {
        store.removeThumb(thumb);
        return (_Local.failed, null);
      }
      path = copy;
    }

    final dot = file.name.lastIndexOf('.');
    final title = file.title ?? (dot > 0 ? file.name.substring(0, dot) : file.name);
    final item = store.locked(() {
      // The collection may have been deleted during the copy.
      if (store.read().collection(collection.id) == null) return null;
      final item = Item(
        id: id,
        collectionId: collection.id,
        sourceUrl: '',
        source: 'local',
        // A cache copy (photo picker) says nothing about where the original is.
        sourceId: file.picked ? null : file.path,
        audioOnly: file.audio,
        status: ItemStatus.ready,
        title: title,
        autoTitle: title,
        uploader: file.artist,
        durationS: file.durationS,
        sizeBytes: file.sizeBytes,
        mediaPath: path,
        thumbPath: thumb,
        linked: !move,
        createdAt: at,
        updatedAt: at,
      );
      store.putItem(item);
      return item;
    });
    if (item == null) {
      if (move) await media.delete(path);
      store.removeThumb(thumb);
      return (_Local.failed, null);
    }
    return (_Local.stored, item);
  }

  /// Stores a linked media item in Mixtape: copy into its collection's folder,
  /// then the item (same id) points to the copy and is no longer a link. The
  /// original is only requested from Android once the copy is stored; it stays
  /// if another linked media item holds it or if Android refuses. Copy
  /// impossible: the link stays.
  Future<ConvertOutcome> moveLinkedIn(String itemId, {SystemWindow? systemWindow}) async {
    final source = local;
    if (source == null) throw StateError('LibraryService without LocalMedia');
    final library = store.read();
    final item = library.item(itemId);
    final collection = item == null ? null : library.collection(item.collectionId);
    final original = item?.mediaPath;
    if (item == null ||
        collection == null ||
        original == null ||
        !item.linked ||
        !item.isReady ||
        !_exists(original)) {
      return ConvertOutcome.failed;
    }

    String? copy;
    try {
      copy = await source.copyIn(
        original,
        audio: item.audioOnly,
        folder: collection.folder,
        hidden: _hidden(collection),
      );
    } catch (_) {
      copy = null;
    }
    if (copy == null) return ConvertOutcome.failed;

    final stored = store.locked(() {
      // Deleted, converted or relinked elsewhere during the copy: leave it alone.
      final current = store.read().item(itemId);
      if (current == null || !current.linked || current.mediaPath != original) return false;
      store.putItem(current.copyWith(linked: false, mediaPath: copy, updatedAt: store.clock()));
      return true;
    });
    if (!stored) {
      await media.delete(copy);
      return ConvertOutcome.failed;
    }

    // The link is no longer a link: another linked media item may still hold
    // the file. And a copy deleted since leaves the original as the only copy.
    if (store.read().isLinkedPath(original, exceptItemId: itemId) || !_exists(copy)) {
      return ConvertOutcome.originalKept;
    }
    try {
      return await _inWindow(systemWindow, () => source.deleteOriginals([original]))
          ? ConvertOutcome.moved
          : ConvertOutcome.originalKept;
    } catch (_) {
      return ConvertOutcome.originalKept;
    }
  }

  /// The deletion request, inside [window] if there is one.
  static Future<bool> _inWindow(SystemWindow? window, Future<bool> Function() request) =>
      window == null ? request() : window(request);

  /// "Find the file...": the link takes the chosen file. false if the item
  /// is not a link, or if another media item of its collection already has
  /// this file (linked, or moved into Mixtape from it). The thumbnail is
  /// remade from the found file, at the same location (same id); if the
  /// file has none, the old one is kept.
  Future<bool> relink(String itemId, LocalFile file) async {
    bool allowed(Library library, Item? item) =>
        item != null &&
        item.linked &&
        _twin(library, item.collectionId, 'local', file.path, item.audioOnly, itemId) == null &&
        !library.itemsOf(item.collectionId).any((o) => o.id != itemId && o.mediaPath == file.path);

    final library = store.read();
    if (!allowed(library, library.item(itemId))) return false;
    String? thumb;
    try {
      thumb = await local?.saveThumb(file.path, audio: file.audio, id: itemId);
    } catch (_) {
      thumb = null;
    }
    return store.locked(() {
      // The library may have changed while making the thumbnail.
      final library = store.read();
      final item = library.item(itemId);
      if (!allowed(library, item)) {
        if (thumb != null && thumb != item?.thumbPath) store.removeThumb(thumb);
        return false;
      }
      store.putItem(item!.copyWith(
        mediaPath: file.path,
        sourceId: file.path,
        status: ItemStatus.ready,
        durationS: file.durationS,
        sizeBytes: file.sizeBytes,
        thumbPath: thumb,
        clearError: true,
        updatedAt: store.clock(),
      ));
      return true;
    });
  }

  /// Makes this video the cover of its collection.
  void setCover(String itemId) => store.locked(() {
        final library = store.read();
        final item = library.item(itemId);
        final collection = item == null ? null : library.collection(item.collectionId);
        if (item == null || collection == null) return;
        store.putCollection(collection.copyWith(coverItemId: itemId, updatedAt: store.clock()));
      });

  void renameItem(String id, String title) => store.locked(() {
        final item = store.read().item(id);
        if (item == null) return;
        final clean = title.trim();
        store.putItem(item.copyWith(
          title: clean.isEmpty ? item.autoTitle : clean,
          titleIsCustom: clean.isNotEmpty,
          updatedAt: store.clock(),
        ));
      });

  /// Returns false if the video is already in the target collection.
  Future<bool> moveItem(String id, String collectionId) async {
    final destination = store.locked(() {
      final library = store.read();
      final item = library.item(id);
      final target = library.collection(collectionId);
      if (item == null || target == null) return null;
      if (item.sourceId != null &&
          _twin(library, collectionId, item.source, item.sourceId!, item.audioOnly, id) != null) {
        return null;
      }
      store.putItem(item.copyWith(collectionId: collectionId, updatedAt: store.clock()));
      return target;
    });
    if (destination == null) return false;
    await _relocate(id, destination);
    return true;
  }

  Future<void> deleteItem(String id) async {
    final item = store.locked(() {
      final current = store.read().item(id);
      store.removeItem(id);
      return current;
    });
    await downloader.cancel(id);
    // A download finished but not yet picked up already has its file.
    final result = store.jobResult(id);
    // The file of a linked media item does not belong to Mixtape: it stays where it is.
    final paths = {
      if (item != null && !item.linked) item.mediaPath,
      result?['media_path'] as String?,
    }.nonNulls;
    for (final path in paths) {
      await media.delete(path);
    }
    store.removeThumb(item?.thumbPath);
    store.removeThumb(item?.imagePath);
    store.removeThumb(result?['thumb_path'] as String?);
    store.removeJob(id);
  }

  Future<void> retryItem(String id) async {
    final retried = store.locked(() {
      final library = store.read();
      final item = library.item(id);
      final collection = item == null ? null : library.collection(item.collectionId);
      // A media item from the phone has nothing to download again.
      if (item == null || collection == null || !item.isFailed || item.isLocal) return null;
      final queued = item.copyWith(
        status: ItemStatus.queued,
        clearError: true,
        clearMedia: true,
        updatedAt: store.clock(),
      );
      store.putItem(queued);
      return (queued, collection);
    });
    if (retried == null) return;
    store.removeJob(id);
    await _enqueue(retried.$1, retried.$2);
  }

  // ---- picking up downloads ----------------------------------------------

  /// Stores in the library what the downloads produced, restarts those that
  /// got lost and spots missing files.
  Future<IngestReport> ingest() async {
    var changed = false;
    var duplicates = 0;

    for (final id in store.jobIds()) {
      final result = store.jobResult(id);
      if (result == null) continue; // not finished yet
      final outcome = await _ingestOne(id, result);
      changed = changed || outcome != _Ingested.nothing;
      if (outcome == _Ingested.duplicate) duplicates++;
      store.removeJob(id);
    }

    // Pending videos whose job has disappeared (phone restart...).
    final library = store.read();
    final waiting = [
      for (final item in library.items)
        if (item.isInProgress) item,
    ];
    if (waiting.isNotEmpty) {
      final pending = await downloader.pending();
      for (final item in waiting) {
        if (pending.contains(item.id) || store.jobResult(item.id) != null) continue;
        final collection = library.collection(item.collectionId);
        if (collection != null) await _enqueue(item, collection);
      }
    }

    // "Hide media from the gallery" setting or a collection's side changed,
    // but the moving was interrupted (app closed midway, move refused):
    // finish it, once per launch.
    if (!_placesChecked) {
      _placesChecked = true;
      for (final item in library.items) {
        final path = item.mediaPath;
        final collection = library.collection(item.collectionId);
        if (item.linked ||
            path == null ||
            collection == null ||
            isHiddenPath(path) == _hidden(collection)) {
          continue;
        }
        await _relocate(item.id, collection);
        changed = true;
      }
    }

    // Files deleted by hand from another app. With partial or no access to
    // media, an unreadable link is not a missing file: links are only judged
    // if Android grants full access, read once per type (video, audio) and
    // per pass.
    final fullAccess = <bool, bool>{};
    for (final item in library.items) {
      final path = item.mediaPath;
      if (_relocating > 0) break;
      if (!item.isReady || path == null || _exists(path)) continue;
      final source = local;
      if (item.linked && source != null) {
        final full = fullAccess[item.audioOnly] ??=
            await source.access(audio: item.audioOnly) == MediaAccess.full;
        if (!full) continue;
      }
      store.locked(() {
        final current = store.read().item(item.id);
        // Moved since the library was read: it has not disappeared.
        if (current == null || !current.isReady || current.mediaPath != path) return;
        store.putItem(current.copyWith(
          status: ItemStatus.failed,
          errorCode: 'missing',
          errorMessage: 'file not found: $path',
          updatedAt: store.clock(),
        ));
      });
      changed = true;
    }

    return IngestReport(changed: changed, duplicates: duplicates);
  }

  Future<_Ingested> _ingestOne(String id, Map<String, dynamic> result) async {
    final mediaPath = result['media_path'] as String?;
    final thumbPath = result['thumb_path'] as String?;

    Future<void> discard() async {
      if (mediaPath != null) await media.delete(mediaPath);
      store.removeThumb(thumbPath);
    }

    final library = store.read();
    final item = library.item(id);
    final collection = item == null ? null : library.collection(item.collectionId);
    if (item == null || collection == null) {
      await discard(); // deleted during the download
      return _Ingested.nothing;
    }

    if (result['ok'] != true || mediaPath == null) {
      store.locked(() {
        final current = store.read().item(id);
        if (current == null) return;
        store.putItem(current.copyWith(
          status: ItemStatus.failed,
          errorCode: result['error_code'] as String? ?? 'unknown',
          errorMessage: result['error_message'] as String? ?? '',
          updatedAt: store.clock(),
        ));
      });
      return _Ingested.changed;
    }

    final source = result['source'] as String? ?? item.source;
    final sourceId = result['source_id'] as String? ?? item.sourceId;
    if (sourceId != null &&
        _twin(library, item.collectionId, source, sourceId, item.audioOnly, id) != null) {
      await discard();
      store.locked(() => store.removeItem(id));
      return _Ingested.duplicate;
    }

    // The collection may have been renamed or changed side, the video moved
    // or the "Hide media from the gallery" setting changed in the meantime.
    var path = mediaPath;
    final hidden = _hidden(collection);
    if (result['folder'] != collection.folder || (result['hidden'] as bool? ?? false) != hidden) {
      path = await media.move(
            path,
            audioOnly: item.audioOnly,
            folder: collection.folder,
            hidden: hidden,
          ) ??
          path;
    }

    final uploader = result['uploader'] as String?;
    final caption = result['caption'] as String?;
    final autoTitle = defaultTitle(uploader, result['title'] as String? ?? caption, sourceId);
    final stored = store.locked(() {
      final current = store.read().item(id);
      if (current == null) return false;
      store.putItem(current.copyWith(
        status: ItemStatus.ready,
        source: source,
        sourceId: sourceId,
        title: current.titleIsCustom ? current.title : autoTitle,
        autoTitle: autoTitle,
        uploader: uploader,
        caption: caption,
        durationS: (result['duration_s'] as num?)?.toDouble(),
        sizeBytes: (result['size_bytes'] as num?)?.toInt(),
        mediaPath: path,
        thumbPath: thumbPath,
        clearError: true,
        updatedAt: store.clock(),
      ));
      return true;
    });
    if (!stored) {
      await media.delete(path);
      store.removeThumb(thumbPath);
    }
    return _Ingested.changed;
  }

  // ---- helpers -----------------------------------------------------------

  Future<void> _enqueue(Item item, Collection collection) => downloader.enqueue(
        id: item.id,
        url: item.sourceUrl,
        audioOnly: item.audioOnly,
        folder: collection.folder,
        collectionId: item.collectionId,
        wifiOnly: store.wifiOnly,
        hidden: _hidden(collection),
        private: collection.isPrivate,
      );

  /// Puts the file of a ready video in the folder of [collection], hidden or
  /// not depending on the setting and the side. Returns false if the file
  /// could not be moved.
  Future<bool> _relocate(String id, Collection collection) async {
    final item = store.read().item(id);
    final path = item?.mediaPath;
    if (item == null || path == null || item.linked) return true; // a link never moves
    _relocating++;
    try {
      final moved = await media.move(
        path,
        audioOnly: item.audioOnly,
        folder: collection.folder,
        hidden: _hidden(collection),
      );
      if (moved == null) return false;
      if (moved == path) return true;
      store.locked(() {
        final current = store.read().item(id);
        if (current != null) store.putItem(current.copyWith(mediaPath: moved));
      });
      return true;
    } finally {
      _relocating--;
    }
  }

  /// Another entry for the same video, in the same form, in the collection.
  Item? _twin(
    Library library,
    String collectionId,
    String source,
    String sourceId,
    bool audioOnly,
    String? excludeId,
  ) {
    for (final other in library.itemsOf(collectionId)) {
      if (other.id != excludeId &&
          other.source == source &&
          other.sourceId == sourceId &&
          other.audioOnly == audioOnly) {
        return other;
      }
    }
    return null;
  }
}

enum _Ingested { nothing, changed, duplicate }

enum _Local { stored, duplicate, failed }
