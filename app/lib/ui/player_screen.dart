import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode, SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../app/providers.dart';
import '../app/theme.dart';
import '../core/models.dart';
import '../player/audio_handler.dart';
import 'collection_screen.dart' show shareItem;
import '../l10n/strings.dart';

/// Full-screen player, in the spirit of reels: the video fills the whole screen,
/// the controls are laid over it. Sound keeps going when the phone is locked.
///
/// While a video plays, the controls (seek bar, buttons, back, share) fade
/// away after the delay chosen in Settings, along with Android's status and
/// navigation bars; a tap brings them back. They stay while paused and for
/// audio only, and stay hidden from one video to the next.
///
/// Tap: pause or play (or, when the controls are hidden, show them). Double tap on the right or left: ten
/// seconds forward or back. Swipe up or down: the next or
/// previous media item enters the screen, following the finger.
class PlayerScreen extends ConsumerStatefulWidget {
  const PlayerScreen({super.key});

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> with TickerProviderStateMixin {
  late final MixtapeAudioHandler _handler = ref.read(playerProvider);
  late final VideoController _video = _handler.videoController;

  /// Vertical offset of the current image, in pixels: negative when
  /// swiping up (the next one rises), positive when swiping down.
  late final AnimationController _slide = AnimationController.unbounded(vsync: this);
  bool _switching = false;

  /// Thumbnail laid over the player while it changes media: until the new
  /// video's first image is on screen, the player still shows the old one.
  Item? _cover;
  int _coverSerial = 0;
  late final AnimationController _coverFade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    value: 1,
  );

  /// Direction of the last ten-second jump (-1, 0, 1), to show it briefly.
  int _seekHint = 0;
  int _seekHintSerial = 0;
  Offset _doubleTapAt = Offset.zero;

  static const _seekStep = Duration(seconds: 10);

  /// False once the hiding delay has run out. What is on screen is
  /// [_controlsVisible], which also looks at what is playing.
  bool _controlsShown = true;
  Timer? _hideTimer;

  /// Playback is stopped for good. Between two media items the player says
  /// "not playing" for an instant: that is not a pause, and must not bring
  /// the controls back. So a stop only counts once it has lasted.
  late bool _paused = !_handler.player.state.playing;
  Timer? _pauseTimer;
  static const _pauseAfter = Duration(milliseconds: 600);

  /// Android's bars are hidden along with the controls.
  bool _barsHidden = false;

  /// Room taken by Android's bars when they are shown. Kept while they are
  /// hidden, so that the controls do not jump as they fade.
  double _topInset = 0;
  double _bottomInset = 0;
  late final StreamSubscription<bool> _playingChanges;
  late final StreamSubscription<MediaItem?> _itemChanges;

  @override
  void initState() {
    super.initState();
    // Pausing brings the controls back; playing again restarts the delay.
    _playingChanges = _handler.player.stream.playing.listen((playing) {
      if (mounted) _onPlaying(playing);
    });
    // Going from a video to audio only (or back) changes what is shown.
    _itemChanges = _handler.mediaItem.listen((_) {
      if (mounted) setState(() {});
    });
    _armHideTimer();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _pauseTimer?.cancel();
    if (_barsHidden) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _playingChanges.cancel();
    _itemChanges.cancel();
    _slide.dispose();
    _coverFade.dispose();
    super.dispose();
  }

  /// The controls only go away over a video that is playing.
  bool get _controlsVisible =>
      _controlsShown || _paused || (_handler.currentItem?.audioOnly ?? false);

  void _onPlaying(bool playing) {
    _pauseTimer?.cancel();
    _pauseTimer = null;
    if (!playing) {
      _pauseTimer = Timer(_pauseAfter, () {
        if (mounted && !_handler.player.state.playing) _setPaused();
      });
    } else if (_paused) {
      // Playing again after a pause: the delay starts over.
      _paused = false;
      _wakeControls();
    } else if (_controlsShown && _hideTimer == null) {
      _armHideTimer();
    }
  }

  void _setPaused() {
    _hideTimer?.cancel();
    _hideTimer = null;
    setState(() {
      _paused = true;
      _controlsShown = true;
    });
  }

  /// Hides or shows Android's bars with the controls.
  void _syncBars() {
    final hide = !_controlsVisible;
    if (hide == _barsHidden) return;
    _barsHidden = hide;
    SystemChrome.setEnabledSystemUIMode(
      hide ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
    );
  }

