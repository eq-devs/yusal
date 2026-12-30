import 'dart:convert';
import 'package:yusal/features/shared/model/design_snapshot.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';

/// The acceptance cases of the Almaty rebar and ready-mix pricing: amounts
/// are per-line rounded, pending parts keep their quantities, and a saved
/// result prices the same house the same way after reopening.
void main() {
  var n = 0;
  String next() => 'mp${n++}';
  const stamp = '2026-12-03T00:00:00Z';
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final result = executeCommand(
        extractDesignState(doc),
        DesignCommand(kind, args),
        CommandContext(newId: next, now: () => stamp));
    expect(result, isA<Applied>(),
        reason: result is Rejected ? result.message : kind);
    return composeDocument(doc.meta, (result as Applied).newState);
  }

  Map<String, dynamic> req(String id, String material, double qty, String unit,
          {String grade = 'A500C', int? dia, bool delivery = false}) =>
      {
        'id': id,
        'material': material,
        'grade': grade,
        'diameter_mm': dia,
        'quantity': qty,
        'unit': unit,
        'delivery_required': delivery,
      };
  Map<String, dynamic> saved(List<Map<String, dynamic>> requests,
          List<Map<String, dynamic>> lines) =>
      {
        'version': 'fixture',
        'as_of': '2026-12-03',
        'region': 'almaty',
        'currency': 'kzt',
        'requests': requests,
        'lines': lines,
      };
  Map<String, dynamic> priced(String id, int price, String unit,
          {String status = 'supplier',
          bool delivered = true,
          bool pending = false}) =>
      {
        'id': id,
        'status': status,
        'price': price,
        'unit': unit,
        'source': status,
        'date': '2026-12-01',
        'delivery_included': delivered,
        'delivery_pending': pending,
      };

  test('mixed diameters: 1 t of 12 mm and 2 t of 16 mm make 1 180 000 ₸', () {
    final requests = [
      req('r12', 'rebar', 1, 't', dia: 12),
      req('r16', 'rebar', 2, 't', dia: 16),
      req('basement', 'rebar', 0.4, 't'),
    ];
    final lines = priceMarketRequests(
        saved(requests, [
          priced('r12', 400000, 't'),
          priced('r16', 390000, 't'),
          {
            'id': 'basement',
            'status': 'missing',
            'unit': 't',
            'reason': 'diameter not known'
          },
        ]),
        'almaty',
        Currency.kzt,
        requests);
    final pricedLines = lines.where((l) => l.priced);
    expect(pricedLines.fold(0, (a, l) => a + l.amount!), 1180000);
    expect(pricedLines.fold(0.0, (a, l) => a + l.quantity), 3);
    final pending = lines.singleWhere((l) => l.id == 'basement');
    expect(pending.priced, false);
    expect(pending.quantity, 0.4);
    expect(pending.reason, 'diameter not known');
  });

  test('32 m³ ready-mix at 25 000 delivered is 800 000; pumping stays pending',
      () {
    final requests = [
      req('concrete', 'concrete', 32, 'm3', grade: 'B25', delivery: true),
      req('concrete_pump', 'concrete_pump', 32, 'm3', grade: 'standard'),
    ];
    final lines = priceMarketRequests(
        saved(requests, [
          priced('concrete', 25000, 'm3'),
          {'id': 'concrete_pump', 'status': 'missing', 'unit': 'm3'},
        ]),
        'almaty',
        Currency.kzt,
        requests);
    expect(lines.first.amount, 800000);
    expect(lines.first.deliveryPending, false);
    expect(lines.last.priced, false);
  });

  test(
      'a price without delivery prices the material and counts delivery as pending',
      () {
    final requests = [
      req('concrete', 'concrete', 10, 'm3', grade: 'B25', delivery: true)
    ];
    final lines = priceMarketRequests(
        saved(requests,
            [priced('concrete', 29000, 'm3', delivered: false, pending: true)]),
        'almaty',
        Currency.kzt,
        requests);
    expect(lines.single.amount, 290000);
    expect(lines.single.deliveryPending, true);
    final refused = priceMarketRequests(
        saved(requests, [priced('concrete', 29000, 'm3', delivered: false)]),
        'almaty',
        Currency.kzt,
        requests);
    expect(refused.single.priced, false);
  });

  test(
      'a changed quantity or another region is pending again; KZT never prices CNY',
      () {
    final requests = [
      req('concrete', 'concrete', 32, 'm3', grade: 'B25', delivery: true)
    ];
    final s = saved(requests, [priced('concrete', 25000, 'm3')]);
    final changed = [
      req('concrete', 'concrete', 20, 'm3', grade: 'B25', delivery: true)
    ];
    final l = priceMarketRequests(s, 'almaty', Currency.kzt, changed).single;
    expect(l.priced, false);
    expect(l.reason, 'quantity or spec changed');
    expect(
        priceMarketRequests(s, 'astana', Currency.kzt, requests).single.priced,
        false);
    expect(
        priceMarketRequests(s, 'almaty', Currency.cny, requests).single.priced,
        false);
  });

  test('an expired project quote is not used for a new date', () {
    final requests = [req('r12', 'rebar', 1, 't', dia: 12)];
    final s = saved(requests, [
      {
        ...priced('r12', 395000, 't', status: 'project'),
        'valid_until': '2026-12-02'
      },
    ]);
    expect(
        priceMarketRequests(s, 'almaty', Currency.kzt, requests).single.priced,
        false);
    s['lines'] = [
      {
        ...priced('r12', 395000, 't', status: 'project'),
        'valid_until': '2026-12-31'
      },
    ];
    expect(
        priceMarketRequests(s, 'almaty', Currency.kzt, requests).single.amount,
        395000);
  });

  test('live prices expire after the last day but history keeps the quote', () {
    final requests = [req('r12', 'rebar', 1, 't', dia: 12)];
    for (final status in ['supplier', 'project']) {
      final snapshot = saved(requests, [
        {
          ...priced('r12', 395000, 't', status: status),
          'valid_until': '2026-12-04',
          'includes_labour': true,
        }
      ]);
      MarketLine live(String day) => readMarketAnswer(
              snapshot, 'almaty', Currency.kzt, requests, today: day)!
          .lines.single;
      expect(live('2026-12-04').priced, isTrue);
      expect(live('2026-12-05').priced, isFalse);
      expect(live('2026-12-05').includesLabour, isFalse);
      expect(priceMarketRequests(snapshot, 'almaty', Currency.kzt, requests)
          .single.amount, 395000);
    }
  });

  group('house estimate', () {
    HouseDocument kz() => createKazakhTemplate(stamp, next);

    Map<String, dynamic> priceAll(HouseDocument doc) {
      final requests = buildMarketRequestLines(doc, deriveHouse(doc),
          rebarGrade: 'A500C', concreteGrade: 'B25');
      return saved(requests, [
        for (final r in requests)
          if (r['material'] == 'rebar' && r['diameter_mm'] != null)
            priced(r['id'] as String, 400000, 't')
          else if (r['material'] == 'concrete')
            priced(r['id'] as String, 31000, 'm3')
          else
            {'id': r['id'], 'status': 'missing', 'unit': r['unit']},
      ])
        ..['rebar_grade'] = 'A500C'
        ..['concrete_grade'] = 'B25';
    }

    test('the public tenge field never carries a yuan estimate', () {
      final old = run(kz(), 'SetCost', {'currency': Currency.cny});
      expect(extractDesign(old, const []).estimatedCost, isNull);
      final regional = run(kz(), 'SetCost', {'region': 'almaty'});
      expect(extractDesign(regional, const []).estimatedCost, isNull);
      const book = PriceBook(region: 'almaty', currency: Currency.kzt);
      expect(extractDesign(regional, const [], book: book).estimatedCost,
          estimateCost(regional, deriveHouse(regional),
              currency: Currency.kzt, book: book).total.round());
    });

    test('accepting default tenge prices preserves user money', () {
      var doc = run(kz(), 'SetCost', {
        'target': 20000000, 'paidStage': 'found',
        'paid': 1000000, 'priceKey': 'concrete', 'price': 35000,
      });
      expect(doc.extras.cost.currency, isNull);
      doc = run(doc, 'SetCost', {
        'currency': Currency.kzt, 'region': 'almaty',
        'marketSnapshot': priceAll(doc),
      });
      final cost = doc.extras.cost;
      expect(cost.paid['found'], 1000000);
      expect(cost.target, 20000000);
      expect(cost.prices['concrete'], 35000);
    });

    test('a quoted pumping service enters the foundation total once', () {
      var doc =
          run(kz(), 'SetCost', {'currency': Currency.kzt, 'region': 'almaty'});
      final snapshot = priceAll(doc);
      doc = run(doc, 'SetCost', {'marketSnapshot': snapshot});
      final before =
          estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
      final updated = {
        ...snapshot,
        'lines': [
          for (final row in snapshot['lines'])
            if (row['id'] == 'concrete_pump')
              priced('concrete_pump', 500, 'm3')
            else
              row
        ]
      };
      doc = run(doc, 'SetCost', {'marketSnapshot': updated});
      final after = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
      final pump = after.lines.singleWhere((l) => l.key == 'concrete_pump');
      expect(pump.service, isTrue);
      expect(after.stageMaterials('found') - before.stageMaterials('found'),
          closeTo(pump.total, 0.001));
      expect(after.marketSubtotal! - before.marketSubtotal!, pump.total);
    });

    test('rebar is split by diameter and keeps its mass', () {
      final doc = kz();
      final derived = deriveHouse(doc);
      final requests = buildMarketRequestLines(doc, derived,
          rebarGrade: 'A500C', concreteGrade: 'B25');
      final rebar = requests.where((r) => r['material'] == 'rebar');
      expect(rebar.length, greaterThan(1));
      final e = estimateCost(doc, derived, currency: Currency.kzt);
      final line = e.lines.firstWhere((l) => l.key == 'rebar');
      final steel = e.purchases.where(
          (m) => m.line.stage == 'found' && m.line.key == 'rebar');
      // The floor on the ground is cast in the same stage, on a mesh of its
      // own: the foundation has its part of each bar, the floor the rest.
      double tonnes(String key) => steel.fold(0.0, (s, c) {
            final uses = c.line.lines;
            final all = uses.values.fold(0.0, (a, v) => a + v);
            return s + c.line.weight! / 1000 * (uses[key] ?? 0) / all;
          });
      expect(line.quantity, closeTo(tonnes('rebar'), 1e-9));
      expect({for (final c in steel) ...c.line.lines.keys},
          {'rebar', 'groundFloor'});
      expect(steel.every((c) => c.line.packs! * c.line.packSize! >=
          c.line.quantity - 1e-6), isTrue);
      expect(rebar.fold(0.0, (a, r) => a + (r['quantity'] as double)),
          closeTo(tonnes('rebar') + tonnes('groundFloor'), 1e-9));
    });

    test('saved result reopens to the same total; the budget line matches', () {
      var doc =
          run(kz(), 'SetCost', {'currency': Currency.kzt, 'region': 'almaty'});
      doc = run(doc, 'SetCost', {'marketSnapshot': priceAll(doc)});
      final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
      final reopened = loadHouse(utf8.encode(encodeHouse(doc))).document!;
      final again =
          estimateCost(reopened, deriveHouse(reopened), currency: Currency.kzt);
      expect(again.total, e.total);
      expect(again.marketSubtotal, e.marketSubtotal);
      final steel = e.purchases.where((m) =>
          m.line.stage == 'found' &&
          m.line.key == 'rebar' &&
          !m.line.estimated);
      expect(steel, isNotEmpty);
      for (final c in steel) {
        expect(c.price, 400000);
        expect(c.source, PriceSource.region);
      }
      final concrete = e.marketLines.firstWhere((l) => l.id == 'concrete');
      expect(e.lines.firstWhere((l) => l.key == 'concrete').total,
          concrete.amount!.toDouble());
      // Rebar is only partly priced (the basement has no diameter) or fully;
      // either way the trusted subtotal adds only priced parts.
      expect(e.marketSubtotal,
          e.marketLines.fold(0, (a, l) => a + (l.amount ?? 0)).toDouble());
      expect(e.marketMissingCount,
          e.marketLines.where((l) => !l.priced || l.deliveryPending).length);
    });

    test("the user's own concrete price stays locked over a quote", () {
      var doc =
          run(kz(), 'SetCost', {'currency': Currency.kzt, 'region': 'almaty'});
      doc = run(doc, 'SetCost', {'marketSnapshot': priceAll(doc)});
      doc = run(doc, 'SetCost', {'priceKey': 'concrete', 'price': 27000});
      final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
      expect(e.lines.firstWhere((l) => l.key == 'concrete').price, 27000);
    });

    test('only confirmed delivered masonry reduces estimated trips', () {
      final doc = run(kz(), 'SetCost',
          {'currency': Currency.kzt, 'region': 'almaty'});
      final requests = buildMarketRequestLines(doc, deriveHouse(doc),
          rebarGrade: 'A500C', concreteGrade: 'B25');
      double trips(bool pending, bool delivered) {
        final withPrices = run(doc, 'SetCost', {
          'marketSnapshot': saved(requests, [
            for (final r in requests)
              if (r['id'] == 'masonryExt' || r['id'] == 'masonryInt')
                priced(r['id'] as String, 30000, r['unit'] as String,
                    delivered: delivered, pending: pending),
          ]),
        });
        final e = estimateCost(withPrices, deriveHouse(withPrices));
        return e.lines.singleWhere((l) => l.key == 'delivery').quantity;
      }

      expect(trips(false, true), lessThan(trips(false, false)));
      expect(trips(true, true), trips(false, false));
    });

    test('blocks and other phase 2 lines are priced from a vendor file', () {
      var doc =
          run(kz(), 'SetCost', {'currency': Currency.kzt, 'region': 'almaty'});
      final requests = buildMarketRequestLines(doc, deriveHouse(doc),
          rebarGrade: 'A500C', concreteGrade: 'B25');
      final blocks = requests.singleWhere((r) => r['id'] == 'masonryExt');
      expect(blocks['grade'], 'aerated');
      expect(requests.map((r) => r['id']), contains('cable'));
      doc = run(doc, 'SetCost', {
        'marketSnapshot': saved(requests, [
          {...priced('masonryExt', 30000, blocks['unit'] as String)},
        ])
      });
      final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
      final part = e.marketLines.singleWhere((l) => l.id == 'masonryExt');
      expect(part.amount, (30000 * (blocks['quantity'] as double)).round());
      final line = e.lines.firstWhere((l) => l.key == 'masonryExt');
      expect(line.total, part.amount!.toDouble());
      expect(line.source, PriceSource.region);
    });

    test('changing region or currency drops the saved result', () {
      var doc =
          run(kz(), 'SetCost', {'currency': Currency.kzt, 'region': 'almaty'});
      doc = run(doc, 'SetCost', {'marketSnapshot': priceAll(doc)});
      expect(
          run(doc, 'SetCost', {'region': 'astana'}).extras.cost.marketSnapshot,
          isNull);
      expect(
          run(doc, 'SetCost', {'currency': Currency.cny})
              .extras
              .cost
              .marketSnapshot,
          isNull);
    });

    test('an old document without the new fields opens as before', () {
      final doc = kz();
      final e = estimateCost(doc, deriveHouse(doc));
      expect(e.marketSubtotal, isNull);
      expect(e.marketLines, isEmpty);
      expect(doc.extras.cost.toJson().containsKey('marketSnapshot'), false);
    });
  });

  test('a resolver answer missing a requested line is refused whole', () {
    final requests = [
      req('a', 'rebar', 1, 't', dia: 12),
      req('b', 'rebar', 1, 't', dia: 16)
    ];
    expect(
        () => validateMarketResponse({
              'version': 'v',
              'lines': [
                {'id': 'a', 'status': 'missing', 'unit': 't'}
              ]
            }, requests),
        throwsFormatException);
  });

  test('a paid row keeps a comma grade and a quoted vendor note whole', () {
    final csv = invoiceCsv([
      {'material': 'concrete', 'grade': 'B22,5', 'unit': 'm3', 'price': 41000, //
        'quantity': 12.5, 'vat': 'yes', 'delivery': 'yes'},
      {'material': 'rebar', 'grade': 'A "500" C', 'diameter_mm': 12, 'unit': 't', //
        'price': 312000, 'quantity': 1, 'vat': 'yes', 'delivery': 'no'},
    ]);
    expect(
        csv,
        'material,grade,diameter_mm,unit,price,quantity,vat,delivery\n'
        'concrete,"B22,5",,m3,41000,12.5,yes,yes\n'
        'rebar,"A ""500"" C",12,t,312000,1,yes,no\n');
  });
}
