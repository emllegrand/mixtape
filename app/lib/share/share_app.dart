/// Share screen: a sheet over the originating app to choose the collection,
/// and the form (video or audio only).
library;

import 'package:material_ui/material_ui.dart';

import '../app/env.dart';
import '../app/theme.dart';
import '../core/library_service.dart';
import '../core/links.dart';
import '../core/mixtape_share.dart';
import '../core/models.dart';
import '../l10n/strings.dart';

const _bridge = bridge;

Future<void> runShare() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await _runShare();
  } on Object {
    // The activity is transparent: without this, an error would leave it
    // invisible over the originating app, which would seem frozen.
    await _bridge.toast(tr.couldNotAdd);
    await _bridge.finish();
  }
}

Future<void> _runShare() async {
  final service = await openLibrary();
  final shared = await _bridge.getShare();

  // A mixtape sent by someone: a whole collection to create.
  final mixtape = isMixtapeMessage(shared.text) ? parseMixtape(shared.text) : null;
  if (mixtape != null) {
    runApp(_ImportApp(service: service, mixtape: mixtape));
    return;
  }

  final link = extractLink(shared.text);

  if (link == null) {
    await _bridge.toast(tr.noLinkInShare);
    await _bridge.finish();
    return;
  }

  // Refusals known in advance: better say so before showing the sheet.
  if (parseLink(link) == null) {
    await _bridge.toast(tr.notDownloadable);
    await _bridge.finish();
    return;
  }
  if (service.blockYoutube && isYoutube(link)) {
    await _bridge.toast(tr.youtubeUnsupported);
    await _bridge.finish();
    return;
  }

  // Direct share shortcut: the collection is known, no need for a screen.
  // Always as video; for audio only, go through the Mixtape icon. A shortcut
  // left over to a collection moved to the hidden side does not count.
  final target = service.read().shareTarget(shared.shortcutId);
  if (target != null) {
    await _send(service, link, target, audioOnly: false);
    return;
  }

  runApp(_ShareApp(service: service, link: link));
}

/// Writes the pending video to the library, schedules its download (a system
/// job, which runs even with the app closed) and then closes.
Future<void> _send(
  LibraryService service,
  String link,
  Collection collection, {
  required bool audioOnly,
}) async {
  final outcome = await service.addLink(link, collection.id, audioOnly: audioOnly);
  await _bridge.setShortcuts(service.read());
  // Read again: it may have just been created, and its side decides the message.
  await _bridge.toast(addedMessage(outcome, service.read().collection(collection.id) ?? collection));
  await _bridge.finish();
}

/// Sheet for an incoming mixtape: its name, editable, and a button.
class _ImportApp extends StatefulWidget {
  const _ImportApp({required this.service, required this.mixtape});

  final LibraryService service;
  final SharedMixtape mixtape;

  @override
  State<_ImportApp> createState() => _ImportAppState();
}

