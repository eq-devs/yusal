import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_timber.dart';
import 'package:yusal/features/editor/engine/core/analysis/savings.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// Ways to pay less (7.3 E of the plan): each worked out for the whole
/// house, none by losing a price.
void main() {
  var n = 0;
  String next() => 's${n++}';
  const stamp = '2026-12-28T00:00:00Z';
  HouseDocument run(HouseDocument d, String kind, Map<String, dynamic> a) {
    final r = executeCommand(extractDesignState(d), DesignCommand(kind, a),
        CommandContext(newId: next, now: () => stamp));
    if (r is Rejected) throw StateError('$kind: ${r.message}');
    return composeDocument(d.meta, (r as Applied).newState);
  }

  CostEstimate cost(HouseDocument d) =>
      estimateCost(d, deriveHouse(d), currency: Currency.kzt);
  final gable = run(createKazakhTemplate(stamp, next), 'SetRoof', {
    'roof': {'type': 'gable', 'ridgeDir': 'H', 'pitchDeg': 30, 'overhang': 500}
  });
  List<Saving> savings(HouseDocument d) {
    final g = deriveHouse(d);
    final e = cost(d);
    return findSavings(d, g, e,
        choices: costChoices(d, g, estimate: e),
        // All stages together, as the page asks for it.
        need: (c) => offerNeed(
            c, e.purchases, SiteLedger.of(d.extras.cost.details.events)),
        today: '2026-12-28');
  }

  MaterialCost bar(CostEstimate e, String size) => e.purchases
      .firstWhere((c) => c.line.key == 'rebar' && c.line.detail == size);
  Map<String, dynamic> quote(MaterialCost c, int price,
          {int? delivery = 0, String until = '2027-01-31', bool? tax = true}) =>
      Offer(
              id: next(),
              vendor: 'A',
              item: c.line.key,
              detail: c.line.detail,
              unit: c.unit,
              prices: {0: price},
              delivery: delivery,
              taxIncluded: tax,
              validUntil: until)
          .toJson();
  HouseDocument offered(List<Map<String, dynamic>> offers) =>
      run(gable, 'SetCostDetails', {
        'details': {'offers': offers}
      });
  HouseDocument take(HouseDocument d, Saving s) =>
      s.commands.fold(d, (d, c) => run(d, c.$1, c.$2));

  test('a cheaper quote is offered, and taking it saves what was said', () {
    final c = bar(cost(gable), 'Ø12');
    final d = offered([quote(c, (c.price! * .8).round())]);
    // Written down, a quote changes nothing by itself.
    expect(cost(d).total, cost(gable).total);
    final s = savings(d).firstWhere((s) => s.kind == SavingKind.offer);
    expect(s.product!.line.detail, 'Ø12');
    final after = cost(take(d, s));
    expect(after.total - cost(d).total, closeTo(s.delta, .5));
    expect(s.delta, lessThan(0));
    // The price is that of this size alone.
    expect(bar(after, 'Ø12').price, (c.price! * .8).round());
    expect(bar(after, 'Ø12').source, PriceSource.own);
    expect(bar(after, 'Ø8').price, bar(cost(gable), 'Ø8').price);
    // Taken, it is no saving any more.
    expect(
        savings(take(d, s)).where((s) => s.kind == SavingKind.offer), isEmpty);
  });

  test('a quote out of date, unclear or dearer once brought is not offered',
      () {
    final c = bar(cost(gable), 'Ø12');
    final low = (c.price! * .8).round();
    for (final q in [
      quote(c, low, until: '2026-12-01'),
      quote(c, low, delivery: null),
      quote(c, low, tax: null),
      quote(c, low, delivery: 100000000),
      {...quote(c, low), 'minimum': (c.quantity * 300).ceil()},
      // Dearer by more than the lorry it saves.
      quote(c, (c.price! * 1.2).round()),
    ]) {
      expect(savings(offered([q])).where((s) => s.kind == SavingKind.offer),
          isEmpty);
    }
  });

  test('a board length is offered only if every piece can still be cut', () {
    for (final stock in [6000, 3000, 5000]) {
      final d = run(gable, 'SetCostDetails', {
        'details': {
          'timber': {'stock': stock}
        }
      });
      final now = roofTimber(d)!.impossible;
      for (final s in savings(d).where((s) => s.kind == SavingKind.stock)) {
        final after = take(d, s);
        expect(s.from, stock);
        expect(roofTimber(after)!.impossible, lessThanOrEqualTo(now));
        expect(cost(after).total - cost(d).total, closeTo(s.delta, .5));
      }
    }
  });

  test('what leaves the house as it is comes first; each saves alone', () {
    final c = bar(cost(gable), 'Ø12');
    final d = offered([quote(c, (c.price! * .9).round())]);
    final list = savings(d);
    final kinds = [for (final s in list) s.kind == SavingKind.choice];
    expect(kinds, [...kinds]..sort((a, b) => (a ? 1 : 0) - (b ? 1 : 0)));
    expect(kinds, contains(true));
    for (final s in list) {
      final after = cost(take(d, s));
      expect(after.total - cost(d).total,
          closeTo(s.delta - (s.offer?.offer.delivery ?? 0), .5));
      expect(after.missing.length, lessThanOrEqualTo(cost(d).missing.length));
    }
  });

  test('a price for one size is lost with the quality it was for', () {
    var d = run(gable, 'SetCostDetails', {
      'details': {
        'timber': {'quality': timberQualities.first}
      }
    });
    d = run(d, 'SetCost', {'priceKey': 'timber/50×150', 'price': 99000});
    expect(d.extras.cost.prices, contains('timber/50×150'));
    final again = composeDocument(d.meta, extractDesignState(d));
    expect(again.extras.cost.prices['timber/50×150'], 99000);
    d = run(d, 'SetCostDetails', {
      'details': {
        'timber': {'quality': timberQualities.last}
      }
    });
    expect(d.extras.cost.prices, isNot(contains('timber/50×150')));
  });
}
