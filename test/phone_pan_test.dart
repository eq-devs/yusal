import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'storage_test.dart' show MemoryFiles;

/// T26 on a phone: the sample house, nothing picked, one finger laid on the
/// living room's top window and dragged slowly down and right, as
/// `adb shell input swipe 664 716 864 994 900` does on a 1080×2400 screen.
/// Before T29 and T26 the window left its wall for the wall at the finger.
void main() {
  Future<void> drag(WidgetTester t, {required Duration hold}) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    t.view.padding = const FakeViewPadding(top: 63, bottom: 63);
    t.view.viewPadding = const FakeViewPadding(top: 63, bottom: 63);
    addTearDown(t.view.reset);
    var n = 0;
    final doc = createKazakhTemplate('2026-12-25T00:00:00Z', () => 'p${n++}');
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pump(const Duration(seconds: 1));
    });
    final canvas = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is FloorPlanPainter);
    final painter = t.widget<CustomPaint>(canvas.first).painter!
        as FloorPlanPainter;
    Offset at(double x, double y) =>
        t.getTopLeft(canvas.first) + painter.point(x, y, t.getSize(canvas.first));
    final openings = deriveHouse(doc).floors.first.openings;
    final window = openings.firstWhere((o) =>
        o.opening is WindowOpening && o.axis.pos == 13000 && o.start > 4200);
    final from = at((window.start + window.end) / 2, window.axis.pos.toDouble());
    final g = await t.startGesture(from);
    await t.pump(hold);
    const steps = 112;
    for (var i = 1; i <= steps; i++) {
      await g.moveTo(from +
          Offset(200 / 2.625 * i / steps, 278 / 2.625 * i / steps));
      await t.pump(const Duration(milliseconds: 8));
    }
    await g.up();
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 2));
    final saved = await store.openProject(id);
    final after = deriveHouse(saved).floors.first.openings;
    expect(
        after.map((o) => (o.opening.id, o.axis.id, o.start)).toSet(),
        openings.map((o) => (o.opening.id, o.axis.id, o.start)).toSet(),
        reason: 'no door or window moves');
  }

  testWidgets('T26: a slow drag from a window on a phone leaves it in place',
      (t) => drag(t, hold: const Duration(milliseconds: 20)));

  testWidgets('T26: a press, then a drag, from a window leaves it in place',
      (t) => drag(t, hold: const Duration(milliseconds: 700)));
}
