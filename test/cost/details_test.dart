import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/history/design_history.dart';
import 'package:yusal/features/editor/engine/core/analysis/offers.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

void main() {
  var n = 0;
  String next() => 'd${n++}';
  const stamp = '2026-12-28T00:00:00Z';
  CommandResult tryRun(
          HouseDocument doc, String kind, Map<String, dynamic> a) =>
      executeCommand(extractDesignState(doc), DesignCommand(kind, a),
          CommandContext(newId: next, now: () => stamp));
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> a) {
    final r = tryRun(doc, kind, a);
    if (r is Rejected) throw StateError('$kind: ${r.message}');
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  HouseDocument set(HouseDocument d, Map<String, dynamic> details) =>
      run(d, 'SetCostDetails', {'details': details});
  Map<String, Object?> event(String id, SiteEventKind kind,
          {int quantity = 0, int amount = 0, String ref = ''}) =>
      SiteEvent(
              id: id,
              kind: kind,
              date: '2026-12-28',
              item: goodsEvents.contains(kind) ? 'brick' : '',
              quantity: quantity,
              amount: amount,
              ref: ref)
          .toJson();
  HouseDocument book(HouseDocument d, List<Map<String, Object?>> events) =>
      run(d, 'RecordSite', {'events': events});
  Matcher refused = isA<Rejected>();
  final kz = createKazakhTemplate(stamp, next);

  test('everything set survives saving, and a default is not written', () {
    expect(encodeHouse(kz), isNot(contains('"details"')));
    var d = set(kz, {
      'sheet': {'total': 1200, 'cover': 1150, 'byCover': true},
      'timber': {'stock': 4500, 'kerf': 5, 'joinRafters': true},
      'blocks': {
        'brick': {'length': 250, 'width': 120, 'height': 88, 'pallet': 400}
      },
      'loose': ['screw'],
      'delivered': ['brick'],
      'skipped': ['connection'],
      'services': {
        'electric': {'state': 'done', 'mark': '3/10.0'}
      },
      'warmFloors': [kz.floors.first.rooms.first.id],
      'contracts': {'roof': 900000},
      'limits': {'walls': 5000000},
      'reserveOnMaterials': true,
      'formUses': 4,
      'offers': [
        const Offer(
                id: 'o1',
                vendor: 'A',
                item: 'brick',
                unit: 'pcs',
                prices: {0: 80, 1000000: 75},
                delivery: 0,
                taxIncluded: true)
            .toJson()
      ],
    });
    d = book(d, [event('e1', SiteEventKind.receive, quantity: 500)]);
    final back = loadHouse(utf8.encode(encodeHouse(d)));
    expect(back.document, d);
    expect(back.document!.extras.cost.details.toJson(),
        d.extras.cost.details.toJson());
    // Taking each back leaves nothing behind.
    final clean = set(d, {
      for (final k in d.extras.cost.details.toJson().keys)
        if (k != 'events') k: null
    });
    // The entry, and the stages it was written down by.
    expect(clean.extras.cost.details.toJson().keys, ['sevenStages', 'events']);
  });

  test('what cannot be is refused and changes nothing', () {
    for (final bad in [
      {
        'sheet': {'total': 900, 'cover': 1100}
      },
      {
        'timber': {'stock': 10}
      },
      {
        'blocks': {
          'brick': {'length': 0}
        }
      },
      {
        'contracts': {'walls': -5}
      },
      {'formUses': 0},
      {'events': <Object>[]},
      {'loose': 'screw'},
    ]) {
      expect(tryRun(kz, 'SetCostDetails', {'details': bad}), refused,
          reason: '$bad');
    }
  });

  group('E06 a price is for the block it was given for', () {
    final priced = run(
        run(kz, 'SetCost',
            {'priceKey': 'masonryExt', 'price': 41000, 'includesLabour': true}),
        'SetCost',
        {'priceKey': 'windows', 'price': 52000});
    test('another block drops it and leaves the rest', () {
      final brick = run(priced, 'SetCost', {'outerUnit': MasonryUnit.brick});
      expect(brick.extras.cost.prices, {'windows': 52000});
      expect(brick.extras.cost.installedPrices, isEmpty);
      // The same block again changes nothing.
      final same = run(priced, 'SetCost', {'outerUnit': MasonryUnit.aerated});
      expect(same.extras.cost.prices, priced.extras.cost.prices);
    });
    test('another size of it does too, more packs do not', () {
      final size = set(priced, {
        'blocks': {
          'aerated': {'length': 600, 'height': 250}
        }
      });
      expect(size.extras.cost.prices, {'windows': 52000});
      final pallets = set(priced, {
        'blocks': {
          'aerated': {'pallet': 60, 'wholePallets': true}
        }
      });
      expect(pallets.extras.cost.prices, priced.extras.cost.prices);
      final blocks = estimateCost(pallets, deriveHouse(pallets))
          .purchases
          .where((m) => m.line.key == 'blockAerated');
      for (final m in blocks) {
        expect(m.line.packs! * 60, greaterThanOrEqualTo(m.line.quantity));
      }
    });
  });

  test('old design brings back its materials but keeps current accounts', () {
    final was = set(kz, {
      'sheet': {'total': 1200, 'cover': 1100},
      'timber': {'stock': 4500, 'rafterDepth': 180},
      'blocks': {
        'aerated': {'height': 250}
      }
    });
    var now = set(kz, {
      'sheet': {'total': 1200, 'cover': 1150},
    });
    now = run(now, 'SetCost', {'priceKey': 'roofSheet', 'price': 2900});
    now = book(now, [event('paid', SiteEventKind.pay, amount: 120000)]);
    final restored = SavedPlan.restored(was, now);
    final reopened = loadHouse(utf8.encode(encodeHouse(restored))).document!;
    final cost = reopened.extras.cost;
    expect(cost.details.sheet?.cover, 1100);
    expect(cost.details.timber.stock, 4500);
    expect(cost.details.timber.rafterDepth, 180);
    expect(cost.details.block(MasonryUnit.aerated).height, 250);
    expect(cost.prices.containsKey('roofSheet'), isFalse);
    expect(SiteLedger.of(cost.details.events).paid, 120000);
  });

  test('site entries survive undo, redo and edits after undo', () {
    final h = DesignHistory(kz)..commit(set(kz, {'formUses': 2}));
    h.commit(book(h.present, [event('p', SiteEventKind.pay, amount: 200000)]));
    expect(h.undoDepth, 1);
    h.undo();
    expect(h.present.extras.cost.details.formUses, 1);
    h.commit(book(h.present, [event('r', SiteEventKind.receive, quantity: 20)]));
    expect(h.canRedo, isTrue);
    h.redo();
    expect(h.present.extras.cost.details.formUses, 2);
    h.undo();
    h.commit(set(h.present, {'formUses': 3}));
    final reopened = loadHouse(utf8.encode(encodeHouse(h.present))).document!;
    final ledger = SiteLedger.of(reopened.extras.cost.details.events);
    expect(ledger.paid, 200000);
    expect(ledger.items['brick']!.onHand, 20);
  });

  test('two receipts close two orders, not the same one twice', () {
    final d = book(kz, [
      event('a', SiteEventKind.order, quantity: 5000),
      event('b', SiteEventKind.order, quantity: 5000),
      event('b1', SiteEventKind.receive, quantity: 5000, ref: 'b'),
    ]);
    final ledger = SiteLedger.of(d.extras.cost.details.events);
    expect(ledger.openOrders, {'a': 5000});
    for (final bad in [
      event('r', SiteEventKind.receive, quantity: 1, ref: 'b'),
      event('r', SiteEventKind.receive, quantity: 5001, ref: 'a'),
      event('r', SiteEventKind.receive, quantity: 1, ref: 'b1'),
      {...event('r', SiteEventKind.receive, quantity: 1, ref: 'a'), 'item': 'sand'},
    ]) {
      expect(tryRun(d, 'RecordSite', {'events': [bad]}), refused);
    }
    final done = book(d, [
      event('a1', SiteEventKind.receive, quantity: 5000, ref: 'a'),
    ]);
    final finalBook = SiteLedger.of(done.extras.cost.details.events);
    expect(finalBook.stillToOrder('brick', 130), 30);
    expect(finalBook.openOrders, isEmpty);
  });

  test('partial deliveries respect supplier, unit and reversals', () {
    final d = book(kz, [
      {...event('a', SiteEventKind.order, quantity: 5000),
        'unit': 'pcs', 'vendor': 'A'},
      {...event('b', SiteEventKind.receive, ref: 'a', quantity: 2000),
        'unit': 'pcs', 'vendor': 'A'},
    ]);
    final current = SiteLedger.of(d.extras.cost.details.events);
    expect(current.openOrders, {'a': 3000});
    for (final (unit, vendor) in [('kg', 'A'), ('pcs', 'B')]) {
      expect(tryRun(d, 'RecordSite', {
        'events': [
          {...event('c', SiteEventKind.receive, ref: 'a', quantity: 50),
            'unit': unit, 'vendor': vendor}
        ]
      }), refused);
    }
    final undo = book(d, [event('r', SiteEventKind.reverse, ref: 'b')]);
    final reopened = SiteLedger.of(undo.extras.cost.details.events);
    expect(reopened.openOrders, {'a': 5000});
  });

  test('legacy over-receipt does not promise a second delivery', () {
    SiteEvent row(String id, String ref) => SiteEvent(
        id: id,
        kind: ref.isEmpty ? SiteEventKind.order : SiteEventKind.receive,
        date: '2026-12-28',
        item: 'brick',
        quantity: 5000,
        ref: ref);
    final l = SiteLedger.of([
      row('a', ''),
      row('b', ''),
      row('b1', 'b'),
      row('b2', 'b'),
    ]);
    expect(l.items['brick']!.needsReview, isTrue);
    expect(l.items['brick']!.onHand, 10000);
    expect(l.stillToOrder('brick', 130), 30);
  });

  group('E13 the book of the site', () {
    test('an entry sent twice is written once', () {
      final e = event('a', SiteEventKind.pay, amount: 100);
      final d = book(book(kz, [e]), [e]);
      expect(d.extras.cost.details.events.length, 1);
      expect(
          tryRun(d, 'RecordSite', {
            'events': [event('a', SiteEventKind.pay, amount: 200)]
          }),
          refused);
    });
    test('part of an order comes, some goes back, nothing is lost', () {
      final d = book(kz, [
        event('o', SiteEventKind.order, quantity: 100),
        event('r1', SiteEventKind.receive, quantity: 40, ref: 'o'),
        event('r2', SiteEventKind.receive, quantity: 30, ref: 'o'),
        event('u', SiteEventKind.use, quantity: 25),
        event('b', SiteEventKind.sendBack, quantity: 10),
        event('w', SiteEventKind.spoil, quantity: 5),
        event('p', SiteEventKind.putBack, quantity: 3),
      ]);
      final i = SiteLedger.of(d.extras.cost.details.events).items['brick']!;
      expect((i.onHand, i.onTheWay, i.spent), (33, 30, 22));
      expect(i.received + i.putBack + i.leftover,
          i.onHand + i.used + i.sentBack + i.spoiled);
      for (final e in [
        event('x', SiteEventKind.use, quantity: 34),
        event('x', SiteEventKind.sendBack, quantity: 34),
        event('x', SiteEventKind.putBack, quantity: 23),
        event('x', SiteEventKind.receive, quantity: 1, ref: 'no'),
        event('x', SiteEventKind.reverse, ref: 'r1'),
        event('x', SiteEventKind.reverse, ref: 'o'),
      ]) {
        expect(
            tryRun(d, 'RecordSite', {
              'events': [e]
            }),
            refused,
            reason: '$e');
      }
    });
    test('a mistake is taken back once, and stays to be read', () {
      var d = book(kz, [
        event('c', SiteEventKind.contract, amount: 800000),
        event('p', SiteEventKind.pay, amount: 200000, ref: 'c'),
      ]);
      expect(
          tryRun(d, 'RecordSite', {
            'events': [event('x', SiteEventKind.reverse, ref: 'c')]
          }),
          refused);
      d = book(d, [event('x', SiteEventKind.reverse, ref: 'p')]);
      final l = SiteLedger.of(d.extras.cost.details.events);
      expect((l.paid, l.outstanding), (0, 800000));
      expect(d.extras.cost.details.events.length, 3);
      expect(
          tryRun(d, 'RecordSite', {
            'events': [event('y', SiteEventKind.reverse, ref: 'p')]
          }),
          refused);
      expect(
          tryRun(d, 'RecordSite', {
            'events': [event('y', SiteEventKind.refund, amount: 1, ref: 'c')]
          }),
          refused);
    });
    test('money in the book keeps its currency', () {
      final d = book(kz, [event('p', SiteEventKind.pay, amount: 5)]);
      expect(tryRun(d, 'SetCost', {'currency': Currency.cny}), refused);
    });
    test('what the house will have cost counts nothing twice', () {
      final l = SiteLedger.of([
        const SiteEvent(
            id: 'c',
            kind: SiteEventKind.contract,
            date: '2026-12-01',
            amount: 800,
            stage: 'walls'),
        const SiteEvent(
            id: 'p',
            kind: SiteEventKind.pay,
            date: '2026-12-02',
            amount: 200,
            ref: 'c'),
        const SiteEvent(
            id: 'q',
            kind: SiteEventKind.pay,
            date: '2026-12-02',
            amount: 100,
            stage: 'roof'),
      ]);
      final f = atCompletion(l, {'walls': 700, 'roof': 300, 'mep': 50}, 150);
      // Paid 300, agreed and unpaid 600, roof 200 and services 50 to come;
      // the walls ran 100 over, out of the reserve.
      expect(f, (
        spent: 300,
        committed: 600,
        forecast: 250,
        reserve: 50,
        total: 1200
      ));
    });
  });

  test('replace the default pack after deducting orders across stages', () {
    MaterialCost stage(String name) => MaterialCost(
        line: MaterialLine(key: 'brick', stage: name, unit: 'pcs',
            quantity: 6, packSize: 10),
        key: 'brick', unit: 'pcs', quantity: 10);
    final first = stage('walls');
    final book = SiteLedger.of(const [
      SiteEvent(id: 'order', kind: SiteEventKind.order, item: 'brick',
          unit: 'pcs', quantity: 100, date: '2026-12-27')
    ]);
    final need = offerNeed(first, [first, stage('roof')], book);
    expect(need, 11);
    final offers = [
      for (final pack in [0, 600])
        Offer(id: 'p$pack', vendor: 'Yard', item: 'brick', unit: 'pcs',
            prices: const {0: 100}, pack: pack, delivery: 0, taxIncluded: true)
    ];
    final result = compareOffers(need, offers, '2026-12-28',
        defaultPack: first.defaultPack);
    expect(result.map((o) => o.quantity), [12, 20]);
  });

  test('compare extra packs at a cheaper tier with freight included', () {
    Offer offer(String id, int freight) => Offer(
        id: id, vendor: id, item: 'brick', unit: 'pcs', pack: 500,
        prices: const {0: 100, 1100: 60, 1500: 50, 2000: 45},
        delivery: freight, taxIncluded: true);
    final list = compareOffers(9, [
      offer('far', 300), offer('near', 100),
      const Offer(id: 'flat', vendor: 'flat', item: 'brick', unit: 'pcs',
          prices: {0: 100}, delivery: 0, taxIncluded: true)
    ], '2026-12-28');
    expect(list.map((o) => o.total), [850, 900, 1050]);
    expect((list.first.quantity, list.first.price), (15, 50));
  });

  test('offers by what they cost on the site', () {
    Offer offer(String id, Map<int, int> prices,
            {int? delivery = 0,
            bool? tax = true,
            int pack = 0,
            String until = ''}) =>
        Offer(
            id: id,
            vendor: id,
            item: 'brick',
            unit: 'pcs',
            prices: prices,
            delivery: delivery,
            taxIncluded: tax,
            pack: pack,
            validUntil: until);
    final list = compareOffers(
        1000,
        [
          offer('dear', {0: 100}),
          offer('unsaid', {0: 50}, delivery: null),
          offer('steps', {0: 120, 100000: 80}, delivery: 15000),
          offer('packs', {0: 90}, pack: 60000),
          offer('old', {0: 10}, until: '2026-12-01'),
          offer('big', {200000: 1}),
        ],
        '2026-12-28');
    expect([
      for (final l in list) (l.offer.id, l.total)
    ], [
      ('steps', 95000),
      ('dear', 100000),
      ('packs', 108000),
      ('unsaid', 50000),
      ('old', 10000)
    ]);
  });
}
