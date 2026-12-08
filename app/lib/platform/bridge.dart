/// Channel to the Android code (see PlatformChannel.kt): sharing, shortcuts,
/// downloads, files of the visible folder and files already on the
/// phone.
library;

import 'package:flutter/services.dart';

import '../core/library_service.dart';
import '../core/local_media.dart';
import '../core/models.dart';

class SharedContent {
  const SharedContent({this.text, this.shortcutId});

  final String? text;

  /// ID of the collection when the share comes from a direct shortcut.
  final String? shortcutId;
}

/// A site where one can connect one's account (`full` flavor).
class SiteAccount {
  const SiteAccount({required this.id, required this.name, required this.connected});

  final String id;
  final String name;
  final bool connected;
}

class PlatformBridge implements Downloader, MediaFiles, LocalMedia {
  const PlatformBridge();

  static const _channel = MethodChannel('mixtape/platform');

  // ---- sharing -----------------------------------------------------------

  /// What was shared to the share screen. Empty elsewhere.
  Future<SharedContent> getShare() async {
    final data = await _invoke<Map<Object?, Object?>>('getShare');
    return SharedContent(
      text: data?['text'] as String?,
      shortcutId: data?['shortcutId'] as String?,
    );
  }

  Future<void> toast(String text) => _invoke<void>('toast', {'text': text});

  /// Opens Android's Share menu on a link. Returns false if it could not open.
  Future<bool> shareLink(String url, {String? title}) async =>
      await _invoke<bool>('shareLink', {'url': url, 'title': title}) ?? false;

  /// Opens Android's Share menu on a text (a mixtape to send).
  Future<bool> shareText(String text, {String? title}) => shareLink(text, title: title);

  /// Closes the share screen.
  Future<void> finish() => _invoke<void>('finish');

  /// Publishes the main-side collections of [library] as direct share
  /// shortcuts, the most recent first, and makes Android forget those of
  /// hidden playlists.
  Future<void> setShortcuts(Library library) => _invoke<void>('setShortcuts', {
        'collections': [
          for (final c in library.face(private: false).recentCollections.take(4))
            {'id': c.id, 'name': c.name},
        ],
        'removed': [
          for (final c in library.collections)
            if (c.isPrivate) c.id,
        ],
      });

