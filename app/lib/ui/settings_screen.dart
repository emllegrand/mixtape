import 'package:flutter/services.dart' show Clipboard, PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app/env.dart';
import '../app/providers.dart';
import '../app/theme.dart';
import '../core/library_store.dart';
import '../core/mixtape_share.dart';
import '../core/models.dart';
import 'dialogs.dart';
import '../l10n/strings.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  String? _ytdlpVersion;
  String? _appVersion;
  bool _updating = false;
  bool _moving = false;

  /// Android's permanent permission ("Media management"), null until it
  /// has been read. Reread on returning to the app: it is changed in
  /// Android's settings.
  bool? _manageMedia;
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    _loadVersion();
    if (hasManageMedia) {
      _loadManageMedia();
      _lifecycle = AppLifecycleListener(onResume: _loadManageMedia);
    }
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _loadManageMedia() async {
    final allowed = await bridge.canManageMedia();
    if (mounted) setState(() => _manageMedia = allowed);
  }

  Future<void> _loadVersion() async {
    final app = await bridge.appVersion();
    if (mounted) setState(() => _appVersion = app);
    final version = await bridge.ytdlpVersion();
    if (mounted) setState(() => _ytdlpVersion = version);
  }

  Future<void> _updateYtdlp() async {
    setState(() => _updating = true);
    try {
      final version = await bridge.updateYtdlp();
      if (!mounted) return;
      setState(() => _ytdlpVersion = version ?? _ytdlpVersion);
      showNotice(context, tr.ytdlpUpToDate(version));
    } on PlatformException catch (error) {
      if (mounted) showNotice(context, tr.updateFailed(error.message ?? error.code));
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  /// Asks for the app language: the phone's, French or English.
  Future<void> _pickLanguage() async {
    final current = appLanguage.value;
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final (code, label) in [
              ('', tr.phoneLanguage),
              ('fr', 'Français'),
              ('en', 'English'),
            ])
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(label),
                trailing: (current ?? '') == code ? const Icon(Icons.check, color: amber) : null,
                onTap: () => Navigator.pop(context, code),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == (current ?? '')) return;
    await chooseLanguage(ref.read(serviceProvider).store, picked.isEmpty ? null : picked);
  }

  /// Asks after how long the video player hides its controls.
  Future<void> _pickHideControls() async {
    final current = ref.read(libraryProvider).controlsHideSeconds;
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final seconds in LibraryStore.controlsHideChoices)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(tr.hideControlsAfter(seconds)),
                trailing: current == seconds ? const Icon(Icons.check, color: amber) : null,
                onTap: () => Navigator.pop(context, seconds),
              ),
          ],
        ),
      ),
    );
    if (picked == null || picked == current) return;
    ref.read(libraryProvider.notifier).setControlsHideSeconds(picked);
  }

  /// Reads a received mixtape from the clipboard, asks for its name, creates it.
  Future<void> _importMixtape() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final mixtape = parseMixtape(clipboard?.text);
    if (mixtape == null) {
      showNotice(context, tr.nothingInClipboard);
      return;
    }
    final count = mixtape.entries.length;
    final name = await promptText(
      context,
      title: tr.importVideos(count),
      initial: mixtape.name ?? '',
      hint: tr.mixtapeName,
      action: tr.import,
    );
    if (name == null || !mounted) return;
    final result = await ref.read(libraryProvider.notifier).importMixtape(mixtape, name: name);
    if (!mounted) return;
    showNotice(context, result?.message ?? tr.noneCouldBeAdded);
    if (result != null) context.go('/');
  }

  /// Moves all the files to the hidden folders, or back out of them.
  Future<void> _setHideMedia(bool value) async {
    setState(() => _moving = true);
    // The play queue points to the old locations: stop it.
    await ref.read(playerProvider).stop();
    final failures = await ref.read(libraryProvider.notifier).setHideMedia(value);
    if (!mounted) return;
    setState(() => _moving = false);
    if (failures > 0) {
      showNotice(context, tr.filesNotMoved(failures));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(libraryProvider);
    final controller = ref.read(libraryProvider.notifier);
    final shown = state.shown;
    // As with "Space used": linked media aren't stored in Mixtape.
    final stored = shown.storedCount;

    return Scaffold(
      appBar: AppBar(title: Text(tr.settings)),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.language),
            title: Text(tr.language),
            subtitle: Text(switch (appLanguage.value) {
              'fr' => 'Français',
              'en' => 'English',
              _ => tr.phoneLanguage,
            }),
            onTap: _pickLanguage,
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: Text(tr.hideControls),
            subtitle: Text(tr.hideControlsHint(state.controlsHideSeconds)),
            onTap: _pickHideControls,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.wifi),
            title: Text(tr.wifiOnly),
            subtitle: Text(tr.wifiOnlyHint),
            value: state.wifiOnly,
            onChanged: controller.setWifiOnly,
          ),
          SwitchListTile(
            secondary: _moving
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.visibility_off_outlined),
            title: Text(tr.hideMedia),
            subtitle: Text(state.hideMedia ? tr.hideMediaOn : tr.hideMediaOff),
            isThreeLine: state.hideMedia,
            value: state.hideMedia,
            onChanged: _moving ? null : _setHideMedia,
          ),
          if (hasManageMedia)
            ListTile(
              leading: const Icon(Icons.drive_file_move_outlined),
              title: Text(tr.moveWithoutConfirmation),
              subtitle: switch (_manageMedia) {
                null => null,
                true => Text(tr.allowed),
                false => Text(tr.notAllowed),
              },
              trailing: const Icon(Icons.chevron_right),
              onTap: bridge.openManageMedia,
            ),
          ListTile(
            leading: const Icon(Icons.sd_storage_outlined),
            title: Text(tr.spaceUsed),
            subtitle: Text(
              tr.spaceUsedDetail(
                formatBytes(shown.usedBytes),
                stored,
                hidden: state.hideMedia || state.faceB,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.content_paste_go_outlined),
            title: Text(tr.importMixtape),
            subtitle: Text(tr.importMixtapeHint),
            onTap: _importMixtape,
          ),
          ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: Text(tr.reviewTutorial),
            subtitle: Text(tr.tutorialHint),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/tutorial'),
          ),
          if (hasAccounts)
            ListTile(
              leading: const Icon(Icons.manage_accounts_outlined),
              title: Text(tr.connectedAccounts),
              subtitle: Text(tr.connectedAccountsHint),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/accounts'),
            ),
          // Nothing of the hidden side appears here while it is closed.
          if (state.faceB) ...[
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(tr.faceB, style: Theme.of(context).textTheme.titleSmall),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.screenshot_outlined),
              title: Text(tr.faceBScreenshots),
              subtitle: Text(tr.faceBScreenshotsHint),
              value: state.faceBScreenshots,
              onChanged: controller.setFaceBScreenshots,
            ),
          ],
          const Divider(),
          ListTile(
            leading: const Icon(Icons.system_update_alt),
            title: Text(isPlayFlavor ? tr.downloadEngine : tr.updateYtdlp),
            subtitle: Text(
              isPlayFlavor ? tr.ytdlpBundled(_ytdlpVersion) : tr.ytdlpUpdateHint(_ytdlpVersion),
            ),
            trailing: _updating
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            onTap: _updating || isPlayFlavor ? null : _updateYtdlp,
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(tr.about),
            subtitle: Text(tr.aboutHint(_appVersion)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/about'),
          ),
        ],
      ),
    );
  }
}
