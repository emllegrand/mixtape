/// The tutorial: a short looping film that shows how to add a
/// video from another app. A finger taps Share, then Mixtape, then
/// a collection; the caption is written large at the top of the film.
///
/// It stands in for the home screen as long as nothing has been added, and
/// can be watched again from the settings.
library;

import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import 'home_page.dart';
import '../l10n/strings.dart';

const _cream = Color(0xFFF6ECE4);
const _card = Color(0xFF241A17);

/// The tutorial reopened from the settings, on its own screen.
class TutorialScreen extends StatelessWidget {
  const TutorialScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Tutorial(onDone: () => context.pop())),
  );
}

class Tutorial extends StatefulWidget {
  const Tutorial({super.key, required this.onDone, this.onLogoLongPress});

  /// "Got it".
  final VoidCallback onDone;
  final VoidCallback? onLogoLongPress;

  @override
  State<Tutorial> createState() => _TutorialState();
}

class _TutorialState extends State<Tutorial> {
  /// Where the film is, from 0 to 6: the video alone, the finger on Share, the
  /// list of apps, the finger on Mixtape, Mixtape's sheet, the finger on
  /// the collection, then "added".
  int _phase = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    final wait = switch (_phase) {
      6 => 2400,
      0 => 900,
      _ => 1150,
    };
    _timer = Timer(Duration(milliseconds: wait), () {
      if (!mounted) return;
      setState(() => _phase = (_phase + 1) % 7);
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// The step told by the caption: 0 to 2, then 3 once it's added.
  int get _step => _phase == 6 ? 3 : _phase ~/ 2;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(onLongPress: widget.onLogoLongPress, child: const MixtapeLogo(size: 36)),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  tr.tutorialTitle,
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: FittedBox(
              child: _Film(phase: _phase, step: _step),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            tr.tutorialSubtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 3; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == (_step > 2 ? 2 : _step) ? 20 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == (_step > 2 ? 2 : _step) ? _cream : const Color(0xFF5A4A41),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: widget.onDone,
            style: FilledButton.styleFrom(
              backgroundColor: amber,
              foregroundColor: onAmber,
              minimumSize: const Size.fromHeight(52),
              textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            child: Text(tr.gotIt),
          ),
        ],
      ),
    );
  }
}

/// The film, drawn at 160 × 250 then scaled to the available space. The
/// finger positions are in this coordinate space.
class _Film extends StatelessWidget {
  const _Film({required this.phase, required this.step});

  final int phase;
  final int step;

  static const _slide = Duration(milliseconds: 450);
  static const _ease = Cubic(0.2, 0.8, 0.2, 1);

  @override
  Widget build(BuildContext context) {
    final appsOpen = phase == 2 || phase == 3;
    final sheetOpen = phase == 4 || phase == 5;
    final (Offset finger, bool touching) = switch (phase) {
      1 => (const Offset(137, 171), true),
      2 => (const Offset(137, 171), false),
      3 => (const Offset(100, 202), true),
      4 => (const Offset(100, 202), false),
      5 => (const Offset(52, 158), true),
      _ => (const Offset(110, 225), false),
    };

    return SizedBox(
      width: 160,
      height: 250,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        // All the film's text is at the drawing's scale, not the phone's.
        child: MediaQuery.withNoTextScaling(
          child: DefaultTextStyle(
            style: const TextStyle(color: Colors.white, fontSize: 9, height: 1.3),
            child: Stack(
              children: [
                // Another app's video, drawn in a neutral way.
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF7B4BD6), Color(0xFFD6457A)],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 9,
                  right: 46,
                  bottom: 11,
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${tr.tutorialAccount}\n',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: tr.tutorialVideoCaption),
                      ],
                    ),
                    style: const TextStyle(fontSize: 8),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 96,
                  width: 30,
                  child: Column(
                    children: [
                      const Icon(Icons.favorite, size: 18, color: Colors.white),
                      const SizedBox(height: 12),
                      const Icon(Icons.chat_bubble, size: 18, color: Colors.white),
                      const SizedBox(height: 12),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: amber,
                          shape: BoxShape.circle,
                          boxShadow: [BoxShadow(color: amber.withValues(alpha: 0.3), spreadRadius: 4)],
                        ),
                        child: const Icon(Icons.share, size: 16, color: onAmber),
                      ),
                    ],
                  ),
                ),
                // The background darkens when a sheet is open.
                Positioned.fill(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 350),
                    opacity: appsOpen || sheetOpen ? 1 : 0,
                    child: const ColoredBox(color: Color(0x8C000000)),
                  ),
                ),
                // The caption, large, on a dark veil.
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xEB0C0908), Color(0x990C0908), Color(0x000C0908)],
                        stops: [0, 0.62, 1],
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 13, 12, 26),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        layoutBuilder: (current, previous) =>
                            Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
                        child: _Caption(key: ValueKey(step), step: step),
                      ),
                    ),
                  ),
                ),
                // Android's list of apps.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 92,
                  child: AnimatedSlide(
                    duration: _slide,
                    curve: _ease,
                    offset: Offset(0, appsOpen ? 0 : 1.05),
                    child: const _AppsSheet(),
                  ),
                ),
                // Mixtape's sheet.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 152,
                  child: AnimatedSlide(
                    duration: _slide,
                    curve: _ease,
                    offset: Offset(0, sheetOpen ? 0 : 1.05),
                    child: _MixtapeSheet(chosen: phase == 5),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 16,
                  height: 30,
                  child: AnimatedSlide(
                    duration: const Duration(milliseconds: 350),
                    offset: Offset(0, phase == 6 ? 0 : 0.35),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 350),
                      opacity: phase == 6 ? 1 : 0,
                      child: Container(
                        decoration: BoxDecoration(color: _cream, borderRadius: BorderRadius.circular(15)),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.check, size: 13, color: onAmber),
                            const SizedBox(width: 5),
                            Text(
                              tr.addedTo(tr.tutorialMusic),
                              style: const TextStyle(color: onAmber, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // The finger.
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 500),
                  curve: _ease,
                  left: finger.dx - 12,
                  top: finger.dy - 12,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: touching ? 1 : 0,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: const Color(0x59FFFFFF),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
                ),
                // The edge of the film's screen.
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFF3A2A22), width: 2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  const _Caption({super.key, required this.step});

  final int step;

  @override
  Widget build(BuildContext context) {
    final (kicker, before, word, after) = tr.tutorialCaption(step);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          kicker,
          style: const TextStyle(color: amber, fontSize: 7.5, fontWeight: FontWeight.w700, letterSpacing: 1),
        ),
        const SizedBox(height: 3),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: before),
              TextSpan(
                text: word,
                style: const TextStyle(color: amber),
              ),
              TextSpan(text: after),
            ],
          ),
          style: const TextStyle(
            color: _cream,
            fontSize: 17,
            height: 1.1,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }
}

