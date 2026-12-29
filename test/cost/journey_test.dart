import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/market_list.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// The money as a road, and the list taken to the market.
void main() {
  var n = 0;
  String next() => 'jr${n++}';
  final doc = createKazakhTemplate('2026-12-03T00:00:00Z', next);
  final e = estimateCost(doc, deriveHouse(doc));
  final purchases = e.purchases;

  group('the road', () {
    test('its stops are the total, each part standing at one of them', () {
      final j = costJourney(e);
      expect(j.stops.fold(0.0, (s, x) => s + x.step.amount),
          closeTo(e.total, 0.01));
      expect(j.last, -1);
      expect(j.standing, isEmpty);
      expect(j.toPay, closeTo(e.total, 0.01));
      final seen = <String>{};
      for (final s in j.stops) {
        expect(s.fresh.intersection(seen), isEmpty, reason: s.stage);
        seen.addAll(s.fresh);
      }
      expect(seen, j.stops.last.step.parts);
    });

    test('money reaches a stop only when it pays for the whole of it', () {
      final road = costJourney(e).stops;
      for (final (i, s) in road.indexed) {
        final enough = costJourney(e, funds: s.step.due.ceil());
        expect(enough.last, greaterThanOrEqualTo(i), reason: s.stage);
        final almost = costJourney(e, funds: s.step.due.floor() - 1);
        expect(almost.last, i - 1, reason: s.stage);
        expect(almost.short, closeTo(s.step.due - s.step.due.floor() + 1, 0.01));
        expect(almost.stops[i].funded, isFalse);
      }
      final rich = costJourney(e, funds: e.total.ceil() + 500000);
      expect(rich.done, isTrue);
      expect(rich.next, isNull);
      expect(rich.over, closeTo(500000, 1));
      expect(rich.standing, road.last.step.parts);
    });

    test('what is paid already is not asked for again', () {
      final first = costJourney(e).stops.first;
      final paid = {first.stage: first.step.amount.ceil()};
      final j = costJourney(e, paid: paid);
      expect(j.last, 0);
      expect(j.stops.first.paid, paid[first.stage]);
      expect(j.stops.first.left, closeTo(0, 1));
      expect(j.toPay, closeTo(e.total - first.step.amount, 1));
      // The stage still costs what it costs.
      expect(j.stops.first.step.amount, first.step.amount);
    });

    test('a stage whose price nobody knows is still a stop', () {
      const short = CostEstimate(
          currency: Currency.kzt,
          labourPct: 0,
          contingencyPct: 0,
          buildingArea: 100,
          lines: [
            CostLine(
                key: 'concrete',
                stage: 'found',
                quantity: 10,
                unit: 'm3',
                price: 1000),
            CostLine(
                key: 'boiler',
                stage: 'mep',
                quantity: 1,
                unit: 'pcs',
                price: 0,
                missing: ['boiler']),
          ]);
      final j = costJourney(short);
      expect(j.of('mep'), isNotNull);
      expect(j.of('mep')!.missing, {'boiler'});
      expect(j.of('found')!.missing, isEmpty);
      expect(j.of('roof'), isNull);
    });
  });

  group('the list', () {
    test('every product of the template has a shop and a look of its own', () {
      final houses = [
        for (final roof in ['flat', 'gable', 'hip'])
          for (final cover in RoofCovering.values)
            (roof, cover)
      ];
      final keys = <String>{for (final c in purchases) c.line.key};
      for (final (roof, cover) in houses) {
        final r = executeCommand(
            extractDesignState(doc),
            DesignCommand('SetRoof', {
              'roof': {
                'type': roof,
                'ridgeDir': 'H',
                'pitchDeg': 30,
                'overhang': 500
              }
            }),
            CommandContext(newId: next, now: () => '2026-12-03T00:00:00Z'));
        if (r is! Applied) continue;
        final s = executeCommand(r.newState,
            DesignCommand('SetCost', {'roofCovering': cover}),
            CommandContext(newId: next, now: () => '2026-12-03T00:00:00Z'));
        final d = composeDocument(
            doc.meta, s is Applied ? s.newState : r.newState);
        keys.addAll([
          for (final c in estimateCost(d, deriveHouse(d)).purchases) c.line.key
        ]);
      }
      expect(keys.length, greaterThan(30));
      expect([
        for (final k in {...keys, ...defaultMaterialPrices[Currency.kzt]!.keys})
          if (!knownGoods(k)) k
      ], isEmpty);
    });

    test('shops hold every row once, the dearest first', () {
      final groups = mergePurchases(purchases);
      final shops = byShop(groups);
      expect({for (final (_, rows) in shops) ...rows}, groups.toSet());
      expect(shops.fold(0, (s, x) => s + x.$2.length), groups.length);
      expect([for (final (s, _) in shops) s.index],
          orderedEquals([for (final (s, _) in shops) s.index]..sort()));
      for (final (_, rows) in shops) {
        for (var i = 1; i < rows.length; i++) {
          expect(rows[i].total, lessThanOrEqualTo(rows[i - 1].total));
        }
      }
    });

    test('bars are counted, and mixers are never too few', () {
      final groups = mergePurchases(purchases);
      final bar =
          loadOf(groups.firstWhere((g) => g.first.line.id == 'rebar/Ø12'));
      final rows = purchases.where((c) => c.line.id == 'rebar/Ø12');
      expect(bar.packs, rows.fold(0, (s, c) => s + c.line.packs!));
      expect(bar.packs * rows.first.line.packSize!,
          greaterThanOrEqualTo(bar.quantity));
      expect(bar.tonnes, greaterThan(0));
      for (final g in groups.where((g) => g.first.line.key == 'concrete')) {
        final l = loadOf(g);
        expect(l.mixers * mixerLoad, greaterThanOrEqualTo(l.quantity));
        expect((l.mixers - 1) * mixerLoad, lessThan(l.quantity));
        expect(l.packs, 0);
      }
    });

    test('a tick is deliveries for its stages; taking it back clears it', () {
      final g = mergePurchases(purchases)
          .firstWhere((g) => g.first.line.id == 'rebar/Ø12');
      var events = <SiteEvent>[];
      expect(boughtAll(g, gotOf(purchases, events)), isFalse);
      events = boughtEvents(g, const {}, date: '2026-12-03', id: next);
      expect(events.length, g.rows.length);
      final got = gotOf(purchases, events);
      expect(boughtAll(g, got), isTrue);
      expect({for (final c in got.keys) c.line.id}, {'rebar/Ø12'});
      // A second tick finds nothing to write.
      expect(boughtEvents(g, got, date: '2026-12-03', id: next), isEmpty);
      final back = [
        for (final x in tickedEvents(g, events))
          SiteEvent(
              id: next(),
              kind: SiteEventKind.reverse,
              date: '2026-12-04',
              ref: x.id)
      ];
      expect(back.length, events.length);
      expect(gotOf(purchases, [...events, ...back]), isEmpty);
      expect(tickedEvents(g, [...events, ...back]), isEmpty);
    });

    test('a delivery from a named seller is not taken back by a tick', () {
      final g = mergePurchases(purchases)
          .firstWhere((g) => g.first.line.id == 'rebar/Ø12');
      final l = g.first.line;
      final sold = SiteEvent(
          id: 'sold',
          kind: SiteEventKind.receive,
          date: '2026-12-03',
          item: l.key,
          detail: l.detail,
          unit: l.unit,
          quantity: 1000,
          stage: l.stage,
          vendor: 'ТОО Мастер');
      expect(tickedEvents(g, [sold]), isEmpty);
      // Ten metres are here: the tick writes down only the rest.
      final got = gotOf(purchases, [sold]);
      expect(got.values.single, 10);
      final rest = boughtEvents(g, got, date: '2026-12-03', id: next);
      expect(boughtAll(g, gotOf(purchases, [sold, ...rest])), isTrue);
      expect(rest.fold(0, (s, x) => s + x.quantity) / 100 + 10,
          closeTo(g.rows.fold(0.0, (s, c) => s + c.ownerNeed), 0.05));
    });

    test('goods bought for one stage do not tick another', () {
      final all = mergePurchases(purchases)
          .firstWhere((g) => g.first.line.id == 'rebar/Ø12');
      final found =
          BuyGroup([all.rows.firstWhere((c) => c.line.stage == 'found')]);
      final events =
          boughtEvents(found, const {}, date: '2026-12-03', id: next);
      final got = gotOf(purchases, events);
      expect(boughtAll(found, got), isTrue);
      expect(boughtAll(all, got), isFalse);
    });

    test('the next stage to buy for moves on once the first is bought', () {
      final first = nextToBuy(purchases, const {})!;
      final rows = purchases.where((c) => c.line.stage == first).toList();
      final events = [
        for (final g in mergePurchases(rows))
          ...boughtEvents(g, const {}, date: '2026-12-03', id: next)
      ];
      final after = nextToBuy(purchases, gotOf(purchases, events));
      expect(costStages.indexOf(after!), greaterThan(costStages.indexOf(first)));
      expect(stageCosts.values.expand((x) => x), contains(first));
    });
  });
}
