/// The library on disk: one JSON file per collection and per video.
///
/// Two Dart engines write here in the same process (the app and the share
/// screen). A regular file lock does not keep them apart, so the lock is
/// taken by creating a file exclusively.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'models.dart';

class LibraryStore {
  LibraryStore(this.root, {int Function()? clock})
      : clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch) {
    for (final dir in [_collections, _items, jobsDir, thumbsDir]) {
      dir.createSync(recursive: true);
    }
  }

  /// The app's private folder, shared with the Android code.
  final Directory root;
  final int Function() clock;

  Directory get _collections => Directory('${root.path}/library/collections');
  Directory get _items => Directory('${root.path}/library/items');

  /// Written by the Android code: request, progress and result of each download.
  Directory get jobsDir => Directory('${root.path}/jobs');
  Directory get thumbsDir => Directory('${root.path}/thumbs');
  File get _lock => File('${root.path}/library/.lock');
  File get _prefs => File('${root.path}/library/prefs.json');

  final String _tag = Random.secure().nextInt(1 << 32).toRadixString(36);
  int _counter = 0;
  int _depth = 0;

  // ---- lock --------------------------------------------------------------

  /// Runs [body] as the only one modifying the library. Reentrant.
  T locked<T>(T Function() body) {
    if (_depth > 0) return body();
    _acquire();
    _depth++;
    try {
      return body();
    } finally {
      _depth--;
      try {
        _lock.deleteSync();
      } on FileSystemException {
        // Already broken by the other engine after it expired.
      }
    }
  }

  void _acquire() {
    final deadline = DateTime.now().add(const Duration(seconds: 12));
    while (true) {
      try {
        _lock.createSync(exclusive: true);
        return;
      } on FileSystemException {
        // Lock held. Sections are short: if it is older than ten seconds,
        // its owner is dead.
        try {
          final age = DateTime.now().difference(_lock.lastModifiedSync());
          if (age > const Duration(seconds: 10) || DateTime.now().isAfter(deadline)) {
            _lock.deleteSync();
          }
        } on FileSystemException {
          // Released in the meantime.
        }
        sleep(const Duration(milliseconds: 5));
      }
    }
  }

  // ---- files -------------------------------------------------------------

  Map<String, dynamic>? _readJson(File file) {
    try {
      if (!file.existsSync()) return null;
      final json = jsonDecode(file.readAsStringSync());
      return json is Map ? Map<String, dynamic>.from(json) : null;
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  void _writeJson(File file, Map<String, dynamic> value) {
    final tmp = File('${file.path}.${_tag}_${_counter++}.tmp');
    tmp.writeAsStringSync(jsonEncode(value), flush: true);
    tmp.renameSync(file.path);
  }

  List<Map<String, dynamic>> _readAll(Directory dir) => [
        for (final file in dir.listSync().whereType<File>())
          if (file.path.endsWith('.json')) ?_readJson(file),
      ];

  // ---- reading -----------------------------------------------------------

  /// The whole library, with the progress of running downloads.
  Library read() {
    final collections = <Collection>[];
    for (final json in _readAll(_collections)) {
      try {
        collections.add(Collection.fromJson(json));
      } on TypeError {
        continue; // damaged file
      }
    }
    final items = <Item>[];
    for (final json in _readAll(_items)) {
      try {
        var item = Item.fromJson(json);
        if (item.isInProgress) {
          final progress = jobProgress(item.id);
          if (progress != null) {
            item = item.copyWith(status: ItemStatus.downloading, progress: progress);
          }
        }
        items.add(item);
      } on TypeError {
        continue;
      }
    }
    collections.sort((a, b) {
      final byDate = a.createdAt.compareTo(b.createdAt);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
    items.sort((a, b) {
      final byDate = a.createdAt.compareTo(b.createdAt);
      return byDate != 0 ? byDate : a.id.compareTo(b.id);
    });
    return Library(collections: collections, items: items);
  }

  // ---- writing (call while holding the lock) ------------------------------

  void putCollection(Collection c) =>
      _writeJson(File('${_collections.path}/${c.id}.json'), c.toJson());

  void removeCollection(String id) => _delete(File('${_collections.path}/$id.json'));

  void putItem(Item item) => _writeJson(File('${_items.path}/${item.id}.json'), item.toJson());

  void removeItem(String id) => _delete(File('${_items.path}/$id.json'));

  void _delete(FileSystemEntity entity) {
    try {
      if (entity.existsSync()) entity.deleteSync(recursive: true);
    } on FileSystemException {
      // Already gone.
    }
  }

  // ---- downloads (folders written by Android) ------------------------------

  /// IDs of the downloads that have a folder, finished or not.
  List<String> jobIds() => [
        for (final dir in jobsDir.listSync().whereType<Directory>())
          dir.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
      ];

  Map<String, dynamic>? jobResult(String id) =>
      _readJson(File('${jobsDir.path}/$id/result.json'));

  /// Progress from 0 to 1 if the download is running, otherwise null.
  double? jobProgress(String id) {
    final state = _readJson(File('${jobsDir.path}/$id/state.json'));
    if (state == null || state['phase'] != 'downloading') return null;
    return ((state['progress'] as num?)?.toDouble() ?? 0).clamp(0, 1).toDouble();
  }

  void removeJob(String id) => _delete(Directory('${jobsDir.path}/$id'));

  void removeThumb(String? path) {
    if (path != null) _delete(File(path));
  }

  // ---- settings ----------------------------------------------------------

  bool get wifiOnly => _readJson(_prefs)?['wifi_only'] as bool? ?? false;

  set wifiOnly(bool value) =>
      locked(() => _writeJson(_prefs, {...?_readJson(_prefs), 'wifi_only': value}));

  /// Language chosen in Settings: "fr", "en", or null to follow the
  /// phone's.
  String? get language {
    final value = _readJson(_prefs)?['language'];
    return value == 'fr' || value == 'en' ? value as String : null;
  }

  set language(String? value) =>
      locked(() => _writeJson(_prefs, {...?_readJson(_prefs), 'language': value}));

  /// Media stored in hidden folders (`Movies/.Mixtape`), which the gallery
  /// and other apps do not show.
  bool get hideMedia => _readJson(_prefs)?['hide_media'] as bool? ?? false;

  set hideMedia(bool value) =>
      locked(() => _writeJson(_prefs, {...?_readJson(_prefs), 'hide_media': value}));

  /// Delays offered for [controlsHideSeconds]; 0 means never.
  static const controlsHideChoices = [3, 5, 10, 0];

  /// Seconds of video playback after which the full-screen player hides its
  /// controls. 0: they stay.
  int get controlsHideSeconds {
    final value = _readJson(_prefs)?['controls_hide_seconds'];
    return value is int && controlsHideChoices.contains(value) ? value : 3;
  }

  set controlsHideSeconds(int value) =>
      locked(() => _writeJson(_prefs, {...?_readJson(_prefs), 'controls_hide_seconds': value}));

  static String _lastKey(bool private) => private ? 'last_private_collection' : 'last_collection';

  /// Last collection played on a side, featured on its home screen.
  String? lastCollectionOf({required bool private}) =>
      _readJson(_prefs)?[_lastKey(private)] as String?;

  /// Last video played in each collection, to resume from there.
  Map<String, String> get lastItems {
    final json = _readJson(_prefs)?['last_items'];
    return json is Map
        ? {
            for (final entry in json.entries)
              if (entry.value is String) '${entry.key}': entry.value as String,
          }
        : {};
  }

  void setLastItem(String collectionId, String itemId, {required bool private}) => locked(() {
        final prefs = {...?_readJson(_prefs)};
        prefs['last_items'] = {...lastItems, collectionId: itemId};
        prefs[_lastKey(private)] = collectionId;
        _writeJson(_prefs, prefs);
      });

  /// Screenshots allowed while the hidden side is open.
  bool get faceBScreenshots => _readJson(_prefs)?['face_b_screenshots'] as bool? ?? false;

  set faceBScreenshots(bool value) =>
      locked(() => _writeJson(_prefs, {...?_readJson(_prefs), 'face_b_screenshots': value}));

  /// Grid of a collection: tight square thumbnails (the default), or tall
  /// thumbnails with the title.
  bool get squareGrid => _readJson(_prefs)?['square_grid'] as bool? ?? true;

  set squareGrid(bool value) =>
      locked(() => _writeJson(_prefs, {...?_readJson(_prefs), 'square_grid': value}));

  /// The tutorial on the empty home screen was closed: it no longer shows by itself.
  bool get tutorialSeen => _readJson(_prefs)?['tutorial_seen'] as bool? ?? false;

  set tutorialSeen(bool value) =>
      locked(() => _writeJson(_prefs, {...?_readJson(_prefs), 'tutorial_seen': value}));

  /// Android's permanent consent ("Media management") has already been
  /// offered after a move: it is not offered again.
  bool get manageMediaOffered => _readJson(_prefs)?['manage_media_offered'] as bool? ?? false;

  set manageMediaOffered(bool value) =>
      locked(() => _writeJson(_prefs, {...?_readJson(_prefs), 'manage_media_offered': value}));
}
