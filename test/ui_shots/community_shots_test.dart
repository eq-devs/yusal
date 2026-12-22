// Asking for opinions, what others said and the notices on a phone
// for visual review (not run in CI).
// SHOTS_OUT=/path flutter test test/ui_shots/community_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/backup/page.dart' show PlatformReload;
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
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

  testWidgets(skip: out == null, 'community pages', (t) async {
    Directory(out!).createSync(recursive: true);
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    appLang = lang;
    addTearDown(() => appLang = AppLang.zh);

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
    final store = ProjectStore(fileSystem: MemoryFiles());
    await t.pumpWidget(
        RepaintBoundary(key: _shot, child: testApp(b, store: store)));
    await t.pumpAndSettle();
    var id = 0;
    await store.createProject(createHouse(
        name: 'Family house',
        width: 10000,
        depth: 12000,
        columns: 2,
        rows: 2,
        timestamp: '2026-11-04T00:00:00Z',
        newId: () => 'h_${id++}'));
    t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('home-ask')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-ask')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('focus-layout')));
    await t.pumpAndSettle();
    await snap('1-publish');
    await t.tap(find.byType(FilledButton).last);
    await t.pumpAndSettle();
    final post = (await b.myPosts()).firstWhere((p) => p.title == 'Family house');
    for (final (who, text) in [
      (SeedIds.mason, 'The kitchen is 25 m², the boiler room only 9. Move this wall half a metre.'),
      (SeedIds.owner2, 'The hall is narrow for winter boots. Ours is 2 m wide.'),
    ]) {
      b.signInAs(who);
      await b.comment(post.id, text);
    }
    b.signInAs(SeedIds.owner);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('home-reviews')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-reviews')));
    await t.pumpAndSettle();
    await snap('2-critiques');
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('me-button')).hitTestable().first);
    await t.pumpAndSettle();
    await snap('3-me');
    await t.tap(find.byKey(const Key('me-notices')));
    await t.pumpAndSettle();
    await snap('3-notices');
    await t.tap(find.byWidgetPredicate((w) =>
        w is InkWell && '${w.key}'.contains('notice-n')).first);
    await t.pumpAndSettle();
    await snap('4-notice-open');
  });
}
