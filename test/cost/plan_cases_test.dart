import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/budget_watch.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/deliveries.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/linear_cut.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/plan_compare.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_faces.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_sheets.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_timber.dart';
import 'package:yusal/features/editor/engine/core/analysis/services.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// The 32 worked cases of the plan (section 10.1), by their ids, each
/// asked of the code the app runs.
void main() {
  test('sheet lengths respect both maximum and step after laps', () {
    const s = SheetSpec(longest: 1450, step: 500, lap: 200);
    expect(sheetLengths(6000, s), List.filled(8, 1000));
    for (var span = 1; span <= 14000; span += 37) {
      final pieces = sheetLengths(span.toDouble(), s);
      expect(pieces.every((l) => l <= s.longest && l % s.step == 0), isTrue);
      expect(pieces.reduce((a, b) => a + b - s.lap), greaterThanOrEqualTo(span));
    }
    const bad = SheetSpec(longest: 500, step: 1000);
    expect(bad.problem, isNotNull);
    expect(() => sheetLengths(6000, bad), throwsArgumentError);
  });

  CostEstimate estimate(List<CostLine> lines,
          {int labour = 35, int reserve = 0, bool onMaterials = false}) =>
      CostEstimate(
          currency: Currency.kzt,
          lines: lines,
          labourPct: labour,
          contingencyPct: reserve,
          reserveOnMaterials: onMaterials,
          buildingArea: 100);
  CostLine line(String key, double quantity, int price,
          {bool service = false,
          PriceSource source = PriceSource.example,
          List<String> missing = const []}) =>
      CostLine(
          key: key,
          stage: 'roof',
          quantity: quantity,
          unit: 'm2',
          price: price,
          service: service,
          source: source,
          missing: missing);
  MaterialCost priced(MaterialLine l, int price,
          {List<String> loose = const []}) =>
      priceMaterials(
              [l],
              Currency.kzt,
              CostSpec(
                  prices: {l.key: price}, details: CostDetails(loose: loose)))
          .single;
  RoofFace slope(String id, double width, double length) =>
      RoofFace(id: id, side: HouseSide.front, width: width, origin: 0, pieces: [
        [
          (u: 0.0, v: 0.0),
          (u: width, v: 0.0),
          (u: width, v: length),
          (u: 0.0, v: length)
        ]
      ]);

  test('L01 the old estimate line, as it was', () {
    final e = estimate([line('roofCover', 100, 6500)], reserve: 10);
    expect([e.materials, e.labour, e.contingency, e.total],
        [650000, 227500, 87750, 965250]);
  });
  test('L02 the old list line, as it was', () {
    final m = priced(
        const MaterialLine(
            key: 'profiledSheet',
            stage: 'roof',
            quantity: 100 * 108 / 100,
            unit: 'm2'),
        2600);
    expect((m.quantity, m.total), (108, 280800));
  });

  group('sheets', () {
    for (final (id, cover, total, count, gross, money) in [
      ('R01', 1100, 1150, 20, 115.0, 299000),
      ('R02', 1150, 1200, 18, 108.0, 280800),
    ]) {
      test('$id two slopes of 10 × 5 m', () {
        final p = laySheets([slope('a', 10000, 5000), slope('b', 10000, 5000)],
            SheetSpec(cover: cover, total: total));
        expect((p.count, p.gross), (count, gross));
        final m = priced(
            MaterialLine(
                key: 'profiledSheet',
                stage: 'roof',
                quantity: p.priced,
                unit: 'm2'),
            2600);
        expect(m.total, money);
      });
    }
    test('R03 and R04 a millimetre more is a sheet more', () {
      expect(sheetRows(9900, 1100), 9);
      expect(sheetRows(9901, 1100), 10);
      expect(laySheets([slope('a', 9901, 3000)], SheetSpec.profiled).count, 10);
    });
    test('R05 a slope longer than the longest sheet', () {
      final l = sheetLengths(10000, const SheetSpec(step: 1));
      expect((l.length, l.reduce((a, b) => a + b)), (2, 10200));
    });
  });

  group('timber', () {
    test('W01 36 rafters of 5 m out of 6 m', () {
      final needs = [for (var i = 0; i < 36; i++) CutNeed('r$i', 5000)];
      final g = TimberGroup(
          key: 'rafter',
          width: 50,
          depth: 150,
          needs: needs,
          plan: cutLengths(needs, [6000]));
      expect(g.plan.bars.length, 36);
      expect(g.net, closeTo(1.35, 1e-9));
      expect(g.bought, closeTo(1.62, 1e-9));
      expect(g.plan.offcut, 36000);
      expect(
          priced(
                  MaterialLine(
                      key: 'timber',
                      stage: 'roof',
                      quantity: g.bought,
                      unit: 'm3'),
                  120000)
              .total,
          194400);
    });
    const two = [CutNeed('a', 3000), CutNeed('b', 3000)];
    test('W02 two halves without a saw cut', () {
      expect(cutLengths(two, [6000]).bars.length, 1);
    });
    test('W03 the saw takes 3 mm', () {
      expect(cutLengths(two, [6000], kerf: 3).bars.length, 2);
    });
    test('W04 7 m in one piece is not to be had from 6 m', () {
      final p = cutLengths([const CutNeed('a', 7000)], [6000]);
      expect(p.feasible, false);
      expect(p.bars, isEmpty);
      expect(p.impossible.single.id, 'a');
    });
  });

  group('the ceiling under a cold attic', () {
    // 10 × 8 m to the axes of 400 walls, a 200 wall along the middle.
    const cell = PlanRect(0, 0, 10000, 8000);
    const walls = [
      PlanRect(-200, -200, 10200, 200),
      PlanRect(-200, 7800, 10200, 8200),
      PlanRect(-200, 200, 200, 7800),
      PlanRect(9800, 200, 10200, 7800),
      PlanRect(200, 3900, 9800, 4100),
    ];
    test('C01 beams by hand', () {
      final beams = ceilingBeams([cell], walls);
      // Across the house, wall to wall: 3900 − 200 = 3700 clear, and 100 on
      // each wall. 10 m at 600 is 17 gaps, 18 lines; the first and the last
      // lie in the end walls and are not needed: 16 lines, two beams each.
      expect(beams.length, 32);
      expect({for (final b in beams) b.length}, {3900});
      // 3700 / 24 = 154, so 200 deep.
      expect(ceilingDepth(3900), 200);
      final g = TimberGroup(
          key: 'ceiling',
          width: 50,
          depth: 200,
          needs: beams,
          plan: cutLengths(beams, [6000]));
      // 32 × 3.9 × 0.05 × 0.2, and one beam out of each 6 m length.
      expect(g.net, closeTo(1.248, 1e-9));
      expect(g.bought, closeTo(1.92, 1e-9));
    });
    test('C02 no wall between: one long span, the deepest beam', () {
      final beams = ceilingBeams([cell], walls.sublist(0, 4));
      expect(beams.length, 16);
      expect({for (final b in beams) b.length}, {7800});
      expect(ceilingDepth(7800), 250);
      // Longer than any length sold: said, not joined.
      expect(cutLengths(beams, [6000]).impossible.length, 16);
    });
    test('C03 beams and boards are in the list and the estimate', () {
      var n = 0;
      final ctx = CommandContext(
          newId: () => 'c${n++}', now: () => '2026-12-29T00:00:00Z');
      HouseDocument run(
              HouseDocument doc, String kind, Map<String, dynamic> args) =>
          composeDocument(
              doc.meta,
              (executeCommand(extractDesignState(doc),
                      DesignCommand(kind, args), ctx) as Applied)
                  .newState);
      HouseDocument gable(HouseDocument doc) => run(doc, 'SetRoof', {
            'roof': {
              'type': 'gable', 'ridgeDir': 'H', 'pitchDeg': 40, 'overhang': 500
            }
          });
      final flat = createKazakhTemplate(ctx.now(), ctx.newId);
      double inner(HouseDocument d) {
        final base = deriveHouse(d).floors.last.base;
        return (footprintArea(base) -
                wallsOf(base, d.extras.foundation)
                    .where((w) => w.role == WallRole.exterior)
                    .fold(0.0, (s, w) => s + w.rect.area)) /
            1e6;
      }

      Iterable<String> keys(HouseDocument d) =>
          estimateCost(d, deriveHouse(d)).lines.map((l) => l.key);
      expect(keys(flat), isNot(contains('atticFloor')));
      final cold = gable(flat);
      expect(cold.roof.attic, isFalse);
      final e = estimateCost(cold, deriveHouse(cold));
      final l = e.lines.singleWhere((l) => l.key == 'atticFloor');
      expect(l.quantity, closeTo(inner(cold), 1e-6));
      final bought = [
        for (final k in l.kit) (k.product.line.detail, k.product.quantity)
      ];
      final beams = roofTimber(cold)!.of('ceiling')!;
      expect(bought, hasLength(2));
      expect(
          bought.firstWhere((b) => b.$1 == '25×150').$2,
          closeTo(inner(cold) * 0.025 * 1.1, 1e-6));
      expect(bought.firstWhere((b) => b.$1 == beams.section).$2,
          closeTo(beams.bought, 1e-6));
      // A lived-in attic has its lining along the slopes instead.
      final two = gable(createTemplate('two', ctx.now(), ctx.newId));
      expect(keys(two), contains('atticFloor'));
      expect(keys(run(two, 'SetAttic', {'knee': 1200})),
          isNot(contains('atticFloor')));
    });
  });

  test('contract stock is separate and owner packs round only once', () {
    MaterialCost row(String stage, double need, double covered) =>
        MaterialCost(
            line: MaterialLine(
                key: 'brick', stage: stage, quantity: need, unit: 'pcs',
                packSize: 50, pack: 'pallet'),
            key: 'brick',
            unit: 'pcs',
            quantity: need,
            covered: covered);
    final store = SiteLedger.of([
      const SiteEvent(id: 'r', kind: SiteEventKind.receive, date: '2026-12-28',
          item: 'brick', quantity: 3000)
    ]);
    final orders = ownerOrders([
      row('found', 100, 1),
      row('walls', 60, 0.5),
      row('roof', 10, 0),
      row('finish', 20, 0),
    ], store);
    expect(orders.values.map((o) => o.quantity), [0, 0, 50, 0]);
  });

  group('blocks', () {
    test('partial top course, offcuts and commercial attributes', () {
      const spec = BlockSpec(length: 600, height: 200, joint: 0, spare: 0);
      for (final draw in [false, true]) {
        expect(layWall(6000, 2850, const [], spec, 300,
            keepCourses: draw).mothers, 150);
      }
      const b = BlockSpec(length: 250, height: 65, width: 120,
          quality: 'M125 solid', pallet: 500);
      expect(piecesPerM3(MasonryUnit.brick, b, 380), 394);
      expect(mortarIn(MasonryUnit.brick, b, 380), 0.24);
    });

    for (final (id, height, net, bought) in [
      ('B01', 200, 200, 210),
      ('B02', 250, 160, 168)
    ]) {
      test('$id a wall of 6 × 4 m', () {
        final spec = BlockSpec(length: 600, height: height, joint: 0);
        final wall = layWall(6000, 4000, const [], spec, 300);
        expect(wall.mothers, net);
        final b = buyBlocks(wall.mothers + 0.0, spec);
        expect(b.quantity, bought);
        final m3 = b.quantity * blockVolume(spec, 300);
        expect(m3, closeTo(7.56, 1e-9));
        final m = priced(
            MaterialLine(
                key: 'blockAerated',
                stage: 'walls',
                quantity: b.quantity,
                unit: 'pcs',
                priceFactor: blockVolume(spec, 300)),
            28000);
        expect(m.total, 211680);
      });
    }
    test('B03 a lintel over a window is taken off once', () {
      // 4 m² and 1 m², a quarter of a square metre in common.
      const window = PlanRect(1000, 0, 3000, 2000);
      const lintel = PlanRect(1000, 1875, 3000, 2375);
      expect(30 - facesCovered([window, lintel]) / 1e6, 25.25);
    });
    test('B04 only whole pallets', () {
      final b = buy(210, pack: 60);
      expect((b.packs, b.quantity, b.spare), (4, 240, 30));
    });
    test('B05 one course of 2520 mm', () {
      final r = layRun(2520, 490, 10);
      final whole = r.blocks.where((b) => b.whole);
      expect(whole.length, 5);
      expect(whole.last.u + whole.last.length, 2490);
      expect((r.remainder, r.endPiece), (30, 20));
    });
  });

  group('packs', () {
    const screws = MaterialLine(
        key: 'screw', stage: 'roof', quantity: 800, unit: 'pcs', packSize: 250);
    test('Q01 whole packs of screws', () {
      final m = priced(screws, 25);
      expect(buy(800, pack: 250).packs, 4);
      expect((m.quantity, m.total), (1000, 25000));
    });
    test('Q02 the same screws by the piece', () {
      final m = priced(screws, 25, loose: ['screw']);
      expect((m.quantity, m.total), (800, 20000));
    });
    test('Q03 51 kg of cement is two bags', () {
      final m = priced(
          const MaterialLine(
              key: 'cement',
              stage: 'found',
              quantity: 51,
              unit: 'kg',
              packSize: 50,
              priceFactor: 0.001),
          60000);
      expect(buy(51, pack: 50).packs, 2);
      expect((m.quantity, m.total), (0.1, 6000));
    });
    test('Q04 two rooms share one pack', () {
      final b = buy(100.0 + 100, pack: 250);
      expect((b.packs, b.spare), (1, 50));
      expect(shareOut(6250, [100, 100]), [3125, 3125]);
    });
    test('Q05 the least trips by weight and by volume', () {
      expect(leastTrips(12, 26, 10, 12), 3);
    });
  });

  group('the estimate', () {
    test('Q06 no labour on what the contractor does whole', () {
      final e = estimate(
          [line('contract', 1, 100000, service: true), line('tile', 1, 40000)]);
      expect((e.labour, e.total), (14000, 154000));
    });
    test('Q07 the reserve on materials alone', () {
      final e = estimate(
          [line('tile', 1, 200000), line('crane', 1, 15000, service: true)],
          labour: 0, reserve: 10, onMaterials: true);
      expect((e.contingency, e.total), (20000, 235000));
    });
    test('Q08 no lorry for what the suppliers bring', () {
      const list = [
        MaterialLine(key: 'brick', stage: 'walls', quantity: 9000, unit: 'pcs')
      ];
      expect(deliveries(list, {}).single.trips, greaterThan(0));
      expect(deliveries(list, {'brick'}), isEmpty);
    });
    test('Q09 what is known, what is a guess and what is missing', () {
      final e = estimate([
        line('a', 1, 600, source: PriceSource.own),
        line('b', 1, 300, source: PriceSource.region),
        line('c', 1, 100, missing: ['x', 'y']),
      ]);
      expect(e.materials, 1000);
      expect(e.coverage(PriceSource.own), 0.6);
      expect(e.missing.length, 2);
    });
  });

  group('services', () {
    test('M01 nothing drawn: half a point a square metre, 8 m to each', () {
      final a = electricAllowance(100);
      expect(servicePart(ServiceState.open, 0, a.points),
          (quantity: 50, estimated: true));
      expect(servicePart(ServiceState.open, 0, a.cable),
          (quantity: 400, estimated: true));
    });
    test('M02 drawn and called done: what is drawn', () {
      final a = electricAllowance(100);
      expect(servicePart(ServiceState.done, 30, a.points),
          (quantity: 30, estimated: false));
      expect(servicePart(ServiceState.done, 250, a.cable),
          (quantity: 250, estimated: false));
    });
  });

  group('the site', () {
    SiteEvent goods(String id, SiteEventKind kind, int q, {String ref = ''}) =>
        SiteEvent(
            id: id,
            kind: kind,
            date: '2026-12-28',
            item: 'brick',
            quantity: q * 100,
            ref: ref);
    SiteEvent money(String id, SiteEventKind kind, int amount,
            {String ref = ''}) =>
        SiteEvent(
            id: id, kind: kind, date: '2026-12-28', amount: amount, ref: ref);
    test('I01 what is still to order', () {
      final book = SiteLedger.of([
        goods('r', SiteEventKind.receive, 50),
        goods('u', SiteEventKind.use, 20),
        goods('o', SiteEventKind.order, 10),
      ]);
      final short = book.stillToOrder('brick', 100);
      final b = buy(short, pack: 25);
      expect((short, b.quantity, b.spare), (40, 50, 10));
    });
    test('I02 a deposit, and part of it back', () {
      final c = SiteLedger.of([
        money('c', SiteEventKind.contract, 800000),
        money('p', SiteEventKind.pay, 200000, ref: 'c'),
        money('b', SiteEventKind.refund, 50000, ref: 'c'),
      ]).contracts['c']!;
      expect((c.netPaid, c.outstanding), (150000, 650000));
    });
    test('I03 room in the budget, then over it', () {
      expect(budgetRoom(20000000, 18640000).room, 1360000);
      final over = budgetRoom(20000000, 18640000 + 1500000);
      expect((over.room, over.over), (-140000, true));
    });
    test('I04 an order that arrives is not counted twice', () {
      final order = goods('o', SiteEventKind.order, 50);
      expect(SiteLedger.of([order]).stillToOrder('brick', 80), 30);
      // Fifty ordered serve the first stage; the second gets what is left.
      final one = SiteLedger.of([order]);
      expect(one.stillToOrder('brick', 40), 0);
      expect(one.stillToOrder('brick', 30, before: 40), 20);
      expect(
          SiteLedger.of(
                  [order, goods('r', SiteEventKind.receive, 50, ref: 'o')])
              .stillToOrder('brick', 80),
          30);
    });
    test('I05 the saving is A less B', () {
      final c = comparePlans(estimate([line('a', 1, 12600000)], labour: 0),
          estimate([line('b', 1, 10000000)], labour: 0));
      expect((c.saving, c.fair), (2600000, true));
    });
  });

  // E20: hundreds of random cases with a fixed seed.
  group('E20 random cases', () {
    test('no slope is left uncovered and no steel is lost sight of', () {
      final r = math.Random(20261228);
      for (var n = 0; n < 200; n++) {
        final w = 1000.0 + r.nextInt(14000);
        final h = 800.0 + r.nextInt(9000);
        final top = r.nextInt(3) == 0 ? 0.0 : r.nextDouble() * w;
        final lean = r.nextDouble() * (w - top);
        final face = RoofFace(
            id: 'f$n',
            side: HouseSide.front,
            width: w,
            origin: 0,
            pieces: [
              [
                (u: 0.0, v: 0.0),
                (u: w, v: 0.0),
                if (top > 0) (u: lean + top, v: h),
                (u: lean, v: h)
              ]
            ]);
        final spec = SheetSpec(
            cover: 500 + r.nextInt(650),
            longest: 3000 + r.nextInt(5000),
            lap: 100 + r.nextInt(200),
            step: 1 + r.nextInt(50));
        final p = laySheets([face], spec);
        for (var k = 0; k < 60; k++) {
          final u = r.nextDouble() * w;
          final v = r.nextDouble() * h;
          if (!face.covers(u, v)) continue;
          expect(
              p.sheets.any((s) =>
                  u >= s.u - 0.01 &&
                  u <= s.u + s.width + 0.01 &&
                  v >= s.v - 0.5 &&
                  v <= s.v + s.length + 0.5),
              true,
              reason: 'case $n at $u, $v');
        }
        expect(p.sheets.every((s) => s.length <= spec.longest), true);
        expect(
            p.sheets.fold(0.0, (s, x) => s + x.net) / 1e6, closeTo(p.net, 0.01),
            reason: 'case $n');
        expect(p.net + p.lapped + p.wasted, closeTo(p.gross, 1e-6));
        expect(p.sheets.map((s) => s.number).toSet().length, p.count);
        expect(laySheets([face], spec).length, p.length);
      }
    });

    // The least number of stock lengths, tried every way.
    int least(List<int> lengths, int stock, int kerf) {
      var best = lengths.length;
      void go(int i, List<int> room) {
        if (room.length >= best) return;
        if (i == lengths.length) {
          best = room.length;
          return;
        }
        for (var b = 0; b < room.length; b++) {
          final left = room[b] - kerf - lengths[i];
          if (left < 0) continue;
          go(i + 1, [...room]..[b] = left);
        }
        go(i + 1, [...room, stock - lengths[i]]);
      }

      go(0, const []);
      return best;
    }

    test('every mother piece adds up, and small plans are the least', () {
      final r = math.Random(7);
      for (var n = 0; n < 300; n++) {
        final kerf = r.nextInt(5);
        final lengths = [
          for (var i = 0; i < 1 + r.nextInt(7); i++) 300 + r.nextInt(5700)
        ];
        final plan = cutLengths(
            [for (final (i, l) in lengths.indexed) CutNeed('$i', l)], [6000],
            kerf: kerf);
        for (final b in plan.bars) {
          expect(b.used + b.kerf + b.offcut + b.scrap, b.stock);
        }
        expect(plan.used, lengths.fold(0, (s, l) => s + l));
        expect(plan.bars.expand((b) => b.cuts).map((c) => c.id).toSet().length,
            lengths.length);
        expect(plan.proven, true, reason: 'case $n');
        // The tried-every-way answer lets the last cut fall off the end.
        expect(plan.bars.length, least(lengths, 6000, kerf),
            reason: 'case $n $lengths');
      }
    });

    test('shares of money add up to it', () {
      final r = math.Random(3);
      for (var n = 0; n < 500; n++) {
        final total = r.nextInt(5000000) - 1000000;
        final w = [for (var i = 0; i < 1 + r.nextInt(9); i++) r.nextDouble()];
        expect(shareOut(total, w).fold(0, (s, v) => s + v), total);
      }
    });
  });

  test('what is not a quantity is refused', () {
    expect(() => buy(double.nan), throwsArgumentError);
    expect(() => buy(-1), throwsArgumentError);
    expect(() => buy(1, pack: 0), throwsArgumentError);
    expect(() => roundMoney(double.infinity), throwsArgumentError);
    expect(buy(0, pack: 60, minimum: 100).quantity, 0);
    expect(buy(12, minimum: 100).quantity, 100);
  });
}
