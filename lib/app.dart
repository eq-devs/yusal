import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/admin/page.dart';
import 'package:yusal/features/trust/page.dart';
import 'package:yusal/features/backup/page.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/backup/state/auto_backup.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/auth/page.dart';
import 'package:yusal/features/home/pages/critiques.dart';
import 'package:yusal/features/home/pages/publish_post.dart';
import 'package:yusal/features/shared/motion/scroll.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/state/session.dart';
import 'package:yusal/features/shared/ui/links.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/update_prompt.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/features/vision/page.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/repository/audio_device.dart';
import 'package:yusal/features/voice/repository/speech.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/haptics/haptic.dart';
import 'package:yusal/service/push/push_setup.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/service/storage/ui_prefs.dart';
import 'package:yusal/service/update/code_push.dart';
import 'package:yusal/service/update/store_update.dart';
import 'package:yusal/service/voice/voice_settings.dart';

/// App startup, each part run once however often it is asked for.
///
/// * [ready]: what the first frame needs, read from the device only (the
///   settings, the saved session with the signed-in account, Firebase). No
///   network, so a cold start is the same online and offline.
/// * [start]: everything that talks to a server (session sync, push, code
///   push), side by side once [ready] is done; no screen waits for it.
abstract final class Boot {
  static final Future<void> ready = Future.wait([
    _step('settings', loadSettings),
    _step('voice settings', VoiceSettings.instance.load),
    _step('session', ApiClient.app.loadSession),
    // How the pages were left (the district chosen on Discover).
    _step('page prefs', UiPrefs.load),
    // Analytics and crash reports on iOS / Android; no-op on the web.
    _step('firebase', FirebaseSetup.init),
  ]);

  /// Keeps the account's copy of every design up to date.
  static final _backup = AutoBackup(
      ProjectStore.app, HttpBackupRepository(ApiClient.app),
      account: () => ApiClient.app.currentAccount?.id);

  static Future<void> start() async {
    // Before the first listing, which is what finds designs not backed up.
    _backup.start();
    // An account deleted elsewhere leaves its houses on this phone in view.
    ApiClient.app.onAccountDeleted = ProjectStore.app.releaseOwner;
    await ready;
    // After the first frame is on screen, so a permission prompt (push)
    // never covers a blank window.
    await WidgetsBinding.instance.endOfFrame;
    WidgetsBinding.instance.addObserver(_AccountOnResume());
    // Not waited for: a touch before the engine is up still plays.
    unawaited(Haptic.warmUp());
    await Future.wait([
      _step('session sync', ApiClient.app.syncSession),
      _step(
          'push',
          PushSetup(ApiClient.app, appNavigator,
                  opener: openPush, arrived: pushArrived)
              .start),
      // Over-the-air patches (Shorebird); a no-op outside `shorebird release`.
      _step('code push', () async => CodePush().start()),
      // New store builds: the App Store and Google Play only.
      if (_hasStore)
        _step('store update',
            StoreUpdatePrompt(UpgraderStoreUpdates(), appNavigator).start),
    ]);
  }

  static bool get _hasStore =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// One failed step never keeps the app from starting.
  static Future<void> _step(String name, Future<Object?> Function() run) async {
    final began = _clock.elapsedMilliseconds;
    try {
      await run();
    } catch (e, st) {
      if (kDebugMode) debugPrint('boot $name: $e\n$st');
    }
    if (_trace) {
      debugPrint('boot: $name $began→${_clock.elapsedMilliseconds} ms');
    }
  }

  /// `--dart-define=BOOT_TRACE=true` logs when each startup step ends and
  /// when the first frame is drawn, in ms since `main()`, for
  /// scripts/cold_start.sh; off in every normal build.
  static const _trace = bool.fromEnvironment('BOOT_TRACE');
  static final _clock = Stopwatch()..start();

  /// Logs the first frame under [_trace]; called once from `main()`.
  static void traceFirstFrame() {
    if (!_trace) return;
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) =>
        debugPrint('boot: first frame ${_clock.elapsedMilliseconds} ms'));
  }
}

/// Reads the account again when the app comes back to the foreground, so a
/// role granted or revoked meanwhile shows without a restart.
class _AccountOnResume with WidgetsBindingObserver {
  DateTime _last = DateTime.now();

  /// Don't ask again on every quick app switch.
  static const _minInterval = Duration(minutes: 1);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Leaving the app may be the last it runs: what waits goes up now.
    if (state == AppLifecycleState.paused) unawaited(Boot._backup.flush());
    if (state != AppLifecycleState.resumed) return;
    // Pushes that came while the app was away did not reach it: the bell
    // counts again, after any absence (it is only a refetch).
    final context = appNavigator.currentContext;
    if (context != null && ApiClient.app.currentAccount != null) {
      pushArrived(context);
    }
    final now = DateTime.now();
    if (now.difference(_last) < _minInterval) return;
    _last = now;
    ApiClient.app.refreshAccount();
  }
}

/// The root: nothing until [Boot.ready] (the first frame is held, so the
/// native launch screen stays up), then the app.
class BootGate extends StatelessWidget {
  const BootGate({super.key});

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
      future: Boot.ready,
      builder: (context, snap) => snap.connectionState == ConnectionState.done
          ? const ProviderScope(child: HouseApp())
          : const SizedBox.shrink());
}

