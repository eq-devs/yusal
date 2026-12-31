import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_draft.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;

/// What is tried on the price pages waits beside the design: it is there
/// on every page and after the app was closed, and taking it is one step.
void main() {
  Future<HouseEditorState> open(WidgetTester t,
      {Map<String, Object> kept = const {}}) async {
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true, ...kept});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc = createKazakhTemplate('2026-11-17T00:00:00Z', () => 'id${n++}');
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            theme: buildTheme(Tokens.light),
            home: HouseEditor(
                entry: ProjectEntry('project', doc),
                store: ProjectStore(fileSystem: MemoryFiles()),
                initialTab: 'cost'))));
    await t.pumpAndSettle();
    return t.state<HouseEditorState>(find.byType(HouseEditor));
  }

  final brick = DraftChange.choice('outerUnit', MasonryUnit.brick);
  final seam = DraftChange.choice('roof', RoofCovering.seam);

  testWidgets('a change tried is not in the house until it is taken, and '
      'going from page to page keeps it', (t) async {
    final e = await open(t);
    final house = e.history.present;
    final total = e.estimate.total;
    final other = MasonryUnit.values
        .firstWhere((u) => u != house.extras.cost.outerUnit && u.index < 3);
    e.tryChange(DraftChange.choice('outerUnit', other));
    await t.pumpAndSettle();
    expect(identical(e.history.present, house), isTrue);
    expect(e.estimate.total, total);
    final sum = e.draftSumNow!;
    expect(sum.together.abs(), greaterThan(1));
    e.openStop('found');
    await t.pumpAndSettle();
    e.openStop('walls');
    await t.pumpAndSettle();
    e.openCost(null);
    await t.pumpAndSettle();
    expect([for (final c in e.priceDraft.changes) c.slot], ['outerUnit']);
    expect(identical(e.draftSumNow, sum), isTrue);

    expect(e.takeDraft(), isTrue);
    await t.pumpAndSettle();
    expect(e.history.present.extras.cost.outerUnit, other);
    expect(e.estimate.total, closeTo(total + sum.together, 0.01));
    expect(e.priceDraft.isEmpty, isTrue);
    expect(e.draftSumNow, isNull);
    // One step back is the house as it was.
    e.editor.undo();
    expect(e.history.present.extras.cost.outerUnit, house.extras.cost.outerUnit);
  });

  testWidgets('the draft is put away as it is made and read when the '
      'design is opened again', (t) async {
    var e = await open(t);
    e
      ..tryChange(brick)
      ..tryChange(seam);
    await t.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    final kept = prefs.getString(e.priceDraftKey)!;
    expect([for (final c in CostDraft.fromJson(jsonDecode(kept)).changes) c.slot],
        ['outerUnit', 'roof']);
    e.dropChange('roof');
    await t.pumpAndSettle();
    final one = prefs.getString(e.priceDraftKey)!;

    await t.pumpWidget(const SizedBox());
    e = await open(t, kept: {'cost_draft_project': one});
    expect([for (final c in e.priceDraft.changes) c.slot], ['outerUnit']);
    e.dropDraft();
    await t.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getString(e.priceDraftKey),
        isNull);
  });

  testWidgets('choosing what the house already has is no change', (t) async {
    final e = await open(t);
    e.tryChange(DraftChange.choice(
        'outerUnit', e.history.present.extras.cost.outerUnit));
    await t.pumpAndSettle();
    expect(e.priceDraft.isEmpty, isTrue);
  });

  testWidgets('a draft kept as a plan leaves the house as it was', (t) async {
    final e = await open(t);
    final house = e.history.present;
    e.tryChange(seam);
    await t.pumpAndSettle();
    final sum = e.draftSumNow!;
    await t.runAsync(() => e.keepDraftAsPlan('B'));
    await t.pumpAndSettle();
    expect(identical(e.history.present, house), isTrue);
    expect(e.priceDraft.isEmpty, isTrue);
    final plan = e.costPlans!.single;
    expect(plan.name, 'B');
    expect(plan.total, closeTo(sum.after.total, 0.01));
    expect(plan.choices['roof'], 'seam');
  });
}
