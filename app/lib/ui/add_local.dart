/// Add from the phone: the screen for picking videos and sounds already
/// saved on the phone (mockups 2A, 2B, 2D). Folders first, with
/// "Recent" at the top; then a folder's content, videos in a grid by
/// date, sounds in rows. The selection spans the whole screen, both tabs
/// and all folders.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/env.dart';
import '../app/providers.dart';
import '../app/theme.dart';
import '../core/face_b_guard.dart';
import '../core/local_media.dart';
import '../l10n/strings.dart';
import 'wave.dart';

/// Background of chips and of cells without a thumbnail (the collection's).
const _card = Color(0xFF241A17);

/// Active chip: dark amber.
const _chipOn = Color(0xFF3A2812);

/// Selection circle of a sound not chosen yet.
const _ring = Color(0xFF6B5A50);

/// Opens the picker screen. [collectionId]: the target collection if it is
/// known (its name as title, its files greyed out). [single]: a single file,
/// returned as soon as it is tapped ("Find the file…"), of type [audio].
///
/// Returns null if the screen closes without a choice, including when it goes
/// away without being closed: go_router doesn't complete a `push`'s future
/// when the stack is replaced (`go('/')` when the hidden side closes).
Future<List<LocalFile>?> pickLocalFiles(BuildContext context,
    {String? collectionId, bool single = false, bool? audio}) {
  final query = {
    'c': ?collectionId,
    if (single) 'single': '1',
    if (audio != null) 'audio': audio ? '1' : '0',
  };
  final pending = Completer<List<LocalFile>?>();
  _pending = pending;
  context
      .push<List<LocalFile>>(
        Uri(path: '/add', queryParameters: query.isEmpty ? null : query).toString(),
      )
      .then((files) {
    if (!pending.isCompleted) pending.complete(files);
  });
  return pending.future;
}

/// The pending [pickLocalFiles] request, which the screen completes (with no
/// choice) if it goes away without having been closed.
Completer<List<LocalFile>?>? _pending;

/// The open folder (level 2). [bucket] null: "Recent", the whole phone.
typedef _Place = ({String? bucket, String name});

/// What the screen knows about a tab (videos or sounds).
class _Tab {
  /// null: not read yet.
  MediaAccess? access;

  /// Android's dialog has already been shown during this opening of the screen.
  bool asked = false;
  bool loading = false;
  List<LocalFolder> folders = const [];
  _Place? open;
}

class AddLocalScreen extends ConsumerStatefulWidget {
  const AddLocalScreen({super.key, this.collectionId, this.single = false, this.audio});

  final String? collectionId;
  final bool single;
  final bool? audio;

  @override
  ConsumerState<AddLocalScreen> createState() => _AddLocalScreenState();
}

class _AddLocalScreenState extends ConsumerState<AddLocalScreen> with WidgetsBindingObserver {
  late bool _audio = widget.audio ?? false;
  final _tabs = {false: _Tab(), true: _Tab()};

  /// Files by (sound, folder), most recent first.
  final _files = <(bool, String?), List<LocalFile>>{};

  /// Date groups of a [_files] list, computed once.
  final _sections = Expando<List<DateSection>>();
  final _selection = PickSelection();
  final _thumbs = ThumbLoader<({String path, bool audio}), Uint8List>(
    (key) => bridge.localThumb(key.path, audio: key.audio),
  );

  /// Android's access dialog is open: coming back from it is not a
  /// return from the settings.
  bool _requesting = false;

  /// Android's photo picker is open, or the chosen videos are being copied
  /// into the cache (`play` flavor).
  bool _picking = false;

  /// The [pickLocalFiles] request this screen answers.
  final Completer<List<LocalFile>?>? _answer = _pending;