/// The list of apps Android offers for sharing. The four columns have
/// the same width: Mixtape is the third one, under the finger.
class _AppsSheet extends StatelessWidget {
  const _AppsSheet();

  @override
  Widget build(BuildContext context) {
    Widget app(String name, {bool mixtape = false}) => Expanded(
      child: Column(
        children: [
          if (mixtape)
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [BoxShadow(color: amber, spreadRadius: 2)],
              ),
              child: const MixtapeLogo(size: 28),
            )
          else
            Container(
              width: 28,
              height: 28,
              decoration: const BoxDecoration(color: Color(0xFF4A4D55), shape: BoxShape.circle),
            ),
          const SizedBox(height: 3),
          Text(
            name,
            style: TextStyle(
              fontSize: 7,
              color: mixtape ? Colors.white : Colors.white70,
              fontWeight: mixtape ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ],
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF26282D),
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: SizedBox(
              height: 14,
              child: Text(
                tr.tutorialShare,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              app(tr.tutorialMessages),
              app(tr.tutorialCopy),
              app('Mixtape', mixtape: true),
              app(tr.tutorialMore),
            ],
          ),
        ],
      ),
    );
  }
}

/// Mixtape's share sheet, with the same words as the real one.
class _MixtapeSheet extends StatelessWidget {
  const _MixtapeSheet({required this.chosen});

  /// The finger is on "Music".
  final bool chosen;

  @override
  Widget build(BuildContext context) {
    Widget row(
      Widget leading,
      String label, {
      bool bold = false,
      Color? color,
      bool on = false,
      Widget? trailing,
    }) => AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: on ? amber.withValues(alpha: 0.16) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: on ? amber : Colors.transparent, width: 1.5),
      ),
      child: Row(
        children: [
          leading,
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: color ?? _cream, fontWeight: bold ? FontWeight.w700 : FontWeight.w400),
            ),
          ),
          ?trailing,
        ],
      ),
    );
    Widget square(List<Color> colors) => Container(
      width: 14,
      height: 14,
      margin: const EdgeInsets.only(right: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 14,
            child: Text(
              tr.addTo,
              style: const TextStyle(color: _cream, fontSize: 10, fontWeight: FontWeight.w700),
            ),
          ),
          row(
            const SizedBox.shrink(),
            tr.audioOnly,
            trailing: Container(
              width: 20,
              height: 11,
              padding: const EdgeInsets.all(1.5),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: const Color(0xFF4A3A33),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(color: Color(0xFFB9A79B), shape: BoxShape.circle),
              ),
            ),
          ),
          row(square(const [Color(0xFFFF9A3C), Color(0xFFC2362B)]), tr.tutorialMusic, bold: true, on: chosen),
          row(square(const [Color(0xFF1FA39A), Color(0xFF1C5F8A)]), tr.tutorialMotivation),
          row(
            const Padding(
              padding: EdgeInsets.only(right: 6),
              child: Icon(Icons.add, size: 14, color: amber),
            ),
            tr.newCollection,
            bold: true,
            color: amber,
          ),
        ],
      ),
    );
  }
}
