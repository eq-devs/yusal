// What shows where a widget failed to build (FailedPart), for the owner's
// review, by day and by night (not run in CI).
// SHOTS_OUT=/path flutter test test/ui_shots/error_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/app.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/failed_part.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';
import 'editor_shots_test.dart' show loadFont;

final _shot = GlobalKey();

/// A house whose card cannot be drawn: reading its title throws.
class _BrokenPost extends HousePost {
  _BrokenPost(HousePost p)
      : super(
            id: p.id,
            ownerId: p.ownerId,
            projectId: p.projectId,
            snapshotId: p.snapshotId,
            title: p.title,
            story: p.story,
            region: p.region,
            createdAt: p.createdAt,
            updatedAt: p.updatedAt,
            area: p.area,
            floors: p.floors,
            rooms: p.rooms,
            estimatedCost: p.estimatedCost,
            tags: p.tags,
            likeCount: p.likeCount,
            commentCount: p.commentCount,
            preview: p.preview);
  @override
  String get title => throw StateError('shot');
}

/// The feed with its first house broken.
class _OneBroken extends MockBackend {
  _OneBroken() : super(latency: Duration.zero);
  @override
  Future<List<HousePost>> feed(FeedFilter f) async {
    final list = await super.feed(f);
    return [for (final (i, p) in list.indexed) i == 0 ? _BrokenPost(p) : p];
  }
}

/// A page whose build throws.
class _BrokenPage extends StatelessWidget {
  const _BrokenPage();
  @override
  Widget build(BuildContext context) => throw StateError('shot');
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

  for (final night in [false, true]) {
    final theme = night ? 'dark' : 'light';
    testWidgets(skip: out == null, 'failed parts, $theme', (t) async {
      Directory(out!).createSync(recursive: true);
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      t.view.padding = const FakeViewPadding(top: 47, bottom: 34);
      t.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
      appLang = lang;
      appTheme = night ? ThemeChoice.night : ThemeChoice.day;
      addTearDown(() {
        appLang = AppLang.zh;
        appTheme = ThemeChoice.auto;
      });
      // The broken card throws on every rebuild; the framework checks both
      // hooks are back before the test's tear-downs run.
      final flutters = ErrorWidget.builder;
      final onError = FlutterError.onError;
      FailedPart.install(details: false);
      FlutterError.onError = (_) {};
      try {
        Future<void> snap(String name) async {
          await t.pump(const Duration(milliseconds: 900));
          final boundary =
              t.renderObject<RenderRepaintBoundary>(find.byKey(_shot));
          await t.runAsync(() async {
            final image = await boundary.toImage(pixelRatio: 2);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
          });
        }

        final b = _OneBroken()..signInAs(SeedIds.owner);
        await b.markAllRead();
        await t.pumpWidget(RepaintBoundary(
            key: _shot,
            child: testApp(b, store: ProjectStore(fileSystem: MemoryFiles()))));
        await t.pumpAndSettle();
        final scroll = find.byType(CustomScrollView).first;
        while (find.byType(FailedPart).evaluate().isEmpty) {
          await t.drag(scroll, const Offset(0, -200));
          await t.pumpAndSettle();
        }
        await t.ensureVisible(find.byType(FailedPart));
        await t.drag(scroll, const Offset(0, 200));
        await t.pumpAndSettle();
        await snap('1-card-$theme');

        pushPage<void>(
            appNavigator.currentContext!, (_) => const _BrokenPage());
        await t.pumpAndSettle();
        await snap('2-page-$theme');
      } finally {
        ErrorWidget.builder = flutters;
        FlutterError.onError = onError;
      }
    });
  }
}