  _Tab get _tab => _tabs[_audio]!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openTab(_audio));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Closed normally, the push's future has already completed (before the end of
    // the exit animation). Otherwise the screen was removed from the stack: no choice.
    final answer = _answer;
    if (answer != null && !answer.isCompleted) answer.complete(null);
    super.dispose();
  }

  /// Back from Android's settings: access may have changed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _requesting) return;
    for (final audio in const [false, true]) {
      final tab = _tabs[audio]!;
      if (tab.access == null || tab.loading || tab.access == MediaAccess.full) continue;
      bridge.access(audio: audio).then((access) {
        if (mounted && access != tab.access && !tab.loading) _load(audio, ask: false);
      });
    }
  }

  void _openTab(bool audio) {
    // `play` flavor: no access to the phone's videos, the photo picker instead.
    if (!audio && !hasVideoLibrary) return;
    final tab = _tabs[audio]!;
    if (tab.access == null && !tab.loading) _load(audio);
  }

  /// Reads the access (and asks for it once if missing), then the folders and
  /// "Recent".
  Future<void> _load(bool audio, {bool ask = true}) async {
    final tab = _tabs[audio]!;
    setState(() => tab.loading = true);
    var access = await bridge.access(audio: audio);
    if (access == MediaAccess.none && ask && !tab.asked) {
      tab.asked = true;
      access = await _request(audio);
    }
    var folders = const <LocalFolder>[];
    List<LocalFile>? recent;
    if (access != MediaAccess.none) {
      (folders, recent) =
          await (bridge.localFolders(audio: audio), bridge.localFiles(audio: audio)).wait;
    }
    if (!mounted) return;
    setState(() {
      tab
        ..access = access
        ..folders = folders
        ..loading = false;
      _files.removeWhere((key, _) => key.$1 == audio);
      if (recent != null) _files[(audio, null)] = recent;
    });
    final open = tab.open;
    if (open != null && open.bucket != null && access != MediaAccess.none) {
      _loadFiles(audio, open.bucket);
    }
  }

  /// Android's access dialog. It doesn't count as leaving the app: the
  /// hidden side stays open while it is on screen.
  Future<MediaAccess> _request(bool audio) async {
    _requesting = true;
    try {
      return await ref
          .read(libraryProvider.notifier)
          // May open the full-screen picker for partial access.
          .duringSystemWindow(SystemWindowKind.fullScreen, () => bridge.requestAccess(audio: audio));
    } finally {
      _requesting = false;
    }
  }

  Future<void> _loadFiles(bool audio, String? bucket) async {
    final files = await bridge.localFiles(audio: audio, bucket: bucket);
    if (mounted) setState(() => _files[(audio, bucket)] = files);
  }

  /// "Allow all": Android's dialog, then everything is reread.
  Future<void> _allowAll() async {
    if (_requesting) return;
    final audio = _audio;
    await _request(audio);
    if (mounted) await _load(audio, ask: false);
  }

  /// `play` flavor: Android's photo picker on videos. The chosen videos come
  /// back already copied into the cache, and leave the screen at once, with
  /// the sounds selected so far. It doesn't count as leaving the app: the
  /// hidden side stays open while the picker is on screen.
  Future<void> _pickVideos() async {
    if (_picking) return;
    setState(() => _picking = true);
    var picked = const <LocalFile>[];
    try {
      picked = await ref
          .read(libraryProvider.notifier)
          .duringSystemWindow(SystemWindowKind.fullScreen, bridge.pickVideos);
    } catch (_) {
      // Picker missing on this phone: nothing chosen.
    } finally {
      if (mounted) setState(() => _picking = false);
    }
    if (!mounted || picked.isEmpty) return;
    context.pop([..._selection.files, ...picked]);
  }

  void _switchTab(bool audio) {
    if (audio == _audio) return;
    setState(() => _audio = audio);
    _openTab(audio);
  }

  void _openFolder(_Place place) {
    setState(() => _tab.open = place);
    if (!_files.containsKey((_audio, place.bucket))) _loadFiles(_audio, place.bucket);
  }

  /// Back: from a folder to the folder list, otherwise leave the screen.
  void _back() {
    if (_tab.open != null) {
      setState(() => _tab.open = null);
    } else {
      context.pop();
    }
  }

  void _toggle(LocalFile file) {
    if (widget.single) {
      context.pop([file]);
      return;
    }
    setState(() => _selection.toggle(file));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ground = theme.scaffoldBackgroundColor;
    final bottom = MediaQuery.paddingOf(context).bottom;
    // The displayed side only: a hidden playlist, with the hidden side closed,
    // is neither named nor greyed out.
    final shown = ref.watch(libraryProvider).shown;
    final collectionId = widget.collectionId;
    final target = collectionId == null ? null : shown.collection(collectionId);
    final already = pathsAlreadyIn(shown, target?.id);
    final tab = _tab;
    final open = tab.open;
    final showButton = !widget.single && _selection.length > 0;
    // Space left under the lists for the bottom button.
    final listBottom = bottom + (showButton ? 96.0 : 16.0);

    final Widget content;
    if (!_audio && !hasVideoLibrary) {
      content = _picking
          ? const _Preparing()
          : _SystemPicker(single: widget.single, onPick: _pickVideos);
    } else if (tab.access == null || tab.loading) {
      content = const Center(child: CircularProgressIndicator(color: amber));
    } else if (tab.access == MediaAccess.none) {
      content = _NoAccess(onOpenSettings: bridge.openAppSettings);
    } else if (open == null) {
      content = _folderList(listBottom);
    } else {
      final files = _files[(_audio, open.bucket)];
      if (files == null) {
        content = const Center(child: CircularProgressIndicator(color: amber));
      } else if (files.isEmpty) {
        content = _Empty(audio: _audio);
      } else if (_audio) {
        content = ListView.builder(
          padding: EdgeInsets.only(top: 8, bottom: listBottom),
          itemCount: files.length,
          itemBuilder: (context, index) {
            final file = files[index];
            return _SoundRow(
              file: file,
              rank: _selection.rankOf(file.path),
              single: widget.single,
              greyed: already.contains(file.path),
              thumbs: _thumbs,
              onTap: () => _toggle(file),
            );
          },
        );
      } else {
        content = _videoGrid(files, already, listBottom);
      }
    }

    return Scaffold(
      body: PopScope(
        canPop: open == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _tab.open = null);
        },
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SafeArea(
                  bottom: false,
                  child: _Header(
                    title: widget.single
                        ? tr.findFileTitle
                        : target == null
                            ? tr.addFromPhone
                            : tr.addToName(target.name),
                    subtitle: open?.name,
                    onBack: _back,
                  ),
                ),
                if (!widget.single)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                    child: Row(
                      children: [
                        _Chip(
                          icon: Icons.videocam_outlined,
                          label: tr.tabVideos,
                          on: !_audio,
                          onTap: () => _switchTab(false),
                        ),
                        const SizedBox(width: 6),
                        _Chip(
                          icon: Icons.music_note_outlined,
                          label: tr.tabSounds,
                          on: _audio,
                          onTap: () => _switchTab(true),
                        ),
                      ],
                    ),
                  ),
                if (tab.access == MediaAccess.partial && !tab.loading)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 6, 0),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, size: 18, color: theme.colorScheme.onSurfaceVariant),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            tr.partialAccess,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ),
                        TextButton(onPressed: _allowAll, child: Text(tr.allowAll)),
                      ],
                    ),
                  ),
                Expanded(child: content),
              ],
            ),
            if (showButton)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [ground.withValues(alpha: 0), ground],
                      stops: const [0, 0.38],
                    ),
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(14, 28, 14, 16 + bottom),
                    child: FilledButton(
                      onPressed: () => context.pop(_selection.files),
                      style: FilledButton.styleFrom(
                        backgroundColor: amber,
                        foregroundColor: onAmber,
                        minimumSize: const Size.fromHeight(48),
                        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      child: Text(_addLabel()),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _addLabel() {
    final files = _selection.files;
    final sounds = files.where((f) => f.audio).length;
    return tr.addCount(videos: files.length - sounds, sounds: sounds);
  }

  /// Level 1: "Recent", then the phone's folders.
  Widget _folderList(double listBottom) {
    final audio = _audio;
    final recent = _files[(audio, null)] ?? const <LocalFile>[];
    final folders = _tab.folders;
    if (recent.isEmpty && folders.isEmpty) return _Empty(audio: audio);
    return ListView(
      padding: EdgeInsets.only(top: 8, bottom: listBottom),
      children: [
        _FolderRow(
          covers: [for (final file in recent.take(4)) file.path],
          name: tr.recentFolder,
          location: tr.allFolders,
          count: recent.length,
          audio: audio,
          thumbs: _thumbs,
          onTap: () => _openFolder((bucket: null, name: tr.recentFolder)),
        ),
        for (final folder in folders)
          _FolderRow(
            covers: folder.covers,
            name: folder.name,
            location: folder.path,
            count: folder.count,
            audio: audio,
            thumbs: _thumbs,
            onTap: () => _openFolder((bucket: folder.id, name: folder.name)),
          ),
      ],
    );
  }

  /// Level 2, videos: grid of three, grouped by date.
  Widget _videoGrid(List<LocalFile> files, Set<String> already, double listBottom) {
    final now = DateTime.now();
    final sections = _sections[files] ??= groupByDate(files, now);
    final label = Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.9,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        );
    return CustomScrollView(
      slivers: [
        for (final section in sections) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 7),
              child: Text(
                switch (section.bucket) {
                  DateBucket.today => tr.today,
                  DateBucket.thisWeek => tr.thisWeek,
                  DateBucket.month => tr.monthOf(
                      section.month,
                      year: section.year == now.year ? null : section.year,
                    ),
                }
                    .toUpperCase(),
                style: label,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: section.files.length,
              itemBuilder: (context, index) {
                final file = section.files[index];
                return _VideoTile(
                  file: file,
                  rank: _selection.rankOf(file.path),
                  single: widget.single,
                  greyed: already.contains(file.path),
                  thumbs: _thumbs,
                  onTap: () => _toggle(file),
                );
              },
            ),
          ),
        ],
        SliverToBoxAdapter(child: SizedBox(height: listBottom)),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.subtitle, required this.onBack});

  final String title;
  final String? subtitle;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 14, 8),
      child: Row(
        children: [
          IconButton(onPressed: onBack, tooltip: tr.back, icon: const Icon(Icons.arrow_back)),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Videos" or "Sounds" chip.
class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.on, required this.onTap});

  final IconData icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = on ? amber : Theme.of(context).colorScheme.onSurfaceVariant;
    return Material(
      color: on ? _chipOn : _card,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of the folder list: four previews, name, location, count.
class _FolderRow extends StatelessWidget {
  const _FolderRow({
    required this.covers,
    required this.name,
    required this.location,
    required this.count,
    required this.audio,
    required this.thumbs,
    required this.onTap,
  });

  final List<String> covers;
  final String name;
  final String location;
  final int count;
  final bool audio;
  final ThumbLoader<({String path, bool audio}), Uint8List> thumbs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sub = theme.colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: 50,
              height: 50,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(13),
                child: _Mosaic(covers: covers, audio: audio, thumbs: thumbs),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: sub),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text('$count', style: theme.textTheme.bodyMedium?.copyWith(color: sub)),
            Icon(Icons.chevron_right, size: 20, color: sub),
          ],
        ),
      ),
    );
  }
}