class _ImportAppState extends State<_ImportApp> {
  late final _name = TextEditingController(text: widget.mixtape.name ?? '');
  bool _sending = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    if (_sending) return;
    setState(() => _sending = true);
    final result = await widget.service.importMixtape(widget.mixtape, name: _name.text);
    await _bridge.setShortcuts(widget.service.read());
    await _bridge.toast(result?.message ?? tr.noneCouldBeAddedToast);
    await _bridge.finish();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.mixtape.entries.length;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      theme: mixtapeTheme,
      home: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(
              children: [
                // Tapping outside the sheet cancels.
                Positioned.fill(
                  child: GestureDetector(
                    onTap: _bridge.finish,
                    child: const ColoredBox(color: Colors.black54),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Material(
                    color: theme.colorScheme.surfaceContainerHigh,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                    clipBehavior: Clip.antiAlias,
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          24, 20, 24, 16 + MediaQuery.viewInsetsOf(context).bottom,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(tr.receivedMixtape, style: theme.textTheme.titleLarge),
                            const SizedBox(height: 4),
                            Text(
                              tr.videosToDownload(count),
                              style: theme.textTheme.bodyMedium
                                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: _name,
                              enabled: !_sending,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(labelText: tr.collectionName),
                              onSubmitted: (_) => _import(),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: _sending ? null : _import,
                              style: FilledButton.styleFrom(
                                backgroundColor: amber,
                                foregroundColor: onAmber,
                              ),
                              icon: const Icon(Icons.download_outlined),
                              label: Text(tr.createMixtape),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ShareApp extends StatelessWidget {
  const _ShareApp({required this.service, required this.link});

  final LibraryService service;
  final String link;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        color: Colors.transparent,
        theme: mixtapeTheme,
        home: _ShareSheet(service: service, link: link),
      );
}

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({required this.service, required this.link});

  final LibraryService service;
  final String link;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  late final Library _library = widget.service.read();
  late final List<Collection> _public = _library.face(private: false).recentCollections;
  late final List<Collection> _private = _library.face(private: true).recentCollections;

  /// The hidden side was opened in this sheet: choose among its collections.
  bool _faceB = false;

  List<Collection> get _collections => _faceB ? _private : _public;
  final _name = TextEditingController();
  bool _creating = false;
  bool _sending = false;
  bool _audioOnly = false;

  @override
  void initState() {
    super.initState();
    // With only hidden playlists, creating one is not offered right away:
    // the "Hidden side" row must stay visible.
    _creating = _public.isEmpty && _private.isEmpty;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(Collection collection) async {
    if (_sending) return;
    setState(() => _sending = true);
    await _send(widget.service, widget.link, collection, audioOnly: _audioOnly);
  }

  /// Fingerprint, otherwise the phone's PIN; then the hidden playlists.
  Future<void> _openFaceB() async {
    if (_sending || !await _bridge.unlockFaceB() || !mounted) return;
    setState(() {
      _faceB = true;
      _creating = false;
    });
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty || _sending) return;
    setState(() => _sending = true);
    final collection = widget.service.createCollection(name, private: _faceB);
    await _send(widget.service, widget.link, collection, audioOnly: _audioOnly);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Tapping outside the sheet cancels.
          Positioned.fill(
            child: GestureDetector(
              onTap: _bridge.finish,
              child: const ColoredBox(color: Colors.black54),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Material(
              color: theme.colorScheme.surfaceContainerHigh,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.6,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                        child: Text(
                          _faceB ? tr.addToFaceB : tr.addTo,
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      SwitchListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                        secondary: const Icon(Icons.music_note_outlined),
                        title: Text(tr.audioOnly),
                        value: _audioOnly,
                        onChanged: _sending ? null : (value) => setState(() => _audioOnly = value),
                      ),
                      const Divider(height: 1),
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final collection in _collections)
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                                leading: const Icon(Icons.library_music_outlined),
                                title: Text(collection.name),
                                onTap: () => _pick(collection),
                              ),
                            // A single row, without a name, for all hidden playlists.
                            if (!_faceB && _private.isNotEmpty) ...[
                              if (_public.isNotEmpty) const Divider(height: 1),
                              ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                                leading: const Icon(Icons.lock_outline, color: amber),
                                title: Text(tr.faceB),
                                subtitle: Text(tr.unlockHint),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: _openFaceB,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      if (_creating)
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            24, 12, 12, 12 + MediaQuery.viewInsetsOf(context).bottom,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _name,
                                  autofocus: true,
                                  textCapitalization: TextCapitalization.sentences,
                                  decoration: InputDecoration(
                                    hintText: tr.collectionName,
                                    border: InputBorder.none,
                                  ),
                                  onSubmitted: (_) => _create(),
                                ),
                              ),
                              IconButton.filled(
                                onPressed: _create,
                                icon: const Icon(Icons.check),
                                tooltip: tr.createAndAdd,
                              ),
                            ],
                          ),
                        )
                      else
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                          leading: const Icon(Icons.add),
                          title: Text(tr.newCollection),
                          onTap: () => setState(() => _creating = true),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
