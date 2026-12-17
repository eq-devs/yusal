// Local storage that cannot open is retried on every call; each place
// that fails is reported once per run, so one broken phone does not fill
// the crash list.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/storage/local_cache.dart';
import 'package:yusal/service/storage/ui_prefs.dart';

void main() {
  final reported = <String>[];
  setUp(() {
    reported.clear();
    FirebaseSetup.onReport = (_, __, where) => reported.add(where);
  });
  tearDown(() => FirebaseSetup.onReport = null);

  test('a report asked for once is sent once per place', () {
    for (var i = 0; i < 3; i++) {
      FirebaseSetup.report(StateError('$i'), StackTrace.current,
          where: 'once_test.a', once: true);
      FirebaseSetup.report(StateError('$i'), StackTrace.current,
          where: 'once_test.b', once: true);
    }
    // Without once, every failure is reported as before.
    FirebaseSetup.report(StateError('x'), StackTrace.current,
        where: 'once_test.c');
    FirebaseSetup.report(StateError('x'), StackTrace.current,
        where: 'once_test.c');
    expect(reported,
        ['once_test.a', 'once_test.b', 'once_test.c', 'once_test.c']);
  });

  test('boxes that cannot open report each place once, and keep trying',
      () async {
    // No app folder in a test: every open fails.
    for (var i = 0; i < 3; i++) {
      expect(await LocalCache.read('k'), isNull);
      await LocalCache.write('k', 1);
      await LocalCache.clear();
      expect(await UiPrefs.read('k'), isNull);
      await UiPrefs.write('k', 1);
    }
    expect(reported, [
      'local_cache.read',
      'local_cache.write',
      'local_cache.clear',
      'ui_prefs.read',
      'ui_prefs.write',
    ]);

    // Once storage opens, they work.
    final dir = await Directory.systemTemp.createTemp('yusal_once');
    addTearDown(() => dir.delete(recursive: true));
    LocalCache.openIn(dir.path);
    UiPrefs.openIn(dir.path);
    await LocalCache.write('k', 2);
    await UiPrefs.write('k', 3);
    expect(await LocalCache.read('k'), 2);
    expect(await UiPrefs.read('k'), 3);
    expect(reported.length, 5);
  });
}
