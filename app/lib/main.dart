import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'app/env.dart';
import 'app/providers.dart';
import 'app/theme.dart';
import 'core/car.dart';
import 'player/audio_handler.dart';
import 'share/share_app.dart';
import 'ui/about_screen.dart';
import 'ui/accounts_screen.dart';
import 'ui/add_local.dart';
import 'ui/collection_screen.dart';
import 'ui/collections_screen.dart';
import 'ui/launch.dart';
import 'ui/mini_player.dart';
import 'ui/player_screen.dart';
import 'ui/settings_screen.dart';
import 'ui/tutorial.dart';
import 'l10n/strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  // A library staged for this install (moving from another app ID) comes first.
  final restored = await bridge.restore();
  final service = await openLibrary();
  // Android's own texts (notifications) follow the restored language choice.
  if (restored) await bridge.setLanguage(service.store.language);
  final player = await AudioService.init(
    builder: MixtapeAudioHandler.new,
    config: AudioServiceConfig(
      androidNotificationChannelId: 'com.intee.mixtape.playback',
      androidNotificationChannelName: tr.playbackChannel,
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      // Android Auto: lists, not grids (no thumbnails there).
      androidBrowsableRootExtras: const {
        AndroidContentStyle.supportedKey: true,
        AndroidContentStyle.browsableHintKey: AndroidContentStyle.listItemHintValue,
        AndroidContentStyle.playableHintKey: AndroidContentStyle.listItemHintValue,
      },
    ),
  );
  // What the car can browse: the main side, read again from disk on every
  // request (the app is not necessarily on screen).
  player.carCatalog = () => CarCatalog(
        service.read(),
        lastCollectionId: service.store.lastCollectionOf(private: false),
        lastItemIds: service.store.lastItems,
      );
  runApp(ProviderScope(
    overrides: [
      serviceProvider.overrideWithValue(service),
      playerProvider.overrideWithValue(player),
    ],
    child: const MixtapeApp(),
  ));
}

/// Entry point of the share screen (see ShareActivity.kt).
@pragma('vm:entry-point')
Future<void> shareMain() => runShare();

class MixtapeApp extends ConsumerStatefulWidget {
  const MixtapeApp({super.key});

  @override
  ConsumerState<MixtapeApp> createState() => _MixtapeAppState();
}

class _MixtapeAppState extends ConsumerState<MixtapeApp> with WidgetsBindingObserver {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  late final GoRouter _router;
  final _subscriptions = <StreamSubscription<Object?>>[];

  /// The app left the screen with the hidden side open. It redraws nothing in
  /// the background: on return, its first frame would still show the hidden
  /// side while it flips over. This curtain covers it in the meantime.
  bool _curtain = false;

  /// The launch animation is still playing. Once per opening of the app: on
  /// a mere return from another app, it does not replay.
  bool _launching = true;

  /// The app was closed (swiped away from recent apps, or left with the Back
  /// button). The Dart engine survives, kept alive by the player: main() will
  /// not run again, so the animation is replayed on reopening.
  bool _closed = false;

