import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// T36 (E16): a 320-wide phone and a phone on its side, in Russian, the
/// longest of the four languages.
void main() {
  Future<HouseDocument> open(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    appLang = AppLang.ru;
    addTearDown(() => appLang = AppLang.zh);
    var n = 0;
    final doc = createKazakhTemplate('2026-12-25T00:00:00Z', () => 's${n++}');
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    return doc;
  }

  testWidgets('320 wide: the whole price, the panel title on one line',
      (t) async {
    await open(t, const Size(320, 568));
    expect(t.takeException(), isNull);
    // The price on the view switch is never cut short.
    final price = find.descendant(
        of: find.byKey(const ValueKey('quick-cost')),
        matching: find.byType(Text));
    final paragraph = t.renderObject<RenderParagraph>(price);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(
        paragraph.size.width,
        greaterThanOrEqualTo(
            paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5));
    await t.tap(find.byKey(const ValueKey('quick-furniture')));
    await t.pumpAndSettle();
    final title = find.text('Мебель', findRichText: true).first;
    expect(t.getSize(title).height, lessThan(20 * 2));
    expect(t.takeException(), isNull);
  });

  testWidgets('on its side: the card leaves half the plan, nothing spills',
      (t) async {
    final doc = await open(t, const Size(844, 390));
    expect(t.takeException(), isNull, reason: 'the bars fit');
    final canvas = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is FloorPlanPainter);
    final painter =
        t.widget<CustomPaint>(canvas.first).painter! as FloorPlanPainter;
    final room = deriveFloorBase(doc, doc.floors.first.id)
        .roomGeometry
        .expand((g) => g.clearRects)
        .reduce((a, b) => a.area >= b.area ? a : b);
    await t.tapAt(t.getTopLeft(canvas.first) +
        painter.point(
            room.left + 300, room.bottom + 300, t.getSize(canvas.first)));
    await t.pumpAndSettle();
    final card = find
        .ancestor(
            of: find.byKey(const Key('selection-grip')),
            matching: find.byType(Container))
        .first;
    expect(t.getSize(card).height,
        lessThanOrEqualTo(t.getSize(canvas.first).height / 2 + 1));
    expect(t.takeException(), isNull);
  });
}
