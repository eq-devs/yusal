import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'package:yusal/firebase_options.dart';
import 'package:yusal/service/api/api_failure.dart';

/// Firebase (Analytics, Crashlytics, and the base for push) on iOS and
/// Android. The web build and tests run without it.
class FirebaseSetup {
  FirebaseSetup._();

  static bool _ready = false;

  /// Whether Firebase started on this device.
  static bool get ready => _ready;

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// Starts Firebase once; later calls return the first result.
  static Future<bool> init() async {
    if (_ready) return true;
    if (!_supported) return false;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
            options: DefaultFirebaseOptions.currentPlatform);
      }
      _ready = true;
    } catch (e) {
      debugPrint('firebase: init failed, running without it ($e)');
      return false;
    }
    _wireCrashlytics();
    return true;
  }

  static void _wireCrashlytics() {
    // Debug runs on a developer's phone shouldn't fill the crash list.
    final crashlytics = FirebaseCrashlytics.instance
      ..setCrashlyticsCollectionEnabled(!kDebugMode);
    final previousFlutterError = FlutterError.onError;
    FlutterError.onError = (details) {
      previousFlutterError?.call(details);
      crashlytics.recordFlutterFatalError(details);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      crashlytics.recordError(error, stack, fatal: true);
      return true;
    };
  }

  /// Records a non-fatal [error] caught at [where], a fixed code location
  /// such as 'project_store.load' (never user content). Sent to
  /// Crashlytics when Firebase is ready, printed in debug, otherwise
  /// nothing; it never throws. An [ApiFailure] is the server's answer or
  /// no connection, both expected, so it is not reported. With [once],
  /// only the first failure at [where] in this run is reported: for places
  /// that fail again on every call while a device is broken.
  static void report(Object error, StackTrace stack,
      {required String where, bool once = false}) {
    if (error is ApiFailure) return;
    if (once && !_reportedOnce.add(where)) return;
    onReport?.call(error, stack, where);
    if (kDebugMode) debugPrint('$where: $error');
    if (!_ready) return;
    // A JSON or number parse error quotes its input, which may be the
    // user's design: keep only its message.
    final sent =
        error is FormatException ? FormatException(error.message) : error;
    FirebaseCrashlytics.instance
        .recordError(sent, stack, reason: where)
        .catchError((Object _) {});
  }

  /// Sets a Crashlytics key every later report carries; does nothing until
  /// Firebase is ready, never throws.
  static void setKey(String key, String value) {
    if (!_ready) return;
    FirebaseCrashlytics.instance
        .setCustomKey(key, value)
        .catchError((Object _) {});
  }

  static final _reportedOnce = <String>{};

  /// Sees every [report] (tests).
  @visibleForTesting
  static void Function(Object error, StackTrace stack, String where)? onReport;

  /// Sees every [logEvent], with or without Firebase (tests).
  @visibleForTesting
  static void Function(String name, Map<String, Object> parameters)? onEvent;

  /// Logs one Analytics event; does nothing until Firebase is ready.
  static void logEvent(String name, Map<String, Object> parameters) {
    onEvent?.call(name, parameters);
    if (!_ready) return;
    FirebaseAnalytics.instance
        .logEvent(name: name, parameters: parameters)
        .catchError((Object _) {});
  }

  /// Screen views for Analytics; empty until Firebase is ready.
  static List<NavigatorObserver> get observers => _ready
      ? [FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance)]
      : const [];
}