  /// Changes with each opening, to start from a fresh animation.
  int _launches = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    appLanguage.addListener(_languageChanged);
    _router = GoRouter(
      initialLocation: '/',
      // A hidden playlist does not open while the hidden side is closed.
      redirect: (_, state) {
        final id = state.pathParameters['id'];
        if (id == null) return null;
        final library = ref.read(libraryProvider);
        final private = library.library.collection(id)?.isPrivate ?? false;
        return private && !library.faceB ? '/' : null;
      },
      routes: [
        GoRoute(path: '/', builder: (_, _) => const CollectionsScreen()),
        GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
        if (hasAccounts) GoRoute(path: '/accounts', builder: (_, _) => const AccountsScreen()),
        GoRoute(path: '/tutorial', builder: (_, _) => const TutorialScreen()),
        GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
        // The picker screen for the phone's media (see pickLocalFiles).
        GoRoute(
          path: '/add',
          builder: (_, state) {
            final query = state.uri.queryParameters;
            return AddLocalScreen(
              collectionId: query['c'],
              single: query['single'] == '1',
              audio: switch (query['audio']) {
                '1' => true,
                '0' => false,
                _ => null,
              },
            );
          },
        ),
        GoRoute(
          path: '/player',
          pageBuilder: (_, state) => CustomTransitionPage<void>(
            key: state.pageKey,
            child: const PlayerScreen(),
            transitionDuration: const Duration(milliseconds: 420),
            reverseTransitionDuration: const Duration(milliseconds: 320),
            transitionsBuilder: (_, animation, _, child) => PlayerRise(
              animation: animation,
              fromBar: state.extra == MiniPlayer.origin,
              child: child,
            ),
          ),
        ),
        GoRoute(
          path: '/c/:id',
          builder: (_, state) => CollectionScreen(collectionId: state.pathParameters['id']!),
        ),
      ],
    );
    _subscriptions.add(
      ref.read(libraryProvider.notifier).notices.stream.listen(
            (message) => _messengerKey.currentState?.showSnackBar(SnackBar(content: Text(message))),
          ),
    );
    // The hidden side closes: leave whatever came from it (sheets, collection,
    // player) and go back to the main side's home screen.
    ref.listenManual(libraryProvider.select((state) => state.faceB), (previous, next) {
      if (previous != true || next) return;
      // Closed with the app off screen, after the fact (end of an Android
      // window during which the app was left): the curtain, as on exit.
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed && !_curtain) {
        setState(() => _curtain = true);
      }
      _router.routerDelegate.navigatorKey.currentState
          ?.popUntil((route) => route.settings is Page);
      _router.go('/');
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      bridge.requestNotifications();
      _openFromNotification();
    });
  }

  /// Tap on a failure notification: open the collection concerned.
  Future<void> _openFromNotification() async {
    final id = await bridge.takeLaunchCollection();
    final collection = id == null ? null : ref.read(libraryProvider).library.collection(id);
    if (collection == null) return;
    // Failure in a hidden playlist: the hidden side first.
    if (collection.isPrivate && !await ref.read(libraryProvider.notifier).unlock()) return;
    _router.push('/c/${collection.id}');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _router.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The app leaves the screen: the hidden side closes. Playback continues.
    // (Not on "inactive", which the unlock sheet triggers.)
    // Leaving during an Android window opened by the app only closes it when
    // the window ends (see lock).
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      final controller = ref.read(libraryProvider.notifier);
      final wasOpen = ref.read(libraryProvider).faceB;
      controller.lock(keepSecure: true);
      // The curtain also when the closing is waiting: an Android dialog stays
      // in the task, and on return the app shows through it.
      if (wasOpen && (!ref.read(libraryProvider).faceB || controller.closePending)) {
        setState(() => _curtain = true);
      }
    }
    if (state == AppLifecycleState.detached) {
      _closed = true;
      // Swiped away from recent apps: closed, Android window or not. The Dart
      // engine survives: without this, reopening would land on the hidden side.
      final wasOpen = ref.read(libraryProvider).faceB;
      ref.read(libraryProvider.notifier).lockOnExit();
      if (wasOpen && !ref.read(libraryProvider).faceB) setState(() => _curtain = true);
    }
    // Back in the app: a video may have been shared or downloaded in the meantime.
    if (state != AppLifecycleState.resumed) return;
    if (_closed) {
      _closed = false;
      setState(() {
        _launching = true;
        _launches++;
      });
    }
    if (_curtain) unawaited(_liftCurtain());
    ref.read(libraryProvider.notifier).refresh();
    // The Dart engine may already be running without a screen (playback in
    // progress) when a notification is tapped: main() does not run again, so
    // this is where to check whether a notification opened the app.
    _openFromNotification();
  }

  /// Lifts the curtain, on return to the app. First, the closing that was
  /// waiting for an Android window to end is decided (the window ends just
  /// before this return). Then, if the hidden side has closed, waits for the
  /// flip and for its screens to leave. If it stayed open (media picker),
  /// there is nothing to flip.
  Future<void> _liftCurtain() async {
    await ref.read(libraryProvider.notifier).closeSettled;
    if (!mounted) return;
    if (!ref.read(libraryProvider).faceB) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (!mounted) return;
    }
    // Left again in the meantime: the next return will lift the curtain.
    if (!_curtain || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    setState(() => _curtain = false);
    ref.read(libraryProvider.notifier).releaseSecure();
  }

  /// The language has just been changed in Settings.
  void _languageChanged() {
    if (mounted) setState(() {});
  }

  /// The phone's language changed while the app was running: follow it,
  /// unless a language was chosen in Settings.
  @override
  void didChangeLocales(List<Locale>? locales) {
    applyLanguage();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        // Changing the language rebuilds every screen, where it stands.
        key: ValueKey(tr.english),
        title: 'Mixtape',
        debugShowCheckedModeBanner: false,
        theme: mixtapeTheme,
        scaffoldMessengerKey: _messengerKey,
        routerConfig: _router,
        builder: (context, child) => Stack(
          fit: StackFit.expand,
          children: [
            ?child,
            if (_curtain) ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
            if (_launching)
              LaunchAnimation(
                key: ValueKey(_launches),
                toHeader: ref.read(libraryProvider).shown.collections.isNotEmpty,
                onDone: () {
                  if (_launching) setState(() => _launching = false);
                },
              ),
          ],
        ),
      );
}

