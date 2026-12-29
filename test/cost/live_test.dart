import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/commands/drawn_wall_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;

/// E11: the money follows the wall under the finger, and one undo takes
/// both back.
void main() {
  late HouseEditorState editor;
  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                entry: ProjectEntry(
                    'project',
                    createKazakhTemplate(
                        '2026-11-17T00:00:00Z', () => 'id${n++}')),
                store: ProjectStore(fileSystem: MemoryFiles()),
                initialTab: 'plan'))));
    await t.pumpAndSettle();
    editor = t.state<HouseEditorState>(find.byType(HouseEditor));
    final living =
        editor.floor.rooms.firstWhere((r) => r.type == RoomType.living);
    editor.update(() => editor.selectedRoomId = living.id);
    await t.pumpAndSettle();
  }

  /// The grip of the living room's left side, on the screen.
  Offset grip() {
    final line = editor.roomSides.firstWhere((l) => l.side == RoomSide.left);
    final box =
        editor.canvasKey.currentContext!.findRenderObject()! as RenderBox;
    final at = editor
        .interactionPainter()
        .point(line.pos.toDouble(), (line.from + line.to) / 2, box.size);
    return box.localToGlobal(at);
  }

  double priced(HouseDocument d) =>
      estimateCost(d, deriveHouse(d), currency: Currency.kzt).total;

  testWidgets('the figure follows the finger and ends as the house costs',
      (t) async {
    await open(t);
    final before = editor.history.present;
    final was = editor.estimate.total;
    expect(editor.dragCostText, isNull);
    final finger = await t.startGesture(grip());
    for (var i = 0; i < 12; i++) {
      await finger.moveBy(const Offset(-5, 0));
      await t.pump(const Duration(milliseconds: 30));
    }
    await t.pump(const Duration(milliseconds: 150));
    await t.pump();
    // Nothing is written yet, and the price tab says the difference.
    expect(editor.history.present, same(before));
    final preview = editor.spatialDocument!;
    final said = editor.dragCostText!;
    expect(find.text(said), findsOneWidget);
    expect(editor.dragCost, closeTo(priced(preview) - was, .001));
    await finger.up();
    await t.pumpAndSettle();
    expect(editor.dragCostText, isNull);
    expect(editor.estimate.total - was, closeTo(editor.dragCost, .001));
    expect(editor.history.present, isNot(same(before)));
    editor.undo();
    await t.pumpAndSettle();
    expect(editor.history.canUndo, isFalse, reason: 'one drag, one step');
    expect(editor.estimate.total, was);
    editor.redo();
    await t.pumpAndSettle();
    expect(editor.estimate.total - was, closeTo(editor.dragCost, .001));
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('a second finger or leaving the page drops the drag', (t) async {
    await open(t);
    final before = editor.history.present;
    final one = await t.startGesture(grip());
    await one.moveBy(const Offset(-20, 0));
    await one.moveBy(const Offset(-20, 0));
    await t.pump(const Duration(milliseconds: 120));
    expect(editor.dragCostText, isNotNull);
    final two = await t.startGesture(grip() + const Offset(60, 80));
    await t.pump();
    expect(editor.dragCostText, isNull);
    await two.up();
    await one.up();
    await t.pumpAndSettle();
    expect(editor.history.present, same(before));

    final again = await t.startGesture(grip());
    await again.moveBy(const Offset(-20, 0));
    await again.moveBy(const Offset(-20, 0));
    await t.pump(const Duration(milliseconds: 20));
    await t.pumpWidget(const SizedBox.shrink());
    await again.up();
    await t.pumpAndSettle();
  });
}
