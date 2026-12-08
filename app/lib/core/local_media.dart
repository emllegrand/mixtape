/// Files already on the phone, added to a collection.
///
/// Pure Dart: MediaStore and deletion go through [LocalMedia], implemented by
/// the Android code and replaced by a fake in tests.
library;

import 'dart:async';

import 'models.dart';

/// A file on the phone, as MediaStore describes it.
class LocalFile {
  const LocalFile({
    required this.path,
    required this.audio,
    required this.name,
    this.title,
    this.artist,
    this.durationS,
    this.sizeBytes,
    this.addedAt = 0,
    this.picked = false,
  });

  /// Actual location.
  final String path;
  final bool audio;

  /// File name, with extension.
  final String name;

  /// Title of an audio file, if known.
  final String? title;
  final String? artist;
  final double? durationS;
  final int? sizeBytes;

  /// Seconds, for sorting and grouping by date.
  final int addedAt;

  /// Chosen in Android's photo picker (`play` flavor): [path] is a copy in
  /// the app's cache, not the original, which Mixtape can't see. Always
  /// copied into the collection; never linked, its original never deleted.
  final bool picked;

  /// Reads what the Android code sends (integers or decimals).
  factory LocalFile.fromMap(Map<Object?, Object?> map) => LocalFile(
        path: map['path'] as String,
        audio: map['audio'] as bool? ?? false,
        name: map['name'] as String? ?? '',
        title: map['title'] as String?,
        artist: map['artist'] as String?,
        durationS: (map['durationS'] as num?)?.toDouble(),
        sizeBytes: (map['sizeBytes'] as num?)?.toInt(),
        addedAt: (map['addedAt'] as num?)?.toInt() ?? 0,
        picked: map['picked'] as bool? ?? false,
      );
}

/// A folder on the phone (a MediaStore "bucket") that contains videos, or
/// audio files.
class LocalFolder {
  const LocalFolder({
    required this.id,
    required this.name,
    required this.path,
    required this.count,
    this.covers = const [],
  });

  /// ID of the folder for MediaStore (`BUCKET_ID`).
  final String id;
  final String name;

  /// Location, relative to the phone's storage (`DCIM/Camera`).
  final String path;
  final int count;

  /// The most recent files in the folder, four at most.
  final List<String> covers;

  factory LocalFolder.fromMap(Map<Object?, Object?> map) => LocalFolder(
        id: map['id'] as String,
        name: map['name'] as String? ?? '',
        path: map['path'] as String? ?? '',
        count: (map['count'] as num?)?.toInt() ?? 0,
        covers: [...?(map['covers'] as List<Object?>?)?.whereType<String>()],
      );
}

enum MediaAccess { none, partial, full }

abstract interface class LocalMedia {
  /// Copies into the collection's folder. Returns the location of the copy, or null.
  Future<String?> copyIn(
    String path, {
    required bool audio,
    required String folder,
    required bool hidden,
  });

  /// Has Android delete the originals (a single request). false if refused.
  Future<bool> deleteOriginals(List<String> paths);

  /// Writes the thumbnail to the thumbnails folder. null if the file has none.
  Future<String?> saveThumb(String path, {required bool audio, required String id});

  Future<MediaAccess> access({required bool audio});
}

class AddLocalReport {
  const AddLocalReport({
    this.collection,
    this.added = 0,
    this.duplicates = 0,
    this.failed = 0,
    this.originalsKept = 0,
  });

  /// Null: the collection no longer exists.
  final Collection? collection;
  final int added, duplicates, failed, originalsKept;
}

/// The selection of the picker screen: ordered, no duplicates (key: path).
class PickSelection {
  final _files = <LocalFile>[];

  /// In the order they were tapped.
  List<LocalFile> get files => List.unmodifiable(_files);

  int get length => _files.length;

  /// 1, 2, 3... or null.
  int? rankOf(String path) {
    final index = _files.indexWhere((f) => f.path == path);
    return index < 0 ? null : index + 1;
  }

  /// Adds the file, or removes it if it was there.
  void toggle(LocalFile file) {
    final index = _files.indexWhere((f) => f.path == file.path);
    if (index < 0) {
      _files.add(file);
    } else {
      _files.removeAt(index);
    }
  }
}

