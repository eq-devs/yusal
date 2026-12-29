// One estimate read three ways: by part, by stage and as a list to buy.
// What one page shows has to be found again on the next.
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

import 'benchmark_houses_test.dart' show bounds, house;

HouseDocument with_(HouseDocument doc, String command, Map<String, Object?> a) {
  final done = executeCommand(extractDesignState(doc), DesignCommand(command, a),
      CommandContext(newId: () => 's', now: () => '2026-12-29T00:00:00Z'));
  if (done is! Applied) throw StateError('$command $a refused');
  return composeDocument(doc.meta, done.newState);
}

void main() {
  // Every benchmark house, built to each of the three states, hired and
  // by the family itself.
  final cases = <String, HouseDocument>{
    for (final name in bounds.keys)
      for (final scope in CostScope.values)
        for (final self in [false, true])
          '$name · ${scope.name}${self ? ' · self' : ''}': with_(
              with_(house(name), 'SetCostDetails', {
                'details': {'scope': scope.name}
              }),
              'SetCost',
              {'selfAll': self}),
  };

  for (final MapEntry(key: name, value: doc) in cases.entries) {
    test('$name: the four things add up to the total, stage by stage', () {
      final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
      final all = costMakeup(e);
      expect(all.total, closeTo(e.total, 1e-6));
      expect(all.reserve, e.contingency);
      expect(all.labour, closeTo(e.labour, 1e-6));
      expect(all.services, greaterThanOrEqualTo(0));
      // The materials are the shopping list, to the last unit of money.
      expect(all.materials, e.purchases.fold(0.0, (s, c) => s + c.total));

      var materials = 0.0;
      var services = 0.0;
      var labour = 0.0;
      var reserve = 0.0;
      for (final step in buildSteps(e)) {
        final costs = stageCosts[step.stage]!;
        final m = costMakeup(e, costs);
        // A stage's own figure is these four, and its materials are the
        // list narrowed to it.
        expect(m.total, closeTo(step.amount, 1e-6), reason: step.stage);
        expect(
            m.materials,
            e.purchases
                .where((c) => costs.contains(c.line.stage))
                .fold(0.0, (s, c) => s + c.total),
            reason: step.stage);
        materials += m.materials;
        services += m.services;
        labour += m.labour;
        reserve += m.reserve;
      }
      expect(materials, all.materials);
      expect(services, closeTo(all.services, 1e-6));
      expect(labour, closeTo(all.labour, 1e-6));
      expect(reserve, closeTo(all.reserve, 1e-6));
    });

    test('$name: the parts and the reserve are the same total', () {
      final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
      final split = costBreakdown(doc, deriveHouse(doc), estimate: e);
      final all = costMakeup(e);
      expect(split.parts.fold(0.0, (s, p) => s + p.budget),
          closeTo(all.before, 1e-6));
    });

    test('$name: rows put together come to what they came to apart', () {
      final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
      final groups = mergePurchases(e.purchases);
      expect(groups.fold(0.0, (s, g) => s + g.total),
          e.purchases.fold(0.0, (s, c) => s + c.total));
      expect([for (final g in groups) ...g.rows], unorderedEquals(e.purchases));
      for (final g in groups) {
        for (final c in g.rows) {
          expect(c.line.id, g.first.line.id);
          expect(c.price, g.first.price);
          expect(c.unit, g.first.unit);
          expect(c.source, g.first.source);
        }
        expect(g.quantity,
            closeTo(g.rows.fold(0.0, (s, c) => s + c.quantity), 1e-9));
      }
      // No product is left in two rows that could be one.
      final seen = <Object>{};
      for (final g in groups) {
        if (g.first.price == null) continue;
        expect(seen.add((g.first.line.id, g.first.unit, g.first.price,
            g.first.source, g.first.covered)), isTrue,
            reason: g.first.line.id);
      }
    });

    test('$name: a work opens into the products the list has', () {
      final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
      final taken = <MaterialCost, double>{};
      final paid = <MaterialCost, int>{};
      for (final l in e.lines) {
        for (final k in kitShares(l)) {
          expect(e.purchases, contains(k.product));
          // The same price as on the list: the waste is in the quantity.
          expect(k.quantity * k.product.price!, closeTo(k.amount, 1),
              reason: '${l.key} ${k.product.line.id}');
          taken[k.product] = (taken[k.product] ?? 0) + k.quantity;
          paid[k.product] = (paid[k.product] ?? 0) + k.amount;
        }
      }
      for (final c in e.purchases) {
        if (c.price == null || c.covered > 0) continue;
        expect(paid[c], c.full.round(), reason: c.line.id);
        expect(taken[c], closeTo(c.quantity, 1e-6), reason: c.line.id);
      }
    });
  }

  test('the bar of the template house is one row, opened into three', () {
    final doc = cases['乡村住宅 10 × 13，平屋顶 · shell']!;
    final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
    final bar = mergePurchases(e.purchases)
        .singleWhere((g) => g.first.line.id == 'rebar/Ø12');
    expect([for (final c in bar.rows) c.line.stage], ['found', 'walls', 'roof']);
    expect(bar.total, 130356 + 130356 + 1141603);
    // The cushion is the gravel of the list: 15 % more of it, at its price.
    final cushion = e.lines.singleWhere((l) => l.key == 'cushion');
    final gravel = kitShares(cushion).single;
    expect(gravel.product.price, 7000);
    expect(gravel.quantity, closeTo(cushion.quantity * 1.15, 0.01));
    expect(gravel.amount, cushion.total);
  });

  test('a product is not put together across two prices or with no price', () {
    MaterialCost row(String stage, int? price,
            {PriceSource source = PriceSource.example, double covered = 0}) =>
        MaterialCost(
            line: MaterialLine(
                key: 'rebar', detail: 'Ø12', stage: stage, quantity: 100, unit: 'm'),
            key: 'rebar',
            unit: 't',
            quantity: 0.1,
            price: price,
            source: source,
            covered: covered);
    expect(mergePurchases([row('found', 380000), row('walls', 380000)]),
        hasLength(1));
    expect(mergePurchases([row('found', 380000), row('walls', 390000)]),
        hasLength(2));
    expect(
        mergePurchases([
          row('found', 380000),
          row('walls', 380000, source: PriceSource.own)
        ]),
        hasLength(2));
    expect(
        mergePurchases([row('found', 380000), row('walls', 380000, covered: 1)]),
        hasLength(2));
    expect(mergePurchases([row('found', null), row('walls', null)]),
        hasLength(2));
  });

  test('marks are for prices of more than one source', () {
    final doc = cases['乡村住宅 10 × 13，平屋顶 · shell']!;
    CostEstimate of(HouseDocument d) =>
        estimateCost(d, deriveHouse(d), currency: Currency.kzt);
    expect(pricesMixed(of(doc)), isFalse);
    expect(
        pricesMixed(of(with_(doc, 'SetCost', {'priceKey': 'concrete', 'price': 40000}))),
        isTrue);
  });

  test('what a narrower estimate leaves out is said by stage', () {
    expect(stagesLeftOut(CostScope.shell), ['openings', 'mep', 'finish', 'site']);
    expect(stagesLeftOut(CostScope.rough), ['finish']);
    expect(stagesLeftOut(CostScope.simple), isEmpty);
  });

  test('another choice is priced on the same walls, and changes nothing', () {
    final doc = cases['乡村住宅 10 × 13，平屋顶 · simple']!;
    final derived = deriveHouse(doc);
    final now = estimateCost(doc, derived, currency: Currency.kzt, today: '2026-12-29');
    final shell = totalAfter(doc, derived, 'SetCostDetails', {
      'details': {'scope': 'shell'}
    }, book: null, currency: Currency.kzt, today: '2026-12-29');
    final other = cases['乡村住宅 10 × 13，平屋顶 · shell']!;
    expect(shell,
        estimateCost(other, deriveHouse(other), currency: Currency.kzt, today: '2026-12-29').total);
    expect(shell, lessThan(now.total));
    expect(doc.extras.cost.details.scope, CostScope.simple);
    expect(
        totalAfter(doc, derived, 'NoSuchCommand', const {},
            book: null, currency: Currency.kzt, today: '2026-12-29'),
        isNull);
  });
}
