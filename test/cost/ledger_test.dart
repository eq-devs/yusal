import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_faces.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_sheets.dart';
import 'package:yusal/features/editor/engine/core/analysis/services.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// The budget and the shopping list are one book: every way of adding it
/// up gives the same money.
void main() {
  var n = 0;
  String next() => 'l${n++}';
  const stamp = '2026-12-28T00:00:00Z';
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> a) {
    final r = executeCommand(extractDesignState(doc), DesignCommand(kind, a),
        CommandContext(newId: next, now: () => stamp));
    if (r is Rejected) throw StateError('$kind: ${r.message}');
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  HouseDocument details(HouseDocument doc, CostDetails d,
      {CostSpec Function(CostSpec)? also}) {
    final cost = doc.extras.cost.copyWith(details: d);
    return withExtras(
        doc, doc.extras.copyWith(cost: also == null ? cost : also(cost)));
  }

  final flat = createKazakhTemplate(stamp, next);
  HouseDocument roofed(String type, [RoofCovering? c]) {
    final d = run(flat, 'SetRoof', {
      'roof': {
        'type': type,
        if (type == 'gable') 'ridgeDir': 'H',
        'pitchDeg': 30,
        'overhang': 500
      }
    });
    return c == null ? d : run(d, 'SetExterior', {'roof': c});
  }

  HouseDocument file(String name) =>
      loadHouse(File('test/fixtures/$name').readAsBytesSync()).document!;
  final houses = {
    'flat': flat,
    'gable': roofed('gable'),
    'profiled': roofed('gable', RoofCovering.profiled),
    'hip': roofed('hip'),
    'two floors': file('full_two_floor_gable.house'),
  };
  CostEstimate cost(HouseDocument d, {PriceBook? book}) =>
      estimateCost(d, deriveHouse(d), currency: Currency.kzt, book: book);
  CostLine line(CostEstimate e, String key) =>
      e.lines.firstWhere((l) => l.key == key);
  bool has(CostEstimate e, String key) => e.lines.any((l) => l.key == key);

  group('every way of adding up is the same money', () {
    for (final h in houses.entries) {
      test(h.key, () {
        final derived = deriveHouse(h.value);
        final e = estimateCost(h.value, derived, currency: Currency.kzt);
        expect(costStages.fold(0.0, (s, k) => s + e.stageTotal(k)),
            closeTo(e.materials + e.labour, 1e-6));
        final b = costBreakdown(h.value, derived, estimate: e);
        expect(b.parts.fold(0.0, (s, p) => s + p.budget),
            closeTo(e.materials + e.labour, 1e-6));
        expect(b.purchase, e.purchases.fold(0.0, (s, m) => s + m.total));
        // What a product costs is shared out to the lines it goes into, to
        // the last tenge.
        for (final l in e.lines.where((l) => l.kit.isNotEmpty)) {
          expect(l.total, l.kit.fold(0, (s, p) => s + p.amount), reason: l.key);
          expect(l.mix.values.fold(0, (s, v) => s + v), l.total);
        }
        for (final m in e.purchases) {
          if (m.line.lines.isEmpty) continue;
          final kits = e.lines
              .expand((l) => l.kit)
              .where((p) => identical(p.product, m));
          final whole = m.line.parts.values.fold(0.0, (s, v) => s + v) -
              m.line.lines.values.fold(0.0, (s, v) => s + v);
          if (whole.abs() < 1e-6) {
            expect(kits.fold(0, (s, p) => s + p.amount), m.full,
                reason: m.line.id);
          }
        }
        expect(
            e.lines.every((l) =>
                l.quantity.isFinite && l.quantity > 0 && l.total.isFinite),
            true);
      });
    }
  });

  /// The blocks of a flat roof's parapet by hand: once round the house, the
  /// corners laid once, from the roof slab up.
  double parapetMasonry(HouseDocument d) {
    final t = structuralThickness(d);
    final round = outlineLength(deriveHouse(d).floors.last.base) - 4 * t;
    return round * (d.roof.parapetHeight! - d.defaults.slabThickness) * t / 1e9;
  }

  test('flat template purchases use the blocks in the wall drawings', () {
    final g = deriveHouse(flat);
    final net = laidWallsOf(flat, g, exterior: true).fold(
        0, (n, w) => n + wallLayout(flat, g, w.wall.segment.ref)!.mothers);
    final blocks = cost(flat).purchases
        .where((m) => m.line.key == 'blockAerated')
        .fold(0.0, (s, m) => s + (m.line.parts['outerWalls'] ?? 0));
    // The drawings are of the walls; the parapet stands over them.
    final parapet = parapetMasonry(flat) *
        piecesPerM3(MasonryUnit.aerated, flat.extras.cost.details.block(MasonryUnit.aerated), structuralThickness(flat));
    expect(parapet, greaterThan(0));
    expect(blocks, closeTo(net + parapet, 1e-6));
    expect(blocks, greaterThan(0));
  });

  test('a price of steel moves the budget and the list by the same sum', () {
    final d = houses['profiled']!;
    final dear =
        run(d, 'SetCost', {'priceKey': 'profiledSheet', 'price': 3600});
    final a = cost(d);
    final b = cost(dear);
    double list(CostEstimate e) => e.purchases.fold(0.0, (s, m) => s + m.total);
    expect(b.materials - a.materials, closeTo(list(b) - list(a), 1e-6));
    expect(b.materials, greaterThan(a.materials));
    expect(line(b, 'roofCover_profiled').from(PriceSource.own), greaterThan(0));
    expect(line(b, 'roofCover_profiled').from(PriceSource.example),
        greaterThan(0));
  });

  test('sheets are bought as laid, with nothing on top', () {
    final d = houses['profiled']!;
    final p = roofSheets(d)!;
    final row = cost(d)
        .purchases
        .firstWhere((m) => m.line.key == 'profiledSheet' && m.line.waste == 0);
    expect(row.quantity, closeTo(p.priced, 1e-9));
  });

  group('contracts and the family doing it itself', () {
    test('a stage given away whole costs what was agreed', () {
      final d = details(flat, CostDetails(contracts: const {'walls': 5000000}));
      final e = cost(d);
      expect(e.stageTotal('walls'), 5000000);
      expect(e.stageLabour('walls'), 0);
      // The list still says what the walls take, but the family buys none.
      final walls = e.purchases.where((m) => m.line.stage == 'walls');
      expect(walls, isNotEmpty);
      expect(walls.fold(0.0, (s, m) => s + m.total), 0);
      // A dearer block does not move an agreed sum (E07).
      final dear =
          cost(run(d, 'SetCost', {'priceKey': 'blockAerated', 'price': 90000}));
      expect(dear.stageTotal('walls'), 5000000);
      expect(dear.total, closeTo(e.total, 1e-6));
    });
    test('a line priced with its installation has no labour', () {
      var d = run(houses['profiled']!, 'SetCost',
          {'priceKey': 'roofCover_profiled', 'price': 9000});
      d = withExtras(
          d,
          d.extras.copyWith(
              cost: d.extras.cost
                  .copyWith(installedPrices: ['roofCover_profiled'])));
      final e = cost(d);
      final l = line(e, 'roofCover_profiled');
      expect(l.total, closeTo(l.quantity * 9000, 1e-6));
      expect(e.lineLabour(l), 0);
      expect(e.purchases.firstWhere((m) => m.line.key == 'profiledSheet').total,
          0);
    });
  });

  test('lorries only for what no supplier brings', () {
    final e = cost(flat);
    expect(
        line(e, 'delivery').quantity, e.trips.fold(0, (s, t) => s + t.trips));
    final all = cost(details(
        flat,
        CostDetails(
            delivered: {for (final m in e.purchases) m.line.key}.toList())));
    expect(has(all, 'delivery'), false);
  });

  group('services', () {
    test('three sockets do not make a cheaper house', () {
      final before = cost(flat);
      final d = run(flat, 'AddUtility', {
        'floorId': flat.floors.first.id,
        'kind': UtilityKind.socket,
        'x': 1500,
        'y': 1500
      });
      expect(line(cost(d), 'elecPoint').quantity,
          line(before, 'elecPoint').quantity);
      final mark = serviceMark(d, ServiceKind.electric);
      final done = details(
          d,
          CostDetails(services: {
            ServiceKind.electric: ServiceSpec(ServiceState.done, mark: mark)
          }));
      final e = cost(done);
      expect(line(e, 'elecPoint').quantity, 1);
      expect(e.serviceChanged, isEmpty);
      // The rest stays as it was.
      expect(line(e, 'pipe').quantity, line(before, 'pipe').quantity);
      // Drawing on asks for another look, and loses nothing.
      final more = run(done, 'AddUtility', {
        'floorId': flat.floors.first.id,
        'kind': UtilityKind.socket,
        'x': 2500,
        'y': 1500
      });
      expect(cost(more).serviceChanged, {ServiceKind.electric});
      expect(line(cost(more), 'elecPoint').quantity, 2);
    });
    test('a warm floor takes the place of the radiators of its room', () {
      final e = cost(flat);
      final d = details(
          flat,
          CostDetails(warmFloors: [
            for (final f in flat.floors)
              for (final r in f.rooms) r.id
          ]));
      final warm = cost(d);
      expect(has(e, 'floorPipe'), false);
      expect(line(warm, 'floorPipe').quantity, greaterThan(300));
      expect(line(warm, 'boiler').quantity, 1);
      expect(has(warm, 'radiator'), false);
    });
    test('what the house does not need is not in it', () {
      final d = details(
          flat,
          CostDetails(skipped: const [
            'connection'
          ], services: const {
            ServiceKind.heating: ServiceSpec(ServiceState.none)
          }));
      final e = cost(d);
      expect(['connection', 'boiler', 'radiator'].any((k) => has(e, k)), false);
    });
  });

  group('walls and roofs measured once', () {
    test('corners and meetings of walls are laid once', () {
      final d = houses['flat']!;
      final derived = deriveHouse(d);
      final wt = wallTakeoff(d, derived);
      final st = structureTakeoff(d, derived);
      final m = masonryVolumes(d, wt, st);
      final t = structuralThickness(d);
      final base = derived.floors.first.base;
      // By hand: a ring of the outline less four corners.
      final face = outlineLength(base) * wt.height -
          wt.exteriorOpenings -
          4 * t * wt.height;
      final belt = (outlineLength(base) - 4 * t) * ringBeamHeight;
      final outside = (m.exterior - parapetMasonry(d)) * 1e9 / t;
      expect(outside, lessThanOrEqualTo(face - belt + 1));
      expect(outside, greaterThan((face - belt) * 0.9));
    });
    test('the slopes measure what they cover on the ground', () {
      for (final type in ['gable', 'hip']) {
        final d = roofed(type);
        final s = roofShape(d)!;
        final w = d.footprint.width + 1000.0;
        final h = d.footprint.depth + 1000.0;
        expect(s.area * 0.8660254, closeTo(w * h, w * h * 1e-6), reason: type);
        expect(roofTakeoff(d)!.area, closeTo(s.area / 1e6, 1e-6));
      }
    });
  });
}
