import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Flips its content like a cassette when [back] changes: it turns
/// around its vertical axis, and halfway through the new side
/// appears, the right way round.
class FaceFlip extends StatefulWidget {
  const FaceFlip({super.key, required this.back, required this.child});

  /// True when [child] is the hidden side.
  final bool back;
  final Widget child;

  @override
  State<FaceFlip> createState() => _FaceFlipState();
}

class _FaceFlipState extends State<FaceFlip> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
    value: 1,
  );

  /// The side being left, shown during the first half of the turn.
  Widget? _leaving;

  @override
  void didUpdateWidget(FaceFlip old) {
    super.didUpdateWidget(old);
    if (old.back == widget.back) return;
    _leaving = old.child;
    _controller.forward(from: 0).whenCompleteOrCancel(() {
      if (mounted) setState(() => _leaving = null);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final leaving = _leaving;
          if (leaving == null || !_controller.isAnimating) return widget.child;
          final t = Curves.easeInOutCubic.transform(_controller.value);
          // Up to a quarter turn, the old side fades away edge-on;
          // then the new one comes in from the other side, not mirrored.
          final first = t < 0.5;
          final angle = (first ? t : t - 1) * math.pi * (widget.back ? 1 : -1);
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0012)
              ..rotateY(angle),
            child: IgnorePointer(child: first ? leaving : widget.child),
          );
        },
      );
}