/// The app's navigator, for opening what a tapped push points to.
final appNavigator = GlobalKey<NavigatorState>();

/// The microphone for voice control, on phones and tablets.
AudioDevice? voiceAudio = voiceBuiltIn && voicePlatform ? PluginAudio() : null;

const _locales = [
  Locale('kk'),
  Locale('ru'),
  Locale('zh'),
  Locale('en'),
  Locale('ky'),
  Locale('uz'),
];

/// Light and dark themes per theme choice, built once each: a language
/// switch rebuilds the app but keeps the same ThemeData objects.
final _themes = <ThemeChoice, (ThemeData, ThemeData)>{};
(ThemeData, ThemeData) _themesFor(ThemeChoice choice) => _themes[choice] ??= (
      buildTheme(choice == ThemeChoice.night ? Tokens.night : Tokens.light),
      buildTheme(choice == ThemeChoice.day ? Tokens.light : Tokens.night),
    );

/// The root widget: theme, language and routes.
class HouseApp extends ConsumerWidget {
  const HouseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final (light, dark) = _themesFor(settings.theme);
    return MaterialApp(
        navigatorKey: appNavigator,
        navigatorObservers: [...FirebaseSetup.observers, VoiceSlot.dialogs],
        title: 'Üisal',
        debugShowCheckedModeBanner: false,
        // ANT's default list effect on every platform: pulled past an
        // end, the seams between a list's rows open like an accordion and
        // pull together again (motion/accordion.dart).
        scrollBehavior: const AppScrollBehavior(),
        // System texts (back, close, copy / paste, pickers) and what
        // screen readers announce follow the app language.
        locale: Locale(settings.lang.name),
        supportedLocales: _locales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: light,
        darkTheme: dark,
        themeMode: switch (settings.theme) {
          ThemeChoice.auto => ThemeMode.system,
          ThemeChoice.day => ThemeMode.light,
          ThemeChoice.night => ThemeMode.dark
        },
        // Day and night change at once, with no transition.
        themeAnimationDuration: Duration.zero,
        builder: (context, child) => VoiceHost(
            navigator: appNavigator,
            repos: VoiceRepositories(session: ref.read(sessionProvider)),
            voice: ref.read(voiceRepositoryProvider),
            audio: voiceAudio,
            child: child!),
        // A link (`/h/<id>` on the web, `yusal://app/...` in the app, see
        // [linkDestination]) opens its page, signed in or not; everything
        // else is the app shell.
        onGenerateRoute: _route,
        // One route for the opening address, not one per path segment. On
        // the web a shared house has nothing underneath it; in the app the
        // shell is underneath, so back leads into the app.
        onGenerateInitialRoutes: (name) => [
              if (!kIsWeb && linkDestination(name) != null)
                _page(const ToShell()),
              _page(linkDestination(name) ?? const ToShell()),
            ]);
  }

  static Route<dynamic> _page(Destination to) =>
      platformRoute((_) => pageFor(to));

  /// A link opened while the app runs. One the app has no page for, or
  /// the bare app link (`/`), opens nothing: pushing the shell again would
  /// stack a second app on the first.
  static Route<dynamic> _route(RouteSettings settings) {
    final to = linkDestination(settings.name);
    if (to == null) return _NothingRoute();
    return _page(to);
  }
}

/// A route that closes itself at once and shows nothing.
class _NothingRoute extends PageRouteBuilder<void> {
  _NothingRoute()
      : super(
            opaque: false,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            pageBuilder: (context, _, __) => const _CloseAtOnce());
}

class _CloseAtOnce extends StatefulWidget {
  const _CloseAtOnce();
  @override
  State<_CloseAtOnce> createState() => _CloseAtOnceState();
}

class _CloseAtOnceState extends State<_CloseAtOnce> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // This route itself: a page pushed in the same frame is on top.
      if (mounted) closeOwnRoute(context);
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// The page of each [Destination]; installed by `main()` (and the tests'
/// setup) with `Routes.pages = appPage`.
Widget appPage(Destination to) => switch (to) {
      ToAdmin() => const AdminPage(),
      ToAppeals() => const MyAppealsPage(),
      ToBackup(:final highlight) => BackupPage(highlight: highlight),
      ToEditor(:final entry, :final store) =>
        HouseEditor(entry: entry, store: store),
      ToLogin() => const LoginPage(),
      ToNotices() => const NoticesPage(),
      ToNotice(:final noticeId, :final notice) =>
        NoticeDetailPage(noticeId: noticeId, notice: notice),
      ToPost(
        :final postId,
        :final preview,
        :final comments,
        :final commentId
      ) =>
        PostPage(
            postId: postId,
            preview: preview,
            comments: comments,
            commentId: commentId),
      ToCritiques(:final post, :final onEdit) =>
        CritiquesPage(post: post, onEdit: onEdit),
      ToPublishPost(:final entry) => PublishPostPage(entry: entry),
      ToShell() => const PlatformShell(),
      ToVision() => const VisionPage(),
    };
