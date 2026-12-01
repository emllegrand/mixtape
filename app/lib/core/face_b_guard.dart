/// When does the hidden side close around Android's windows?
library;

import 'dart:async';

/// The kind of an Android window opened by the app.
enum SystemWindowKind {
  /// A translucent dialog (the consent to delete the originals). It never
  /// sends the app to the background: leaving during it is a real exit
  /// (Home, recent apps, screen off). And Android leaves it in Mixtape's
  /// task: it can be answered on return.
  dialog,

  /// A window that can cover the whole screen (the media access request,
  /// which sometimes opens the "Select photos and videos" picker): the app
  /// then goes to the background without anyone having left it.
  fullScreen,
}

/// The hidden side closes as soon as the app leaves the screen. Yet an
/// Android window opened by the app itself (permission request, deletion
/// consent) can send it to the background without anyone having left it:
/// the closing is then skipped, and noted.
///
/// When the last window ends, the skipped closing is replayed:
/// - skipped during a dialog: the hidden side closes right away, whether the
///   app came back or not. Coming back and answering the dialog left in the
///   task must not reopen the hidden side without a fingerprint;
/// - otherwise: it closes if the app has not come back to the foreground
///   shortly after (the window's answer arrives just before that return).
///
/// Swiping the app away from recent apps closes the hidden side in any case.
///
/// Without Flutter: [resumed] says whether the app is in the foreground,
/// [settle] waits for a possible return, [close] closes the hidden side.
class FaceBGuard {
  FaceBGuard({
    required this.close,
    required this.resumed,
    Future<void> Function()? settle,
  }) : _settle = settle ?? (() => Future<void>.delayed(const Duration(milliseconds: 500)));

  final void Function() close;
  final bool Function() resumed;
  final Future<void> Function() _settle;

  /// Android windows open right now, and among them the dialogs.
  int _windows = 0;
  int _dialogs = 0;

  /// The app left the screen during a window: closing to replay.
  /// Completed when it is replayed, forgiven or done by [detach].
  Completer<void>? _skipped;

  /// The exit happened during a dialog: no forgiveness.
  bool _duringDialog = false;

  /// Changes with every decision started or cancelled: only the last counts.
  int _turn = 0;

  /// A skipped closing is still waiting for a window to end: the hidden side
  /// may be open behind it, but it must not show (curtain).
  bool get pending => _skipped != null;

  /// Completes when no closing is waiting any more: replayed, forgiven,
  /// or done by [detach]. Right away if nothing is waiting.
  Future<void> get settled => _skipped?.future ?? Future<void>.value();

  /// The hidden side does not close during [window]: an Android window
  /// opened by the app, of kind [kind], which is not an exit from the app.
  /// Reentrant.
  Future<T> during<T>(SystemWindowKind kind, Future<T> Function() window) async {
    final dialog = kind == SystemWindowKind.dialog;
    _windows++;
    if (dialog) _dialogs++;
    try {
      return await window();
    } finally {
      _windows--;
      if (dialog) _dialogs--;
      if (_windows == 0 && pending) {
        if (_duringDialog) {
          // Before the caller takes over again (its message depends on it).
          _turn++;
          _settleSkip();
          close();
        } else {
          unawaited(_decide());
        }
      }
    }
  }

  /// The app leaves the screen. true: the hidden side closes right away.
  /// false: a window is open; the closing is noted, and [close] will do it
  /// when the last window ends (see the class).
  bool mayClose() {
    if (_windows == 0) return true;
    _skipped ??= Completer<void>();
    if (_dialogs > 0) _duringDialog = true;
    return false;
  }

  /// The app is closed (swiped away from recent apps): the hidden side
  /// closes, window open or not, and nothing is left to replay.
  void detach() {
    _turn++;
    _settleSkip();
    close();
  }

  void _settleSkip() {
    final skipped = _skipped;
    _skipped = null;
    _duringDialog = false;
    skipped?.complete();
  }

  Future<void> _decide() async {
    final turn = ++_turn;
    await _settle();
    // Another window opened in the meantime: decide when it ends.
    if (turn != _turn || _windows > 0 || !pending) return;
    final forgiven = resumed();
    _settleSkip();
    if (!forgiven) close();
  }
}
