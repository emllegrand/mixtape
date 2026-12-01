import 'dart:ui' show ImageFilter;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/env.dart';
import '../app/providers.dart';
import '../app/theme.dart';
import '../core/accounts.dart';
import '../core/face_b_guard.dart';
import '../core/local_media.dart';
import '../core/models.dart';
import '../platform/bridge.dart';
import 'add_flow.dart';
import 'add_local.dart';
import 'collections_screen.dart';
import 'dialogs.dart';
import 'mini_player.dart';
import 'play.dart';
import 'thumbnail.dart';
import '../l10n/strings.dart';

/// Background of the secondary buttons and chips, on the app's brown.
const _card = Color(0xFF241A17);

/// An open collection, like an album sleeve: the cover spreads its
/// colour at the top of the screen, then the name, "Play" and "Shuffle", and
/// the grid of videos.
class CollectionScreen extends ConsumerStatefulWidget {
  const CollectionScreen({super.key, required this.collectionId});

  final String collectionId;

  @override
  ConsumerState<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends ConsumerState<CollectionScreen> with WidgetsBindingObserver {
  final _scroll = ScrollController();

  /// From 0 (cover visible) to 1 (cover gone under the top bar).
  final _folded = ValueNotifier<double>(0);

  /// Android access to videos (false) and to sounds (true), which linked
  /// media need to be played. Reread on each return to the app.
  final _access = <bool, MediaAccess>{};

  /// Android's access dialog is on screen.
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(() {
      _folded.value = ((_scroll.offset - 190) / 70).clamp(0.0, 1.0);
    });
    _readAccess();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _folded.dispose();
    super.dispose();
  }

