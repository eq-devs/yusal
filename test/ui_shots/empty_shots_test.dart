// Empty pages (nothing published, no designs, nothing saved, no notices)
// for visual review (not run in CI).
// SHOTS_OUT=/path flutter test test/ui_shots/empty_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';
import 'editor_shots_test.dart' show loadFont;

final _shot = GlobalKey();

/// Signed in with nothing of my own: no posts, nothing saved, no notices.
class _Empty extends MockBackend {
  _Empty() : super(latency: Duration.zero);
  @override
  Future<List<HousePost>> myPosts() async => const [];
}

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

  testWidgets(skip: out == null, 'empty pages', (t) async {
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
      await t.pumpAndSettle();
      final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_shot));
      await t.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    final b = _Empty()..signInAs(SeedIds.roofTeam);
    for (final id in await b.likedPosts()) {
      await b.toggleLike(id);
    }
    await t.pumpWidget(RepaintBoundary(
        key: _shot,
        child: testApp(b, store: ProjectStore(fileSystem: MemoryFiles()))));
    await t.pumpAndSettle();

    // My houses, with no designs.
    await t.tap(find.byType(ShellBarTab).at(1));
    await t.pumpAndSettle();
    await snap('1-my-houses');

    // Me, scrolled to My posts.
    await t.tap(find.byType(ShellBarTab).at(2));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('me-posts-empty-go')));
    await t.pumpAndSettle();
    await snap('2-my-posts');

    // Favourites.
    final fav = find.text('Favourites').first;
    await t.ensureVisible(fav);
    await t.pumpAndSettle();
    await t.tap(fav);
    await t.pumpAndSettle();
    await snap('3-favourites');
  });
}
