/// The player. A single video player (media_kit) that carries on as audio when
/// the screen turns off, driven by audio_service for the notification, the
/// lock screen and the headset buttons.
library;

import 'dart:async';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart' show appFlavor;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/car.dart';
import '../core/models.dart';
import '../l10n/strings.dart';

enum PlayMode { continuous, shuffle, repeatOne }

/// Where to play a video from: local file if it was copied, otherwise the server's stream.
class MediaSource {
  const MediaSource(
    this.uri, {
    this.headers = const {},
    this.picture,
    this.artUri,
    this.artHeaders = const {},
  });

  final String uri;
  final Map<String, String> headers;

  /// The picture in the app's private folder, for Mixtape's screens.
  final String? picture;

  /// The same, as the notification and Android Auto read it.
  final Uri? artUri;
  final Map<String, String> artHeaders;
}

typedef SourceResolver = MediaSource Function(Item item);

/// Address of the picture [path] (`thumbs/<name>.jpg`) for what runs outside
/// Mixtape: Android Auto (lists, player card in split screen) and the lock
/// screen, which cannot read the app's private folder.
/// Served by ArtProvider.kt. Never for the hidden side.
Uri artUri(String path) => Uri(
      scheme: 'content',
      host: appFlavor == 'play' ? 'com.intee.mixtape.play.art' : 'com.intee.mixtape.art',
      path: '/${path.split('/').last}',
    );

/// Everything is on the phone: the file in the visible folder, the picture in
/// the app's private folder (the media item's, otherwise that of [collection]).
SourceResolver localSource(Collection? collection) => (item) {
      final art = item.picture ?? collection?.imagePath;
      return MediaSource(
        item.mediaPath ?? '',
        picture: art,
        artUri: art == null ? null : artUri(art),
      );
    };

class MixtapeAudioHandler extends BaseAudioHandler with SeekHandler {
  MixtapeAudioHandler() {
    videoController; // created before any playback, not when the screen first opens
    _subscriptions.addAll([
      player.stream.playing.listen((_) => _broadcast()),
      player.stream.buffering.listen((_) => _broadcast()),
      player.stream.completed.listen((_) => _broadcast()),
      player.stream.duration.listen(_onDuration),
      player.stream.playlist.listen((_) => _onTrackChanged()),
      player.stream.position.listen(_onPosition),
      player.stream.error.listen(_onError),
    ]);
    _initSession();
  }

  final Player player = Player(
    configuration: const PlayerConfiguration(title: 'Mixtape'),
  );

  /// Video output, created only once: the player screen plugs into it each
  /// time it opens, and playback does not stop when the screen is left.
  late final VideoController videoController = VideoController(player);
  final _subscriptions = <StreamSubscription<Object?>>[];

  List<Item> _items = const [];
  String? _collectionName;

  /// The queue comes from the hidden side: nothing of it may leave the app.
  bool _private = false;
  PlayMode _mode = PlayMode.continuous;
  final _modeController = StreamController<PlayMode>.broadcast();
  int _consecutiveErrors = 0;
  bool _resumeAfterInterruption = false;
  AudioSession? _session;
  Duration _lastBroadcastPosition = Duration.zero;

  PlayMode get mode => _mode;
  Stream<PlayMode> get modeStream => _modeController.stream;
  List<Item> get items => _items;

