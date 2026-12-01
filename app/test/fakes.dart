import 'package:mixtape/core/library_service.dart';
import 'package:mixtape/core/local_media.dart';

class FakeDownloader implements Downloader {
  final enqueued = <Map<String, Object>>[];
  final cancelled = <String>[];
  Set<String> scheduled = {};

  @override
  Future<void> enqueue({
    required String id,
    required String url,
    required bool audioOnly,
    required String folder,
    required String collectionId,
    required bool wifiOnly,
    required bool hidden,
    required bool private,
  }) async {
    enqueued.add({
      'id': id,
      'url': url,
      'audioOnly': audioOnly,
      'folder': folder,
      'wifiOnly': wifiOnly,
      'hidden': hidden,
      'private': private,
    });
    scheduled.add(id);
  }

  @override
  Future<void> cancel(String id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }

  @override
  Future<Set<String>> pending() async => {...scheduled};
}

/// Mimics the visible folder: a `/media/Mixtape/folder/file` path, or
/// `/media/.Mixtape/folder/file` for the hidden folder.
class FakeMedia implements MediaFiles {
  final files = <String>{};
  bool failMoves = false;

  /// Paths received by [move] and [delete]: a linked media item never goes through them.
  final moves = <String>[];
  final deletes = <String>[];

  @override
  Future<String?> move(
    String path, {
    required bool audioOnly,
    required String folder,
    required bool hidden,
  }) async {
    moves.add(path);
    if (failMoves || !files.contains(path)) return null;
    final moved = '/media/${hidden ? '.Mixtape' : 'Mixtape'}/$folder/${path.split('/').last}';
    files
      ..remove(path)
      ..add(moved);
    return moved;
  }

  @override
  Future<void> delete(String path) async {
    deletes.add(path);
    files.remove(path);
  }
}

/// Mimics MediaStore and the copy into Mixtape. Shares the `files` set of
/// [FakeMedia]: a file "on the phone" is a path in that set.
class FakeLocal implements LocalMedia {
  FakeLocal(this.files);

  final Set<String> files;

  /// Paths whose copy fails.
  final failCopies = <String>{};
  bool grantDelete = true;
  MediaAccess accessLevel = MediaAccess.full;

  /// Called at the start of each copy: a way to change the library midway.
  Future<void> Function(String path)? onCopy;

  final copies = <String>[];
  final deleteRequests = <List<String>>[];

  @override
  Future<String?> copyIn(
    String path, {
    required bool audio,
    required String folder,
    required bool hidden,
  }) async {
    copies.add(path);
    await onCopy?.call(path);
    if (failCopies.contains(path)) return null;
    final copy = '/media/${hidden ? '.Mixtape' : 'Mixtape'}/$folder/${path.split('/').last}';
    files.add(copy);
    return copy;
  }

  @override
  Future<bool> deleteOriginals(List<String> paths) async {
    deleteRequests.add([...paths]);
    if (!grantDelete) return false;
    files.removeAll(paths);
    return true;
  }

  /// Paths with no thumbnail (audio with no cover art).
  final noThumbs = <String>{};

  /// Thumbnails written: (file, id).
  final thumbs = <(String, String)>[];

  @override
  Future<String?> saveThumb(String path, {required bool audio, required String id}) async {
    if (noThumbs.contains(path)) return null;
    thumbs.add((path, id));
    return '/thumbs/$id.jpg';
  }

  @override
  Future<MediaAccess> access({required bool audio}) async => accessLevel;
}
