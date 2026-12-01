import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/providers.dart';
import 'wave.dart';
import '../l10n/strings.dart';

/// Mini player at the bottom of the library screens. When nothing is playing,
/// it shows [idle] (the home screen's "Resume" bar), or nothing.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key, this.idle});

  /// What takes the bar's place when nothing is playing.
  final Widget? idle;

  /// Height of the bar, without the screen's bottom inset.
  static const height = 60.0;

  /// Passed to the player route when it is opened from the bar: it is
  /// then the bar that rises (see [PlayerRise]).
  static const origin = 'mini-player';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final state = ref.watch(libraryProvider);
    return StreamBuilder<MediaItem?>(
      stream: player.mediaItem,
      initialData: player.mediaItem.value,
      builder: (context, mediaSnapshot) {
        final media = mediaSnapshot.data;
        if (media == null) return idle ?? const SizedBox.shrink();
        // The title comes from the library, not from what is sent to the
        // system: for the hidden side, the latter says nothing.
        final item = state.library.item(media.id);
        final collection = item == null ? null : state.library.collection(item.collectionId);
        // Hidden-side video while that side is closed: the bar doesn't name it.
        final veiled = (collection?.isPrivate ?? false) && !state.faceB;
        final title = veiled ? tr.nowPlaying : item?.displayTitle ?? media.title;
        final album = veiled ? null : collection?.name ?? media.album;
        final scheme = Theme.of(context).colorScheme;
        return Material(
          color: scheme.surfaceContainerHigh,
          child: SafeArea(
            top: false,
            child: InkWell(
              onTap: () async {
                // The player would show the video: the hidden side first.
                if (veiled && !await ref.read(libraryProvider.notifier).unlock()) return;
                if (context.mounted) context.push('/player', extra: origin);
              },
              child: Container(
                height: height,
                padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                child: StreamBuilder<PlaybackState>(
                  stream: player.playbackState,
                  initialData: player.playbackState.value,
                  builder: (context, stateSnapshot) {
                    final playing = stateSnapshot.data?.playing ?? false;
                    return Row(
                      children: [
                        PlayingWave(playing: playing),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              if (album != null)
                                Text(
                                  album,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: playing ? player.pause : player.play,
                          icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                          tooltip: playing ? tr.pause : tr.playTooltip,
                        ),
                        IconButton(
                          onPressed: player.skipToNext,
                          icon: const Icon(Icons.skip_next),
                          tooltip: tr.next,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Opening the player: it rises from the bottom of the screen. From the mini
/// player, it starts underneath it and carries it along, so that it's the bar
/// that seems to rise, uncovering the media item, up to full screen. Going back
/// retraces the path in reverse.
class PlayerRise extends StatelessWidget {
  const PlayerRise({
    super.key,
    required this.animation,
    required this.fromBar,
    required this.child,
  });

  final Animation<double> animation;
  final bool fromBar;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bar = fromBar ? MiniPlayer.height + media.padding.bottom : 0.0;
    final travel = media.size.height - bar;
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(animation.value);
        return Transform.translate(
          offset: Offset(0, travel * (1 - t)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              child!,
              // The bar stays on top of the player while it fades out.
              if (fromBar && t < 0.5)
                Align(
                  alignment: Alignment.topCenter,
                  child: IgnorePointer(
                    child: Opacity(opacity: 1 - t * 2, child: const MiniPlayer()),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
