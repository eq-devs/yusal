// The key pages, compared with the pictures checked in: the exam a change
// must pass before it reaches users (yusal-api exams/README.md). The real
// fonts are not loaded, so text is drawn as the test font's boxes: layout,
// colours and spacing are compared, and the pictures are the same on macOS
// and Linux. After a deliberate change, look at the new pictures and write
// them again with
//   flutter test test/goldens --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qazvoice/qazvoice.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/backup/page.dart' show PlatformReload;
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';
import '../ui_shots/app_shots_test.dart' show SeededVoice;

void main() {
  testWidgets('the main pages, signed in with one house', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    addTearDown(t.view.reset);
    // The phone's speech engines are not there in a test.
    QazVoice.useMock(platform: MockQazPlatform());
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    final b = SeededVoice()..signInAs(SeedIds.owner);
    await b.markAllRead();
    final store = ProjectStore(fileSystem: MemoryFiles());
    await t.pumpWidget(RepaintBoundary(child: testApp(b, store: store)));
    await t.pumpAndSettle();
    var id = 0;
    await store.createProject(createHouse(
        name: 'Village house',
        width: 10000,
        depth: 8000,
        columns: 3,
        rows: 2,
        timestamp: '2026-11-04T00:00:00Z',
        newId: () => 'g${id++}'));
    t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
    await t.pumpAndSettle();

    Future<void> page(String name) async {
      await t.pump(const Duration(milliseconds: 900));
      await expectLater(
          find.byType(RepaintBoundary).first, matchesGoldenFile('page_$name.png'));
    }

    for (final (label, name) in [
      ('我的家', 'my_houses'),
      ('发现', 'discover'),
    ]) {
      await t.tap(find.byTooltip(label));
      await t.pumpAndSettle();
      await page(name);
    }
    // Me opens from the avatar, over the shell.
    await t.tap(find.byKey(const Key('me-button')).first);
    await t.pumpAndSettle();
    await page('me');
  });
}
