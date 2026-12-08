/// The home screen: the collection you were in, large, the others in a row,
/// then the latest videos added.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/env.dart';
import '../app/providers.dart';
import '../app/theme.dart';
import '../core/download_batch.dart';
import '../core/models.dart';
import 'add_flow.dart';
import 'collection_screen.dart';
import 'collections_screen.dart';
import 'dialogs.dart';
import 'mini_player.dart';
import 'play.dart';
import 'thumbnail.dart';
import 'wave.dart';
import '../l10n/strings.dart';

/// What the home screen needs, computed once per display.
class HomeData {
  HomeData(this.state) {
    for (final collection in library.collections) {
      itemsOf[collection.id] = library.itemsOf(collection.id);
    }
  }

  final LibraryState state;
  final itemsOf = <String, List<Item>>{};

  /// The library of the displayed side.
  late final Library library = state.shown;
  List<Collection> get collections => library.collections;

  /// The collection to feature: the last one listened to, otherwise the last one added to.
  Collection? get featured {
    final last = state.lastCollectionId;
    return (last == null ? null : library.collection(last)) ??
        (collections.isEmpty ? null : library.recentCollections.first);
  }

  List<Item> ready(String collectionId) => [
        for (final item in itemsOf[collectionId] ?? const <Item>[])
          if (item.isReady) item,
      ];

  /// The image that represents the collection (see [Library.coverOf]).
  String? cover(String collectionId) => library.coverOf(collectionId);

  /// Rank, among the ready videos, of the one where you stopped. Zero if
  /// the collection was never listened to or if that video is gone.
  int resumeIndex(String collectionId) {
    final last = state.lastItemIds[collectionId];
    final index = last == null ? -1 : ready(collectionId).indexWhere((i) => i.id == last);
    return index < 0 ? 0 : index;
  }

  /// The video to resume from, or null to start at the beginning.
  String? resumeId(String collectionId) {
    final index = resumeIndex(collectionId);
    return index == 0 ? null : ready(collectionId)[index].id;
  }

  /// Part already listened to, from 0 to 1, or null if at the beginning.
  double? resumeProgress(String collectionId) {
    final index = resumeIndex(collectionId);
    final count = ready(collectionId).length;
    return index == 0 || count == 0 ? null : index / count;
  }

  double seconds(String collectionId) =>
      ready(collectionId).fold(0, (sum, item) => sum + (item.durationS ?? 0));

  String _count(List<Item> items) {
    final sounds = items.where((i) => i.audioOnly).length;
    return tr.mediaCount(videos: items.length - sounds, sounds: sounds);
  }

  String summary(String collectionId) {
    final videos = _count(itemsOf[collectionId] ?? const []);
    final duration = seconds(collectionId);
    return duration < 30 ? videos : '$videos · ${formatDuration(duration)}';
  }

  /// "video 3 of 6 · 11 min left" if you stopped partway, otherwise
  /// the usual summary.
  String resumeSummary(String collectionId) {
    final index = resumeIndex(collectionId);
    if (index == 0) return summary(collectionId);
    final items = ready(collectionId);
    final rest = items.skip(index).fold<double>(0, (sum, item) => sum + (item.durationS ?? 0));
    final place = tr.videoPlace(index + 1, items.length);
    return rest < 30 ? place : '$place · ${tr.remaining(formatDuration(rest))}';
  }

  int failed(String collectionId) =>
      (itemsOf[collectionId] ?? const <Item>[]).where((i) => i.isFailed).length;

  /// All ready videos, most recent first.
  List<Item> get recent => [
        for (final item in library.items.reversed)
          if (item.isReady) item,
      ];

  /// "30 videos · 1 h 12 of listening".
  String get total {
    final items = recent;
    final duration = items.fold<double>(0, (sum, item) => sum + (item.durationS ?? 0));
    final videos = _count(items);
    return duration < 30 ? videos : '$videos · ${tr.listening(formatDuration(duration))}';
  }
}

/// Creates a collection on the displayed side. Returns its id, or
/// null if the user gives up.
Future<String?> newCollection(BuildContext context, WidgetRef ref) async {
  final name = await promptText(context, title: tr.newCollection, hint: tr.name, action: tr.create);
  if (name == null || !context.mounted) return null;
  return ref.read(libraryProvider.notifier).createCollection(name);
}

