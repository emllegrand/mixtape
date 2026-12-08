/// Add from the phone: the flow, from the picker screen to the final
/// message. Picking the files (add_local.dart), the collection if it isn't
/// known, "move or leave" (mockup 3A), progress, message, and, once, the
/// offer of Android's permanent permission.
library;

import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/env.dart';
import '../app/providers.dart';
import '../app/theme.dart';
import '../core/library_service.dart';
import '../core/local_media.dart';
import '../core/models.dart';
import '../l10n/strings.dart';
import 'add_local.dart';
import 'dialogs.dart';
import 'home_page.dart';

/// Background of the "move or leave" sheet.
const _sheet = Color(0xFF241A17);

/// Background of a card on the sheet.
const _option = Color(0xFF30231E);

/// Background of the circle that holds a card's icon.
const _optionRound = Color(0xFF17110F);

/// The whole flow: picking the files, the collection if [collectionId]
/// is null, "move or leave", adding with progress, final message.
///
/// Any wait may see the starting screen disappear (the hidden side
/// closes when the app leaves the screen): before adding, we then stop
/// without doing anything; a move already started runs to the end, and its
/// message says nothing about a hidden playlist if the hidden side has closed.
Future<void> addFromPhone(BuildContext context, WidgetRef ref, {String? collectionId}) async {
  // Read without going through the starting screen, which may vanish on the way.
  final container = ProviderScope.containerOf(context, listen: false);
  final files = await pickLocalFiles(context, collectionId: collectionId);
  if (files == null || files.isEmpty || !context.mounted) return;

  // The displayed side only, with a way to create a collection.
  Collection? target;
  if (collectionId == null) {
    target = await pickCollection(
      context,
      title: tr.addTo,
      collections: ref.read(libraryProvider).shown.collections,
      newLine: true,
    );
    if (target == null || !context.mounted) return;
    if (identical(target, newCollectionChoice)) {
      // Created on the displayed side: private on the hidden side.
      final id = await newCollection(context, ref);
      if (id == null || !context.mounted) return;
      target = ref.read(libraryProvider).shown.collection(id);
    }
  } else {
    target = ref.read(libraryProvider).shown.collection(collectionId);
  }
  if (target == null) {
    // Deleted during the picking.
    showNotice(context, tr.couldNotAdd);
    return;
  }

  // Videos from Android's photo picker (`play` flavor) are always copied:
  // the sheet only concerns the others.
  final others = [for (final f in files) if (!f.picked) f];
  final picked = files.length - others.length;
  final move = others.isEmpty ? false : await _askMove(context, others, target);
  if (move == null || !context.mounted) {
    if (picked > 0) unawaited(bridge.clearPickedVideos());
    return;
  }

  final controller = ref.read(libraryProvider.notifier);
  final AddLocalReport report;
  try {
    report = move || picked > 0
        ? await _moveWithProgress(context, controller, files, target.id, move: move)
        // A link is immediate: no progress.
        : await controller.addLocal(files, target.id, move: false);
  } finally {
    if (picked > 0) unawaited(bridge.clearPickedVideos());
  }

  tellOutcome(
    context.mounted ? context : null,
    container,
    private: target.isPrivate,
    message: addLocalMessage(report),
    failed: report.added == 0 || report.failed > 0,
  );
  if (move && report.added > 0 && context.mounted) await _offerManageMedia(context, ref);
}

/// The closing message of an action on a collection ([private]: on the hidden side).
/// It only mentions a hidden playlist while the hidden side is open:
/// if it closed on the way (the app left the screen), a success says nothing and a
/// failure only says [Strings.couldNotAdd], even if the starting screen is
/// still there (the home screen). [message] null: nothing to say. [context]: the
/// starting screen if it is still there, otherwise the message goes through `notices`.
void tellOutcome(
  BuildContext? context,
  ProviderContainer container, {
  required bool private,
  required String? message,
  required bool failed,
}) {
  final closed = private && !container.read(libraryProvider).faceB;
  final shown = closed ? (failed ? tr.couldNotAdd : null) : message;
  if (shown == null) return;
  if (context != null && context.mounted) {
    showNotice(context, shown);
  } else {
    container.read(libraryProvider.notifier).notices.add(shown);
  }
}

/// "Move into Mixtape" for a linked media item, under the progress dialog.
/// Success: nothing to say; Android kept the original: we say so; failure: the
/// link stays and we say the media item couldn't be added.
Future<void> moveLinkedInFlow(BuildContext context, WidgetRef ref, Item item) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final private = container.read(libraryProvider).library.isPrivateItem(item.id);
  final controller = ref.read(libraryProvider.notifier);
  final outcome = await _withProgress(context, 1, (_) => controller.moveLinkedIn(item.id));
  tellOutcome(
    context.mounted ? context : null,
    container,
    private: private,
    message: switch (outcome) {
      ConvertOutcome.moved => null,
      ConvertOutcome.originalKept => tr.originalKept,
      ConvertOutcome.failed => tr.couldNotAdd,
    },
    failed: outcome == ConvertOutcome.failed,
  );
}

