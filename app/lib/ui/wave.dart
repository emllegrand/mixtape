import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

/// The logo's wave, small: it beats during playback and, at rest, takes back
/// the logo's shape, with bars decreasing towards the right.
class PlayingWave extends StatefulWidget {
  const PlayingWave({super.key, required this.playing, this.size = 24});

  final bool playing;
  final double size;

  @override
  State<PlayingWave> createState() => _PlayingWaveState();
}

class _PlayingWaveState extends State<PlayingWave> with SingleTickerProviderStateMixin {
  late final AnimationController _beat =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  static const _bars = 5;

  @override
  void initState() {
    super.initState();
    if (widget.playing) _beat.repeat();
  }

  @override
  void didUpdateWidget(PlayingWave old) {
    super.didUpdateWidget(old);
    if (widget.playing == old.playing) return;
    if (widget.playing) {
      _beat.repeat();
    } else {
      _beat.stop();
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final width = size / 8;
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: _beat,
        builder: (context, _) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < _bars; i++)
              AnimatedContainer(
                // The switch between rest and playback is smooth; during
                // playback, the beat sets the height.
                duration: Duration(milliseconds: widget.playing ? 0 : 200),
                width: width,
                height: widget.playing
                    ? size * (0.2 + 0.7 * (0.5 + 0.5 * math.sin((_beat.value - i * 0.14) * 2 * math.pi)))
                    : size * (0.85 - i * 0.16),
                decoration: BoxDecoration(
                  color: amber,
                  borderRadius: BorderRadius.circular(width / 2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