/// A folder's previews in their square (mockup 2A), separated by a
/// thin line: one fills it, two split it into halves, three into
/// one half and two quarters, four into four quarters. Each preview fills
/// its cell, cropped, whatever the shape of the image.
class _Mosaic extends StatelessWidget {
  const _Mosaic({required this.covers, required this.audio, required this.thumbs});

  final List<String> covers;
  final bool audio;
  final ThumbLoader<({String path, bool audio}), Uint8List> thumbs;

  /// The line between two previews.
  static const _gap = 1.5;

  @override
  Widget build(BuildContext context) {
    // Each cell gets tight constraints: the image covers all of it.
    Widget cell(int index) => Expanded(
          child: SizedBox.expand(
            child: _LocalThumb(path: covers[index], audio: audio, thumbs: thumbs, iconSize: 12),
          ),
        );
    Widget row(List<Widget> children) =>
        Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    Widget column(List<Widget> children) =>
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    const across = SizedBox(width: _gap);
    const down = SizedBox(height: _gap);
    return switch (covers.length) {
      0 => const ColoredBox(color: _card, child: SizedBox.expand()),
      1 => row([cell(0)]),
      2 => row([cell(0), across, cell(1)]),
      3 => row([
          cell(0),
          across,
          Expanded(child: column([cell(1), down, cell(2)])),
        ]),
      _ => column([
          Expanded(child: row([cell(0), across, cell(1)])),
          down,
          Expanded(child: row([cell(2), across, cell(3)])),
        ]),
    };
  }
}

