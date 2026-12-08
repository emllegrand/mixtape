/// What the two entry points (the app and the share screen) have in common:
/// the library on disk and the link to the Android code.
library;

import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart' show appFlavor;
import 'package:path_provider/path_provider.dart';

import '../core/library_service.dart';
import '../core/library_store.dart';
import '../l10n/strings.dart';
import '../platform/bridge.dart';

const bridge = PlatformBridge();

/// Google Play flavor: YouTube refused, yt-dlp never updated by the app.
bool get isPlayFlavor => appFlavor == 'play';

/// Connected accounts (Instagram, TikTok, Vimeo): `full` flavor only. A
/// constant, so that the compiler strips from the `play` flavor everything
/// that depends on it.
const hasAccounts = appFlavor != 'play';

/// Android's "Media management" (delete originals without a dialog): the
/// permission is only declared in the `full` flavor.
const hasManageMedia = appFlavor != 'play';

/// Mixtape's own screen for the phone's videos (folders, grid by date):
/// `full` flavor only. Google Play keeps access to all the phone's videos for
/// galleries and file managers, so the `play` flavor goes through Android's
/// photo picker, and its videos are always copied in (never moved or linked).
const hasVideoLibrary = appFlavor != 'play';

/// The language chosen in Settings: "fr", "en", or null to follow the
/// phone's. The app rebuilds when it changes.
final appLanguage = ValueNotifier<String?>(null);

/// Puts the texts in the chosen language, or else in the phone's
/// (see `lib/l10n/strings.dart`).
void applyLanguage() =>
    useLanguage(appLanguage.value ?? PlatformDispatcher.instance.locale.languageCode);

/// Changes the app language ([choice] null: the phone's). The Android code
/// is told, so that notifications follow.
Future<void> chooseLanguage(LibraryStore store, String? choice) async {
  store.language = choice;
  await bridge.setLanguage(choice);
  // Before notifying the screens, which rebuild right away.
  useLanguage(choice ?? PlatformDispatcher.instance.locale.languageCode);
  appLanguage.value = choice;
  applyLanguage();
}

Future<LibraryService> openLibrary() async {
  // The app's private folder (filesDir on the Android side): the Android code
  // writes the progress and the result of downloads there.
  final root = await getApplicationSupportDirectory();
  final store = LibraryStore(root);
  appLanguage.value = store.language;
  applyLanguage();
  return LibraryService(
    store: store,
    downloader: bridge,
    media: bridge,
    local: bridge,
    blockYoutube: isPlayFlavor,
  );
}