/// The home screen's "+" (mockup 1C): create a collection, or add a
/// media item already on the phone. With no collection on the displayed side,
/// adding first creates one, then goes there.
Future<void> showAddMenu(BuildContext context, WidgetRef ref) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: const Icon(Icons.add_box_outlined),
            title: Text(tr.newCollection),
            onTap: () => Navigator.pop(context, 'new'),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24),
            leading: const Icon(Icons.folder_outlined),
            title: Text(tr.addFromPhone),
            subtitle: Text(tr.addFromPhoneHint),
            onTap: () => Navigator.pop(context, 'phone'),
          ),
        ],
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice == 'new') {
    await newCollection(context, ref);
    return;
  }
  if (ref.read(libraryProvider).shown.collections.isNotEmpty) {
    await addFromPhone(context, ref);
    return;
  }
  final id = await newCollection(context, ref);
  if (id != null && context.mounted) await addFromPhone(context, ref, collectionId: id);
}

/// Plays the collection, resuming where you stopped.
Future<void> _resume(BuildContext context, WidgetRef ref, HomeData data, Collection collection) =>
    playCollection(
      context,
      ref,
      collection,
      data.itemsOf[collection.id] ?? const [],
      startId: data.resumeId(collection.id),
    );

// ---- building blocks ----------------------------------------------------------

/// Opens the hidden side from the home screen (long press on the logo). Does nothing,
/// and shows nothing, if there is no hidden playlist.
Future<void> openFaceB(BuildContext context, WidgetRef ref) async {
  final state = ref.read(libraryProvider);
  // Even empty: a hidden playlist can be created from there, and the unlock
  // sheet then says nothing about whether hidden playlists exist.
  if (state.faceB) return;
  if (!await bridge.canUnlock()) {
    if (context.mounted) showNotice(context, LibraryController.noScreenLock);
    return;
  }
  await ref.read(libraryProvider.notifier).unlock();
}

/// Home screen header. Main side: the logo (a long press opens the hidden side),
/// "Your mixtapes". Hidden side: the mirrored logo, "Hidden side", and the padlock
/// that closes it.
class HomeHeader extends ConsumerWidget {
  const HomeHeader({super.key, required this.data});

  final HomeData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final faceB = data.state.faceB;
    final title = theme.textTheme.headlineSmall
        ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.6);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 14),
      child: Row(
        children: [
          if (faceB)
            Transform.flip(flipX: true, child: const MixtapeLogo(size: 40))
          else
            GestureDetector(
              onLongPress: () => openFaceB(context, ref),
              child: const MixtapeLogo(size: 40),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (faceB)
                  Row(
                    children: [
                      Flexible(child: Text(tr.faceB, style: title, maxLines: 1)),
                      const SizedBox(width: 8),
                      const _PrivatePill(),
                    ],
                  )
                else
                  Text(tr.yourMixtapes, style: title),
                Text(
                  data.total,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => showAddMenu(context, ref),
            icon: const Icon(Icons.add),
            tooltip: tr.add,
          ),
          IconButton(
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
            tooltip: tr.settings,
          ),
          if (faceB)
            IconButton(
              onPressed: ref.read(libraryProvider.notifier).lock,
              icon: const Icon(Icons.lock_outline, color: amber),
              tooltip: tr.closeFaceB,
            ),
        ],
      ),
    );
  }
}

class _PrivatePill extends StatelessWidget {
  const _PrivatePill();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: amber),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          tr.privateBadge,
          style: const TextStyle(
            color: amber,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
      );
}

/// The app logo: a sound wave whose envelope points to the right,
/// like a play button. Same proportions as the icon.
class MixtapeLogo extends StatelessWidget {
  const MixtapeLogo({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) {
    const heights = [220, 176, 132, 88, 44];
    final unit = size / 512;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF15171C),
        borderRadius: BorderRadius.circular(size * 0.26),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final height in heights)
            Container(
              width: 32 * unit,
              height: height * unit,
              margin: EdgeInsets.symmetric(horizontal: 13 * unit),
              decoration: BoxDecoration(
                color: amber,
                borderRadius: BorderRadius.circular(16 * unit),
              ),
            ),
        ],
      ),
    );
  }
}

/// Discreet row while videos are downloading: the rank of the one being
/// downloaded in the series, and its progress.
class _DownloadBanner extends StatelessWidget {
  const _DownloadBanner({required this.status});