/// A video of the grid: rounded thumbnail, duration, selection circle.
class _VideoTile extends StatelessWidget {
  const _VideoTile({
    required this.file,
    required this.rank,
    required this.single,
    required this.greyed,
    required this.thumbs,
    required this.onTap,
  });

  final LocalFile file;

  /// Rank in the selection, or null.
  final int? rank;

  /// A single file, taken as soon as it is tapped: no selection circle.
  final bool single;

  /// Already in the collection: greyed out, marked with the wave, not selectable.
  final bool greyed;
  final ThumbLoader<({String path, bool audio}), Uint8List> thumbs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final duration = file.durationS;
    return InkWell(
      onTap: greyed ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Opacity(
              opacity: greyed ? 0.32 : 1,
              child: _LocalThumb(path: file.path, audio: false, thumbs: thumbs),
            ),
          ),
          if (rank != null)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: amber, width: 3),
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          if (greyed)
            const Positioned(left: 5, top: 5, child: _AlreadyMark())
          else if (!single)
            Positioned(right: 6, top: 6, child: _Tick(rank: rank)),
          if (duration != null && duration >= 1)
            Positioned(
              right: 5,
              bottom: 5,
              child: _Pill(
                child: Text(
                  _clock(duration),
                  style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A sound: round thumbnail, title, "duration · folder", selection circle.
class _SoundRow extends StatelessWidget {
  const _SoundRow({
    required this.file,
    required this.rank,
    required this.single,
    required this.greyed,
    required this.thumbs,
    required this.onTap,
  });

  final LocalFile file;
  final int? rank;

  /// A single file, taken as soon as it is tapped: no selection circle.
  final bool single;
  final bool greyed;
  final ThumbLoader<({String path, bool audio}), Uint8List> thumbs;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duration = file.durationS;
    final title = file.title?.isNotEmpty == true ? file.title! : file.name;
    final folder = parentFolderName(file.path);
    final detail = [
      if (duration != null && duration >= 1) _clock(duration),
      if (folder.isNotEmpty) folder,
    ].join(' · ');
    return InkWell(
      onTap: greyed ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(
          children: [
            Opacity(
              opacity: greyed ? 0.32 : 1,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipOval(child: _LocalThumb(path: file.path, audio: true, thumbs: thumbs, iconSize: 20)),
                    if (rank != null)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: amber, width: 3),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Opacity(
                opacity: greyed ? 0.32 : 1,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    if (detail.isNotEmpty)
                      Text(
                        detail,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
            ),
            if (greyed) ...[
              const SizedBox(width: 8),
              const _AlreadyMark(),
            ] else if (!single) ...[
              const SizedBox(width: 8),
              _Tick(rank: rank, onImage: false),
            ],
          ],
        ),
      ),
    );
  }
}

/// Selection circle: empty, or amber with the rank.
class _Tick extends StatelessWidget {
  const _Tick({required this.rank, this.onImage = true});

  final int? rank;

  /// Placed on a thumbnail (white border), otherwise on the background (brown border).
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final on = rank != null;
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? amber : (onImage ? const Color(0x40000000) : null),
        border: Border.all(
          color: on ? amber : (onImage ? const Color(0xD9FFFFFF) : _ring),
          width: 1.5,
        ),
      ),
      child: on
          ? Text(
              '$rank',
              style: const TextStyle(color: onAmber, fontSize: 11, fontWeight: FontWeight.w700),
            )
          : null,
    );
  }
}

