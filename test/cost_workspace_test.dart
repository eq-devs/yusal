import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

void main() {
  for (final size in [const Size(390, 844), const Size(844, 390), const Size(1280, 800)]) {
    testWidgets('workspace changes preserve scene and appearance at $size',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      var id = 0;
      final doc =
          createTemplate('three', '2026-11-15T00:00:00Z', () => 'id${id++}');
      await tester.pumpWidget(ProviderScope(
          child: MaterialApp(
              home: HouseEditor(
                  initialView3d: true,
                  entry: ProjectEntry('project', doc),
                  store: ProjectStore(fileSystem: MemoryFiles())))));
      await tester.pumpAndSettle();
      final toggle = find.byKey(const Key('scene-cost'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      final scene = find.byType(SceneView);
      final state = tester.state(scene);
      final viewport = tester.getRect(scene);
      await tester.tap(find.byKey(const Key('cost-render')));
      await tester.pumpAndSettle();
      await tester.tap(find.byWidgetPredicate(
          (w) => w is PopupMenuItem<CostRender> && w.value == CostRender.xray));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cost-mode-build')));
      await tester.pumpAndSettle();
      expect(tester.getRect(scene), viewport);
      expect(tester.state(scene), same(state));
      final look = tester.widget<SceneView>(scene).cost!;
      expect(look.render, CostRender.xray);
      expect(look.built, isNotNull);
      await tester.tap(find.byKey(const Key('cost-mode-plans')));
      await tester.pumpAndSettle();
      expect(tester.widget<SceneView>(scene).cost!.render, CostRender.xray);
      expect(tester.widget<SceneView>(scene).cost!.built, isNull);
      expect(tester.getRect(scene), viewport);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
