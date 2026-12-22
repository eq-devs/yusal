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
import 'tabs.dart' show openTab;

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
      if (toggle.evaluate().isEmpty) {
        // On a phone the priced house is reached from the cost page.
        await tester.tap(find.byKey(const ValueKey('quick-cost')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('budget-view-model')));
      } else {
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
      }
      await tester.pumpAndSettle();
      final scene = find.byType(SceneView);
      final state = tester.state(scene);
      final viewport = tester.getRect(scene);
      expect(viewport.size, size);
      expect(tester.widget<SceneView>(scene).cost!.render, CostRender.hologram);
      expect(find.byKey(const Key('cost-range')), findsNothing);
      await tester.tap(find.byKey(const Key('cost-hud-details')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('cost-range')), findsOneWidget);
      final details = find.byKey(const Key('open-budget-details')).first;
      await tester.ensureVisible(details);
      await tester.tap(details);
      await tester.pumpAndSettle();
      expect(scene, findsNothing);
      await tester.tap(find.byKey(const Key('budget-back-to-model')));
      await tester.pumpAndSettle();
      expect(tester.state(scene), same(state));
      await tester.ensureVisible(find.byKey(const Key('cost-hud-details')));
      await tester.tap(find.byKey(const Key('cost-hud-details')));
      await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const Key('cost-close')));
      await tester.pumpAndSettle();
      await openTab(tester, 'cost');
      await tester.pumpAndSettle();
      final projectModel = find.byKey(const Key('budget-view-model'));
      // A phone's page opens on the total and its parts, the workings
      // below them, built as they scroll in.
      final overview = find.byKey(const Key('cost-overview'));
      if (overview.evaluate().isNotEmpty) {
        await tester.scrollUntilVisible(projectModel, 200,
            scrollable: find
                .ancestor(of: overview, matching: find.byType(Scrollable))
                .first);
      }
      await tester.ensureVisible(projectModel);
      await tester.tap(projectModel);
      await tester.pumpAndSettle();
      expect(scene, findsOneWidget);
      await tester.tap(find.byKey(const Key('cost-close')));
      await tester.pumpAndSettle();
      expect(projectModel, findsOneWidget);
      if (size.width == 390) {
        final locate = find.byKey(const Key('budget-locate-walls-outerWalls'));
        // The stages wait behind their button under the total.
        final byStage = find.byKey(const ValueKey('cost-section-stages'));
        await tester.ensureVisible(byStage);
        await tester.tap(byStage);
        await tester.pumpAndSettle();
        for (var drag = 0; drag < 25 && locate.hitTestable().evaluate().isEmpty; drag++) {
          await tester.dragFrom(const Offset(190, 620), const Offset(0, -340));
          await tester.pumpAndSettle();
        }
        expect(locate.hitTestable(), findsOneWidget);
        await tester.tap(locate);
        await tester.pumpAndSettle();
        expect(tester.widget<SceneView>(scene).cost!.focus, 'outerWalls');
        final stateBeforeDetails = tester.state(scene);
        final link = find.byKey(const Key('open-budget-details')).last;
        await tester.ensureVisible(link);
        await tester.tap(link);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('budget-related-lines')), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(tester.state(scene), same(stateBeforeDetails));
        expect(tester.widget<SceneView>(scene).cost!.focus, 'outerWalls');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
