import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/features/shared/model/design_snapshot.dart';
import 'package:yusal/features/editor/widgets/plan_viewer.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';

void main() {
  var n = 0;
  final doc = createTemplate('three', '2026-11-04T00:00:00Z', () => 'p${n++}');
  final snap = buildSnapshot(
      projectId: 'private',
      doc: doc,
      stages: const [],
      lines: const [],
      summary: 'plan');
  test('published geometry is frozen and excludes private extras', () {
    final loaded = loadHouse(utf8.encode(snap.planJson!)).document!;
    expect(loaded.extras.isEmpty, isTrue);
    expect(loaded.floors, doc.floors);
    expect(encodeHouse(loaded), snap.planJson);
  });
  testWidgets('public attachment opens read only with zoom controls',
      (t) async {
    appLang = AppLang.zh;
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: Scaffold(
                body: SingleChildScrollView(
                    child: PlanAttachment(snapshot: snap))))));
    await t.tap(find.byKey(const Key('plan-open')));
    await t.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byTooltip('重置缩放'), findsOneWidget);
    // Named after the house; nothing in it edits.
    expect(find.text(snap.projectName), findsOneWidget);
    await t.tap(find.text('立体'));
    await t.pumpAndSettle();
    expect(find.byType(SceneView), findsOneWidget);
    expect(t.widget<SceneView>(find.byType(SceneView)).doc.floors, doc.floors);
    // The roof comes off from the bar over the drawing.
    expect(t.widget<SceneView>(find.byType(SceneView)).settings.roof, isTrue);
    await t.tap(find.byKey(const Key('viewer-roof')));
    await t.pumpAndSettle();
    expect(t.widget<SceneView>(find.byType(SceneView)).settings.roof, isFalse);
    await t.tap(find.text('平面'));
    await t.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('private attachment cannot be opened', (t) async {
    appLang = AppLang.zh;
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home:
                Scaffold(body: PlanAttachment(snapshot: snap, hidden: true)))));
    expect(find.byKey(const Key('plan-open')), findsNothing);
    expect(find.text('图纸未公开，可联系发布者'), findsOneWidget);
  });
}
