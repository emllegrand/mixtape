import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/env.dart';
import '../app/theme.dart';
import 'dialogs.dart';
import '../l10n/strings.dart';

/// Where the source code is published. The GPL requires telling users where
/// to get it; the repo must exist under this address before any release.
const sourceCodeUrl = 'https://github.com/emllegrand/mixtape';
const _licenseUrl = 'https://www.gnu.org/licenses/gpl-3.0.html';

/// Settings → About: version, GPL-3 notice, privacy policy (Google Play asks
/// for a link inside the app), source code, component licenses.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  String? _version;

  @override
  void initState() {
    super.initState();
    bridge.appVersion().then((version) {
      if (mounted) setState(() => _version = version);
    });
  }

  Future<void> _open(String url) async {
    final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!opened && mounted) showNotice(context, tr.cannotOpenLink);
  }

  void _licenses() {
    _registerNativeLicenses();
    showLicensePage(
      context: context,
      applicationName: 'Mixtape',
      applicationVersion: _version,
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr.about)),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Mixtape', style: text.headlineSmall),
                const SizedBox(height: 4),
                Text(tr.versionLabel(_version), style: text.bodyMedium),
                const SizedBox(height: 16),
                Text(tr.gplNotice, style: text.bodyMedium),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(tr.privacyPolicy),
            subtitle: Text(tr.privacyPolicyHint),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => _open(tr.privacyPolicyUrl),
          ),
          ListTile(
            leading: const Icon(Icons.code, color: amber),
            title: Text(tr.sourceCode),
            subtitle: const Text(sourceCodeUrl),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => _open(sourceCodeUrl),
          ),
          ListTile(
            leading: const Icon(Icons.gavel_outlined),
            title: Text(tr.licenseText),
            subtitle: const Text(_licenseUrl),
            trailing: const Icon(Icons.open_in_new),
            onTap: () => _open(_licenseUrl),
          ),
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: Text(tr.componentLicenses),
            subtitle: Text(tr.componentLicensesHint),
            trailing: const Icon(Icons.chevron_right),
            onTap: _licenses,
          ),
        ],
      ),
    );
  }
}

/// The components shipped on the Android side, which Flutter's license list
/// doesn't know about (it only lists Dart packages).
const _nativeLicenses = [
  ('youtubedl-android', 'GNU General Public License v3.0.\nhttps://github.com/yausername/youtubedl-android'),
  ('yt-dlp', 'The Unlicense (public domain).\nhttps://github.com/yt-dlp/yt-dlp'),
  ('Python', 'Python Software Foundation License.\nhttps://docs.python.org/3/license.html'),
  ('FFmpeg', 'GNU Lesser General Public License / GNU General Public License.\nhttps://ffmpeg.org/legal.html'),
  ('QuickJS', 'MIT License.\nhttps://bellard.org/quickjs/'),
];

bool _nativeRegistered = false;

void _registerNativeLicenses() {
  if (_nativeRegistered) return;
  _nativeRegistered = true;
  LicenseRegistry.addLicense(() async* {
    for (final (name, text) in _nativeLicenses) {
      yield LicenseEntryWithLineBreaks([name], text);
    }
  });
}