  /// Back from Android's settings: access may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_asking) _readAccess();
  }

  Future<void> _readAccess() async {
    final (videos, sounds) = await (bridge.access(audio: false), bridge.access(audio: true)).wait;
    if (!mounted) return;
    setState(() {
      _access[false] = videos;
      _access[true] = sounds;
    });
  }

  /// Android's dialog that grants access. It doesn't count as leaving
  /// the app: the hidden side stays open while it is on screen.
  Future<void> _allowAccess(bool audio) async {
    if (_asking) return;
    _asking = true;
    try {
      await ref
          .read(libraryProvider.notifier)
          // May open the full-screen picker for partial access.
          .duringSystemWindow(SystemWindowKind.fullScreen, () => bridge.requestAccess(audio: audio));
    } finally {
      _asking = false;
    }
    if (mounted) await _readAccess();
  }

  @override
  Widget build(BuildContext context) {
    final collectionId = widget.collectionId;
    final library = ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final collection = library.library.collection(collectionId);

    if (collection == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(tr.collectionGone)),
      );
    }

    final items = library.library.itemsOf(collectionId);
    final ready = [
      for (final item in items)
        if (item.isReady) item,
    ];
    final square = library.squareGrid;
    // Types (video, sound) for which some links are unplayable for lack of full access.
    final blocked = [
      for (final audio in const [false, true])
        if (_access[audio] case final access?
            when access != MediaAccess.full && items.any((i) => i.linked && i.audioOnly == audio))
          audio,
    ];
    final ground = Theme.of(context).scaffoldBackgroundColor;
    final top = MediaQuery.paddingOf(context).top;

    final VoidCallback? play = ready.isEmpty
        ? null
        : () => playCollection(context, ref, collection, items);
    final VoidCallback? shuffle = ready.isEmpty
        ? null
        : () => playCollection(context, ref, collection, items, shuffle: true);
    void add() => addFromPhone(context, ref, collectionId: collectionId);

    Future<void> menu() async {
      await showCollectionMenu(context, ref, collection);
      if (context.mounted &&
          ref.read(libraryProvider).library.collection(collectionId) == null) {
        context.pop();
      }
    }

    return Scaffold(
      bottomNavigationBar: const MiniPlayer(),
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: controller.refresh,
            edgeOffset: top + 56,
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: _Sleeve(
                    cover: library.library.coverOf(collectionId),
                    name: collection.name,
                    summary: _summary(items, ready, library.library.linkedCount(collectionId)),
                    ground: ground,
                    top: top,
                    onPlay: play,
                    onShuffle: shuffle,
                    onAdd: add,
                  ),
                ),
                for (final audio in blocked)
                  SliverToBoxAdapter(
                    child: _AccessLine(
                      text: tr.allowLinkedAccess(audio: audio),
                      onTap: () => _allowAccess(audio),
                    ),
                  ),
                if (items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text(tr.noVideoInCollection),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 6,
                        crossAxisSpacing: 6,
                        // Square, or a vertical 9:16 thumbnail plus two lines of title.
                        childAspectRatio: square ? 1 : 0.47,
                      ),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return _ReelTile(
                          item: item,
                          square: square,
                          onTap: () => item.isReady
                              ? playCollection(
                                  context,
                                  ref,
                                  collection,
                                  items,
                                  startId: item.id,
                                )
                              : showItemMenu(context, ref, item),
                          onLongPress: () => showItemMenu(context, ref, item),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
          // The top bar stays in place. Transparent over the cover, it
          // takes on the background, the name and a play button once the cover is gone.
          ValueListenableBuilder<double>(
            valueListenable: _folded,
            builder: (context, folded, _) => Container(
              color: ground.withValues(alpha: folded),
              padding: EdgeInsets.fromLTRB(8, top + 4, 8, 4),
              height: top + 56,
              child: Row(
                children: [
                  _RoundButton(
                    icon: Icons.arrow_back,
                    tooltip: tr.back,
                    onPressed: () => context.pop(),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Opacity(
                      opacity: folded,
                      child: Text(
                        collection.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  if (folded > 0 && play != null)
                    Opacity(
                      opacity: folded,
                      child: IgnorePointer(
                        ignoring: folded < 0.5,
                        child: IconButton(
                          onPressed: play,
                          tooltip: tr.play,
                          style: IconButton.styleFrom(
                            backgroundColor: amber,
                            foregroundColor: onAmber,
                          ),
                          icon: const Icon(Icons.play_arrow),
                        ),
                      ),
                    ),
                  // The cover's "+", once the cover is gone.
                  if (folded > 0)
                    Opacity(
                      opacity: folded,
                      child: IgnorePointer(
                        ignoring: folded < 0.5,
                        child: _RoundButton(
                          icon: Icons.add,
                          tooltip: tr.addFromPhone,
                          background: _card,
                          onPressed: add,
                        ),
                      ),
                    ),
                  _RoundButton(
                    icon: square ? Icons.view_column_outlined : Icons.grid_on,
                    tooltip: square
                        ? tr.tallThumbs
                        : tr.squareThumbs,
                    onPressed: () => controller.setSquareGrid(!square),
                  ),
                  _RoundButton(
                    icon: Icons.more_vert,
                    tooltip: tr.actions,
                    onPressed: menu,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "9 videos · 21 min", and "· 3 linked" if there are linked media.
String _summary(List<Item> items, List<Item> ready, int linked) {
  final seconds = ready.fold<double>(0, (sum, item) => sum + (item.durationS ?? 0));
  final sounds = items.where((i) => i.audioOnly).length;
  return [
    tr.mediaCount(videos: items.length - sounds, sounds: sounds),
    if (seconds >= 30) formatDuration(seconds),
    if (linked > 0) tr.linkedCount(linked),
  ].join(' · ');
}

/// At the top of the grid: some linked media can't be played for lack
/// of access. Tapping it shows Android's dialog.
class _AccessLine extends StatelessWidget {
  const _AccessLine({required this.text, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sub = theme.colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 14, 10),
        child: Row(
          children: [
            Icon(Icons.info_outline, size: 18, color: sub),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: sub)),
            ),
            Icon(Icons.chevron_right, size: 20, color: sub),
          ],
        ),
      ),
    );
  }
}

/// "3:12".
String _clock(double seconds) {
  final total = seconds.round();
  final minutes = total ~/ 60;
  final rest = (total % 60).toString().padLeft(2, '0');
  if (minutes < 60) return '$minutes:$rest';
  return '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}:$rest';
}

/// Round button of the top bar, readable over the cover as well as the background.
/// On a card background, it is also the cover's neutral "+".
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.background = const Color(0x7317110F),
    this.size,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color background;

  /// Forced diameter, otherwise an IconButton's.
  final double? size;

  @override
  Widget build(BuildContext context) {
    final size = this.size;
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      style: IconButton.styleFrom(
        backgroundColor: background,
        foregroundColor: Colors.white,
        fixedSize: size == null ? null : Size.square(size),
      ),
      icon: Icon(icon),
    );
  }
}

/// The top of the screen: the blurred cover as background, fading into the
/// app's brown, then the sharp cover, the name and the two buttons.
class _Sleeve extends StatelessWidget {
  const _Sleeve({
    required this.cover,
    required this.name,
    required this.summary,
    required this.ground,
    required this.top,
    required this.onPlay,
    required this.onShuffle,
    required this.onAdd,
  });

  /// Cover image (see [Library.coverOf]).
  final String? cover;
  final String name;
  final String summary;
  final Color ground;
  final double top;
  final VoidCallback? onPlay;
  final VoidCallback? onShuffle;

  /// Add from the phone (mockup 1A).
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final empty = ColoredBox(
      color: _card,
      child: Icon(
        Icons.library_music_outlined,
        size: 48,
        color: scheme.onSurfaceVariant,
      ),
    );
    return Stack(
      children: [
        if (cover != null)
          Positioned.fill(
            child: RepaintBoundary(
              child: ClipRect(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 48, sigmaY: 48),
                  child: PictureImage(path: cover!, placeholder: const SizedBox()),
                ),
              ),
            ),
          ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: cover == null
                    ? [const Color(0xFF3A1F14), ground]
                    : [
                        ground.withValues(alpha: 0.15),
                        ground.withValues(alpha: 0.6),
                        ground,
                      ],
                stops: cover == null ? null : const [0, 0.6, 1],
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(14, top + 60, 14, 16),
          child: Column(
            children: [
              Container(
                width: 148,
                height: 148,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(color: Color(0x73000000), blurRadius: 30, offset: Offset(0, 14)),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: cover == null
                      ? empty
                      : PictureImage(
                          path: cover!,
                          placeholder: empty,
                          alignment: const Alignment(0, -0.35),
                        ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                summary,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onPlay,
                      style: FilledButton.styleFrom(
                        backgroundColor: amber,
                        foregroundColor: onAmber,
                        minimumSize: const Size.fromHeight(48),
                        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      icon: const Icon(Icons.play_arrow),
                      label: Text(tr.play),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onShuffle,
                      style: FilledButton.styleFrom(
                        backgroundColor: _card,
                        foregroundColor: scheme.onSurface,
                        minimumSize: const Size.fromHeight(48),
                        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      icon: const Icon(Icons.shuffle, size: 20),
                      label: Text(tr.shuffle),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Neutral: amber is kept for "Play".
                  _RoundButton(
                    icon: Icons.add,
                    tooltip: tr.addFromPhone,
                    background: _card,
                    size: 48,
                    onPressed: onAdd,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReelTile extends StatelessWidget {
  const _ReelTile({
    required this.item,
    required this.square,
    required this.onTap,
    required this.onLongPress,
  });

  final Item item;

  /// Square thumbnail without a title.
  final bool square;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duration = item.durationS;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // In a square, a vertical video is cropped: we'd rather keep the
                  // top, where the faces are.
                  ReelThumbnail(
                    item: item,
                    alignment: square
                        ? const Alignment(0, -0.35)
                        : Alignment.center,
                  ),
                  if (item.isInProgress)
                    ColoredBox(
                      color: Colors.black54,
                      child: Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          // Filled circle as soon as the progress is known.
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: amber,
                            value: (item.progress ?? 0) > 0.02
                                ? item.progress
                                : null,
                          ),
                        ),
                      ),
                    ),
                  if (item.isFailed)
                    ColoredBox(
                      color: Colors.black54,
                      child: Center(
                        child: Icon(
                          Icons.error,
                          color: theme.colorScheme.error,
                          size: 32,
                        ),
                      ),
                    ),
                  // Linked media item: the file stayed where it was (mockup 3B).
                  if (item.linked)
                    Positioned(
                      left: 5,
                      top: 5,
                      child: Container(
                        width: 20,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0x9E000000),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Icon(Icons.link, size: 12, color: amber),
                      ),
                    ),
                  if (item.audioOnly)
                    const Positioned(
                      right: 5,
                      top: 5,
                      child: _Pill(child: Icon(Icons.music_note, size: 12, color: Colors.white)),
                    ),
                  if (item.isReady && duration != null && duration >= 1)
                    Positioned(
                      right: 5,
                      bottom: 5,
                      child: _Pill(
                        child: Text(
                          _clock(duration),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!square)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 5, 4, 6),
              child: Text(
                item.displayTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}

/// Small dark badge on a thumbnail: duration, audio only.
class _Pill extends StatelessWidget {
  const _Pill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xB317110F),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        child: child,
      ),
    );
  }
}

/// Opens Android's Share menu on the video's original link, the one
/// from Instagram, TikTok or the site it comes from. For a hidden-side
/// video, without its title: this menu is outside the app.
Future<void> shareItem(BuildContext context, Item item, {required bool private}) async {
  final shared = await bridge.shareLink(
    item.sourceUrl,
    title: private || item.title.isEmpty ? null : item.title,
  );
  if (!shared && context.mounted) showNotice(context, tr.cannotShareLink);
}

/// Actions on a video: rename, move, delete, reopen, share, retry.
Future<void> showItemMenu(
  BuildContext context,
  WidgetRef ref,
  Item item,
) async {
  final controller = ref.read(libraryProvider.notifier);
  // Could a connected account unlock this video? (`full` flavor)
  SiteAccount? account;
  if (hasAccounts && accountSiteOf(item) != null) {
    final site = (await bridge.accounts()).where((a) => a.id == accountSiteOf(item)).firstOrNull;
    if (site != null && offersSignIn(item, connected: site.connected)) account = site;
    if (!context.mounted) return;
  }
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(
              item.isFailed
                  ? '${errorLabel(item.errorCode)}\n${item.title.isNotEmpty ? item.title : item.sourceUrl}'
                  : item.displayTitle,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          if (account != null)
            ListTile(
              leading: const Icon(Icons.login, color: amber),
              title: Text(tr.signInTo(account.name)),
              subtitle: Text(tr.signInToHint),
              onTap: () => Navigator.pop(context, 'signin'),
            ),
          // A media item from the phone has nothing to download again.
          if (item.isFailed && !item.isLocal)
            ListTile(
              leading: const Icon(Icons.refresh),
              title: Text(tr.retryDownload),
              onTap: () => Navigator.pop(context, 'retry'),
            ),
          // A link whose file has disappeared (mockup 4C).
          if (item.linked && item.isFailed)
            ListTile(
              leading: const Icon(Icons.search),
              title: Text(tr.findFile),
              onTap: () => Navigator.pop(context, 'find'),
            ),
          if (item.linked && item.isReady)
            ListTile(
              leading: const Icon(Icons.move_to_inbox_outlined),
              title: Text(tr.moveIntoMixtape),
              onTap: () => Navigator.pop(context, 'movein'),
            ),
          if (item.hasThumbnail)
            ListTile(
              leading: const Icon(Icons.photo_outlined),
              title: Text(tr.useAsCover),
              onTap: () => Navigator.pop(context, 'cover'),
            ),
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: Text(item.imagePath == null ? tr.chooseImage : tr.changeImage),
            onTap: () => Navigator.pop(context, 'image'),
          ),
          if (item.imagePath != null)
            ListTile(
              leading: const Icon(Icons.hide_image_outlined),
              title: Text(tr.removeImage),
              onTap: () => Navigator.pop(context, 'noimage'),
            ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(tr.rename),
            onTap: () => Navigator.pop(context, 'rename'),
          ),
          ListTile(
            leading: const Icon(Icons.drive_file_move_outlined),
            title: Text(tr.moveToOtherCollection),
            onTap: () => Navigator.pop(context, 'move'),
          ),
          // A media item from the phone has no original link.
          if (!item.isLocal && item.sourceUrl.isNotEmpty) ...[
            ListTile(
              leading: const Icon(Icons.open_in_new),
              title: Text(tr.openOriginal),
              onTap: () => Navigator.pop(context, 'open'),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(tr.shareLink),
              onTap: () => Navigator.pop(context, 'share'),
            ),
          ],
          ListTile(
            leading: const Icon(Icons.delete_outline),
            // A link gets removed: the file stays on the phone.
            title: Text(item.linked ? tr.removeFromMixtape : tr.delete),
            onTap: () => Navigator.pop(context, 'delete'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  switch (action) {
    case 'signin':
      // Connected: the video starts again, this time with the account if the site asks for it.
      if (account != null && await bridge.accountLogin(account.id)) {
        await controller.retryItem(item.id);
      }
    case 'retry':
      await controller.retryItem(item.id);
    case 'movein':
      await moveLinkedInFlow(context, ref, item);
    case 'find':
      await _findFile(context, ref, item);
    case 'cover':
      controller.setCover(item.id);
      showNotice(context, tr.newCover);
    case 'image':
      await chooseImageFlow(context, ref, itemId: item.id);
    case 'noimage':
      controller.removeImage(itemId: item.id);
    case 'rename':
      final title = await promptText(
        context,
        title: tr.renameVideo,
        initial: item.title,
        action: tr.rename,
      );
      if (title != null) controller.renameItem(item.id, title);
    case 'move':
      final state = ref.read(libraryProvider);
      final others = [
        for (final c in state.destinations)
          if (c.id != item.collectionId) c,
      ];
      // Hidden side closed: its collections fit in one row that names none.
      final faceBLine = !state.faceB && state.hasFaceB;
      if (others.isEmpty && !faceBLine) {
        showNotice(context, tr.noOtherCollection);
        return;
      }
      var target = await pickCollection(
        context,
        title: tr.moveTo,
        collections: others,
        faceBLine: faceBLine,
      );
      if (identical(target, faceBChoice)) {
        if (!await controller.unlock() || !context.mounted) return;
        target = await pickCollection(
          context,
          title: tr.moveToFaceBPick,
          collections: ref.read(libraryProvider).library.face(private: true).collections,
        );
      }
      if (target == null || !context.mounted) return;
      final moved = await controller.moveItem(item, target.id);
      if (!context.mounted) return;
      showNotice(
        context,
        moved
            ? tr.movedTo(target.name)
            : tr.alreadyInNamed(target.name),
      );
    case 'open':
      final opened = await launchUrl(
        Uri.parse(item.sourceUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) {
        showNotice(context, tr.cannotOpenLink);
      }
    case 'share':
      await shareItem(
        context,
        item,
        private: ref.read(libraryProvider).library.isPrivateItem(item.id),
      );
    case 'delete':
      final path = item.mediaPath;
      final folder = path == null ? '' : parentFolderName(path);
      // A link (mockup 4A): the file stays where it is. If it has disappeared, there is
      // no folder left to name.
      final ok = item.linked
          ? await confirm(
              context,
              title: tr.removeFromMixtapeTitle,
              message: item.isReady && folder.isNotEmpty ? tr.fileStaysIn(folder) : tr.onlyLinkRemoved,
              action: tr.remove,
            )
          : await confirm(
              context,
              title: tr.deleteVideoTitle,
              // A phone media item in failure has no download: its
              // copy has disappeared, all that's left is to take it out of the collection.
              message: item.isReady
                  ? tr.fileWillBeDeleted
                  : item.isLocal
                      ? tr.removedFromCollection
                      : tr.downloadWillBeDropped,
            );
      if (ok) await controller.deleteItem(item.id);
  }
}

/// "Find the file…" (mockup 4C): the picker screen, a single file of
/// the media item's type, which then takes over that file and leaves failure.
Future<void> _findFile(BuildContext context, WidgetRef ref, Item item) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final private = container.read(libraryProvider).library.isPrivateItem(item.id);
  final files = await pickLocalFiles(
    context,
    collectionId: item.collectionId,
    single: true,
    audio: item.audioOnly,
  );
  if (files == null || files.isEmpty) return;
  // The hidden side closed during the picking: leave it alone.
  if (private && !container.read(libraryProvider).faceB) return;
  final controller = container.read(libraryProvider.notifier);
  if (await controller.relink(item.id, files.first)) {
    // The thumbnail was redone at the same location: the old image is forgotten.
    final thumb = container.read(libraryProvider).library.item(item.id)?.thumbPath;
    if (thumb != null) evictThumbnail(thumb);
    return;
  }
  // Still a link: the file is already in the collection.
  final current = container.read(libraryProvider).library.item(item.id);
  tellOutcome(
    context.mounted ? context : null,
    container,
    private: private,
    message: current != null && current.linked ? tr.alreadyInThisCollection : tr.couldNotAdd,
    failed: true,
  );
}
