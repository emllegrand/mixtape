import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/env.dart';
import '../app/providers.dart';
import '../app/theme.dart';
import '../core/library_service.dart' show deleteCollectionMessage;
import '../core/mixtape_share.dart';
import '../core/models.dart';
import 'dialogs.dart';
import 'flip.dart';
import 'home_page.dart';
import 'mini_player.dart';
import 'tutorial.dart';
import '../l10n/strings.dart';

/// Hidden side background: colder than the main side's.
const faceBGround = Color(0xFF0D0E12);

/// The home screen: see home_page.dart. It has two sides, like a cassette: the
/// main side shows the public collections, the hidden side (opened with the
/// fingerprint or the phone's passcode) the hidden playlists.
class CollectionsScreen extends ConsumerWidget {
  const CollectionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final faceB = state.faceB;
    final empty = state.shown.collections.isEmpty;
    final data = HomeData(state);
    // As long as nothing has been added on the main side, the home screen is the tutorial.
    // Once dismissed, it only comes back through the settings.
    final tutorial = !faceB && !state.tutorialSeen && state.shown.items.isEmpty;

    final Widget face;
    if (tutorial) {
      face = SafeArea(
        bottom: false,
        child: Tutorial(
          onDone: controller.setTutorialSeen,
          // A long press on the logo opens the hidden side, as on the home screen.
          onLogoLongPress: () => openFaceB(context, ref),
        ),
      );
    } else if (faceB) {
      face = SafeArea(
        bottom: false,
        child: empty
            // Opened empty, or the last hidden playlist is gone: we stay on the hidden side.
            ? Column(
                children: [
                  HomeHeader(data: data),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 40),
                        child: Text(tr.faceBEmpty, textAlign: TextAlign.center),
                      ),
                    ),
                  ),
                ],
              )
            : FeaturedPage(data: data),
      );
    } else if (empty) {
      face = Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.graphic_eq, size: 56, color: amber),
              const SizedBox(height: 16),
              Text(
                tr.noCollection,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const _TutorialLink(),
            ],
          ),
        ),
      );
    } else {
      face = SafeArea(bottom: false, child: FeaturedPage(data: data));
    }

    return PopScope(
      // Back gesture on the hidden side: close it instead of leaving the app.
      canPop: !faceB,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) controller.lock();
      },
      child: Scaffold(
        appBar: empty && !faceB && !tutorial
            ? AppBar(
                // Without a public collection there is no logo on the home screen:
                // the long press that opens the hidden side is on the title.
                title: GestureDetector(
                  onLongPress: () => openFaceB(context, ref),
                  child: const Text('Mixtape'),
                ),
                actions: [
                  IconButton(
                    onPressed: () => context.push('/settings'),
                    icon: const Icon(Icons.settings_outlined),
                    tooltip: tr.settings,
                  ),
                ],
              )
            : null,
        // Empty library: only one possible action, so a real button. Afterwards
        // adding is done from the header, so as not to hide anything.
        floatingActionButton: empty && !faceB && !tutorial
            ? FloatingActionButton.extended(
                // Like the header's "+": a collection, or a media item from the phone.
                onPressed: () => showAddMenu(context, ref),
                icon: const Icon(Icons.add),
                label: Text(tr.collection),
              )
            : null,
        // When nothing plays, the bar offers to resume (or start) the featured
        // playlist. Not over the tutorial or an empty library: nothing to play.
        bottomNavigationBar: MiniPlayer(idle: tutorial || empty ? null : ResumeBar(data: data)),
        body: AnimatedContainer(
          duration: const Duration(milliseconds: 600),
          color: faceB ? faceBGround : Theme.of(context).scaffoldBackgroundColor,
          child: FaceFlip(back: faceB, child: face),
        ),
      ),
    );
  }
}

class _TutorialLink extends StatelessWidget {
  const _TutorialLink();

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: () => context.push('/tutorial'),
        child: Text(tr.reviewTutorial),
      );
}

/// Moves a collection to the hidden side, or back to the main side.
Future<void> toggleFaceB(BuildContext context, WidgetRef ref, Collection collection) async {
  final toFaceB = !collection.isPrivate;
  // Without a screen lock, no hidden side: say so before any explanation.
  if (toFaceB && !await bridge.canUnlock()) {
    if (context.mounted) showNotice(context, LibraryController.noScreenLock);
    return;
  }
  if (!context.mounted) return;
  // The very first time, say where the collection goes and how to get back to it.
  if (toFaceB && !ref.read(libraryProvider).hasFaceB) {
    final ok = await confirm(
      context,
      title: tr.moveToFaceBTitle,
      message: tr.moveToFaceBMessage,
      action: tr.moveToFaceB,
    );
    if (!ok) return;
  }
  await ref.read(libraryProvider.notifier).setPrivate(collection.id, toFaceB);
  if (!context.mounted) return;
  // It changed sides: back to the home screen, flipped to the right side.
  final now = ref.read(libraryProvider).library.collection(collection.id);
  if (now != null && now.isPrivate == toFaceB) context.go('/');
}

