import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/service/storage/local_cache.dart';
import 'package:yusal/service/storage/ui_prefs.dart';

void main() {
  test('the feed layout is kept on the phone and survives signing out',
      () async {
    final dir = await Directory.systemTemp.createTemp('yusal_prefs');
    addTearDown(() => dir.delete(recursive: true));
    LocalCache.openIn(dir.path);
    UiPrefs.openIn(dir.path);
    expect(await UiPrefs.read('feed_grid'), isNull);
    await UiPrefs.write('feed_grid', true);
    await LocalCache.clear();
    expect(await UiPrefs.read('feed_grid'), isTrue);
  });

  test('once the box is open, how a page was left is read without waiting',
      () async {
    final dir = await Directory.systemTemp.createTemp('yusal_prefs');
    addTearDown(() => dir.delete(recursive: true));
    UiPrefs.openIn(dir.path);
    await UiPrefs.load();
    await UiPrefs.write('feed_region', 'talgar');
    expect(UiPrefs.peek('feed_region'), 'talgar');
    await UiPrefs.write('feed_region', null);
    expect(UiPrefs.peek('feed_region'), isNull);
  });
}
