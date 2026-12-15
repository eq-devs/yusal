// A phone's home page (no house, one house, several, the notices preview)
// for visual review (not run in CI).
// SHOTS_OUT=/path flutter test test/ui_shots/home_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/backup/page.dart' show PlatformReload;
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/shell/widgets/home_capsule.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';
import 'editor_shots_test.dart' show loadFont;

final _shot = GlobalKey();

void main() {
  final out = Platform.environment['SHOTS_OUT'];
  final lang =
      AppLang.values.byName(Platform.environment['SHOTS_LANG'] ?? 'en');
  setUpAll(() async {
    await loadFont('Inter', [
      for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Inter-$w.otf'
    ]);
    await loadFont('InterDisplay', ['assets/fonts/InterDisplay-600.otf']);
    await loadFont('YusalIcons', ['assets/fonts/YusalIcons.ttf']);
    final flutter = Platform.environment['FLUTTER_ROOT']!;
    await loadFont('MaterialIcons', [
      '$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
    ]);
  });

  testWidgets(skip: out == null, 'home page', (t) async {
    Directory(out!).createSync(recursive: true);
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    appLang = lang;
    addTearDown(() => appLang = AppLang.zh);
    HomeCapsule.previewed = null;

    Future<void> snap(String name) async {
      await t.pump(const Duration(milliseconds: 900));
      final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_shot));
      await t.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    final b = MockBackend(latency: Duration.zero)..signInAs(SeedIds.owner);
    await b.markAllRead();
    final store = ProjectStore(fileSystem: MemoryFiles());
    await t.pumpWidget(
        RepaintBoundary(key: _shot, child: testApp(b, store: store)));
    await t.pumpAndSettle();
    await snap('1-no-house');

    Future<void> add(String name, int w, int d, int columns) async {
      var id = 0;
      await store.createProject(createHouse(
          name: name,
          width: w,
          depth: d,
          columns: columns,
          rows: 2,
          timestamp: '2026-11-04T00:00:00Z',
          newId: () => '${name.hashCode}_${id++}'));
      t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
      await t.pumpAndSettle();
    }

    await add('Village house', 10000, 8000, 3);
    await snap('2-one-house');

    await add('For my parents', 12000, 10000, 2);
    await snap('3-several');

    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -520));
    await t.pumpAndSettle();
    await snap('4-discover');
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, 900));
    await t.pumpAndSettle();

    // Someone starts from my house: an unread notice, previewed once.
    b.signInAs(SeedIds.mason);
    await b.reusePost('post_aigerim');
    b.signInAs(SeedIds.owner);
    await t.pumpAndSettle();
    await snap('5-notices-preview');

    await t.pump(HomeCapsule.stay + const Duration(milliseconds: 100));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('shell-me')));
    await t.pumpAndSettle();
    await snap('6-me');
  });
}