  /// Current video, or null if nothing is loaded.
  Item? get currentItem {
    final playlist = player.state.playlist;
    if (_items.isEmpty || playlist.medias.isEmpty) return null;
    final index = playlist.index.clamp(0, playlist.medias.length - 1);
    final id = playlist.medias[index].extras?['id'] as String?;
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// The media item that follows ([delta] = 1) or precedes (-1) in the actual
  /// playback order, shuffle included. The collection loops.
  Item? neighbor(int delta) {
    final medias = player.state.playlist.medias;
    if (_items.isEmpty || medias.length < 2) return null;
    final index = (player.state.playlist.index + delta) % medias.length;
    final id = medias[index < 0 ? index + medias.length : index].extras?['id'] as String?;
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Moves forward or back within the current media item, without leaving it.
  Future<void> seekBy(Duration offset) {
    final duration = player.state.duration;
    var target = player.state.position + offset;
    if (target < Duration.zero) target = Duration.zero;
    if (duration > Duration.zero && target > duration) target = duration;
    return player.seek(target);
  }

  // ---- audio session -----------------------------------------------------

  Future<void> _initSession() async {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    _session = session;
    // Headset unplugged: pause.
    _subscriptions.add(session.becomingNoisyEventStream.listen((_) => pause()));
    // Call or another app taking the audio: pause, then resume if Android offers to.
    _subscriptions.add(session.interruptionEventStream.listen((event) {
      if (event.begin) {
        if (event.type == AudioInterruptionType.duck) return;
        _resumeAfterInterruption = player.state.playing;
        player.pause();
      } else {
        if (_resumeAfterInterruption && event.type != AudioInterruptionType.unknown) play();
        _resumeAfterInterruption = false;
      }
    }));
  }

  // ---- play queue --------------------------------------------------------

  /// Loads a collection and starts at video [startIndex].
  Future<void> playQueue(
    List<Item> items, {
    required int startIndex,
    required SourceResolver resolve,
    String? collectionName,
    bool private = false,
  }) async {
    if (items.isEmpty) return;
    _items = List.unmodifiable(items);
    _collectionName = collectionName;
    _private = private;
    _consecutiveErrors = 0;
    queue.add([for (final item in items) _mediaItem(item, resolve(item))]);
    final medias = [
      for (final item in items)
        () {
          final source = resolve(item);
          return Media(source.uri, httpHeaders: source.headers, extras: {'id': item.id});
        }(),
    ];
    _sources = {for (final item in items) item.id: resolve(item)};
    // Shuffle order is set on a loaded list: start again from a known state.
    await player.setShuffle(false);
    await _session?.setActive(true);
    await player.open(Playlist(medias, index: startIndex), play: true);
    await _applyMode();
    _onTrackChanged();
  }

  Map<String, MediaSource> _sources = const {};

  /// The picture of a media item in the queue, as playback received it (its
  /// own, otherwise its collection's), for the player screen.
  String? pictureOf(Item item) => _sources[item.id]?.picture ?? item.picture;

  /// What the notification, the lock screen and connected devices see.
  /// For the hidden side: no title, no account, no collection, no thumbnail.
  MediaItem _mediaItem(Item item, MediaSource source, {Duration? duration}) => MediaItem(
        id: item.id,
        title: _private ? neutralTitle : item.displayTitle,
        artist: _private ? null : item.uploader,
        album: _private ? null : _collectionName,
        duration: duration ??
            (item.durationS == null
                ? null
                : Duration(milliseconds: (item.durationS! * 1000).round())),
        artUri: _private ? null : source.artUri,
        artHeaders: _private ? null : source.artHeaders,
      );

  static String get neutralTitle => tr.nowPlaying;

  Future<void> setMode(PlayMode mode) async {
    _mode = mode;
    _modeController.add(mode);
    await _applyMode();
    _broadcast();
  }

  Future<void> _applyMode() async {
    // Continuous: at the end of the collection, start over from the beginning.
    await player.setPlaylistMode(
      _mode == PlayMode.repeatOne ? PlaylistMode.single : PlaylistMode.loop,
    );
    await player.setShuffle(_mode == PlayMode.shuffle);
  }

  // ---- controls (app, notification, lock screen, headset) ----------------

  @override
  Future<void> play() async {
    // Nothing loaded (the car has just connected, a headset button): resume
    // where playback left off, on the main side.
    if (_items.isEmpty && await _startFromCar((catalog) => catalog.resume())) return;
    await _session?.setActive(true);
    await player.play();
  }

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> stop() async {
    await player.stop();
    _items = const [];
    mediaItem.add(null);
    await _session?.setActive(false);
    playbackState.add(playbackState.value.copyWith(
      processingState: AudioProcessingState.idle,
      playing: false,
    ));
    await super.stop();
  }

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() => player.next();

  @override
  Future<void> skipToPrevious() async {
    // Like every player: first go back to the start of the current video.
    if (player.state.position > const Duration(seconds: 3)) {
      await player.seek(Duration.zero);
    } else {
      await player.previous();
    }
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= queue.value.length) return;
    // In shuffle mode, the player's order is not that of the published queue.
    final id = queue.value[index].id;
    final position = player.state.playlist.medias.indexWhere((m) => m.extras?['id'] == id);
    if (position >= 0) await player.jump(position);
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) => setMode(
        shuffleMode == AudioServiceShuffleMode.none ? PlayMode.continuous : PlayMode.shuffle,
      );

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) => setMode(
        repeatMode == AudioServiceRepeatMode.one ? PlayMode.repeatOne : PlayMode.continuous,
      );

  // ---- car (Android Auto) -----------------------------------------------

  /// The main side as it is on the phone, read again on every request.
  /// Provided at startup (see main.dart).
  CarCatalog Function()? carCatalog;

