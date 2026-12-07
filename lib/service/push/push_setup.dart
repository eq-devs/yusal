import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/firebase_setup.dart';

/// What the app needs from a push service; Firebase in the app, a fake in
/// tests.
abstract class PushMessaging {
  /// False when the service can't start here (no Firebase config yet).
  Future<bool> init();
  Future<bool> requestPermission();
  Future<String?> token();
  Stream<String> get tokenRefreshes;

  /// Data of pushes the person taps while the app runs in the background.
  Stream<Map<String, dynamic>> get opened;

  /// Data of the push that launched the app, if any.
  Future<Map<String, dynamic>?> launchedFrom();

  /// Pushes that arrive while the app is open.
  Stream<PushNote> get received;
}

/// A push as it arrived: its text and data.
typedef PushNote = ({String? title, String? body, Map<String, dynamic> data});

class FirebasePushMessaging implements PushMessaging {
  @override
  Future<bool> init() async {
    final ok = await FirebaseSetup.init();
    if (!ok) {
      debugPrint('push: Firebase not available, push is off');
      return false;
    }
    // iOS shows a push as a banner while the app is open too; a tap then
    // opens it like any other. Android leaves that to the app ([received]).
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
            alert: true, badge: true, sound: true);
    return true;
  }

  @override
  Future<bool> requestPermission() async {
    final s = await FirebaseMessaging.instance.requestPermission();
    return s.authorizationStatus == AuthorizationStatus.authorized ||
        s.authorizationStatus == AuthorizationStatus.provisional;
  }

  // The API sends with FCM HTTP v1 to registration tokens. The newer
  // register()/onRegistered gives an installation ID for direct send
  // instead, which the API does not use yet.
  @override
  // ignore: deprecated_member_use
  Future<String?> token() => FirebaseMessaging.instance.getToken();

  @override
  Stream<String> get tokenRefreshes =>
      // ignore: deprecated_member_use
      FirebaseMessaging.instance.onTokenRefresh;

  @override
  Stream<Map<String, dynamic>> get opened =>
      FirebaseMessaging.onMessageOpenedApp.map((m) => m.data);

  @override
  Future<Map<String, dynamic>?> launchedFrom() async =>
      (await FirebaseMessaging.instance.getInitialMessage())?.data;

  @override
  Stream<PushNote> get received => FirebaseMessaging.onMessage.map((m) => (
        title: m.notification?.title,
        body: m.notification?.body,
        data: m.data,
      ));
}

/// Registers this device for pushes with the API and opens what a tapped
/// push points to. Only for the real backend, and not on the web.
class PushSetup {
  PushSetup(this.api, this.navigator,
      {PushMessaging? messaging, this.opener, this.arrived})
      : messaging = messaging ?? FirebasePushMessaging();
  final ApiClient api;
  final GlobalKey<NavigatorState> navigator;
  final PushMessaging messaging;

  /// Opens what a tapped push is about, from its data: the notices
  /// feature's `openPush` in the app (passed in by `app.dart`, so this
  /// service does not depend on a feature). Null opens nothing.
  final Future<void> Function(BuildContext, Map<String, dynamic>)? opener;

  /// A push arrived while the app is open: the notices feature's
  /// `pushArrived` refreshes the bell. On Android, where the system shows
  /// nothing then, [start] also shows it in the app with a way to open it.
  final void Function(BuildContext)? arrived;
  final _subs = <StreamSubscription<Object?>>[];

  static String get platform => switch (defaultTargetPlatform) {
        TargetPlatform.iOS => 'ios',
        TargetPlatform.android => 'android',
        _ => defaultTargetPlatform.name,
      };

