import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

void main() {
  var n = 0;
  String next() => 'wc${n++}';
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

  WallShare windowed(List<WallShare> shares) =>
      shares.firstWhere((s) => s.openings > 0);

  test('outside walls share the house: shares and masonry add up', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final shares = exteriorWallShares(doc, derived);
    expect(shares, isNotEmpty);
    expect(shares.fold(0.0, (s, w) => s + w.share), closeTo(1, 1e-9));
    // The parapet stands over the walls and is no one wall's.
    final st = structureTakeoff(doc, derived);
    final total = masonryVolumes(doc, wallTakeoff(doc, derived), st).exterior -
        st.gableArea * structuralThickness(doc) / 1e9;
    final costs = [for (final s in shares) wallCost(doc, derived, s.ref)!];
    expect(costs.fold(0.0, (s, c) => s + c.masonry), closeTo(total, 1e-6));
    // Rounding each wall to whole pieces is off by at most half a piece
    // a wall.
    final pieces = costs.fold(0, (s, c) => s + c.pieces);
    final whole = masonryPieces(
        doc.extras.cost.outerUnit, total, structuralThickness(doc));
    expect((pieces - whole).abs(), lessThanOrEqualTo(costs.length / 2 + 1));
  });

  test('a wall with a window: net face and bricks as worked by hand', () {
    final doc = run(kz(), 'SetCost', {'outerUnit': MasonryUnit.brick});
    final derived = deriveHouse(doc);
    final shares = exteriorWallShares(doc, derived);
    final wall = windowed(shares);
    expect(wall.net,
        closeTo((wall.length * wall.height - wall.openings) / 1e6, 1e-9));
    final c = wallCost(doc, derived, wall.ref)!;
    expect(c.unit, MasonryUnit.brick);
    final m3 = wall.masonry;
    expect(c.pieces, (m3 * 394).round());
    expect(c.materials.first.key, 'brick',
        reason: 'the bricks come first, never folded away');
    expect(c.materials.first.quantity, c.pieces.toDouble());
    expect(c.materials.any((m) => m.key == 'mortar'), true);
    expect(c.materials.length, lessThanOrEqualTo(6));
  });

  test('aerated wall: groove bar as worked by hand', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final wall = windowed(exteriorWallShares(doc, derived));
    final c = wallCost(doc, derived, wall.ref)!;
    expect(c.unit, MasonryUnit.aerated);
    final rebar = c.materials
        .expand((m) => m.parts.isEmpty ? [m] : m.parts)
        .firstWhere((m) => m.key == 'rebar');
    // 2.5 m of Ø8 a square metre of masonry face, 0.395 kg a metre.
    final face = c.masonry / (structuralThickness(doc) / 1000);
    expect(rebar.quantity, closeTo(face * 2.5 * 0.00617 * 64, 1e-6));
    expect(rebar.quantity, lessThan(face * 2),
        reason: 'a few kilograms a square metre, not tonnes');
  });

  test('the masonry budget of all walls is the estimate line', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final e = estimateCost(doc, derived, currency: Currency.kzt);
    final line = e.lines.firstWhere((l) => l.key == 'masonryExt');
    final sum = exteriorWallShares(doc, derived).fold(0.0,
        (s, w) => s + wallCost(doc, derived, w.ref)!.masonryBudget!.amount);
    final gables = structureTakeoff(doc, derived).gableArea *
        structuralThickness(doc) /
        1e9;
    // What stands over the walls has its own part of every product.
    final above = line.kit.fold(0.0, (s, p) {
      final m = p.product.line;
      final byWall = m.elements.keys.any((k) => k.startsWith('wall:'));
      return s +
          p.amount *
              (byWall
                  ? (m.elements['gable'] ?? 0) / m.lines['masonryExt']!
                  : gables / line.quantity);
    });
    expect(gables, greaterThan(0));
    expect(sum + above, closeTo(line.total, line.total * 1e-9));
  });

  test('swapping the unit: pieces for this wall and the whole estimate', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final wall = windowed(exteriorWallShares(doc, derived));
    final swaps = unitSwaps(doc, derived, wall.ref);
    // Only what there is a price for: the rest would look like a saving.
    expect(swaps.map((s) => s.unit),
        [MasonryUnit.aerated, MasonryUnit.brick, MasonryUnit.cinder]);
    final now = swaps.firstWhere((s) => s.unit == doc.extras.cost.outerUnit);
    expect(
        now.houseTotal,
        closeTo(
            estimateCost(doc, derived, currency: Currency.kzt).total, 1e-6));
    final brick = swaps.firstWhere((s) => s.unit == MasonryUnit.brick);
    final applied = run(doc, 'SetCost', {'outerUnit': MasonryUnit.brick});
    expect(
        brick.houseTotal,
        closeTo(
            estimateCost(applied, deriveHouse(applied), currency: Currency.kzt)
                .total,
            1e-6),
        reason: 'the preview is what applying it gives');
    expect(brick.pieces,
        wallCost(applied, deriveHouse(applied), wall.ref)!.pieces);
  });

  test('an inner wall is costed as an inner wall', () {
    final doc = kz();
    final derived = deriveHouse(doc);
    final spec = doc.extras.foundation;
    final inner = derived.floors.first.base.wallSegments
        .where((s) => s.kind != 'exterior')
        .firstOrNull;
    if (inner != null) {
      expect(wallCost(doc, derived, inner.ref)?.wall.inner, isNot(false));
    }
    expect(wallsOf(derived.floors.first.base, spec), isNotEmpty);
  });

  test('a material without a price waits for a quote instead of costing 0', () {
    const m = WallMaterial(key: 'x', quantity: 3, unit: 'pcs');
    expect(m.awaitingQuote, true);
    expect(m.amount, 0);
    const priced =
        WallMaterial(key: 'y', quantity: 3, unit: 'pcs', price: 10, priced: 3);
    const group =
        WallMaterial(key: 'other', quantity: 0, unit: '', parts: [m, priced]);
    expect(group.awaitingQuote, true);
    expect(group.amount, 30);
  });
}
