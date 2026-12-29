import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/deliveries.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/savings.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/util/cost_workbook.dart';
import 'package:yusal/features/editor/util/xlsx.dart';
import 'package:yusal/service/settings/settings.dart';

/// One price from the shopping list to the parts, the walls, the savings
/// and the papers: a figure shown in two places is the same figure.
void main() {
  var n = 0;
  String next() => 'c${n++}';
  const stamp = '2026-12-28T00:00:00Z';
  const today = '2026-12-28';
  HouseDocument run(HouseDocument d, String kind, Map<String, dynamic> a) {
    final r = executeCommand(extractDesignState(d), DesignCommand(kind, a),
        CommandContext(newId: next, now: () => stamp));
    if (r is Rejected) throw StateError('$kind: ${r.message}');
    return composeDocument(d.meta, (r as Applied).newState);
  }

  HouseDocument details(HouseDocument d, Map<String, dynamic> patch) =>
      run(d, 'SetCostDetails', {'details': patch});
  final house = run(
      run(createKazakhTemplate(stamp, next), 'SetRoof', {
        'roof': {
          'type': 'gable',
          'ridgeDir': 'H',
          'pitchDeg': 30,
          'overhang': 500
        }
      }),
      'SetCost',
      {'currency': Currency.kzt, 'region': 'almaty'});

  /// [d] with a saved market answer: [prices] by request id.
  HouseDocument answered(HouseDocument d, Map<String, int> prices,
      {Map<String, int> book = const {}}) {
    final requests = buildMarketRequestLines(d, deriveHouse(d),
        rebarGrade: 'A500C', concreteGrade: 'B25');
    for (final id in prices.keys) {
      expect(requests.map((r) => r['id']), contains(id));
    }
    return run(d, 'SetCost', {
      'marketSnapshot': {
        'as_of': today,
        'region': 'almaty',
        'currency': 'kzt',
        'rebar_grade': 'A500C',
        'concrete_grade': 'B25',
        if (book.isNotEmpty) 'book': {'prices': book},
        'requests': requests,
        'lines': [
          for (final r in requests)
            if (prices[r['id']] case final p?)
              {
                'id': r['id'],
                'status': 'supplier',
                'price': p,
                'unit': r['unit'],
                'date': '2026-12-20',
                'vendor': 'Yard',
                'delivery': 'no',
                'delivery_included': r['delivery_required'] == true,
              }
        ],
      }
    });
  }

  CostEstimate cost(HouseDocument d) =>
      estimateCost(d, deriveHouse(d), today: today);
  MaterialCost product(CostEstimate e, String key, [String detail = '']) =>
      e.purchases.firstWhere((c) =>
          c.line.key == key && (detail.isEmpty || c.line.detail == detail));
  List<Saving> savings(HouseDocument d) {
    final g = deriveHouse(d);
    final e = cost(d);
    final book = SiteLedger.of(d.extras.cost.details.events);
    return findSavings(d, g, e,
        choices: costChoices(d, g, estimate: e),
        need: (c) => offerNeed(c, e.purchases, book),
        today: today);
  }

  Map<String, dynamic> event(SiteEventKind kind, MaterialCost c, double qty) =>
      SiteEvent(
              id: next(),
              kind: kind,
              date: '2026-12-20',
              item: c.line.key,
              detail: c.line.detail,
              unit: c.line.unit,
              quantity: (qty * 100).round())
          .toJson();
  Map<String, dynamic> offer(MaterialCost c, int price) => Offer(
          id: next(),
          vendor: 'A',
          item: c.line.key,
          detail: c.line.detail,
          unit: c.unit,
          prices: {0: price},
          delivery: 0,
          taxIncluded: true,
          validUntil: '2027-01-31')
      .toJson();

  group('the parts and the walls use the prices of the estimate', () {
    late final steel = answered(house, {'rebar_12': 401000},
        book: {'cement': 41000, 'blockAerated': 23000});
    test('the shopping list by part adds up to what is bought', () {
      final e = cost(steel);
      expect(product(e, 'rebar', 'Ø12').price, 401000);
      final b = costBreakdown(steel, deriveHouse(steel), estimate: e);
      expect(
          b.purchase, closeTo(e.purchases.fold(0.0, (s, c) => s + c.full), 1));
      expect([
        for (final r in b.stages['found']!)
          if (r.key == 'rebar') r.price
      ], contains(401000));
    });
    test('a wall costs its blocks at the price of the list', () {
      final e = cost(steel);
      final g = deriveHouse(steel);
      final ref = exteriorWallShares(steel, g).first.ref;
      final w = wallCost(steel, g, ref, estimate: e)!;
      expect(w.materials.first.key, 'blockAerated');
      expect(w.materials.first.price, product(e, 'blockAerated').price);
      expect(w.materials.first.price, 23000);
    });
  });

  group('savings', () {
    test('an offer saves only on what is still to buy', () {
      final c = product(cost(house), 'rebar', 'Ø12');
      final low = (c.price! * .8).round();
      final all = savings(details(house, {
        'offers': [offer(c, low)],
        'delivered': ['rebar'],
      })).firstWhere((s) => s.kind == SavingKind.offer);
      final half = run(
          details(house, {
            'offers': [offer(c, low)],
            'delivered': ['rebar'],
          }),
          'RecordSite',
          {
            'events': [event(SiteEventKind.order, c, c.line.quantity / 2)]
          });
      final left = savings(half).firstWhere((s) => s.kind == SavingKind.offer);
      final need = cost(house)
          .purchases
          .where((p) => p.line.id == c.line.id)
          .fold(0.0, (s, p) => s + p.line.quantity);
      expect(
          left.delta / all.delta, closeTo(1 - c.line.quantity / 2 / need, .02));
    });

    test('a change that moves a quantity keeps the quote for it', () {
      // Dearer than the example: losing it would look like a saving.
      final brick = run(house, 'SetCost',
          {'outerUnit': MasonryUnit.brick, 'innerUnit': MasonryUnit.brick});
      final now = product(cost(brick), 'cement');
      final d = answered(brick, {'product:cement': now.price! * 3});
      final e = cost(d);
      expect(product(e, 'cement').price, now.price! * 3);
      final g = deriveHouse(d);
      for (final c in costChoices(d, g, estimate: e)) {
        if (c.current) continue;
        final then = estimateCost(withChoice(d, c.group, c.value), g,
            today: today, keepQuotes: e.quotesInUse);
        for (final p in then.purchases.where((p) => p.line.key == 'cement')) {
          expect(p.price, now.price! * 3, reason: '${c.value}');
        }
        expect(c.houseTotal, closeTo(then.total, .5));
      }
    });

    test('a board length does not win by losing the price typed in', () {
      var d = details(house, {
        'timber': {...house.extras.cost.details.timber.toJson(), 'stock': 4000}
      });
      final boards = {
        for (final c in cost(d).purchases)
          if (c.line.key == 'timber') c.line.id: c.price! * 5
      };
      for (final e in boards.entries) {
        d = run(d, 'SetCost', {'priceKey': e.key, 'price': e.value});
      }
      expect(product(cost(d), 'timber').source, PriceSource.own);
      expect(savings(d).where((s) => s.kind == SavingKind.stock), isEmpty);
    });
  });

  group('pumping', () {
    HouseDocument pumped(HouseDocument d) =>
        run(d, 'SetCost', {'priceKey': 'concrete_pump', 'price': 2000});
    Iterable<CostLine> pump(HouseDocument d) =>
        cost(d).lines.where((l) => l.key == 'concrete_pump');
    test('a price typed in counts without a market answer', () {
      expect(pump(pumped(house)).single.price, 2000);
    });
    test('no concrete to buy, nothing to pump', () {
      final d = pumped(answered(house, {'concrete': 30000}));
      expect(pump(d), hasLength(1));
      expect(
          pump(details(d, {
            'skipped': ['concrete']
          })),
          isEmpty);
    });
    test('the quote holds for all of it once a part is ordered', () {
      final c = product(cost(house), 'concrete');
      final ordered = run(house, 'RecordSite', {
        'events': [event(SiteEventKind.order, c, c.line.quantity / 2)]
      });
      final d = answered(ordered, {'concrete': 30000, 'concrete_pump': 1500});
      final line = pump(d).single;
      final concrete = cost(d).lines.firstWhere((l) => l.key == 'concrete');
      expect(line.quantity, concrete.quantity);
      expect(line.total, closeTo(concrete.quantity * 1500, 1));
    });
  });

  test('the priced subtotal takes the price typed in for one size', () {
    final d = answered(house, {'rebar_12': 400000});
    final own = run(d, 'SetCost', {'priceKey': 'rebar/Ø12', 'price': 500000});
    final line = cost(d).marketLines.firstWhere((l) => l.id == 'rebar_12');
    expect(cost(own).marketSubtotal! - cost(d).marketSubtotal!,
        closeTo(line.quantity * 100000, 1));
    expect(cost(own).marketMissingCount, cost(d).marketMissingCount);
  });

  group('partly brought by a contractor', () {
    // Cement goes into the walls' plaster and into the floor: one of the
    // lines is priced with its installation.
    HouseDocument? found;
    MaterialCost? half;
    for (final l in cost(house).lines) {
      if (l.kit.isEmpty) continue;
      final d = run(house, 'SetCost',
          {'priceKey': l.key, 'price': 9000, 'includesLabour': true});
      final c = cost(d)
          .purchases
          .where((c) => c.covered > .05 && c.covered < .95 && c.total > 0)
          .firstOrNull;
      if (c != null) {
        (found, half) = (d, c);
        break;
      }
    }
    final d = found!;
    final c = half!;
    test('the workbook: price times quantity is the amount', () {
      appLang = AppLang.zh;
      final g = deriveHouse(d);
      final sheets = costSheets(
          WorkbookInput(
              doc: d,
              derived: g,
              split: costBreakdown(d, g, estimate: cost(d)),
              date: today,
              sourceName: (s) => s.name,
              eventName: (k) => k.name),
          CostPaper.owner);
      final XlsxSheet buy = sheets.firstWhere((s) => s.name == '材料');
      for (final r in buy.rows.skip(1).take(buy.rows.length - 2)) {
        if (r[7] == null) continue;
        expect((r[7]! as num) * (r[9]! as num), closeTo(r[10]! as num, 1),
            reason: '$r');
      }
      expect(c.covered, greaterThan(0));
    });
    test('the lorries carry only what the family buys', () {
      final e = cost(d);
      for (final t in e.trips) {
        if (!t.keys.contains(c.line.key)) continue;
        final due = [
          for (final m in e.purchases)
            if (t.keys.contains(m.line.key))
              for (final l in deliveries([m.line], const {}))
                l.tonnes * (1 - m.covered)
        ].fold(0.0, (a, b) => a + b);
        expect(t.tonnes, closeTo(due, 1e-6));
        return;
      }
      fail('no lorry for ${c.line.key}');
    });
  });

  test('a shop is asked for the weight of the bar to the kilogram', () {
    appLang = AppLang.zh;
    final g = deriveHouse(house);
    final e = cost(house);
    final sheets = costSheets(
        WorkbookInput(
            doc: house,
            derived: g,
            split: costBreakdown(house, g, estimate: e),
            date: today,
            sourceName: (s) => s.name,
            eventName: (k) => k.name),
        CostPaper.inquiry);
    final rows = sheets.firstWhere((s) => s.name == '材料').rows.skip(1).toList();
    final orders = ownerOrders(e.purchases, SiteLedger.of(const []));
    for (final (i, c) in e.purchases.indexed) {
      if (c.line.key != 'rebar') continue;
      final due = orders['${c.line.stage}:${c.line.id}']!.quantity;
      expect(rows[i][9], closeTo(c.inPriceUnits(due), 1e-6),
          reason: c.line.detail);
    }
  });
}