/// The logo's wave: this file is already in the collection.
class _AlreadyMark extends StatelessWidget {
  const _AlreadyMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF15171C),
        borderRadius: BorderRadius.circular(7),
      ),
      child: const PlayingWave(playing: false, size: 12),
    );
  }
}

/// Small dark badge placed on a thumbnail (as in the collection).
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

/// Thumbnail of a phone file, requested from Android when it comes on
/// screen. Without a thumbnail (sound without cover art), a cell with an icon.
class _LocalThumb extends StatefulWidget {
  const _LocalThumb({required this.path, required this.audio, required this.thumbs, this.iconSize = 24});

  final String path;
  final bool audio;
  final ThumbLoader<({String path, bool audio}), Uint8List> thumbs;
  final double iconSize;

  @override
  State<_LocalThumb> createState() => _LocalThumbState();
}

class _LocalThumbState extends State<_LocalThumb> {
  Uint8List? _bytes;

  /// The request is still waiting for its answer.
  ({String path, bool audio})? _waiting;

  ({String path, bool audio}) get _key => (path: widget.path, audio: widget.audio);

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(_LocalThumb old) {
    super.didUpdateWidget(old);
    if (old.path == widget.path && old.audio == widget.audio) return;
    _drop();
    _bytes = null;
    _ask();
  }

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  void _ask() {
    final key = _key;
    final (found, bytes) = widget.thumbs.peek(key);
    if (found) {
      _bytes = bytes;
      return;
    }
    _waiting = key;
    widget.thumbs.get(key).then((bytes) {
      if (!mounted || _waiting != key) return;
      setState(() {
        _waiting = null;
        _bytes = bytes;
      });
    });
  }

