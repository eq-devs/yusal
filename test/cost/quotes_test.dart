import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// Quotes for the very product: a sheet of this thickness, a board of this
/// section, a brick of this strength.
void main() {
  var n = 0;
  String next() => 'q${n++}';
  const stamp = '2026-12-28T00:00:00Z';
  HouseDocument run(HouseDocument d, String kind, Map<String, dynamic> a) {
    final r = executeCommand(extractDesignState(d), DesignCommand(kind, a),
        CommandContext(newId: next, now: () => stamp));
    if (r is Rejected) throw StateError('$kind: ${r.message}');
    return composeDocument(d.meta, (r as Applied).newState);
  }

  HouseDocument details(HouseDocument d, Map<String, dynamic> patch) =>
      run(d, 'SetCostDetails', {'details': patch});
  HouseDocument house() {
    final d = run(createKazakhTemplate(stamp, next), 'SetRoof', {
      'roof': {
        'type': 'gable',
        'ridgeDir': 'H',
        'pitchDeg': 30,
        'overhang': 500
      }
    });
    return run(d, 'SetCost', {'currency': Currency.kzt, 'region': 'almaty'});
  }

  List<Map<String, dynamic>> ask(HouseDocument d) =>
      buildMarketRequestLines(d, deriveHouse(d),
          rebarGrade: 'A500C', concreteGrade: 'B25');
  HouseDocument answered(HouseDocument d, Map<String, int> prices,
      {String delivery = 'no', bool installed = false}) {
    final requests = ask(d);
    return run(d, 'SetCost', {
      'marketSnapshot': {
        'as_of': '2026-12-28',
        'region': 'almaty',
        'currency': 'kzt',
        'rebar_grade': 'A500C',
        'concrete_grade': 'B25',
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
                'includes_labour': installed,
                'delivery': delivery,
                'delivery_included': delivery == 'yes',
              }
        ],
      }
    });
  }

  CostEstimate cost(HouseDocument d) => estimateCost(d, deriveHouse(d));
  final sheet = {
    'total': 1180,
    'cover': 1100,
    'longest': 6000,
    'lap': 130,
    'step': 10
  };

  test('until the quality is said the request names none', () {
    final d = house();
    final r = ask(d).firstWhere((r) => r['material'] == 'roofSheet');
    expect(r['grade'], '');
    final said = details(d, {
      'sheet': {...sheet, 'quality': '0.5 PE'},
      'timber': {...d.extras.cost.details.timber.toJson(), 'quality': '2 dry'},
      'blocks': {
        'aerated': {'quality': 'D500'}
      },
    });
    final grades = {for (final r in ask(said)) r['id']: r['grade']};
    expect(grades.values, contains('1180×1100 0.5 PE'));
    expect(grades['product:timber/50×150'], '50×150 2 dry');
    expect(grades.values, anyElement(endsWith(' D500')));
  });

  test('supplier inquiry excludes contract goods and outstanding orders', () {
    final d = house();
    final bar = cost(d).purchases.firstWhere(
        (c) => c.line.key == 'rebar' && c.line.stage == 'found');
    final mix = cost(d).purchases.firstWhere(
        (c) => c.line.key == 'concrete' && c.line.stage == 'found');
    final ordered = run(d, 'RecordSite', {
      'events': [
        for (final c in [bar, mix])
          SiteEvent(
              id: c.line.key,
              kind: SiteEventKind.order,
              item: c.line.key,
              detail: c.line.detail,
              unit: c.line.unit,
              quantity: (c.line.quantity * 100).ceil(),
              date: '2026-12-27').toJson()
      ]
    });
    final requests = ask(ordered);
    expect(requests.where((r) => r['material'] == 'concrete'), isEmpty);
    expect(requests.where((r) => r['material'] == 'concrete_pump'), isEmpty);
    final bars = requests.where((r) => r['material'] == 'rebar');
    expect(bars.any((r) => 'Ø${r['diameter_mm']}' == bar.line.detail), isFalse);
    final contracted = details(d, {
      'contracts': {'roof': 10000}
    });
    expect(ask(contracted).where((r) => r['material'] == 'roofSheet'), isEmpty);
  });

  test('covered area cannot reuse a gross quote or a previous width', () {
    final spec = {...sheet, 'quality': '0.5 PE'};
    var d = details(house(), {'sheet': spec});
    final id = ask(d).firstWhere((r) => r['material'] == 'roofSheet')['id'];
    d = answered(d, {id as String: 4200});
    d = details(d, {
      'sheet': {...spec, 'byCover': true}
    });
    final r = ask(d).firstWhere((r) => r['material'] == 'roofSheet');
    expect(r['grade'], 'cover:1180×1100 0.5 PE');
    final m = cost(d).purchases.firstWhere((c) => c.line.key == 'roofSheet');
    expect(m.quote, isNull);
    d = run(d, 'SetCost', {'priceKey': 'roofSheet', 'price': 4500});
    d = details(d, {
      'sheet': {...spec, 'byCover': true, 'total': 1200}
    });
    expect(d.extras.cost.prices.containsKey('roofSheet'), isFalse);
  });

  test('supply and installation is not charged labour again', () {
    final d = details(house(), {
      'sheet': {...sheet, 'quality': '0.5 PE'}
    });
    final id = ask(d).firstWhere((r) => r['material'] == 'roofSheet')['id'];
    final e = cost(answered(d, {id as String: 4321}, installed: true));
    final l = e.lines.singleWhere((l) => l.key == 'roofCover');
    final sheetPart = l.kit.singleWhere((p) => p.product.key == 'roofSheet');
    expect(sheetPart.product.includesLabour, isTrue);
    expect(l.labourBase, l.total - sheetPart.amount);
    expect(l.labourQuantity, 0);
  });

  test('installed ready-mix covers only the volume after existing orders', () {
    final d = house();
    final mix = cost(d).purchases.firstWhere(
        (c) => c.line.key == 'concrete' && c.line.stage == 'found');
    final ordered = run(d, 'RecordSite', {
      'events': [
        SiteEvent(
            id: 'first',
            kind: SiteEventKind.order,
            item: mix.line.key,
            detail: mix.line.detail,
            unit: mix.line.unit,
            quantity: 200,
            date: '2026-12-27').toJson()
      ]
    });
    final e = cost(answered(ordered, {'concrete': 31000},
        delivery: 'yes', installed: true));
    final l = e.lines.singleWhere((l) => l.key == 'concrete');
    expect(l.service, isFalse);
    expect(l.labourQuantity, closeTo(2, 1e-6));
    expect(l.labourBase, l.total - e.marketLines
        .singleWhere((m) => m.id == 'concrete').amount!);
    expect(l.from(PriceSource.example), l.labourBase);
  });

  test('an order for part of the roof still needs its own installation', () {
    var d = details(house(), {
      'sheet': {...sheet, 'quality': '0.5 PE'}
    });
    final m = cost(d).purchases.firstWhere((c) => c.line.key == 'roofSheet');
    final prior = (m.line.quantity * 40).floor();
    d = run(d, 'RecordSite', {
      'events': [
        SiteEvent(
            id: 'first',
            kind: SiteEventKind.order,
            item: m.line.key,
            detail: m.line.detail,
            unit: m.line.unit,
            quantity: prior,
            date: '2026-12-27').toJson()
      ]
    });
    final id = ask(d).firstWhere((r) => r['material'] == 'roofSheet')['id'];
    final e = cost(answered(d, {id as String: 4321}, installed: true));
    final l = e.lines.singleWhere((l) => l.key == 'roofCover');
    final part = l.kit.singleWhere((p) => p.product.key == 'roofSheet');
    final fraction = prior / 100 / m.line.quantity;
    expect(l.labourQuantity, closeTo(l.quantity * fraction, 1e-6));
    expect(l.labourBase, closeTo(l.total - part.amount * (1 - fraction), .01));
    expect(l.service, isFalse);
  });

  test('a quote prices that product alone, and every sum still agrees', () {
    var d = details(house(), {
      'sheet': {...sheet, 'quality': '0.5 PE'},
    });
    final id = ask(d).firstWhere((r) => r['material'] == 'roofSheet')['id'];
    final before = cost(d);
    d = answered(d, {id as String: 4321});
    final e = cost(d);
    final c = e.purchases.firstWhere((c) => c.line.key == 'roofSheet');
    expect((c.price, c.source, c.quote?.source),
        (4321, PriceSource.region, 'supplier'));
    expect(e.marketLines.where((m) => m.material == 'roofCover'), isEmpty,
        reason: 'the covering is priced by its sheets');
    final was = before.purchases.firstWhere((c) => c.line.key == 'roofSheet');
    expect(e.total - before.total, greaterThan(0));
    expect(e.materials - before.materials, closeTo(c.total - was.total, 1.5));
    // Another coating is another product: its quote is gone.
    d = details(d, {
      'sheet': {...sheet, 'quality': '0.45 PE'},
    });
    expect(
        cost(d).purchases.firstWhere((c) => c.line.key == 'roofSheet').source,
        PriceSource.example);
  });

  test("the user's own price comes before any quote", () {
    var d = details(house(), {
      'timber': {
        ...house().extras.cost.details.timber.toJson(),
        'quality': '2 dry'
      },
    });
    d = run(d, 'SetCost', {'priceKey': 'timber', 'price': 99000});
    d = answered(d, {'product:timber/50×150': 130000});
    final c = cost(d).purchases.firstWhere((c) => c.line.id == 'timber/50×150');
    expect((c.price, c.source), (99000, PriceSource.own));
    // Saying another sort drops the price given for the first.
    d = details(d, {
      'timber': {...d.extras.cost.details.timber.toJson(), 'quality': '3 wet'},
    });
    expect(d.extras.cost.prices.containsKey('timber'), false);
  });

  test('a wall priced whole needs no price of its blocks', () {
    final d = details(house(), {
      'blocks': {
        'aerated': {'quality': 'D500'}
      }
    });
    final e = cost(answered(d, {'masonryExt': 30000, 'masonryInt': 30000}));
    expect(
        e.marketLines.where((m) => m.material == 'masonryExt'), hasLength(1));
    expect(e.marketLines.where((m) => m.material == 'blockAerated'), isEmpty);
    expect(e.marketMissingCount,
        e.marketLines.where((m) => !m.priced || m.deliveryPending).length);
  });

  test('blocks brought for their price take no lorry', () {
    final d = details(house(), {
      'blocks': {
        'aerated': {'quality': 'D500'}
      }
    });
    final ids = [
      for (final r in ask(d))
        if (r['material'] == 'blockAerated') r['id'] as String
    ];
    double trips(String delivery) =>
        cost(answered(d, {for (final id in ids) id: 29000}, delivery: delivery))
            .lines
            .singleWhere((l) => l.key == 'delivery')
            .quantity;
    expect(trips('yes'), lessThan(trips('no')));
  });

  test('the dictionary names what the app asks for', () {
    final page = File('docs/price-spec-dictionary.md').readAsStringSync();
    for (final q in [
      ...sheetQualities,
      ...timberQualities,
      ...blockQualities.values.expand((l) => l),
      ...marketExtraKeys,
      ...ask(house()).map((r) => r['material'] as String),
    ]) {
      expect(page, contains('`$q`'), reason: q);
    }
  });
}