/// Sheet 3A: true to move, false to leave in place, null
/// if it is closed without a choice.
Future<bool?> _askMove(BuildContext context, List<LocalFile> files, Collection collection) {
  final sounds = files.where((f) => f.audio).length;
  final videos = files.length - sounds;
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: _sheet,
    builder: (context) {
      final theme = Theme.of(context);
      final sub = theme.colorScheme.onSurfaceVariant;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // On the hidden side, the collection can be named here: we are in it.
              Text(
                tr.filesFor(videos: videos, sounds: sounds, name: collection.name),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.36),
              ),
              Text(
                tr.whereShouldTheyLive(videos: videos, sounds: sounds),
                style: theme.textTheme.bodyMedium?.copyWith(color: sub),
              ),
              const SizedBox(height: 4),
              _MoveOption(
                icon: Icons.drive_file_move_outlined,
                title: tr.moveIntoMixtape,
                text: tr.moveIntoMixtapeHint(videos: videos, sounds: sounds),
                onTap: () => Navigator.pop(context, true),
              ),
              _MoveOption(
                icon: Icons.link,
                title: tr.leaveInPlace(videos: videos, sounds: sounds),
                text: [
                  tr.leaveInPlaceHint(videos: videos, sounds: sounds),
                  if (collection.isPrivate) tr.staysInGallery(videos: videos, sounds: sounds),
                ].join(' '),
                onTap: () => Navigator.pop(context, false),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// A card of sheet 3A: its icon in a circle, its title, what it
/// does with the files. None is preselected.
class _MoveOption extends StatelessWidget {
  const _MoveOption({required this.icon, required this.title, required this.text, required this.onTap});

  final IconData icon;
  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: _option,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(color: _optionRound, shape: BoxShape.circle),
                  child: Icon(icon, size: 20, color: amber),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                        text,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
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

/// Moves (or, without [move], only copies the picked videos, linking the
/// rest) under the progress dialog.
Future<AddLocalReport> _moveWithProgress(
  BuildContext context,
  LibraryController controller,
  List<LocalFile> files,
  String collectionId, {
  required bool move,
}) =>
    _withProgress(
      context,
      files.length,
      copying: !move,
      (onProgress) => controller.addLocal(
        files,
        collectionId,
        move: move,
        onProgress: (count, _) => onProgress(count),
      ),
    );

/// Runs [work] under a progress dialog that can't be dismissed, over
/// [total] files. It always disappears at the end, even if [work] fails.
Future<T> _withProgress<T>(
  BuildContext context,
  int total,
  Future<T> Function(void Function(int done) onProgress) work, {
  bool copying = false,
}) async {
  final done = ValueNotifier<int>(0);
  final navigator = Navigator.of(context);
  final dialog = DialogRoute<void>(
    context: context,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: _MovingDialog(done: done, total: total, copying: copying),
    ),
  );
  unawaited(navigator.push(dialog));
  try {
    return await work((count) => done.value = count);
  } finally {
    // Navigator.pop bypasses the PopScope, which only holds back the back gesture.
    if (dialog.isCurrent) {
      navigator.pop();
    } else if (dialog.isActive) {
      navigator.removeRoute(dialog);
    }
  }
}

/// "Moving 2 of 3", and the progress bar.
class _MovingDialog extends StatelessWidget {
  const _MovingDialog({required this.done, required this.total, this.copying = false});

  /// Files already copied.
  final ValueListenable<int> done;
  final int total;

  /// Copies only, nothing moved: "Copying 2 of 3".
  final bool copying;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      content: ValueListenableBuilder<int>(
        valueListenable: done,
        builder: (context, count, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The one being copied; once all are copied, Android asks for approval.
            Text(
              (copying ? tr.copyingProgress : tr.movingProgress)(min(count + 1, total), total),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                // A single file: its copy has no steps to show.
                value: total <= 1 ? null : count / total,
                minHeight: 4,
                color: amber,
                backgroundColor: scheme.outlineVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// After a first successful move, offers Android's permanent permission
/// once, so that the next moves happen without a dialog. Never on the
/// hidden side: Android's settings screen would close it mid-action;
/// the offer waits for the next move on the main side.
Future<void> _offerManageMedia(BuildContext context, WidgetRef ref) async {
  if (!hasManageMedia || ref.read(libraryProvider).faceB) return;
  final store = ref.read(serviceProvider).store;
  if (store.manageMediaOffered || await bridge.canManageMedia()) return;
  if (!context.mounted) return;
  store.manageMediaOffered = true;
  final allow = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(tr.moveWithoutConfirmationTitle),
      content: Text(tr.moveWithoutConfirmationMessage),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr.later)),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr.allow)),
      ],
    ),
  );
  if (allow == true) await bridge.openManageMedia();
}
