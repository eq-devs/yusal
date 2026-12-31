import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;

/// The panel under the house in the cost view: its lines, a part opened
/// from them, a wall, and the plans kept.
void main() {
  Future<HouseEditorState> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 900);
    addTearDown(t.view.reset);
    var id = 0;
    final doc =
        createTemplate('three', '2026-11-15T00:00:00Z', () => 'id${id++}');
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                initialView3d: true,
                entry: ProjectEntry('project', doc),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    final toggle = find.byKey(const Key('scene-cost'));
    await t.ensureVisible(toggle);
    await t.tap(toggle);
    await t.pumpAndSettle();
    final editor = t.state<HouseEditorState>(find.byType(HouseEditor));
    if (editor.costSheet == 0) {
      editor.update(() => editor.costSheet = 2);
      await t.pumpAndSettle();
    }
    return editor;
  }

  Future<void> tap(WidgetTester t, Finder what) async {
    await t.ensureVisible(what);
    await t.pumpAndSettle();
    await t.tap(what);
    await t.pumpAndSettle();
  }

  testWidgets('a line folded away stays in the total and comes back',
      (t) async {
    final editor = await open(t);
    final part = editor.costParts().parts.firstWhere((p) => p.budget > 0).part;
    final line = find.byKey(ValueKey('cost-part-$part'));
    final total = editor.costParts().estimate.total;
    await tap(t, find.byKey(ValueKey('cost-part-$part-menu')));
    await tap(t, find.text('收起此项'));
    expect(line, findsNothing);
    expect(editor.costParts().estimate.total, total);
    final kept = await SharedPreferences.getInstance();
    expect(kept.getStringList('cost_hidden_project'), ['p:$part']);
    await tap(t, find.byKey(const ValueKey('cost-folded')));
    await tap(t, find.byKey(ValueKey('cost-folded-p:$part-menu')));
    await tap(t, find.text('重新显示'));
    expect(line, findsOneWidget);
    expect(kept.getStringList('cost_hidden_project'), isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('a part says what it takes, and another way of it is confirmed',
      (t) async {
    final editor = await open(t);
    final choice = editor.costChoiceList().firstWhere((c) => !c.current);
    await tap(t, find.byKey(ValueKey('cost-part-${choice.part}')));
    final split = editor.costParts();
    expect(
        t.widget<Text>(find.byKey(const ValueKey('cost-part-amount'))).data,
        editor.costCash(
            split.of(choice.part)!.budget.round(), split.estimate.currency));
    // The materials come before the other ways to build the part.
    final way = ValueKey('cost-choice-${choice.group}-${choice.value.name}');
    expect(t.getTopLeft(find.byKey(const ValueKey('cost-main'))).dy,
        lessThan(t.getTopLeft(find.byKey(way)).dy));
    await tap(t, find.byKey(const ValueKey('cost-how')));
    expect(find.byKey(const ValueKey('cost-purchase')), findsOneWidget);
    await tap(t, find.byKey(way));
    expect(editor.costParts().estimate.total, split.estimate.total,
        reason: 'nothing changes until it is confirmed');
    await tap(t, find.byKey(ValueKey('cost-confirm-${choice.group}')));
    expect(editor.costParts().estimate.total - split.estimate.total,
        closeTo(choice.delta, 1));
    await tap(t, find.byKey(const ValueKey('cost-back')).first);
    expect(find.byKey(const ValueKey('cost-change')), findsOneWidget);
    await tap(t, find.byKey(const ValueKey('cost-change-undo')));
    expect(editor.costParts().estimate.total, split.estimate.total);
    expect(t.takeException(), isNull);
  });

  testWidgets('a wall tried in another unit is built of it once applied',
      (t) async {
    final editor = await open(t);
    final wall = editor.derived.floors.first.base.wallSegments
        .firstWhere((w) => w.kind == 'exterior');
    editor.update(() => editor.scenePicked = WallSource(wall.ref));
    await t.pumpAndSettle();
    final cost = editor.costFor(wall.ref);
    final other = cost.swaps.firstWhere((s) => s.unit != cost.cost!.unit);
    await tap(t, find.byKey(ValueKey('cost-unit-${other.unit.name}')));
    expect(find.byKey(const ValueKey('cost-preview-pieces')), findsOneWidget);
    await tap(t, find.byKey(const ValueKey('cost-apply')));
    expect(editor.costFor(wall.ref).cost!.unit, other.unit);
    expect(editor.costParts().estimate.total, closeTo(other.houseTotal, 1));
    expect(t.takeException(), isNull);
  });

  testWidgets('an open plan marks the parts where the house differs from it',
      (t) async {
    final editor = await open(t);
    await tap(t, find.byKey(const ValueKey('cost-mode-plans')));
    expect(find.byKey(const ValueKey('cost-plans-empty')), findsOneWidget);
    await tap(t, find.byKey(const ValueKey('cost-plan-save')));
    if (find.byType(TextField).evaluate().isNotEmpty) {
      await tap(t, find.text('确定'));
    }
    expect(editor.costPlans, hasLength(1));
    final choice = editor.costChoiceList().firstWhere((c) => !c.current);
    editor.applyChoice(choice);
    editor.update(() => editor.costPlanOpen = editor.costPlans!.single.name);
    await t.pumpAndSettle();
    final differs = editor.costPlanDiff();
    expect(differs[choice.part], isNotNull);
    final look = t.widget<SceneView>(find.byType(SceneView)).cost!;
    expect(look.marked, differs.keys.toSet());
    expect(t.takeException(), isNull);
  });
}
