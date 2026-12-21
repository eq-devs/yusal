// A published house's drawings, on its page and opened, on a phone for
// visual review (not run in CI).
// SHOTS_OUT=/path flutter test test/ui_shots/plan_viewer_shots_test.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/widgets/plan_viewer.dart';
import 'package:yusal/features/shared/model/design_snapshot.dart';
import 'package:yusal/service/settings/settings.dart';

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
  });

  testWidgets(skip: out == null, 'published drawings', (t) async {
    Directory(out!).createSync(recursive: true);
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    t.view.padding = const FakeViewPadding(top: 47, bottom: 34);
    t.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
    addTearDown(t.view.reset);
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

    var n = 0;
    final doc =
        createTemplate('three', '2026-11-04T00:00:00Z', () => 'p${n++}');
    final snapshot = buildSnapshot(
        projectId: 'p',
        doc: doc,
        stages: const [],
        lines: const [],
        summary: 'plan');
    await t.pumpWidget(RepaintBoundary(
        key: _shot,
        child: ProviderScope(
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildPlatformTheme(YTokens.light),
                home: Scaffold(
                    body: SafeArea(
                        child: SingleChildScrollView(
                            padding: const EdgeInsets.all(20),
                            child: PlanAttachment(snapshot: snapshot))))))));
    await t.pumpAndSettle();
    await snap('1-attachment');
    await t.tap(find.byKey(const Key('plan-open')));
    await t.pumpAndSettle();
    await snap('2-plan');
    final second = find.byKey(const Key('viewer-floor-1'));
    if (second.evaluate().isNotEmpty) {
      await t.tap(second);
      await t.pumpAndSettle();
      await snap('3-floor');
    }
  });
}