  // ---- downloads ---------------------------------------------------------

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
  }) =>
      _invoke<void>('enqueueDownload', {
        'id': id,
        'url': url,
        'audioOnly': audioOnly,
        'folder': folder,
        'collectionId': collectionId,
        'wifiOnly': wifiOnly,
        'hidden': hidden,
        'private': private,
      });

  @override
  Future<void> cancel(String id) => _invoke<void>('cancelDownload', {'id': id});

  @override
  Future<Set<String>> pending() async {
    final ids = await _invoke<List<Object?>>('pendingDownloads');
    return {...?ids?.whereType<String>()};
  }

  // ---- visible folder ----------------------------------------------------

  @override
  Future<String?> move(
    String path, {
    required bool audioOnly,
    required String folder,
    required bool hidden,
  }) =>
      _invoke<String>('moveMedia', {
        'path': path,
        'audioOnly': audioOnly,
        'folder': folder,
        'hidden': hidden,
      });

  @override
  Future<void> delete(String path) => _invoke<void>('deleteMedia', {'path': path});

  // ---- files already on the phone (see LocalMedia.kt) ---------------------
  // A failure of the Android code never throws here: null, false, empty
  // list or MediaAccess.none.

  @override
  Future<MediaAccess> access({required bool audio}) async =>
      _access(await _invoke<String>('mediaAccess', {'audio': audio}));

  /// Shows the Android window that grants access to videos (or audio), and
  /// returns the access obtained. Main screen only.
  Future<MediaAccess> requestAccess({required bool audio}) async =>
      _access(await _invoke<String>('requestMediaAccess', {'audio': audio}));

  static MediaAccess _access(String? name) => switch (name) {
        'full' => MediaAccess.full,
        'partial' => MediaAccess.partial,
        _ => MediaAccess.none,
      };

  /// The folders that contain videos (or audio), except Mixtape's, the one
  /// most recently added to first.
  Future<List<LocalFolder>> localFolders({required bool audio}) async => [
        for (final entry in await _invoke<List<Object?>>('localFolders', {'audio': audio}) ?? const <Object?>[])
          if (entry is Map) LocalFolder.fromMap(entry),
      ];

  /// The files of folder [bucket] (null: all), the most recent first.
  Future<List<LocalFile>> localFiles({required bool audio, String? bucket}) async => [
        for (final entry
            in await _invoke<List<Object?>>('localFiles', {'audio': audio, 'bucket': bucket}) ?? const <Object?>[])
          if (entry is Map) LocalFile.fromMap(entry),
      ];

  /// JPEG thumbnail of a phone file, or null (audio without cover art).
  Future<Uint8List?> localThumb(String path, {required bool audio, int size = 256}) =>
      _invoke<Uint8List>('localThumb', {'path': path, 'audio': audio, 'size': size});

  /// Android's photo picker (no permission needed): the chosen image is
  /// scaled down and written as JPEG to [target], in `thumbs/`. Returns
  /// [target], null if nothing was chosen; throws if the image could not be read.
  Future<String?> pickImage(String target) async {
    final path = await _invoke<String>('pickImage', {'target': target});
    if (path == null) throw StateError('unreadable image');
    return path.isEmpty ? null : path;
  }

  /// Android's photo picker on videos (`play` flavor, see PickedVideos.kt):
  /// the chosen videos, already copied into the app's cache. Empty if
  /// nothing was chosen; throws if the picker could not open.
  Future<List<LocalFile>> pickVideos() async {
    final files = await _invoke<List<Object?>>('pickVideos');
    if (files == null) throw StateError('picker unavailable');
    return [for (final entry in files) if (entry is Map) LocalFile.fromMap(entry)];
  }

  /// Deletes the cache copies of [pickVideos], once filed away.
  Future<void> clearPickedVideos() => _invoke<void>('clearPickedVideos');

  @override
  Future<String?> saveThumb(String path, {required bool audio, required String id}) =>
      _invoke<String>('saveLocalThumb', {'path': path, 'audio': audio, 'id': id});

  @override
  Future<String?> copyIn(
    String path, {
    required bool audio,
    required String folder,
    required bool hidden,
  }) =>
      _invoke<String>('copyLocal', {
        'path': path,
        'audio': audio,
        'folder': folder,
        'hidden': hidden,
      });

  @override
  Future<bool> deleteOriginals(List<String> paths) async =>
      await _invoke<bool>('deleteOriginals', {'paths': paths}) ?? false;

  /// Is "media management" granted? (`full` flavor)
  Future<bool> canManageMedia() async => await _invoke<bool>('canManageMedia') ?? false;

  /// Opens Mixtape's "Media management" Android setting.
  Future<void> openManageMedia() => _invoke<void>('openManageMedia');

  /// Opens Mixtape's page in Android's settings.
  Future<void> openAppSettings() => _invoke<void>('openAppSettings');

  // ---- hidden side -------------------------------------------------------

  /// Does the phone have a screen lock? Without one, no hidden side.
  Future<bool> canUnlock() async => await _invoke<bool>('canUnlock') ?? false;

  /// Shows the system unlock sheet (fingerprint, otherwise the phone's
  /// PIN). True only if the person authenticated.
  Future<bool> unlockFaceB() async => await _invoke<bool>('unlockFaceB') ?? false;

  /// Black preview in recent apps and screenshots blocked.
  Future<void> setSecure(bool secure) => _invoke<void>('setSecure', {'secure': secure});

  // ---- misc --------------------------------------------------------------

  /// Restores a library staged in the app's private folder (see
  /// `Restore.kt`). True if one was restored. Call before opening the library.
  Future<bool> restore() async => await _invoke<bool>('restore') ?? false;

  /// The app's version name (e.g. "1.0.0"), for the About screen.
  Future<String?> appVersion() => _invoke<String>('appVersion');

  Future<String?> ytdlpVersion() => _invoke<String>('ytdlpVersion');

  /// Updates yt-dlp. Returns the installed version, or throws [PlatformException].
  Future<String?> updateYtdlp() => _channel.invokeMethod<String>('updateYtdlp');

  /// Collection to open if the app has just been launched from a failure
  /// notification. Returns it only once.
  Future<String?> takeLaunchCollection() => _invoke<String>('takeLaunchCollection');

  /// Asks for the right to show notifications (progress and failures).
  Future<void> requestNotifications() => _invoke<void>('requestNotifications');

  /// Language of the Android code's texts (notifications): "fr", "en", or
  /// null for the phone's.
  Future<void> setLanguage(String? code) => _invoke<void>('setLanguage', {'code': code});

  /// The sites one can sign in to. Empty in the `play` flavor.
  Future<List<SiteAccount>> accounts() async => [
        for (final entry in await _invoke<List<Object?>>('accounts') ?? const <Object?>[])
          if (entry is Map)
            SiteAccount(
              id: entry['id'] as String,
              name: entry['name'] as String,
              connected: entry['connected'] as bool? ?? false,
            ),
      ];

  /// Opens the site's sign-in page. True if signing in succeeded.
  Future<bool> accountLogin(String site) async =>
      await _invoke<bool>('accountLogin', {'site': site}) ?? false;

  Future<void> accountLogout(String site) => _invoke<void>('accountLogout', {'site': site});

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
