import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// The house as a price list: stages, products and walls that explain one
/// another.
void main() {
  var n = 0;
  String next() => 'q${n++}';
  final doc = createKazakhTemplate('2026-12-30T00:00:00Z', next);
  final derived = deriveHouse(doc);
  final e = estimateCost(doc, derived, currency: Currency.kzt);

  test('stages keep their numbers, moving in is the ninth', () {
    expect(stageNumber('prep'), 1);
    expect(stageNumber('roof'), 4);
    expect(stageNumber('finish'), 7);
    expect(stageNumber('handover'), 9);
  });

  test('by the building and by what it is made of, the total is one', () {
    expect(stageBudgets(e).values.fold(0.0, (s, v) => s + v),
        closeTo(e.total, 0.01));
    final made = costMakeup(e);
    final goods = quoteGoods(e).fold(0.0, (s, g) => s + g.total);
    expect(goods, closeTo(made.materials, 1));
    expect(goods + made.services + made.labour + made.reserve,
        closeTo(e.total, 1));
  });

  test('a product is the sum of where it goes', () {
    final bar = quoteGoods(e).firstWhere((g) => g.id == 'rebar/Ø12');
    expect(bar.count, 355);
    expect(bar.stages, ['found', 'walls', 'roof']);
    expect([for (final s in bar.stages) bar.at(s)!.count], [33, 33, 289]);
    expect(bar.parts, {'foundation', 'outerWalls', 'roof'});
    expect(bar.at('finish'), isNull);
  });

  group('the walls of the house', () {
    final outer = houseWalls(doc, derived, inner: false);
    final inner = houseWalls(doc, derived, inner: true);

    test('are its four sides, each whole', () {
      expect({for (final w in outer) w.side}, WallSide.values.toSet());
      expect(outer.every((w) => w.number == null), isTrue);
      final front = outer.firstWhere((w) => w.side == WallSide.front);
      // The front door is in it.
      expect(front.holes.map((h) => h.id), contains(doc.mainEntranceOpeningId));
      expect(front.length, 10000);
      expect(front.gross, 30);
      expect(front.open, closeTo(4.98, 1e-6));
      expect(front.net, closeTo(25.02, 1e-6));
    });

    test('share out the whole, piece by piece', () {
      for (final all in [outer, inner]) {
        expect(all.fold(0.0, (s, w) => s + w.share), closeTo(1, 1e-9));
      }
      expect([for (final w in outer) ...w.refs].length,
          exteriorWallShares(doc, derived).length);
    });

    test('take the blocks the shopping list starts from', () {
      for (final (walls, part) in [(outer, 'outerWalls'), (inner, 'innerWalls')]) {
        final laid = walls.fold(
            0,
            (s, w) =>
                s + houseWallCost(doc, derived, w, estimate: e).blocks);
        final list = e.purchases
            .where((c) =>
                c.line.key == 'blockAerated' && c.line.parts.containsKey(part))
            .fold(0.0, (s, c) => s + (c.line.parts[part] ?? 0));
        // The parapet stands over the walls and is no wall of them.
        final t = structuralThickness(doc);
        final parapet = part != 'outerWalls'
            ? 0.0
            : (outlineLength(derived.floors.last.base) - 4 * t) *
                (doc.roof.parapetHeight! - doc.defaults.slabThickness) *
                t /
                1e9 *
                piecesPerM3(
                    MasonryUnit.aerated,
                    doc.extras.cost.details.block(MasonryUnit.aerated),
                    t);
        expect(laid, (list - parapet).round(), reason: part);
      }
    });

    test('a two-storey house has its sides on every floor', () {
      final two = createTemplate('two', '2026-12-30T00:00:00Z', next);
      final d = deriveHouse(two);
      final all = houseWalls(two, d, inner: false);
      expect({for (final w in all) w.floor}.length, two.floors.length);
      expect(all.fold(0.0, (s, w) => s + w.share), closeTo(1, 1e-9));
      // No two walls of a floor are called the same.
      final names = {for (final w in all) (w.floor, w.side, w.number)};
      expect(names.length, all.length);
    });
  });

  group('a change', () {
    test('is the same by stage and by total, the reserve in it', () {
      final then = withChoice(doc, 'outerUnit', MasonryUnit.brick);
      final b = estimateCost(then, derived, currency: Currency.kzt);
      final c = quoteChange(e, b);
      expect(c.delta, closeTo(b.total - e.total, 1e-6));
      expect(c.stages.fold(0.0, (s, x) => s + x.$2), closeTo(c.delta, 0.01));
      expect(c.stages.first.$1, 'walls');
      expect(c.goods.any((g) => g.key == 'brick' && g.count > 0), isTrue);
      expect(c.goods.any((g) => g.key == 'blockAerated' && g.count < 0), isTrue);
    });

    test('a window of another size is one line, not two', () {
      final w = [
        for (final f in doc.floors)
          for (final o in f.openings)
            if (o.kind == OpeningKind.window) o
      ].reduce((a, b) => a.width > b.width ? a : b);
      final r = executeCommand(
          extractDesignState(doc),
          DesignCommand('ResizeOpening', {'openingId': w.id, 'width': 2700}),
          CommandContext(newId: next, now: () => '2026-12-30'));
      final then = composeDocument(doc.meta, (r as Applied).newState);
      final b = estimateCost(then, deriveHouse(then), currency: Currency.kzt);
      final swapped =
          quoteChange(e, b).goods.where((g) => g.key == 'window').toList();
      expect(swapped.length, 1);
      expect(swapped.single.swapped, isTrue);
      expect(swapped.single.now, startsWith('2700'));
      expect(swapped.single.count, 0);
    });

    test('nothing changed is nothing said', () {
      final c = quoteChange(e, e);
      expect(c.delta, 0);
      expect(c.stages, isEmpty);
      expect(c.goods, isEmpty);
    });
  });
}
