import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_faces.dart';
import 'package:yusal/features/editor/engine/core/analysis/surface_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/utility_plan.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// Everything else a house takes (6.1 of the plan): counted by hand here,
/// bought in what it is sold in, and in the budget once.
double serviceWire(HouseDocument d) => utilityTakeoff(d).powerCable;

void main() {
  var n = 0;
  String next() => 'f${n++}';
  const stamp = '2026-12-28T00:00:00Z';
  HouseDocument run(HouseDocument d, String kind, Map<String, dynamic> a) {
    final r = executeCommand(extractDesignState(d), DesignCommand(kind, a),
        CommandContext(newId: next, now: () => stamp));
    if (r is Rejected) throw StateError('$kind: ${r.message}');
    return composeDocument(d.meta, (r as Applied).newState);
  }

  HouseDocument details(HouseDocument d, Map<String, dynamic> patch) =>
      run(d, 'SetCostDetails', {'details': patch});
  final flat = createKazakhTemplate(stamp, next);
  HouseDocument roofed(String type, {bool attic = false, RoofCovering? c}) {
    final d = run(
        attic
            ? run(flat, 'CopyFloor', {'floorId': flat.floors.first.id})
            : flat,
        'SetRoof',
        {
          'roof': {
            'type': type,
            if (type == 'gable') 'ridgeDir': 'H',
            'pitchDeg': 35,
            'overhang': 500,
            if (attic) ...{'attic': true, 'knee': 1200},
          }
        });
    return c == null ? d : run(d, 'SetExterior', {'roof': c});
  }

  final houses = {
    'flat': flat,
    'gable': roofed('gable'),
    'attic': roofed('gable', attic: true),
    'hip, shingle': roofed('hip', c: RoofCovering.shingle),
    'hip, tile': roofed('hip', c: RoofCovering.clayTile),
    for (final f in FacadeFinish.values)
      f.name: run(flat, 'SetExterior', {'facade': f}),
    'two floors': loadHouse(
            File('test/fixtures/full_two_floor_gable.house').readAsBytesSync())
        .document!,
  };
  List<MaterialLine> list(HouseDocument d) => materialList(d, deriveHouse(d));
  CostEstimate cost(HouseDocument d) =>
      estimateCost(d, deriveHouse(d), currency: Currency.kzt);
  double need(List<MaterialLine> l, String key) =>
      l.where((m) => m.key == key).fold(0.0, (s, m) => s + m.quantity);

  group('tiles', () {
    const spec = FloorSpec(joint: 0);
    PlanRect room(double w, double h) => PlanRect(0, 0, w, h);
    test('a room of whole tiles', () {
      expect(
          layTiles([
            [room(3000, 2400)]
          ], spec),
          (whole: 20, cut: 0, tiles: 20));
    });
    test('strips for one edge share a tile', () {
      // 3200: five whole and 200 left; three strips of 200 less the saw
      // come from two tiles (600 = 200 + 200 and two saw cuts).
      final c = layTiles([
        [room(3200, 2400)]
      ], spec);
      expect((c.whole, c.cut, c.tiles), (20, 4, 22));
    });
    test('offcuts are used in the next room, corners are not shared', () {
      final one = layTiles([
        [room(3200, 600)]
      ], spec);
      final two = layTiles([
        [room(3200, 600)],
        [room(3200, 600)]
      ], spec);
      expect((one.tiles, two.tiles), (6, 11));
      expect(
          layTiles([
            [room(700, 700)]
          ], spec)
              .tiles,
          1 + 1 + 1 + 1);
    });
    test('the joint counts, and an L-shaped room is one room', () {
      expect(
          layTiles([
            [room(3008, 600)]
          ], const FloorSpec())
              .tiles,
          5);
      final l = layTiles([
        [const PlanRect(0, 0, 1200, 600), const PlanRect(0, 600, 600, 1200)]
      ], spec);
      expect((l.whole, l.tiles), (3, 3));
    });
  });

  group('boards', () {
    const spec = FloorSpec(boardLength: 1200, boardWidth: 200);
    test('the end of a row starts the next', () {
      // Rows of 3000: two whole and 600; the 597 left after the cut starts
      // the second row, which then needs 2403.
      expect(
          layBoards([
            [const PlanRect(0, 0, 3000, 200)]
          ], spec),
          3);
      expect(
          layBoards([
            [const PlanRect(0, 0, 3000, 400)]
          ], spec),
          6);
      expect(
          layBoards([
            [const PlanRect(0, 0, 2990, 400)]
          ], spec),
          5);
    });
    test('a stub too short to use is left', () {
      // 1000 out of 1200 leaves 197 every time.
      expect(
          layBoards([
            [const PlanRect(0, 0, 1000, 1000)]
          ], spec),
          5);
    });
    test('never less than the floor', () {
      for (final h in houses.values) {
        final area = need(list(h), 'laminate');
        var dry = 0.0;
        for (final (i, f) in h.floors.indexed) {
          for (final r in f.rooms) {
            if (!usesTileFinish(r.type)) {
              dry +=
                  deriveHouse(h).floors[i].base.roomsById[r.id]?.clearArea ?? 0;
            }
          }
        }
        expect(area, greaterThanOrEqualTo(dry / 1e6));
        expect(area, lessThan(dry / 1e6 * 1.25));
      }
    });
  });

  test('underlay goes on in strips, laps and all', () {
    final shape = roofShape(roofed('gable'))!;
    final f = shape.faces.first;
    final strips = ((f.rise - 150) / 1350).ceil();
    final run = strips * f.width * shape.faces.length / 1000;
    expect(underlayMetres(shape),
        closeTo(run + ((run / 49.85).ceil() - 1) * .15, .01));
    final m = list(roofed('gable')).firstWhere((l) => l.key == 'roofMembrane');
    expect(m.packs, (m.quantity / 75).ceil());
    // A hip roof has no more of it than its strips are long.
    final hip = roofShape(roofed('hip'))!;
    expect(underlayMetres(hip) * 1.5, greaterThan(hip.area / 1e6));
    expect(underlayMetres(hip) * 1.5, lessThan(hip.area / 1e6 * 1.45));
  });

  test('concrete, bar and bags by kind', () {
    final l = list(flat);
    expect({for (final m in l.where((m) => m.key == 'rebar')) m.detail},
        {'Ø6', 'Ø8', 'Ø10', 'Ø12'});
    for (final m in l.where((m) => m.key == 'rebar')) {
      expect(
          m.weight,
          closeTo(m.packs! * 11.7 * barKgPerM(int.parse(m.detail.substring(1))),
              1e-6));
    }
    // Ready-mixed or mixed on site, never both.
    expect(l.any((m) => m.key == 'cement'), false);
    final own = list(run(flat, 'SetCost', {'concreteOnSite': true}));
    expect(own.any((m) => m.key == 'concrete'), false);
    expect(
        own
            .where((m) => m.key == 'cement')
            .every((m) => m.packs == (m.quantity / 50 - 1e-9).ceil()),
        true);
  });

  test('wires and pipes are bought by what they are for', () {
    double bought(HouseDocument d, String key, [String size = '']) => list(d)
        .where((m) => m.key == key && m.detail == size)
        .fold(0.0, (s, m) => s + m.quantity);
    double line(HouseDocument d, String key) =>
        cost(d).lines.firstWhere((l) => l.key == key).quantity;
    expect(bought(flat, 'cable', '3×1.5') + bought(flat, 'cable', '3×2.5'),
        closeTo(line(flat, 'cable'), 1e-6));
    // One socket drawn and called done: its own wire and no other.
    final socket = run(flat, 'AddUtility', {
      'floorId': flat.floors.first.id,
      'kind': UtilityKind.socket,
      'x': 1500,
      'y': 1500
    });
    final done = details(socket, {
      'services': {
        'electric': {'state': 'done'}
      }
    });
    expect(bought(done, 'cable', '3×1.5'), 0);
    expect(bought(done, 'cable', '3×2.5'), greaterThan(0));
    // No water: its pipe goes, the drains and the heating stay.
    final dry = details(flat, {
      'services': {
        'water': {'state': 'none'}
      }
    });
    expect(bought(flat, 'waterPipe'), greaterThan(0));
    expect(bought(dry, 'waterPipe'), 0);
    expect(bought(dry, 'drainPipe'), bought(flat, 'drainPipe'));
    expect(bought(dry, 'heatPipe'), bought(flat, 'heatPipe'));
    expect(bought(dry, 'drainPipe') + bought(dry, 'heatPipe'),
        closeTo(line(dry, 'pipe'), 1e-6));
  });

  test('a socket upstairs has the rise in its wire', () {
    final two = run(flat, 'CopyFloor', {'floorId': flat.floors.first.id});
    double wire(HouseDocument d, String floor) => serviceWire(run(
        d,
        'AddUtility',
        {'floorId': floor, 'kind': UtilityKind.socket, 'x': 1500, 'y': 1500}));
    expect(wire(two, two.floors.last.id) - wire(two, two.floors.first.id),
        closeTo(two.floors.first.height * 1.15 / 1000, .2));
  });

  test('boards used over again are bought once', () {
    final once = cost(flat);
    final four = cost(details(flat, {'formUses': 4}));
    double boards(CostEstimate e) => e.purchases
        .where((c) => c.key == 'formBoard')
        .fold(0.0, (s, c) => s + c.quantity);
    expect(boards(four), closeTo(boards(once) / 4, 1e-6));
    expect(four.total, lessThan(once.total));
  });

  test('insulation costs by its thickness, the price given for it does not',
      () {
    final e = cost(flat);
    int price(CostEstimate e, String id) =>
        e.purchases.firstWhere((c) => c.line.id == id).price!;
    expect(price(e, 'insulation/150 mm'), price(e, 'insulation/100 mm') * 1.5);
    final own =
        cost(run(flat, 'SetCost', {'priceKey': 'insulation', 'price': 4000}));
    expect(price(own, 'insulation/150 mm'), 4000);
  });

  test('a slab foundation is the ground floor already', () {
    expect(cost(flat).lines.any((l) => l.key == 'groundFloor'), true);
    final slab = run(flat, 'SetFoundation', {'type': FoundationType.slab});
    final e = cost(slab);
    expect(e.lines.any((l) => l.key == 'groundFloor'), false);
    expect(
        e.purchases.any((c) => c.line.lines.containsKey('groundFloor')), false);
  });

  for (final h in houses.entries) {
    test('${h.key}: everything bought is in the budget, once', () {
      final e = cost(h.value);
      for (final c in e.purchases) {
        expect(c.line.lines, isNotEmpty,
            reason: '${c.line.stage} ${c.line.id}');
      }
      // The budget's materials are the list and what is priced whole.
      final whole =
          e.lines.where((l) => l.kit.isEmpty).fold(0.0, (s, l) => s + l.total);
      final bought = e.purchases.fold(0.0, (s, c) => s + c.total);
      expect(e.materials, closeTo(whole + bought, .5));
    });

    test('${h.key}: what is not needed is gone from both', () {
      final all = cost(h.value);
      for (final key in {for (final l in all.lines) l.key}) {
        final e = cost(details(h.value, {
          'skipped': [key]
        }));
        expect(e.lines.any((l) => l.key == key), false, reason: key);
        expect(e.purchases.any((c) => c.line.lines.containsKey(key)), false,
            reason: key);
        expect(e.total, lessThan(all.total), reason: key);
      }
    });
  }

  test('a tile price moves the budget by the tiles', () {
    final before = cost(flat);
    final after =
        cost(run(flat, 'SetCost', {'priceKey': 'tile', 'price': 9000}));
    MaterialCost tile(CostEstimate e) =>
        e.purchases.firstWhere((c) => c.key == 'tile');
    expect(after.materials - before.materials,
        closeTo(tile(after).total - tile(before).total, .5));
    expect(after.materials, greaterThan(before.materials));
  });
}