  @override
  Future<List<MediaItem>> getChildren(String parentMediaId, [Map<String, dynamic>? options]) async {
    final catalog = carCatalog?.call();
    if (catalog == null) return const [];
    return [
      for (final entry in catalog.children(parentMediaId))
        MediaItem(
          id: entry.id,
          title: entry.title,
          artist: entry.subtitle,
          playable: entry.playable,
          // The car only sees the main side (see car.dart).
          artUri: entry.picture == null ? null : artUri(entry.picture!),
          duration: entry.durationS == null
              ? null
              : Duration(milliseconds: (entry.durationS! * 1000).round()),
        ),
    ];
  }

  @override
  Future<void> playFromMediaId(String mediaId, [Map<String, dynamic>? extras]) =>
      _startFromCar((catalog) => catalog.resolve(mediaId));

  @override
  Future<void> playFromSearch(String query, [Map<String, dynamic>? extras]) =>
      _startFromCar((catalog) => catalog.search(query));

  /// Loads what the car asked for. Returns false if there is nothing to play.
  Future<bool> _startFromCar(CarStart? Function(CarCatalog catalog) pick) async {
    final catalog = carCatalog?.call();
    final start = catalog == null ? null : pick(catalog);
    if (start == null) return false;
    if (start.shuffle) {
      await setMode(PlayMode.shuffle);
    } else if (_mode == PlayMode.shuffle) {
      // A specific media item: that one, then the rest in order.
      await setMode(PlayMode.continuous);
    }
    final items = start.queue.items;
    await playQueue(
      items,
      startIndex: start.shuffle ? Random().nextInt(items.length) : start.queue.startIndex,
      resolve: localSource(start.collection),
      collectionName: start.collection.name,
    );
    return true;
  }

  // ---- broadcast state ---------------------------------------------------

  void _onTrackChanged() {
    final item = currentItem;
    if (item == null) return;
    final source = _sources[item.id];
    if (source != null && mediaItem.value?.id != item.id) {
      mediaItem.add(_mediaItem(item, source));
    }
    _broadcast();
  }

  void _onDuration(Duration duration) {
    final current = mediaItem.value;
    if (current != null && duration > Duration.zero && current.duration != duration) {
      mediaItem.add(current.copyWith(duration: duration));
    }
  }

  void _onPosition(Duration position) {
    // A video that moves forward proves playback works: forget past errors.
    if (position > const Duration(seconds: 1)) _consecutiveErrors = 0;
    // The system progress bar extrapolates on its own; it is only resynced
    // now and then, and after a seek.
    if ((position - _lastBroadcastPosition).abs() > const Duration(seconds: 5)) _broadcast();
  }

  /// Unplayable video (network down, missing file): skip to the next one rather
  /// than block the sequence. If the whole queue fails, stop.
  ///
  /// The player also reports harmless errors. So it only skips if, three
  /// seconds later, the same video is still there and not moving forward.
  void _onError(String message) {
    if (_items.isEmpty) return;
    final stuckOn = currentItem?.id;
    final stuckAt = player.state.position;
    Future<void>.delayed(const Duration(seconds: 3), () {
      final state = player.state;
      if (_items.isEmpty || !state.playing) return;
      if (currentItem?.id != stuckOn || state.position != stuckAt) return;
      _consecutiveErrors++;
      if (_consecutiveErrors >= _items.length || _mode == PlayMode.repeatOne) {
        _consecutiveErrors = 0;
        player.pause();
        return;
      }
      player.next();
    });
  }

  void _broadcast() {
    final state = player.state;
    _lastBroadcastPosition = state.position;
    final index = queue.value.indexWhere((m) => m.id == currentItem?.id);
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        if (state.playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {MediaAction.seek, MediaAction.seekForward, MediaAction.seekBackward},
      androidCompactActionIndices: const [0, 1, 2],
      processingState: _items.isEmpty
          ? AudioProcessingState.idle
          : state.buffering
              ? AudioProcessingState.buffering
              : AudioProcessingState.ready,
      playing: state.playing,
      updatePosition: state.position,
      bufferedPosition: state.buffer,
      speed: state.rate,
      queueIndex: index < 0 ? null : index,
      shuffleMode: _mode == PlayMode.shuffle
          ? AudioServiceShuffleMode.all
          : AudioServiceShuffleMode.none,
      repeatMode: _mode == PlayMode.repeatOne
          ? AudioServiceRepeatMode.one
          : AudioServiceRepeatMode.all,
    ));
  }
}