  /// Starts the hiding delay again, if there is one and something is playing.
  void _armHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = null;
    final seconds = ref.read(libraryProvider).controlsHideSeconds;
    // With a screen reader, controls that vanish are a trap: keep them.
    final assisted = WidgetsBinding.instance.accessibilityFeatures.accessibleNavigation;
    if (seconds <= 0 || assisted || !_handler.player.state.playing) return;
    _hideTimer = Timer(Duration(seconds: seconds), () {
      _hideTimer = null;
      if (mounted) setState(() => _controlsShown = false);
    });
  }

  /// Shows the controls and starts the delay again.
  void _wakeControls() {
    setState(() => _controlsShown = true);
    _armHideTimer();
  }

  /// A finger on the controls: they stay as long as it is down.
  void _holdControls() {
    _hideTimer?.cancel();
    _hideTimer = null;
  }

  /// Wraps controls laid over the video: they fade out with the delay, and
  /// take no touch while hidden.
  Widget _fading(Widget child) {
    final visible = _controlsVisible;
    return Listener(
      onPointerDown: (_) => _holdControls(),
      onPointerUp: (_) => _armHideTimer(),
      onPointerCancel: (_) => _armHideTimer(),
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 200),
          child: child,
        ),
      ),
    );
  }

  /// A tap on the picture: with the controls hidden it only brings them
  /// back; otherwise it pauses or plays.
  void _onTap() {
    if (!_controlsVisible) return _wakeControls();
    if (_handler.player.state.playing) {
      _setPaused(); // a pause asked for here shows at once
      _handler.pause();
    } else {
      _handler.play();
    }
  }

  void _onDoubleTap(double width) {
    final direction = _doubleTapAt.dx > width / 2 ? 1 : -1;
    _handler.seekBy(_seekStep * direction);
    final serial = ++_seekHintSerial;
    setState(() => _seekHint = direction);
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (mounted && serial == _seekHintSerial) setState(() => _seekHint = 0);
    });
  }

  void _onDragUpdate(DragUpdateDetails details, double height) {
    if (_switching) return;
    final next = _slide.value + details.delta.dy;
    // Nothing to bring in from that direction: the image resists.
    final blocked = _handler.neighbor(next < 0 ? 1 : -1) == null;
    _slide.value = blocked ? next.clamp(-height * 0.08, height * 0.08) : next;
  }

  Future<void> _onDragEnd(DragEndDetails details, double height) async {
    if (_switching) return;
    final velocity = details.primaryVelocity ?? 0;
    final offset = _slide.value;
    final goNext = offset < -height * 0.2 || velocity < -500;
    final goPrevious = offset > height * 0.2 || velocity > 500;
    final delta = goNext ? 1 : (goPrevious ? -1 : 0);
    if (delta == 0 || _handler.neighbor(delta) == null) {
      await _slide.animateTo(0, duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
      return;
    }
    _switching = true;
    // The neighbouring image finishes coming in, then the player switches media underneath.
    await _slide.animateTo(
      delta > 0 ? -height : height,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
    if (!mounted) return;
    final incoming = _handler.neighbor(delta);
    if (incoming == null) {
      // The queue changed during the swipe: nothing to switch to.
      _slide.value = 0;
      _switching = false;
      return;
    }
    final before = _handler.currentItem?.id;
    // The same image stays, now as the cover over the player.
    _showCover(incoming);
    _slide.value = 0;
    if (delta > 0) {
      await _handler.player.next();
    } else {
      await _handler.player.previous();
    }
    _switching = false;
    await _coverUntilShown(incoming, before);
  }

  /// "Previous" or "next" from the buttons: the thumbnail of the media item
  /// to come covers the switch, as with a swipe. Going back to the start of
  /// the same video changes nothing on screen.
  Future<void> _skip(int delta) async {
    final before = _handler.currentItem?.id;
    final restart = delta < 0 && _handler.player.state.position > const Duration(seconds: 3);
    final incoming = restart ? null : _handler.neighbor(delta);
    if (incoming != null) _showCover(incoming);
    await (delta > 0 ? _handler.skipToNext() : _handler.skipToPrevious());
    if (incoming != null) await _coverUntilShown(incoming, before);
  }

  void _showCover(Item item) {
    _coverSerial++;
    _coverFade.value = 1;
    setState(() => _cover = item);
  }

  /// Waits for [item] to replace [before], then for its first image (a video
  /// is on screen once its position moves), and fades the cover away. Never
  /// more than a second and a half: a video that won't start shows anyway.
  Future<void> _coverUntilShown(Item item, String? before) async {
    final serial = _coverSerial;
    final watch = Stopwatch()..start();
    const limit = Duration(milliseconds: 1500);
    while (_handler.currentItem?.id == before && watch.elapsed < limit) {
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    if (!item.audioOnly && _handler.currentItem?.id == item.id && watch.elapsed < limit) {
      if (!_handler.player.state.playing) {
        // Paused: the position won't move; the first image comes shortly after loading.
        await Future<void>.delayed(const Duration(milliseconds: 250));
      } else {
        try {
          await _handler.player.stream.position
              .firstWhere((p) => p > Duration.zero)
              .timeout(limit - watch.elapsed);
          // The image decoded by the player reaches the screen a frame or two later.
          await Future<void>.delayed(const Duration(milliseconds: 60));
        } catch (_) {
          // Not started in time: show what there is.
        }
      }
    }
    if (!mounted || serial != _coverSerial) return;
    await _coverFade.reverse();
    if (mounted && serial == _coverSerial) setState(() => _cover = null);
  }

  @override
  Widget build(BuildContext context) {
    // A new delay chosen in Settings applies from the next time it starts.
    ref.listen(libraryProvider.select((s) => s.controlsHideSeconds), (_, _) => _wakeControls());
    _syncBars();
    final insets = MediaQuery.paddingOf(context);
    if (!_barsHidden) {
      _topInset = insets.top;
      _bottomInset = insets.bottom;
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light icons in the status bar, which sits over the video.
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;
            return Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _onTap,
                  onDoubleTapDown: (details) => _doubleTapAt = details.localPosition,
                  onDoubleTap: () => _onDoubleTap(width),
                  onVerticalDragUpdate: (details) => _onDragUpdate(details, height),
                  onVerticalDragEnd: (details) => _onDragEnd(details, height),
                  child: AnimatedBuilder(
                    animation: _slide,
                    builder: (context, picture) {
                      final offset = _slide.value;
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          Transform.translate(offset: Offset(0, offset), child: picture),
                          if (offset < 0)
                            Transform.translate(
                              offset: Offset(0, offset + height),
                              child: _Poster(handler: _handler, item: _handler.neighbor(1)),
                            ),
                          if (offset > 0)
                            Transform.translate(
                              offset: Offset(0, offset - height),
                              child: _Poster(handler: _handler, item: _handler.neighbor(-1)),
                            ),
                        ],
                      );
                    },
                    child: _Picture(handler: _handler, video: _video),
                  ),
                ),
                if (_cover != null)
                  IgnorePointer(
                    child: FadeTransition(
                      opacity: _coverFade,
                      child: _Poster(handler: _handler, item: _cover),
                    ),
                  ),
                // Play icon in the centre while paused.
                IgnorePointer(
                  child: StreamBuilder<MediaItem?>(
                    stream: _handler.mediaItem,
                    builder: (context, _) => StreamBuilder<bool>(
                      stream: _handler.player.stream.playing,
                      initialData: _handler.player.state.playing,
                      builder: (context, snapshot) {
                        final audio = _handler.currentItem?.audioOnly ?? false;
                        return AnimatedOpacity(
                          opacity: audio || (snapshot.data ?? false) ? 0 : 1,
                          duration: const Duration(milliseconds: 150),
                          child: const Center(
                            child: Icon(Icons.play_arrow, size: 96, color: Colors.white70),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                // Brief reminder of the ten-second jump, on the side tapped.
                IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _seekHint == 0 ? 0 : 1,
                    duration: const Duration(milliseconds: 120),
                    child: Align(
                      alignment: _seekHint < 0 ? const Alignment(-0.7, 0) : const Alignment(0.7, 0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(32),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _seekHint < 0 ? Icons.replay_10 : Icons.forward_10,
                                color: Colors.white,
                                size: 32,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _fading(DecoratedBox(
                    // Dark gradient so that the controls stay readable on a bright video.
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black87],
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(bottom: _bottomInset),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 32, bottom: 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _SeekBar(handler: _handler),
                            _Controls(handler: _handler, onSkip: _skip),
                          ],
                        ),
                      ),
                    ),
                  )),
                ),
                Positioned(
                  left: 4,
                  top: 0,
                  child: Padding(
                    padding: EdgeInsets.only(top: _topInset),
                    child: _fading(IconButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      style: IconButton.styleFrom(backgroundColor: Colors.black26),
                      tooltip: tr.back,
                    )),
                  ),
                ),
                // Share the original link of the current media item. A media item from the
                // phone has none: no button.
                Positioned(
                  right: 4,
                  top: 0,
                  child: Padding(
                    padding: EdgeInsets.only(top: _topInset),
                    child: _fading(StreamBuilder<MediaItem?>(
                      stream: _handler.mediaItem,
                      builder: (context, _) {
                        final current = _handler.currentItem;
                        if (current == null || current.sourceUrl.isEmpty) return const SizedBox.shrink();
                        return IconButton(
                          onPressed: () {
                            final item = _handler.currentItem;
                            if (item != null && item.sourceUrl.isNotEmpty) {
                              shareItem(
                                context,
                                item,
                                private: ref.read(libraryProvider).library.isPrivateItem(item.id),
                              );
                            }
                          },
                          icon: const Icon(Icons.share_outlined, color: Colors.white),
                          style: IconButton.styleFrom(backgroundColor: Colors.black26),
                          tooltip: tr.shareLink,
                        );
                      },
                    )),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Full-screen thumbnail of the neighbouring media item, during the swipe
/// and until the player shows it. Framed like the player frames the video
/// (see [_Picture]): a vertical image fills the screen, a horizontal one
/// stays whole on black, so that nothing jumps when the video takes over.
class _Poster extends StatefulWidget {
  const _Poster({required this.handler, required this.item});

  final MixtapeAudioHandler handler;
  final Item? item;

  @override
  State<_Poster> createState() => _PosterState();
}

class _PosterState extends State<_Poster> {
  String? _path;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener((info, _) {
    final vertical = info.image.height > info.image.width;
    if (vertical == _vertical) return;
    // Already decoded (it was just on screen during the swipe): the answer
    // comes at once, before the first build, with no need to rebuild.
    if (_resolving || !mounted) {
      _vertical = vertical;
    } else {
      setState(() => _vertical = vertical);
    }
  });
  bool _resolving = false;

  /// Orientation of the image, known once it is decoded.
  bool? _vertical;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(_Poster old) {
    super.didUpdateWidget(old);
    _resolve();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  String? get _thumb {
    final item = widget.item;
    return item == null ? null : widget.handler.pictureOf(item);
  }

  void _resolve() {
    final path = _thumb;
    if (path == _path) return;
    _path = path;
    _vertical = null;
    _stream?.removeListener(_listener);
    _stream = path == null ? null : FileImage(File(path)).resolve(createLocalImageConfiguration(context));
    _resolving = true;
    _stream?.addListener(_listener);
    _resolving = false;
  }

  @override
  Widget build(BuildContext context) {
    final path = _thumb;
    final audio = widget.item?.audioOnly ?? false;
    const fallback = Center(child: Icon(Icons.movie_outlined, size: 72, color: Colors.white38));
    return ColoredBox(
      color: Colors.black,
      child: path == null
          ? fallback
          : Image.file(
              File(path),
              fit: !audio && (_vertical ?? true) ? BoxFit.cover : BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
  }
}

/// The image: the video, or the large thumbnail for audio only.
class _Picture extends StatelessWidget {
  const _Picture({required this.handler, required this.video});

  final MixtapeAudioHandler handler;
  final VideoController video;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, _) {
        final item = handler.currentItem;
        if (item != null && item.audioOnly) return _AudioStage(handler: handler, item: item);
        // A vertical video fills the screen, even if the edges get slightly cropped;
        // a horizontal video stays whole, otherwise you'd only see a strip of it.
        return StreamBuilder<int?>(
          stream: handler.player.stream.height,
          initialData: handler.player.state.height,
          builder: (context, _) {
            final width = handler.player.state.width ?? 0;
            final height = handler.player.state.height ?? 0;
            final vertical = height > width;
            return Video(
              controller: video,
              controls: NoVideoControls,
              fit: vertical ? BoxFit.cover : BoxFit.contain,
              fill: Colors.black,
              // Sound must keep going with the screen off: it's the core of the product.
              pauseUponEnteringBackgroundMode: false,
              resumeUponEnteringForegroundMode: false,
            );
          },
        );
      },
    );
  }
}

const _onVideo = TextStyle(color: Colors.white, fontSize: 12);

String _clock(Duration d) {
  final minutes = d.inMinutes;
  final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

class _SeekBar extends StatefulWidget {
  const _SeekBar({required this.handler});

  final MixtapeAudioHandler handler;

  @override
  State<_SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<_SeekBar> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final player = widget.handler.player;
    return StreamBuilder<Duration>(
      stream: player.stream.position,
      initialData: player.state.position,
      builder: (context, snapshot) {
        final duration = player.state.duration;
        final position = snapshot.data ?? Duration.zero;
        final max = duration.inMilliseconds.toDouble();
        final value = (_dragging ?? position.inMilliseconds.toDouble()).clamp(0.0, max > 0 ? max : 0.0);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              SizedBox(
                width: 44,
                child: Text(_clock(position), textAlign: TextAlign.end, style: _onVideo),
              ),
              Expanded(
                child: SliderTheme(
                  // Progress is in amber, as everywhere in the app.
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3,
                    activeTrackColor: amber,
                    inactiveTrackColor: Colors.white30,
                    disabledActiveTrackColor: Colors.white30,
                    disabledInactiveTrackColor: Colors.white30,
                    thumbColor: amber,
                    disabledThumbColor: Colors.white54,
                    overlayColor: amber.withValues(alpha: 0.16),
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  ),
                  child: Slider(
                    value: value,
                    max: max > 0 ? max : 1,
                    onChanged: max > 0 ? (v) => setState(() => _dragging = v) : null,
                    onChangeEnd: (v) {
                      widget.handler.seek(Duration(milliseconds: v.round()));
                      setState(() => _dragging = null);
                    },
                  ),
                ),
              ),
              SizedBox(width: 44, child: Text(_clock(duration), style: _onVideo)),
            ],
          ),
        );
      },
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.handler, required this.onSkip});

  final MixtapeAudioHandler handler;

  /// "Previous" (-1) or "next" (1), with the thumbnail over the switch.
  final void Function(int delta) onSkip;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PlayMode>(
      stream: handler.modeStream,
      initialData: handler.mode,
      builder: (context, modeSnapshot) {
        final mode = modeSnapshot.data ?? PlayMode.continuous;
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _ModeButton(
              icon: Icons.shuffle,
              active: mode == PlayMode.shuffle,
              tooltip: tr.shuffle,
              onPressed: () => handler.setMode(
                mode == PlayMode.shuffle ? PlayMode.continuous : PlayMode.shuffle,
              ),
            ),
            IconButton(
              onPressed: () => onSkip(-1),
              icon: const Icon(Icons.skip_previous_rounded),
              color: Colors.white,
              iconSize: 40,
              tooltip: tr.previous,
            ),
            StreamBuilder<bool>(
              stream: handler.player.stream.playing,
              initialData: handler.player.state.playing,
              builder: (context, snapshot) {
                final playing = snapshot.data ?? false;
                // The same amber circle as the play buttons of the home screen.
                return Tooltip(
                  message: playing ? tr.pause : tr.playTooltip,
                  child: SizedBox(
                    width: 68,
                    height: 68,
                    child: Material(
                      color: amber,
                      shape: const CircleBorder(),
                      elevation: 3,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: playing ? handler.pause : handler.play,
                        child: Icon(
                          playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          color: onAmber,
                          size: 40,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            IconButton(
              onPressed: () => onSkip(1),
              icon: const Icon(Icons.skip_next_rounded),
              color: Colors.white,
              iconSize: 40,
              tooltip: tr.next,
            ),
            _ModeButton(
              icon: Icons.repeat_one,
              active: mode == PlayMode.repeatOne,
              tooltip: tr.repeatOne,
              onPressed: () => handler.setMode(
                mode == PlayMode.repeatOne ? PlayMode.continuous : PlayMode.repeatOne,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Shuffle, repeat: in amber with a dot underneath when active.
class _ModeButton extends StatelessWidget {
  const _ModeButton({
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final bool active;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        IconButton(
          onPressed: onPressed,
          icon: Icon(icon),
          color: active ? amber : Colors.white70,
          tooltip: tooltip,
        ),
        if (active)
          const Positioned(
            bottom: 4,
            child: DecoratedBox(
              decoration: BoxDecoration(color: amber, shape: BoxShape.circle),
              child: SizedBox(width: 4, height: 4),
            ),
          ),
      ],
    );
  }
}

/// The scene for audio only: there is no image to swipe through, so a
/// listening station. The thumbnail in a circle, ringed by a ring that advances
/// with playback, the title, and a wave that beats while it plays.
class _AudioStage extends StatefulWidget {
  const _AudioStage({required this.handler, required this.item});

  final MixtapeAudioHandler handler;
  final Item item;

  @override
  State<_AudioStage> createState() => _AudioStageState();
}

class _AudioStageState extends State<_AudioStage> with SingleTickerProviderStateMixin {
  late final AnimationController _beat =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  // The player only reports its position a few times per second: between two
  // readings, we estimate it on each frame so the ring advances smoothly.
  late Duration _position = widget.handler.player.state.position;
  DateTime _measuredAt = DateTime.now();
  late final StreamSubscription<Duration> _positions =
      widget.handler.player.stream.position.listen((position) {
    _position = position;
    _measuredAt = DateTime.now();
    // While paused nothing animates the ring: redraw it after a jump.
    if (mounted && !_beat.isAnimating) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    _positions; // starts listening
  }

  double _progress() {
    final player = widget.handler.player;
    final total = player.state.duration.inMilliseconds;
    if (total <= 0) return 0;
    var now = _position.inMilliseconds.toDouble();
    if (player.state.playing) {
      now += DateTime.now().difference(_measuredAt).inMilliseconds * player.state.rate;
    }
    return (now / total).clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    _positions.cancel();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.handler.player;
    final item = widget.item;
    final thumb = widget.handler.pictureOf(item);
    const note = Center(child: Icon(Icons.music_note, size: 72, color: Colors.white54));

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.35),
          radius: 0.95,
          colors: [Color(0xFF3A1F14), Color(0xFF17110F)],
        ),
      ),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final disc = math.min(constraints.maxWidth * 0.66, constraints.maxHeight * 0.4);
            return StreamBuilder<bool>(
              stream: player.stream.playing,
              initialData: player.state.playing,
              builder: (context, snapshot) {
                final playing = snapshot.data ?? false;
                // The wave only beats during playback.
                if (playing && !_beat.isAnimating) _beat.repeat();
                if (!playing && _beat.isAnimating) _beat.stop();
                final playlist = player.state.playlist;
                final rank = playlist.medias.isEmpty
                    ? ''
                    : tr.place(playlist.index + 1, playlist.medias.length);
                return Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: disc,
                      height: disc,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AnimatedBuilder(
                            animation: _beat,
                            builder: (context, _) =>
                                CustomPaint(painter: _RingPainter(_progress())),
                          ),
                          Padding(
                            padding: EdgeInsets.all(disc * 0.07),
                            child: ClipOval(
                              child: thumb == null
                                  ? const ColoredBox(color: Color(0xFF241A17), child: note)
                                  : Image.file(
                                      File(thumb),
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                      errorBuilder: (_, _, _) =>
                                          const ColoredBox(color: Color(0xFF241A17), child: note),
                                    ),
                            ),
                          ),
                          Center(
                            child: Container(
                              width: disc * 0.27,
                              height: disc * 0.27,
                              decoration: const BoxDecoration(
                                color: amber,
                                shape: BoxShape.circle,
                                boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 18)],
                              ),
                              child: Icon(
                                playing ? Icons.pause : Icons.play_arrow,
                                color: const Color(0xFF17110F),
                                size: disc * 0.15,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        item.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(rank, style: const TextStyle(color: Colors.white60, fontSize: 13)),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 26,
                      child: AnimatedBuilder(
                        animation: _beat,
                        builder: (context, _) => Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            for (var i = 0; i < 5; i++)
                              Container(
                                width: 4,
                                // At rest, the wave takes back the logo's shape.
                                height: playing
                                    ? 6 + 20 * (0.5 + 0.5 * math.sin((_beat.value - i * 0.14) * 2 * math.pi))
                                    : 22 - i * 4.0,
                                margin: const EdgeInsets.symmetric(horizontal: 2),
                                decoration: BoxDecoration(
                                  color: amber,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    // Space left for the controls laid at the bottom of the screen.
                    SizedBox(height: constraints.maxHeight * 0.16),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

/// Progress ring around the thumbnail.
class _RingPainter extends CustomPainter {
  const _RingPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.032;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = const Color(0xFF3A2A22);
    final done = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = amber;
    canvas.drawArc(rect, 0, 2 * math.pi, false, track);
    if (progress > 0) canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress, false, done);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}
