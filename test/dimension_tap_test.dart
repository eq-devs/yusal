import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';

/// T27 (D13): a size figure opens only from the figure itself, not from
/// the blank band beside the drawing that the dimension line runs through.
void main() {
  var n = 0;
  final doc = createHouse(
      name: 'D',
      width: 12000,
      depth: 10000,
      columns: 1,
      rows: 1,
      initialRoom: true,
      timestamp: '2026-12-25T00:00:00Z',
      newId: () => 'd${n++}');
  final painter = FloorPlanPainter(deriveFloorBase(doc, doc.floors.first.id),
      const {}, const {});
  const size = Size(390, 600);

  test('the figure answers, the line beside it does not', () {
    final overall = painter
        .dimensionSpans(size)
        .firstWhere((s) => s.labelled && s.overall && s.horizontal);
    expect(painter.dimensionAt(overall.label, size)?.sameAs(overall), isTrue);
    // A quarter of the way along the line, far from the figure: blank.
    final aside = Offset.lerp(overall.from, overall.to, 0.2)!;
    expect(painter.dimensionAt(aside, size), isNull);
  });
}
