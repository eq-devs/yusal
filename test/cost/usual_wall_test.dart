import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/usual_wall.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';

/// What walls are laid from by default follows the prices of the city, and
/// only prices of the city itself.
void main() {
  var n = 0;
  String id() => 'u${n++}';
  const at = '2026-12-30T00:00:00Z';
  final house = createKazakhTemplate(at, id);
  HouseDocument run(HouseDocument d, Map<String, dynamic> a) {
    final r = executeCommand(extractDesignState(d), DesignCommand('SetCost', a),
        CommandContext(newId: id, now: () => at));
    if (r is Rejected) throw StateError(r.message);
    return composeDocument(d.meta, (r as Applied).newState);
  }

  final placed = run(house, {'region': 'aktau'});

  PriceBook book(Map<String, (int, bool)> prices) =>
      PriceBook(region: 'aktau', currency: Currency.kzt, prices: {
        for (final e in prices.entries)
          e.key: PriceQuote(e.value.$1,
              source: 'team', date: '2026-12-01', regional: e.value.$2)
      });
  UsualWall? of(PriceBook? b, [HouseDocument? d]) {
    final doc = d ?? placed;
    return usualWall(doc, deriveHouse(doc), b);
  }

  test('where brick is far cheaper the walls are of brick, warmth counted', () {
    final wall = of(book({'brick': (8, true), 'blockAerated': (60000, true)}))!;
    expect(wall.unit, MasonryUnit.brick);
    expect(wall.extra, greaterThan(0));
  });

  test('where brick costs twelve times as much it is never the usual', () {
    expect(
        of(book({'brick': (1200, true), 'blockAerated': (30000, true)}))!.unit,
        MasonryUnit.aerated);
  });

  test('a price that is not of the city decides nothing', () {
    for (final b in [
      {'brick': (8, false), 'blockAerated': (60000, true)},
      {'brick': (8, true), 'blockAerated': (60000, false)},
      {'brick': (8, true)},
      // The country's price of the whole wall is what the estimate takes.
      {
        'brick': (8, true),
        'masonry_brick': (900, false),
        'blockAerated': (60000, true)
      },
      <String, (int, bool)>{},
    ]) {
      expect(of(book(b))!.unit, MasonryUnit.aerated, reason: '$b');
    }
    expect(of(null)!.unit, MasonryUnit.aerated);
  });

  test('a small difference changes nothing', () {
    // The price of a brick at which the two walls cost the same, then a
    // little under it.
    double total(int brick) {
      final d = withChoice(withChoice(placed, 'outerUnit', MasonryUnit.brick),
          'innerUnit', MasonryUnit.brick);
      return estimateCost(d, deriveHouse(d),
              currency: Currency.kzt,
              book:
                  book({'brick': (brick, true), 'blockAerated': (60000, true)}))
          .total;
    }

    final aerated = estimateCost(placed, deriveHouse(placed),
        currency: Currency.kzt,
        book: book({'blockAerated': (60000, true)})).total;
    var even = 200;
    while (total(even) > aerated) {
      even--;
    }
    expect(even, inExclusiveRange(1, 200));
    expect(
        of(book({'brick': (even, true), 'blockAerated': (60000, true)}))!.unit,
        MasonryUnit.aerated);
  });

  test('blocks that want an engineer in two storeys are not the usual', () {
    final prices =
        book({'blockCinder': (10, true), 'blockAerated': (60000, true)});
    expect(of(prices)!.unit, MasonryUnit.cinder);
    final two = run(createTemplate('two', at, id), {'region': 'aktau'});
    expect(of(prices, two)!.unit, MasonryUnit.aerated);
  });

  test('what the person chose, priced or bought stays', () {
    final cheap = book({'brick': (8, true), 'blockAerated': (60000, true)});
    expect(of(cheap, run(placed, {'outerUnit': MasonryUnit.cinder})), isNull);
    // Chosen, then chosen back: still theirs.
    expect(
        of(
            cheap,
            run(run(placed, {'outerUnit': MasonryUnit.cinder}),
                {'outerUnit': MasonryUnit.aerated})),
        isNull);
    expect(of(cheap, run(placed, {'priceKey': 'blockAerated', 'price': 50000})),
        isNull);
    // A design from before anyone recorded who chose.
    final old = withChoice(placed, 'outerUnit', MasonryUnit.brick);
    expect(old.extras.cost.unitsBy, isNull);
    expect(of(cheap, old), isNull);
  });

  test('the region is asked again in the next city; who chose is kept', () {
    final usual = run(placed, {
      'outerUnit': MasonryUnit.brick,
      'innerUnit': MasonryUnit.brick,
      'usualUnit': true
    });
    expect(usual.extras.cost.unitsBy, UnitsBy.region);
    final back = loadHouse(utf8.encode(encodeHouse(usual))).document!;
    expect(back.extras.cost.unitsBy, UnitsBy.region);
    expect(back.extras.cost.outerUnit, MasonryUnit.brick);
    expect(of(book({'brick': (1200, true)}), usual)!.unit, MasonryUnit.aerated);
    expect(run(usual, {'innerUnit': MasonryUnit.cinder}).extras.cost.unitsBy,
        UnitsBy.person);
  });

  test("the list says which prices are the region's own, frozen or not", () {
    final b = priceBookFromJson({
      'region': 'aktau',
      'currency': 'kzt',
      'prices': {
        'brick': {'price': 600, 'source': 'team', 'regional': true},
        'concrete': {'price': 32500, 'source': 'stat'},
      }
    });
    expect(b.prices['brick']!.regional, isTrue);
    expect(b.prices['concrete']!.regional, isFalse);
    expect(priceBookFromJson(freezePriceBook(b)).prices['brick']?.regional,
        isTrue);
  });
}