  final DownloadStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // With no known progress (waiting for the network, reading the page), the bar scrolls.
    final progress = (status.progress ?? 0) > 0.01 ? status.progress : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(
            children: [
              const Icon(Icons.download, color: amber, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr.downloadingRank(status.rank, status.total),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (progress != null)
                          Text(
                            tr.percent((progress * 100).round()),
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: progress == null
                          ? LinearProgressIndicator(
                              minHeight: 3,
                              color: amber,
                              backgroundColor: scheme.outlineVariant,
                            )
                          // The bar slides from one reading to the next; it
                          // starts again from zero with each new video.
                          : TweenAnimationBuilder<double>(
                              key: ValueKey(status.rank),
                              tween: Tween(begin: 0, end: progress),
                              duration: const Duration(milliseconds: 500),
                              builder: (context, value, _) => LinearProgressIndicator(
                                value: value,
                                minHeight: 3,
                                color: amber,
                                backgroundColor: scheme.outlineVariant,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A thumbnail with rounded corners, or a plain background if there is none.
class _Cover extends StatelessWidget {
  /// A collection's cover: the image [path].
  const _Cover({this.path, this.radius = 16}) : item = null;

  /// A media item's thumbnail.
  const _Cover.item(Item this.item, {this.radius = 16}) : path = null;

  final String? path;
  final Item? item;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final empty = ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Icon(
        Icons.library_music_outlined,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
    const top = Alignment(0, -0.35);
    final item = this.item;
    final path = this.path;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: item != null
          ? ReelThumbnail(item: item, alignment: top)
          : path == null
              ? empty
              : PictureImage(path: path, placeholder: empty, alignment: top),
    );
  }
}

/// Badge on a thumbnail: failure, or audio only.
class _Badge extends StatelessWidget {
  _Badge.failed(int count)
      : text = tr.failures(count),
        icon = null,
        color = const Color(0xFFE5484D);

  const _Badge.audio()
      : text = null,
        icon = Icons.music_note,
        color = Colors.black54;

  final String? text;
  final IconData? icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(9)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: text == null ? 3 : 7, vertical: 3),
        child: text == null
            ? Icon(icon, size: 13, color: Colors.white)
            : Text(
                text!,
                style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }
}

/// The mini player's place when nothing plays, on the home screen: the
/// featured playlist (the one of the big card), to resume where you stopped
/// ("Resume · title", "Music · video 2 of 8") or to start ("Play · Music").
/// Nothing if it has no ready media. It only reads the displayed side: on the
/// main side, it never offers a hidden playlist.
class ResumeBar extends ConsumerWidget {
  const ResumeBar({super.key, required this.data});

  final HomeData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collection = data.featured;
    final ready = collection == null ? const <Item>[] : data.ready(collection.id);
    if (collection == null || ready.isEmpty) return const SizedBox.shrink();
    final index = data.resumeIndex(collection.id);
    final title = index > 0 ? tr.resumeNamed(ready[index].displayTitle) : tr.playNamed(collection.name);
    final subtitle = index > 0
        ? '${collection.name} · ${tr.videoPlace(index + 1, ready.length)}'
        : data.summary(collection.id);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: InkWell(
          onTap: () => context.push('/c/${collection.id}'),
          child: Container(
            height: MiniPlayer.height,
            padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
            child: Row(
              children: [
                const PlayingWave(playing: false),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _PlayButton(size: 40, onPressed: () => _resume(context, ref, data, collection)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.onPressed, required this.size});

  final VoidCallback? onPressed;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Material(
        color: onPressed == null ? Colors.white24 : amber,
        shape: const CircleBorder(),
        elevation: 3,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Icon(Icons.play_arrow, color: onAmber, size: size * 0.55),
        ),
      ),
    );
  }
}

/// Large card of the current collection: the thumbnail as background, the name,
/// where you were, and a button to resume.
class _PosterCard extends ConsumerWidget {
  const _PosterCard({required this.data, required this.collection});

  final HomeData data;
  final Collection collection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canPlay = data.ready(collection.id).isNotEmpty;
    final progress = data.resumeProgress(collection.id);
    final failed = data.failed(collection.id);
    return SizedBox(
      height: 240,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          fit: StackFit.expand,
          children: [
            _Cover(path: data.cover(collection.id), radius: 0),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black87],
                  stops: [0.35, 1],
                ),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => context.push('/c/${collection.id}'),
                onLongPress: () => showCollectionMenu(context, ref, collection),
              ),
            ),
            if (failed > 0) Positioned(left: 12, top: 12, child: _Badge.failed(failed)),
            Positioned(
              left: 14,
              right: 12,
              bottom: 12,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: IgnorePointer(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                // "Play" for a playlist not started yet.
                                data.resumeIndex(collection.id) > 0 ? tr.resumeBadge : tr.playBadge,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              Text(
                                collection.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              Text(
                                data.resumeSummary(collection.id),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white70, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      ),
                      _PlayButton(
                        size: 48,
                        onPressed: canPlay ? () => _resume(context, ref, data, collection) : null,
                      ),
                    ],
                  ),
                  if (progress != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 10, right: 2),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 4,
                          color: amber,
                          backgroundColor: Colors.white30,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thumbnail of another collection, with its play button.
class _CollectionCard extends ConsumerWidget {
  const _CollectionCard({required this.data, required this.collection});

  final HomeData data;
  final Collection collection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final canPlay = data.ready(collection.id).isNotEmpty;
    final failed = data.failed(collection.id);
    return SizedBox(
      width: 118,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/c/${collection.id}'),
        onLongPress: () => showCollectionMenu(context, ref, collection),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 118,
              width: 118,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Cover(path: data.cover(collection.id)),
                  if (failed > 0) Positioned(left: 6, top: 6, child: _Badge.failed(failed)),
                  if (canPlay)
                    Positioned(
                      right: 6,
                      bottom: 6,
                      child: _PlayButton(
                        size: 36,
                        onPressed: () => _resume(context, ref, data, collection),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              collection.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            Text(
              data.summary(collection.id),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class FeaturedPage extends ConsumerWidget {
  const FeaturedPage({super.key, required this.data});

  final HomeData data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final featured = data.featured;
    final others = [
      for (final c in data.library.recentCollections)
        if (c.id != featured?.id) c,
    ];
    final recent = data.recent.take(12).toList();
    final download = data.state.download;
    final titleStyle = theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600);
    // A section title: an amber mark before it, how many items it holds after.
    Widget section(String title, int count) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 16, 8),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 16,
                decoration: BoxDecoration(color: amber, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 9),
              Expanded(child: Text(title, style: titleStyle)),
              Text(
                '$count',
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        );
    // Each section on its own rounded panel, slightly lighter than the
    // background: three blocks that read as three different things.
    Widget block(List<Widget> children) => Container(
          margin: const EdgeInsets.fromLTRB(8, 10, 8, 0),
          padding: const EdgeInsets.only(bottom: 12),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
        );
    const side = 12.0;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        HomeHeader(data: data),
        if (download != null) _DownloadBanner(status: download),
        if (featured != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _PosterCard(data: data, collection: featured),
          ),
        if (others.isNotEmpty)
          block([
            section(tr.otherCollections, others.length),
            SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: side),
                itemCount: others.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, index) =>
                    _CollectionCard(data: data, collection: others[index]),
              ),
            ),
          ]),
        if (recent.isNotEmpty)
          block([
            section(tr.recentlyAdded, data.recent.length),
            SizedBox(
              height: 128,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: side),
                itemCount: recent.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, index) => _RecentTile(data: data, item: recent[index]),
              ),
            ),
          ]),
      ],
    );
  }
}

/// A recently added video: a large tile, with its title and its duration.
class _RecentTile extends ConsumerWidget {
  const _RecentTile({required this.data, required this.item});

  final HomeData data;
  final Item item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final collection = data.library.collection(item.collectionId);
    final duration = item.durationS;
    return SizedBox(
      width: 100,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: collection == null
            ? null
            : () => playCollection(
                  context,
                  ref,
                  collection,
                  data.itemsOf[collection.id] ?? const [],
                  startId: item.id,
                ),
        // The same menu as in the playlist: rename, move, share, delete…
        onLongPress: () => showItemMenu(context, ref, item),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 100,
              height: 100,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Cover.item(item, radius: 14),
                  if (item.audioOnly) const Positioned(right: 5, top: 5, child: _Badge.audio()),
                  if (duration != null && duration >= 1)
                    Positioned(
                      right: 5,
                      bottom: 5,
                      child: DecoratedBox(
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          child: Text(
                            _clock(duration),
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// "3:12".
String _clock(double seconds) {
  final total = seconds.round();
  final rest = (total % 60).toString().padLeft(2, '0');
  return '${total ~/ 60}:$rest';
}

