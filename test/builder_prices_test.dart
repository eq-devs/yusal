import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/builder_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// What a builder's price stands for (P1-1 of the deep review). The builder
/// asks exactly what the app counts, so the house costs what it did before,
/// whichever way the price is meant.
void main() {
  var n = 0;
  final ids = CommandContext(newId: () => 'q${n++}', now: () => 'x');
  HouseDocument run(HouseDocument d, Map<String, dynamic> args) {
    final r = executeCommand(
        extractDesignState(d), DesignCommand('SetCost', args), ids);
    expect(r, isA<Applied>(), reason: '$args');
    return composeDocument(d.meta, (r as Applied).newState);
  }

  CostEstimate est(HouseDocument d) =>
      estimateCost(d, deriveHouse(d), currency: Currency.kzt);

  (HouseDocument, int) use(
      HouseDocument d, BuilderCovers covers, Map<String, int> prices) {
    final plan = builderPriceSteps(
        est(withoutFoldedPrices(d)), d.extras.cost, covers, prices);
    var out = d;
    for (final s in plan.steps) {
      out = run(out, s);
    }
    return (out, plan.used);
  }

  Map<String, int> asked(CostEstimate e, int Function(CostLine l) price) =>
      {for (final l in e.lines) l.key: price(l)}
        ..removeWhere((_, v) => v <= 0);

  HouseDocument template(String kind) =>
      createTemplate(kind, '2026-12-31T00:00:00Z', ids.newId);
  final three = template('three');
  final houses = {'three': three, 'five': template('five'), 'two': template('two')};

  /// The unit price is a whole number and packs are whole, so the same
  /// price a unit is not the same sum to the tenge.
  double near(CostEstimate e) => e.total * 0.005;

  test('the house of the report costs what it did', () {
    expect(est(three).total.round(), 22722884);
  });

  for (final MapEntry(key: name, value: house) in houses.entries) {
    final e = est(house);
    test('$name: materials only changes materials', () {
      final prices = asked(e, (l) => l.price);
      final (after, used) = use(house, BuilderCovers.materials, prices);
      expect(used, prices.length);
      expect(est(after).total, closeTo(e.total, near(e)));
      expect(est(after).labour, closeTo(e.labour, near(e)));
    });

    test('$name: labour and materials adds no labour of ours', () {
      final prices = asked(e, (l) => l.price + (l.service ? 0 : l.labourRate));
      final (after, used) = use(house, BuilderCovers.all, prices);
      final b = est(after);
      expect(b.total, closeTo(e.total, near(e)));
      expect(b.labour, 0);
      expect(used, prices.length);
    });

    test('$name: labour only keeps the materials', () {
      final prices = asked(
          e, (l) => serviceLines.contains(l.key) ? l.price : l.labourRate);
      final (after, used) = use(house, BuilderCovers.labour, prices);
      final b = est(after);
      expect(b.total, closeTo(e.total, 1));
      expect(b.materials, closeTo(e.materials, 1));
      expect(used, prices.length);
      // Twice the rate for the work is twice the labour, nothing else.
      final (dear, _) = use(house, BuilderCovers.labour, {
        for (final l in e.lines)
          if (!l.service && l.labourRate > 0) l.key: l.labourRate * 2
      });
      expect(est(dear).materials, closeTo(e.materials, 1));
      expect(est(dear).labour, closeTo(e.labour * 2, 1));
    });
  }

  test('an all-in price of one line reaches no other', () {
    final two = houses['two']!;
    final e = est(two);
    for (final key in ['concrete', 'rebar', 'xps', 'cable']) {
      final (after, _) = use(two, BuilderCovers.all, {key: 90000});
      final b = est(after);
      for (final l in e.lines) {
        if (l.key == key || l.key == 'delivery') continue;
        final now = b.lines.firstWhere((x) => x.key == l.key);
        // Whole packs shared by two lines are bought by one now.
        expect(now.total, closeTo(l.total, l.total * 0.02),
            reason: '$key → ${l.key}');
      }
      final line = b.lines.firstWhere((l) => l.key == key);
      expect(line.total, closeTo(line.quantity * 90000, 1));
    }
  });

  test('a floor priced without its screed keeps the screed', () {
    for (final covers in [BuilderCovers.materials, BuilderCovers.all]) {
      final (after, _) = use(three, covers, {'finishArea': 20000});
      final before = est(three).lines;
      final floor = before.firstWhere((l) => l.key == 'finishArea').quantity;
      final screed = before.firstWhere((l) => l.key == 'floorScreed');
      final line = est(after).lines.firstWhere((l) => l.key == 'finishArea');
      expect(line.total, closeTo(floor * 20000 + screed.total, floor));
    }
  });

  test('one builder after another: only the last price of a line counts', () {
    final e = est(three);
    final (allIn, _) = use(three, BuilderCovers.all, {'windows': 99000});
    final (labour, used) = use(allIn, BuilderCovers.labour, {'windows': 6000});
    expect(used, 1);
    expect(est(labour).total, closeTo(e.total, 1));
    final (materials, _) =
        use(allIn, BuilderCovers.materials, {'windows': 45000});
    expect(est(materials).total, closeTo(e.total, near(e)));
  });

  test('what the house does not have is left out and not counted', () {
    final (after, used) =
        use(three, BuilderCovers.materials, {'gone': 5, 'windows': 45000});
    expect(used, 1);
    expect(after.extras.cost.prices.keys, ['windows']);
  });

  test('the same offer taken twice is the same sum', () {
    for (final house in houses.values) {
      final e = est(house);
      for (final covers in BuilderCovers.values) {
        final prices = asked(
            e,
            (l) => switch (covers) {
                  BuilderCovers.materials => l.price,
                  BuilderCovers.all =>
                    l.price + (l.service ? 0 : l.labourRate),
                  BuilderCovers.labour =>
                    serviceLines.contains(l.key) ? l.price : l.labourRate,
                });
        final (once, _) = use(house, covers, prices);
        final (twice, used) = use(once, covers, prices);
        expect(est(twice).total, closeTo(est(once).total, 1),
            reason: covers.name);
        expect(used, prices.length, reason: covers.name);
        // A dearer offer before it leaves nothing of its materials.
        if (covers == BuilderCovers.all) {
          final (dear, _) =
              use(house, covers, {for (final k in prices.keys) k: 999999});
          expect(est(use(dear, covers, prices).$1).total,
              closeTo(est(once).total, 1));
        }
      }
    }
  });

  test('a floor offered without its screed keeps it the second time too', () {
    final (once, _) = use(three, BuilderCovers.all, {'finishArea': 20000});
    final (twice, _) = use(once, BuilderCovers.all, {'finishArea': 20000});
    expect(est(twice).total, closeTo(est(once).total, 1));
  });

  test('a screed priced without the floor over it counts', () {
    final area =
        est(three).lines.firstWhere((l) => l.key == 'floorScreed').quantity;
    for (final covers in [BuilderCovers.materials, BuilderCovers.all]) {
      final (after, used) = use(three, covers, {'floorScreed': 6000});
      expect(used, 1);
      expect(est(after).lines.firstWhere((l) => l.key == 'floorScreed').total,
          closeTo(area * 6000, 1));
    }
    // Laying it is in the rate of the finishing: nothing to put it against.
    final (_, used) = use(three, BuilderCovers.labour, {'floorScreed': 6000});
    expect(used, 0);
  });

  test('labour for one kind of floor leaves the other as it was', () {
    final two = houses['two']!;
    CostLine tiles(CostEstimate e) =>
        e.lines.firstWhere((l) => l.key == 'finishTileArea');
    final e = est(two);
    final (after, _) = use(two, BuilderCovers.labour, {'finishArea': 5000});
    final b = est(after);
    expect(b.lineLabour(tiles(b)), closeTo(e.lineLabour(tiles(e)), 1));
  });

  test('a price that changes nothing is not counted as used', () {
    final self = run(three, {'selfAll': true});
    final (after, used) =
        use(self, BuilderCovers.labour, {'windows': 6000, 'rebar': 90000});
    expect(used, 0);
    expect(est(after).total, closeTo(est(self).total, 1));

    final wall = deriveHouse(three)
        .floors
        .first
        .base
        .wallSegments
        .firstWhere((s) => s.kind == 'exterior')
        .ref;
    final r = executeCommand(
        extractDesignState(three),
        DesignCommand('SetCostDetails', {
          'details': {
            'walls': {
              '${wall.floorId}/${wall.carrierId}/${wall.startAxisId}/${wall.endAxisId}':
                  {'unit': 'brick'}
            }
          }
        }),
        ids);
    final mixed = composeDocument(three.meta, (r as Applied).newState);
    final (_, walls) = use(mixed, BuilderCovers.all, {'masonryExt': 60000});
    expect(walls, 0);
  });

  test('concrete with the work in it keeps the price of its pumping', () {
    final pumped = run(three, {'priceKey': 'concrete_pump', 'price': 3000});
    final m3 = est(pumped).lines.firstWhere((l) => l.key == 'concrete').quantity;
    const offer = {'concrete': 60000, 'concrete_pump': 4000};
    var house = pumped;
    for (var i = 0; i < 2; i++) {
      final (after, used) = use(house, BuilderCovers.all, offer);
      expect(used, 2);
      expect(
          est(after)
              .lines
              .where((l) => l.key.startsWith('concrete'))
              .fold(0.0, (s, l) => s + l.total),
          closeTo(m3 * 64000, 2));
      house = after;
    }
  });
}