/// The phone's files already in the collection [collectionId] (linked, or
/// moved but with the original left behind): the picker screen greys them
/// out. Empty without a target collection. [library] is that of the side
/// shown: a collection of the other side is not in it, so nothing is greyed.
Set<String> pathsAlreadyIn(Library library, String? collectionId) => {
      if (collectionId != null)
        for (final item in library.itemsOf(collectionId))
          if (item.isLocal && item.sourceId != null) item.sourceId!,
    };

/// "Recordings" for `/storage/emulated/0/Music/Recordings/memo.m4a`.
String parentFolderName(String path) {
  final parts = path.split('/');
  return parts.length < 2 ? '' : parts[parts.length - 2];
}

enum DateBucket { today, thisWeek, month }

/// A group of the picker screen: today, this week, or a month.
class DateSection {
  const DateSection(this.bucket, this.files, {this.year = 0, this.month = 0});

  final DateBucket bucket;

  /// For [DateBucket.month] only.
  final int year, month;
  final List<LocalFile> files;
}

/// Sorts [files] from newest to oldest, in groups: today, the six days
/// before ("this week"), then one group per month. Dates in the phone's
/// time zone.
List<DateSection> groupByDate(List<LocalFile> files, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final week = DateTime(now.year, now.month, now.day - 6);
  final sorted = [...files]..sort((a, b) => b.addedAt.compareTo(a.addedAt));
  final sections = <DateSection>[];
  for (final file in sorted) {
    final date = DateTime.fromMillisecondsSinceEpoch(file.addedAt * 1000);
    final (bucket, year, month) = !date.isBefore(today)
        ? (DateBucket.today, 0, 0)
        : !date.isBefore(week)
            ? (DateBucket.thisWeek, 0, 0)
            : (DateBucket.month, date.year, date.month);
    final last = sections.lastOrNull;
    if (last != null && last.bucket == bucket && last.year == year && last.month == month) {
      last.files.add(file);
    } else {
      sections.add(DateSection(bucket, [file], year: year, month: month));
    }
  }
  return sections;
}

/// The thumbnails of the picker screen: kept in memory ([capacity] at most,
/// the least recently seen forgotten first) and requested [parallel] at a
/// time at most, the last requested first (what just came on screen goes
/// ahead of what has scrolled past). "No thumbnail" (null) is remembered as
/// an answer.
class ThumbLoader<K, V extends Object> {
  ThumbLoader(this._fetch, {this.capacity = 200, this.parallel = 4});

  final Future<V?> Function(K key) _fetch;
  final int capacity;
  final int parallel;

  /// In the order they were seen, the oldest first.
  final _done = <K, V?>{};
  final _requests = <K, _ThumbRequest<V>>{};
  final _queue = <K>[];
  int _running = 0;

  /// (found, thumbnail): what is already in memory, without requesting anything.
  (bool, V?) peek(K key) {
    if (!_done.containsKey(key)) return (false, null);
    final value = _done.remove(key);
    _done[key] = value;
    return (true, value);
  }

  /// The thumbnail, read from memory or requested. Each call still waiting
  /// is undone by [release].
  Future<V?> get(K key) {
    final (found, value) = peek(key);
    if (found) return Future.value(value);
    final request = _requests.putIfAbsent(key, () {
      _queue.add(key);
      return _ThumbRequest<V>();
    });
    request.waiters++;
    _pump();
    return request.completer.future;
  }

  /// Whatever was waiting for [key] no longer wants it (tile scrolled off
  /// screen). A request nobody waits for and not yet started is dropped.
  void release(K key) {
    final request = _requests[key];
    if (request == null || request.started) return;
    if (--request.waiters > 0) return;
    _requests.remove(key);
    _queue.remove(key);
    request.completer.complete(null);
  }

  void _pump() {
    while (_running < parallel && _queue.isNotEmpty) {
      final key = _queue.removeLast();
      final request = _requests[key]!..started = true;
      _running++;
      Future<V?>.sync(() => _fetch(key)).then<V?>((value) => value, onError: (_) => null).then((value) {
        _running--;
        _requests.remove(key);
        _done[key] = value;
        while (_done.length > capacity) {
          _done.remove(_done.keys.first);
        }
        request.completer.complete(value);
        _pump();
      });
    }
  }
}

class _ThumbRequest<V> {
  final completer = Completer<V?>();
  int waiters = 0;
  bool started = false;
}
