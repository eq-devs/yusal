import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:yusal/app.dart';
import 'package:yusal/features/editor/engine/render3d/house_still.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/api/session_store.dart';
import 'package:yusal/service/haptics/haptic.dart';
import 'package:yusal/service/settings/settings.dart';

/// Pages open other features' pages through [appPage]. Every test starts
/// signed out: an empty keystore and an empty session box
/// in a temporary folder.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  Routes.pages = appPage;
  final dir = await Directory.systemTemp.createTemp('yusal_hive');
  Hive.init(dir.path);
  final box = await Hive.openBox<dynamic>(SessionStore.boxName);
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await box.clear();
    // The editor starts with only its everyday pages listed.
    appPro = false;
    // Haptics are on, as on a fresh install.
    Haptic.enabled = true;
    // Loops (an aurora, a marquee) never settle; a test that wants one
    // turns this on itself.
    Motion.ambient = false;
    // The first-launch welcome is a test of its own; the rest start on
    // the shell.
    PlatformShell.welcome = false;
    // A house's picture is worked out in place: the test clock does not
    // wait for another isolate.
    HouseStill.apart = false;
  });
  await testMain();
}
