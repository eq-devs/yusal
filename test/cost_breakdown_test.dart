import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

void main() {
  var n = 0;
  String next() => 'cb${n++}';
  const stamp = '2026-12-03T00:00:00Z';
  HouseDocument kz() => createKazakhTemplate(stamp, next);
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final result = executeCommand(
        extractDesignState(doc),
        DesignCommand(kind, args),
        CommandContext(newId: next, now: () => stamp));
    expect(result, isA<Applied>(),
        reason: result is Rejected ? result.message : kind);
    return composeDocument(doc.meta, (result as Applied).newState);
  }

  test('the parts add up to the estimate and to the shopping list', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final b = costBreakdown(doc, derived);
    final e = b.estimate;
    expect(b.parts.fold(0.0, (s, p) => s + p.budget),
        closeTo(e.materials + e.labour, 1e-3));
    final list = e.purchases;
    final rows = b.parts
        .expand((p) => p.rows)
        .fold(0.0, (s, r) => s + r.amount);
    // A product's sum is rounded to a tenge on the list, not in the parts:
    // each may differ by half of one.
    for (final m in list) {
      final inParts = b.parts
          .expand((p) => p.rows)
          .where((r) => r.key == m.line.key)
          .fold(0.0, (s, r) => s + r.amount);
      final listed =
          list.where((o) => o.line.key == m.line.key).toList();
      expect(inParts,
          closeTo(listed.fold(0.0, (s, o) => s + o.total), listed.length / 2),
          reason: m.key);
    }
    expect(rows,
        closeTo(list.fold(0.0, (s, m) => s + m.total), list.length / 2));
    final names = b.parts.map((p) => p.part).toList();
    for (final p in ['foundation', 'outerWalls', 'innerWalls', 'roof']) {
      expect(names, contains(p));
    }
    // Every part is in the order of the house.
    expect(names, [
      for (final p in costParts)
        if (names.contains(p)) p
    ]);
  });

  test('each part leads with its main material', () {
    final doc = run(kz(), 'SetCost', {'outerUnit': MasonryUnit.brick});
    final b = costBreakdown(doc, deriveHouse(doc));
    expect(b.of('outerWalls')!.rows.first.key, 'brick');
    expect(b.of('innerWalls')!.rows.first.key,
        {MasonryUnit.aerated: 'blockAerated', MasonryUnit.brick: 'brick',
            MasonryUnit.cinder: 'blockCinder'}[doc.extras.cost.innerUnit]);
    expect(b.of('foundation')!.rows.first.key, anyOf('concrete', 'cement'));
  });

  test('materials the family has lower the spend, never the total', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final before = costBreakdown(doc, derived);
    final key = before.of('foundation')!.rows.first.key;
    final had = run(doc, 'SetCost', {'ownedKey': key});
    expect(had.extras.cost.owned, [key]);
    final after = costBreakdown(had, derived);
    expect(after.estimate.total, before.estimate.total);
    expect(after.owned, {key});
    expect(after.ownedAmount, greaterThan(0));
    expect(after.purchase + after.ownedAmount,
        closeTo(before.purchase, 1e-6));
    final f = after.of('foundation')!;
    expect(after.toBuy(f), lessThan(before.toBuy(before.of('foundation')!)));
    // Taken back, and kept through a save.
    final back = run(had, 'SetCost', {'ownedKey': key, 'owned': false});
    expect(back.extras.cost.owned, isEmpty);
    final json = had.extras.cost.toJson();
    expect(json['owned'], [key]);
  });

  test('a lived-in attic is a part of its own', () {
    final doc = kz();
    final e = estimateCost(doc, deriveHouse(doc));
    for (final l in e.lines) {
      final p = partOfLine(l, attic: true);
      expect(costParts, contains(p));
      if (l.key == 'atticIns') expect(p, 'attic');
      if (l.key == 'masonryInt') expect(p, 'innerWalls');
      if (l.key == 'chimney') expect(p, 'chimney');
    }
  });

  test('inner walls: shares add up and a wall can change its unit', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final shares = innerWallShares(doc, derived);
    expect(shares, isNotEmpty);
    expect(shares.fold(0.0, (s, w) => s + w.share), closeTo(1, 1e-9));
    final total = masonryVolumes(doc, wallTakeoff(doc, derived),
            structureTakeoff(doc, derived))
        .interior;
    final costs = [for (final s in shares) wallCost(doc, derived, s.ref)!];
    expect(costs.fold(0.0, (s, c) => s + c.masonry), closeTo(total, 1e-6));
    final c = costs.first;
    expect(c.wall.inner, true);
    expect(c.unit, doc.extras.cost.innerUnit);
    expect(c.masonryBudget?.key, 'masonryInt');
    expect(c.materials.any((m) => m.key == 'insulation'), false);
    final swaps = unitSwaps(doc, derived, c.wall.ref);
    expect(swaps.map((s) => s.unit),
        [MasonryUnit.aerated, MasonryUnit.brick, MasonryUnit.cinder]);
    final other =
        swaps.firstWhere((s) => s.unit != doc.extras.cost.innerUnit);
    final changed = run(doc, 'SetCost', {'innerUnit': other.unit});
    final again = deriveHouse(changed);
    expect(estimateCost(changed, again, currency: Currency.kzt).total, closeTo(other.houseTotal, 1));
    expect(wallCost(changed, again, c.wall.ref)!.unit, other.unit);
  });
}