  void _drop() {
    final waiting = _waiting;
    _waiting = null;
    if (waiting != null) widget.thumbs.release(waiting);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null) {
      return Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true);
    }
    return ColoredBox(
      color: _card,
      child: _waiting != null
          ? null
          : Icon(
              widget.audio ? Icons.music_note_outlined : Icons.movie_outlined,
              size: widget.iconSize,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
    );
  }
}

/// Access denied: the explanation and the way to Android's settings.
class _NoAccess extends StatelessWidget {
  const _NoAccess({required this.onOpenSettings});

  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.perm_media_outlined, size: 40, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(tr.mediaAccessNeeded, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onOpenSettings,
              style: FilledButton.styleFrom(
                backgroundColor: _card,
                foregroundColor: theme.colorScheme.onSurface,
                minimumSize: const Size(0, 48),
              ),
              child: Text(tr.openSettings),
            ),
          ],
        ),
      ),
    );
  }
}

/// `play` flavor, Videos tab: Android's photo picker instead of the
/// phone's folders. In [single] mode ("Find the file…"), a linked video
/// can't exist in this flavor: the button is not offered.
class _SystemPicker extends StatelessWidget {
  const _SystemPicker({required this.single, required this.onPick});

  final bool single;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.video_library_outlined, size: 40, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(tr.pickVideosHint, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            if (!single) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.add),
                label: Text(tr.pickVideos),
                style: FilledButton.styleFrom(
                  backgroundColor: amber,
                  foregroundColor: onAmber,
                  minimumSize: const Size(0, 48),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The chosen videos are being copied into the cache.
class _Preparing extends StatelessWidget {
  const _Preparing();

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: amber),
            const SizedBox(height: 16),
            Text(tr.preparingVideos, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.audio});

  final bool audio;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            audio ? tr.noLocalSounds : tr.noLocalVideos,
            textAlign: TextAlign.center,
          ),
        ),
      );
}

/// "3:12".
String _clock(double seconds) {
  final total = seconds.round();
  final minutes = total ~/ 60;
  final rest = (total % 60).toString().padLeft(2, '0');
  if (minutes < 60) return '$minutes:$rest';
  return '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')}:$rest';
}
