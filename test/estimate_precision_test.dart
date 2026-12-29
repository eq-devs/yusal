import 'dart:convert';

import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/geometry/opening_fit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

void main() {
  var n = 0;
  String next() => 'ch${n++}';
  final ctx = CommandContext(newId: next, now: () => '2026-12-25T00:00:00Z');

  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> a) {
    final r = executeCommand(extractDesignState(doc), DesignCommand(kind, a), ctx);
    expect(r, isA<Applied>(), reason: '$kind: ${r is Rejected ? r.message : r}');
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  CostEstimate cost(HouseDocument doc) =>
      estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);

  test('nearest free interval, integer start, exact fit, and no room', () {
    expect(openingFits(5000, 1000, 2700, [(2000, 3000)]), [3500, 1500]);
    expect(openingFits(4000, 1000, 2000, [(0, 1500), (2500, 4000)]), [2000]);
    expect(openingFits(4000, 1001, 2000, [(0, 1500), (2500, 4000)]), isEmpty);
    expect(openingFits(3000, 901, 0, [(-20, 120.3)]), [571.5]);
    expect(openingFits(3000, 1000, 1200, [(0, 1880), (1200, 2500)]), isEmpty);
  });

  test('a separately priced lintel displaces masonry above the opening', () {
    final initial = createHouse(
        name: 'A', width: 10000, depth: 8000, columns: 1, rows: 1,
        initialRoom: true, timestamp: ctx.now(), newId: next);
    final wall = deriveHouse(initial).floors.first.base.wallSegments
        .firstWhere((w) => w.kind == 'exterior');
    final doc = run(initial, 'AddOpening', {
      'floorId': initial.floors.first.id,
      'anchor': wall.ref.anchor,
      'kind': OpeningKind.door,
      'tapT': 3000,
      'centerAtTap': true,
    });
    final door = doc.floors.first.openings.last;
    final st = structureTakeoff(doc, deriveHouse(doc));
    expect(st.outerDisplaced, greaterThan(0));
    expect(st.outerDisplaced, lessThanOrEqualTo(st.lintelVolume));
    double volume(HouseDocument d) =>
        cost(d).lines.singleWhere((l) => l.key == 'masonryExt').quantity;
    expect(volume(initial) - volume(doc),
        closeTo((door.width * door.height * structuralThickness(doc) +
            st.outerDisplaced) / 1e9, 1e-6));
    expect(cost(doc).lines.singleWhere((l) => l.key == 'lintel').quantity,
        st.lintelLength / 1000);
  });

  for (final byWork in [true, false]) {
    test('installed price, reload and reset, labourByWork=$byWork', () {
      final initial = createTemplate('three', ctx.now(), next);
      final supply = run(initial, 'SetCost', {
        'currency': Currency.kzt, 'priceKey': 'masonryExt', 'price': 29000,
        'labourByWork': byWork, 'labourKey': 'masonryExt', 'labourPrice': 8000,
        'labourPct': 35, 'contingencyPct': 10,
      });
      final bundled = run(supply, 'SetCost', {
        'priceKey': 'masonryExt', 'price': 29000, 'includesLabour': true,
      });
      final saved = loadHouse(utf8.encode(encodeHouse(bundled))).document!;
      final old = cost(supply);
      final after = cost(saved);
      CostLine wall(CostEstimate e) =>
          e.lines.singleWhere((l) => l.key == 'masonryExt');
      expect(old.lineLabour(wall(old)), greaterThan(0));
      expect(after.lineLabour(wall(after)), 0);
      // The contractor brings the blocks too, so some lorries go.
      double delivery(CostEstimate e) =>
          e.lines.singleWhere((l) => l.key == 'delivery').total;
      final lorries = delivery(old) - delivery(after);
      expect(lorries, greaterThan(0));
      expect(old.materials - after.materials, closeTo(lorries, 0.01));
      expect(old.total - after.total,
          closeTo((old.lineLabour(wall(old)) + lorries) * 1.1, 0.01));
      final split = costBreakdown(saved, deriveHouse(saved));
      expect(split.parts.fold(0.0, (s, p) => s + p.budget) + after.contingency,
          closeTo(after.total, 0.01));
      final reset = run(saved, 'SetCost', {'resetPrices': true});
      expect(reset.extras.cost.installedPrices, isEmpty);
      // A currency switch cannot silently discard a quoted labour rate.
      expect(executeCommand(extractDesignState(saved),
          DesignCommand('SetCost', {'currency': Currency.cny}), ctx),
          isA<Rejected>());
      final cleared = run(saved, 'SetCost',
          {'labourKey': 'masonryExt', 'labourPrice': null});
      final switched = run(cleared, 'SetCost', {'currency': Currency.cny});
      expect(switched.extras.cost.installedPrices, isEmpty);
      expect(switched.extras.cost.labourPrices, isEmpty);
    });
  }

  test('a live price book cannot leak across regions', () {
    final doc = run(createTemplate('three', ctx.now(), next), 'SetCost',
        {'region': 'almaty', 'currency': Currency.kzt});
    int price(String region) =>
        estimateCost(doc, deriveHouse(doc), book: PriceBook(
            region: region, currency: Currency.kzt,
            prices: const {'concrete': PriceQuote(12345)}))
        .lines.singleWhere((l) => l.key == 'concrete').price;
    expect(price('almaty'), 12345);
    expect(price('astana'), isNot(12345));
  });

  test('only unbundled lots attract additional labour', () {
    const l = CostLine(key: 'rebar', stage: 'found', quantity: 3, unit: 't',
        price: 400000, fixedTotal: 1180000, labourRate: 60000,
        labourBase: 780000, labourQuantity: 2);
    // Nobody has a rate for this one.
    const none = CostLine(key: 'rebar', stage: 'found', quantity: 3, unit: 't',
        price: 400000, fixedTotal: 1180000,
        labourBase: 780000, labourQuantity: 2);
    double labour(CostLine l) => CostEstimate(
        currency: Currency.kzt, lines: [l], labourPct: 30,
        contingencyPct: 0, buildingArea: 60).labour;
    expect(labour(l), 120000);
    expect(labour(none), 234000);
  });
}