  Future<void> start() async {
    if (kIsWeb || !await messaging.init()) return;
    // Taps that come before the launching push is known wait for it, so
    // a second copy of it is recognised whatever order they arrive in.
    var early = <Map<String, dynamic>>[];
    _subs.add(messaging.opened.listen((data) {
      if (_launchKnown) {
        _tapped(data);
      } else {
        early.add(data);
      }
    }));
    _subs.add(messaging.received.listen(_received));
    Map<String, dynamic>? launch;
    try {
      // Taps wait for it, so it must not hang them.
      launch = await messaging
          .launchedFrom()
          .timeout(const Duration(seconds: 5), onTimeout: () => null);
    } catch (_) {
      // Without the launching push, later taps still open.
    }
    final first = launch;
    if (first == null) _launchKnown = true;
    if (first != null) {
      _launchKey = _key(first);
      _launchedAt = DateTime.now();
      // Let the first frame build the navigator.
      // Taps that came meanwhile are newer: they open after it, on top.
      // Taps until then still wait, so they open above it.
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          _launchKnown = true;
          open(first);
          early.forEach(_tapped);
          early = const [];
        })
        // A callback alone waits for a frame something else asks for.
        ..scheduleFrame();
    } else {
      early.forEach(_tapped);
      early = const [];
    }
    // The system asks "allow notifications?" the moment permission is
    // requested. Pushes are about an account's deals and chats, so the
    // question waits for a sign-in instead of covering the first launch.
    if (api.currentAccount != null) {
      await _askAndRegister();
    } else {
      _signedIn().then((_) => _askAndRegister());
    }
  }

  bool _launchKnown = false;

  void _tapped(Map<String, dynamic> data) {
    // Some iOS plugin versions hand the launching push over a second
    // time, as a tap: open it once.
    final at = _launchedAt;
    if (at != null &&
        _key(data) == _launchKey &&
        DateTime.now().difference(at) < const Duration(seconds: 2)) {
      return;
    }
    open(data);
  }

  Future<void> _askAndRegister() async {
    if (_disposed || !await messaging.requestPermission() || _disposed) return;
    api.changes.addListener(_sessionChanged);
    // Pushes are written in the app's language: say so again when it changes.
    appLangChanges.addListener(_sessionChanged);
    _subs.add(messaging.tokenRefreshes.listen(_register));
    final t = await messaging.token();
    if (t != null) await _register(t);
  }

  /// Completes at once for a restored session, else on the first sign-in.
  Future<void> _signedIn() {
    if (api.currentAccount != null) return Future<void>.value();
    final done = Completer<void>();
    void check() {
      if (api.currentAccount == null) return;
      api.changes.removeListener(check);
      _waitingSignIn = null;
      done.complete();
    }

    _waitingSignIn = check;
    api.changes.addListener(check);
    return done.future;
  }

  /// This device's FCM token, once the system gave one.
  static String? token;

  /// The account and language the token was last registered for.
  String? _registeredFor;

  Future<void> _register(String t) async {
    token = t;
    _registeredFor = null;
    await _registerDevice();
  }

  /// Registers [token] for the signed-in account; again after every
  /// sign-in as someone else. A failure is retried at the next change.
  Future<void> _registerDevice() async {
    final t = token;
    final me = api.currentAccount?.id;
    final key = '$me/${appLang.name}';
    if (t == null || me == null || key == _registeredFor) return;
    _registeredFor = key;
    try {
      await api.request('POST', '/client/devices', body: {
        'token': t,
        'platform': platform,
        'language': appLang.name,
      });
    } on ApiFailure {
      _registeredFor = null;
    }
  }

  void _sessionChanged() {
    // Signing out unregisters the device on the server: the next sign-in,
    // even as the same account, registers it again.
    if (api.currentAccount == null) _registeredFor = null;
    _registerDevice();
  }

  /// The push the app was launched from, and when.
  String? _launchKey;
  DateTime? _launchedAt;

  static String _key(Map<String, dynamic> data) =>
      '${data['notice_id']}/${data['kind']}/${data['ref_id']}';

  /// Opens a tapped push; every tap opens it again.
  void open(Map<String, dynamic> data) {
    // Disposed meanwhile (the launch push or held taps): nothing opens.
    if (_disposed) return;
    final context = navigator.currentContext;
    if (context == null) return;
    opener?.call(context, data);
  }

  void _received(PushNote note) {
    final context = navigator.currentContext;
    if (context == null) return;
    arrived?.call(context);
    final text = note.body ?? note.title;
    if (defaultTargetPlatform != TargetPlatform.android || text == null) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        action: opener == null
            ? null
            : SnackBarAction(
                label: tr3('查看', 'Ашу', 'Открыть', 'Open', ky: 'Ачуу', uz: 'Ochish'),
                onPressed: () => open(note.data))));
  }

  bool _disposed = false;
  VoidCallback? _waitingSignIn;

  void dispose() {
    _disposed = true;
    final w = _waitingSignIn;
    if (w != null) api.changes.removeListener(w);
    api.changes.removeListener(_sessionChanged);
    appLangChanges.removeListener(_sessionChanged);
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
  }
}
