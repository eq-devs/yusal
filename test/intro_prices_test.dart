import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/design_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/me/pages/intro/house.dart';
import 'package:yusal/features/me/pages/intro/pieces.dart';
import 'package:yusal/features/me/pages/intro/prices.dart';

/// The sums of the intro's demo house, and the figure that shows them.
void main() {
  int sum({required bool block, required bool extended}) => [
        for (final part in housePrices(block, 0, extended: extended)) part.$5
      ].fold(0, (a, b) => a + b);

  test('the parts add up to the price the walls reached', () {
    for (final extended in [false, true]) {
      expect(sum(block: false, extended: extended),
          DemoHouse.price(5, extended: extended));
    }
  });

  /// Two rooms, a window in every outside wall and a door between them, as
  /// the model shows: an empty shell would cost a sixth less.
  num real(int width) {
    var n = 0;
    String id() => 'd${n++}';
    var doc = createHouse(
        name: 'demo',
        width: width,
        depth: 6000,
        columns: 2,
        rows: 1,
        timestamp: '2026-12-31T00:00:00Z',
        newId: id);
    final floor = doc.floors.first.id;
    doc = paintCells(doc, floor, [const Cell(0, 0)], RoomType.living, id);
    doc = paintCells(doc, floor, [const Cell(1, 0)], RoomType.bedroom, id);
    for (final w in deriveFloorBase(doc, floor).wallSegments) {
      doc = executeDocumentCommand(
              doc,
              'AddOpening',
              {
                'floorId': floor,
                'anchor': w.ref.anchor,
                'kind': w.kind == 'exterior'
                    ? OpeningKind.window
                    : OpeningKind.door,
                'centerAtTap': true,
                'tapT': 1500
              },
              id)
          .document!;
    }
    expect(doc.floors.first.openings, hasLength(7));
    return estimateCost(doc, deriveHouse(doc), currency: Currency.kzt).total;
  }

  test('the example costs what the app would say of such a house', () {
    // 48 m2 before the voice adds its room, 60 m2 after.
    final small = real(8000);
    expect(DemoHouse.price(5), closeTo(small, small * .1));
    final large = real(10000);
    expect(DemoHouse.price(5, extended: true), closeTo(large, large * .1));
  });

  test('blocks change the price of the walls and nothing else', () {
    final brick = housePrices(false, 0);
    final block = housePrices(true, 0);
    for (var i = 0; i < brick.length; i++) {
      expect(block[i].$5 == brick[i].$5, i != 3);
    }
  });

  testWidgets('a figure rolls from one sum to the next and rests on it',
      (t) async {
    Future<void> show(double at) => t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: RollingFigure(from: '12', to: '13', t: at))));
    await show(.2);
    // Only the changed digit moves: both are there on the way.
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await show(1);
    expect(find.text('2'), findsNothing);
    expect(find.text('3'), findsOneWidget);
  });
}