/// Opens Android's Share menu on the list of the collection's links:
/// the recipient's Mixtape downloads it all again.
Future<void> sendMixtape(BuildContext context, WidgetRef ref, Collection collection) async {
  final items = ref.read(libraryProvider).library.itemsOf(collection.id);
  final text = exportMixtape(collection.name, items);
  final shared =
      text.isNotEmpty && await bridge.shareText(text, title: tr.mixtapeTitle(collection.name));
  if (!context.mounted) return;
  if (!shared) {
    showNotice(context, tr.cannotSendMixtape);
    return;
  }
  // Media from the phone have no link: they aren't sent.
  final missing = leftOut(items);
  if (missing > 0) showNotice(context, tr.notSentFromPhone(missing));
}

/// "Choose an image…" for a media item ([itemId]) or a collection
/// ([collectionId]): Android's photo picker, then a short message
/// if the image couldn't be read.
Future<void> chooseImageFlow(
  BuildContext context,
  WidgetRef ref, {
  String? itemId,
  String? collectionId,
}) async {
  final done = await ref
      .read(libraryProvider.notifier)
      .chooseImage(itemId: itemId, collectionId: collectionId);
  if (done == false && context.mounted) showNotice(context, tr.imageUnreadable);
}

/// Actions on a collection: send, rename, image, change side, delete.
Future<void> showCollectionMenu(BuildContext context, WidgetRef ref, Collection collection) async {
  final controller = ref.read(libraryProvider.notifier);
  // A hidden playlist isn't sent: its name and links would leave
  // the hidden side.
  final canSend = !collection.isPrivate &&
      shareable(ref.read(libraryProvider).library.itemsOf(collection.id)).isNotEmpty;
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (canSend)
            ListTile(
              leading: const Icon(Icons.send_outlined),
              title: Text(tr.sendToSomeone),
              subtitle: Text(tr.sendToSomeoneHint),
              onTap: () => Navigator.pop(context, 'send'),
            ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(tr.rename),
            onTap: () => Navigator.pop(context, 'rename'),
          ),
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: Text(collection.imagePath == null ? tr.chooseImage : tr.changeImage),
            subtitle: Text(tr.collectionImageHint),
            onTap: () => Navigator.pop(context, 'image'),
          ),
          if (collection.imagePath != null)
            ListTile(
              leading: const Icon(Icons.hide_image_outlined),
              title: Text(tr.removeImage),
              onTap: () => Navigator.pop(context, 'noimage'),
            ),
          if (collection.isPrivate)
            ListTile(
              leading: const Icon(Icons.lock_open),
              title: Text(tr.backToFaceA),
              onTap: () => Navigator.pop(context, 'face'),
            )
          else
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: Text(tr.moveToFaceB),
              subtitle: Text(tr.moveToFaceBHint),
              onTap: () => Navigator.pop(context, 'face'),
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: Text(tr.delete),
            onTap: () => Navigator.pop(context, 'delete'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case 'send':
      await sendMixtape(context, ref, collection);
    case 'rename':
      final name = await promptText(
        context,
        title: tr.renameCollection,
        initial: collection.name,
        action: tr.rename,
      );
      if (name != null) await controller.renameCollection(collection.id, name);
    case 'image':
      await chooseImageFlow(context, ref, collectionId: collection.id);
    case 'noimage':
      controller.removeImage(collectionId: collection.id);
    case 'face':
      await toggleFaceB(context, ref, collection);
    case 'delete':
      await deleteCollectionFlow(context, ref, collection);
  }
}

/// Returns true if the collection was deleted.
Future<bool> deleteCollectionFlow(BuildContext context, WidgetRef ref, Collection collection) async {
  final controller = ref.read(libraryProvider.notifier);
  final state = ref.read(libraryProvider);
  final count = state.library.itemsOf(collection.id).length;
  final others = [for (final c in state.destinations) if (c.id != collection.id) c];

  if (count == 0) {
    final ok = await confirm(
      context,
      title: tr.deleteNamed(collection.name),
      message: tr.collectionIsEmpty,
    );
    if (ok) await controller.deleteCollection(collection.id);
    return ok;
  }

  final choice = await askDeleteCollection(
    context,
    name: collection.name,
    // "Move the videos elsewhere" deletes nothing: the counts then
    // only apply to "Delete everything".
    message: deleteCollectionMessage(
      state.library.deletionCounts(collection.id),
      withMoveChoice: others.isNotEmpty,
    ),
    canMove: others.isNotEmpty,
  );
  if (choice == null || !context.mounted) return false;
  if (choice == DeleteCollectionChoice.deleteAll) {
    await controller.deleteCollection(collection.id);
    return true;
  }
  final target = await pickCollection(context, title: tr.moveVideosTo, collections: others);
  if (target == null) return false;
  await controller.deleteCollection(collection.id, moveTo: target.id);
  return true;
}
