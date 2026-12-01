import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';

/// The app's opening animation, laid over the home screen: five amber
/// dots stretch until they form the logo's wave, a beat runs through it, the
/// name appears, then the wave flies off to settle in the home screen header.
///
/// It only plays once per app start. A tap skips it.
class LaunchAnimation extends StatefulWidget {
  const LaunchAnimation({super.key, required this.toHeader, required this.onDone});

  /// The home screen has its header with the logo: the wave goes to settle there.
  /// Otherwise (empty library) it fades out in place.
  final bool toHeader;
  final VoidCallback onDone;

  @override
  State<LaunchAnimation> createState() => _LaunchAnimationState();
}

/// Total duration, in milliseconds. All the animation's timestamps are in
/// this unit.
const _total = 2200.0;

/// Start of the departure towards the home screen.
const _leave = 1500.0;

/// Size of the logo in the centre, and of the one in the home screen header.
const _bigLogo = 200.0;
const _headerLogo = 40.0;

/// Fraction of [ms] elapsed between [from] and [to], from 0 to 1.
double _between(double ms, double from, double to) => ((ms - from) / (to - from)).clamp(0.0, 1.0);

class _LaunchAnimationState extends State<LaunchAnimation> with SingleTickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Animations turned off in the phone's settings: straight to the home screen.
    if (MediaQuery.disableAnimationsOf(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onDone());
      return;
    }
    _clock.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ground = theme.scaffoldBackgroundColor;
    final top = MediaQuery.paddingOf(context).top;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onDone,
      child: LayoutBuilder(
        builder: (context, box) {
          final center = Offset(box.maxWidth / 2, box.maxHeight * 0.47);
          // The logo of the home screen header (see HomeHeader).
          final header = Offset(16 + _headerLogo / 2, top + 12 + 24);
          return AnimatedBuilder(
            animation: _clock,
            builder: (context, _) {
              final ms = _clock.value * _total;
              final word = _between(ms, 850, 1200);
              return Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: ground.withValues(alpha: 1 - _between(ms, _leave + 250, _total)),
                  ),
                  CustomPaint(
                    painter: _WavePainter(
                      ms: ms,
                      center: center,
                      target: widget.toHeader ? header : null,
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: center.dy + 64 + 8 * (1 - Curves.easeOut.transform(word)),
                    child: Opacity(
                      opacity: word * (1 - _between(ms, _leave, _leave + 200)),
                      child: Text(
                        'Mixtape',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: theme.colorScheme.onSurface,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.8,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({required this.ms, required this.center, required this.target});

  final double ms;
  final Offset center;

  /// Where the wave goes to settle, or null to fade out in place.
  final Offset? target;

  /// The logo's bars, in the icon's coordinate space (512 per side).
  static const _heights = [220.0, 176.0, 132.0, 88.0, 44.0];
  static const _width = 32.0;
  static const _pitch = 58.0;

  @override
  void paint(Canvas canvas, Size size) {
    // Amber glow behind the wave.
    final glow = _between(ms, 150, 700) * (1 - _between(ms, _leave, _leave + 300));
    if (glow > 0) {
      const radius = 170.0;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [amber.withValues(alpha: 0.2 * glow), amber.withValues(alpha: 0)],
          ).createShader(Rect.fromCircle(center: center, radius: radius)),
      );
    }

    // Departure: towards the home screen logo while shrinking, or in place.
    final Offset middle;
    final double scale;
    final double fade;
    if (target != null) {
      final flight = Curves.easeInOutCubic.transform(_between(ms, _leave, _leave + 550));
      middle = Offset.lerp(center, target, flight)!;
      scale = 1 + (_headerLogo / _bigLogo - 1) * flight;
      fade = 1 - _between(ms, _leave + 520, _total);
    } else {
      middle = center;
      scale = 1 + 0.15 * Curves.easeIn.transform(_between(ms, _leave, _leave + 350));
      fade = 1 - _between(ms, _leave, _leave + 350);
    }

    final unit = _bigLogo / 512 * scale;
    final width = _width * unit;
    for (var i = 0; i < _heights.length; i++) {
      // Each bar grows out of a dot, with a slight bounce...
      final start = 100.0 + i * 60;
      final grown = Curves.easeOutBack.transform(_between(ms, start, start + 480));
      // ... then the beat passes from left to right.
      final beat = math.sin(math.pi * _between(ms, 700.0 + i * 55, 1040.0 + i * 55));
      final height =
          (width + (_heights[i] * unit - width) * grown) * (1 + 0.24 * beat);
      final x = middle.dx + (i - 2) * _pitch * unit;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, middle.dy), width: width, height: math.max(height, width)),
          Radius.circular(width / 2),
        ),
        Paint()..color = amber.withValues(alpha: _between(ms, start, start + 80) * fade),
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.ms != ms || old.center != center || old.target != target;
}
