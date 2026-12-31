import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';
import 'package:yusal/features/editor/engine/core/analysis/seven_stages.dart';
import 'package:yusal/features/editor/engine/core/analysis/structure_gaps.dart';
import 'package:yusal/features/editor/engine/core/analysis/structure_members.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/analysis/work_packages.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/solids.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

const kzt = Currency.kzt;

HouseDocument run(HouseDocument d, String kind, Map<String, dynamic> args) {
  var n = 0;
  final r = executeCommand(
      extractDesignState(d),
      DesignCommand(kind, args),
      CommandContext(
          newId: () => 'n${n++}', now: () => '2026-12-30T00:00:00Z'));
  if (r is Rejected) throw StateError('$kind $args: ${r.message}');
  return composeDocument(d.meta, (r as Applied).newState);
}

HouseDocument structure(HouseDocument d, Map<String, dynamic> s) =>
    run(d, 'SetStructure', {'structure': s});
HouseDocument details(HouseDocument d, Map<String, dynamic> s) =>
    run(d, 'SetCostDetails', {'details': s});

HouseDocument reload(HouseDocument d) =>
    loadHouse(utf8.encode(encodeHouse(d))).document!;

CostEstimate price(HouseDocument d) =>
    estimateCost(d, deriveHouse(d), currency: kzt);

Map<String, dynamic> member(String kind, int w, int d,
        {List<String> at = const [], int bars = 4, String over = 'bearing'}) =>
    {
      'id': kind,
      'kind': kind,
      'width': w,
      'depth': d,
      'bars': bars,
      if (at.isNotEmpty) 'at': at,
      if (kind == 'beam') 'over': over,
    };

List<String> places(HouseDocument d, {bool corners = true}) => [
      for (final p in columnPlaces(d, deriveHouse(d), 0))
        if (!corners || p.corner) p.place
    ];

void main() {
  var n = 0;
  final flat = createKazakhTemplate('2026-12-30T00:00:00Z', () => 't${n++}');

  group('solids', () {
    test('openings that overlap and leave the wall are taken once', () {
      const wall = Solid(0, 4000, 0, 200, 0, 3000);
      final left = volumeLess(wall, const [
        Solid(500, 1500, 0, 200, 0, 2000),
        Solid(1000, 2000, 0, 200, 1000, 2500),
        Solid(3500, 4500, 0, 200, 0, 1000),
      ]);
      expect(left / 1e9, closeTo(1.7, 1e-9));
      expect(left / 200 / 1e6, closeTo(8.5, 1e-9));
    });
    test('a wall with one opening', () {
      expect(
          volumeLess(const Solid(0, 4000, 0, 200, 0, 3000),
                  const [Solid(1000, 2000, 0, 200, 0, 2000)]) /
              1e9,
          closeTo(2, 1e-9));
    });
    test('a beam cast with its slab', () {
      const slab = Solid(0, 4000, 0, 3000, 2850, 3000);
      const beam = Solid(0, 4000, 1000, 1250, 2600, 3000);
      expect(slab.meet(beam).volume / 1e9, closeTo(0.15, 1e-9));
      expect(unionVolume(const [slab, beam]) / 1e9, closeTo(2.05, 1e-9));
    });
    test('columns and a beam that meet', () {
      final columns = [
        for (var i = 0; i < 4; i++)
          Solid(i * 1000, i * 1000 + 200, 0, 300, 0, 2500)
      ];
      expect(unionVolume(columns) / 1e9, closeTo(0.6, 1e-9));
      // 0.24 m³ of beam, 0.012 of it inside a column.
      const beam = Solid(100, 4100, 0, 300, 2300, 2500);
      const one = Solid(0, 300, 0, 300, 0, 2500);
      expect(beam.volume / 1e9, closeTo(0.24, 1e-9));
      expect(one.meet(beam).volume / 1e9, closeTo(0.012, 1e-9));
      expect(volumeLess(beam, const [one]) / 1e9, closeTo(0.228, 1e-9));
    });
    test('nothing is made of nothing', () {
      expect(unionVolume(const []), 0);
      expect(volumeLess(const Solid(0, 0, 0, 1, 0, 1), const []), 0);
    });
  });

  group('every wall by itself', () {
    for (final (name, d) in [
      ('one floor', flat),
      ('two floors', run(flat, 'CopyFloor', {'floorId': flat.floors.first.id})),
      (
        'a drawn house',
        loadHouse(File('test/fixtures/full_two_floor_gable.house')
                .readAsBytesSync())
            .document!
      ),
    ]) {
      test('$name: walls add up to the house', () {
        final g = deriveHouse(d);
        final st = structureTakeoff(d, g);
        final v = masonryVolumes(d, wallTakeoff(d, g), st);
        double sum(bool exterior) => wallMasonry(d, g, exterior: exterior)
            .fold(0.0, (s, w) => s + w.masonry);
        expect(sum(true) + st.gableArea * structuralThickness(d) / 1e9,
            closeTo(v.exterior, 1e-6));
        expect(sum(false), closeTo(v.interior, 1e-6));
      });
      test('$name: every product adds up over its elements', () {
        for (final l in materialList(d, deriveHouse(d))) {
          double all(Map<String, double> m) =>
              m.values.fold(0.0, (s, x) => s + x);
          expect(all(l.elements), closeTo(all(l.parts), 1e-6 * all(l.parts)),
              reason: l.id);
        }
      });
    }

    test('a belt is cast once where two walls meet', () {
      final d = deriveHouse(flat);
      final top = wallHeight(flat, 0);
      final walls = wallsOf(d.floors.first.base, flat.extras.foundation);
      Solid belt(WallInfo w, (double, double) across) {
        final (lo, hi) = across;
        final a = w.segment.start.pos.toDouble();
        final b = w.segment.end.pos.toDouble();
        return w.horizontal
            ? Solid(a, b, lo, hi, top - ringBeamHeight, top)
            : Solid(lo, hi, a, b, top - ringBeamHeight, top);
      }

      final outer = [
        for (final w in walls)
          if (w.role == WallRole.exterior) w
      ];
      // An inner belt stops at the face of the outside wall, insulation and
      // all; two inner ones share the place they cross in.
      final whole = [
        for (final w in outer)
          belt(
              w,
              w.horizontal
                  ? (w.rect.bottom, w.rect.top)
                  : (w.rect.left, w.rect.right))
      ];
      final inner = [
        for (final w in walls)
          if (w.role == WallRole.bearing) belt(w, masonryBand(flat, w))
      ];
      expect(inner, isNotEmpty);
      final st = structureTakeoff(flat, d);
      expect(
          st.beltExteriorVolume,
          closeTo(
              unionVolume([for (final w in outer) belt(w, masonryBand(flat, w))]),
              1e3));
      expect(st.beltBearingVolume,
          closeTo(unionVolume([...whole, ...inner]) - unionVolume(whole), 1e3));
    });

    test('a wall with a big opening is not a share by area', () {
      final g = deriveHouse(flat);
      final shares = exteriorWallShares(flat, g);
      final t = structuralThickness(flat) / 1000;
      final ratios = [for (final s in shares) s.masonry / (s.net * t)]..sort();
      // Belt, lintels and corners differ from wall to wall.
      expect(ratios.last - ratios.first, greaterThan(0.1));
    });

    test('the walls and what they share come to the masonry of the house', () {
      double walls(HouseDocument d) {
        final g = deriveHouse(d);
        final e = price(d);
        var sum = 0.0;
        for (final w in houseWalls(d, g, inner: false)) {
          for (final p in houseWallCost(d, g, w, estimate: e).pieces) {
            sum += p.budget
                .where((l) => l.key == 'masonryExt')
                .fold(0.0, (s, l) => s + l.amount);
          }
        }
        return sum;
      }

      double house(HouseDocument d) =>
          price(d).lines.firstWhere((l) => l.key == 'masonryExt').total;
      // A parapet no higher than the roof slab has no blocks.
      final bare = run(flat, 'SetRoof', {
        'roof': {
          'type': 'flat',
          'parapetHeight': flat.defaults.slabThickness
        }
      });
      expect(walls(bare), closeTo(house(bare), 2));
      // One that has them stands over the walls and is no wall of them.
      expect(house(flat), greaterThan(house(bare)));
      expect(walls(flat), closeTo(walls(bare), 0.02 * walls(bare)));
    });
  });

  group('packs', () {
    test('two walls of eight take one pack of twenty', () {
      expect(buy(16, pack: 20).packs, 1);
      expect(buy(8, pack: 20).packs! * 2, 2);
    });
    test('a hundred and one with a tenth to spare', () {
      final need = ceilWhole(101 * 1.1);
      expect(need, 112);
      expect(buy(need.toDouble(), pack: 20).packs, 6);
    });
  });

  group('what holds the house up', () {
    test('left out, it is missing and not saved', () {
      final d = details(flat, {
        'skipped': ['ringBeam', 'lintel']
      });
      final e = price(d);
      expect(e.gaps, {
        'ringBeam': StructureGap.leftOut,
        'lintel': StructureGap.leftOut,
      });
      expect(e.complete, isFalse);
      expect(price(flat).complete, isTrue);
      expect(costJourney(e).of('walls')!.complete, isFalse);
      expect(costJourney(e).of('roof')!.complete, isTrue);
    });
    test('the project says it is not needed', () {
      final d = structure(flat, {
        'notNeeded': ['ringBeam']
      });
      final e = price(d);
      expect(e.gaps, isEmpty);
      expect(e.lines.where((l) => l.key == 'ringBeam'), isEmpty);
      // The wall is laid up to the top instead.
      double laid(HouseDocument d) => price(d)
          .lines
          .where((l) => l.key.startsWith('masonry'))
          .fold(0.0, (s, l) => s + l.quantity);
      expect(laid(d), greaterThan(laid(flat)));
    });
    test('leaving out paint is not a gap', () {
      expect(
          price(details(flat, {
            'skipped': ['finishArea', 'gutter']
          })).gaps,
          isEmpty);
    });
    test('a stage given away whole is not short of anything', () {
      final d = details(
          details(flat, {
            'skipped': ['ringBeam']
          }),
          {
            'contracts': {'walls': 5000000}
          });
      expect(price(d).gaps, isEmpty);
    });
    test('a plan that drops the belt is not a saving', () {
      final now = price(flat);
      final less = price(details(flat, {
        'skipped': ['ringBeam']
      }));
      expect(less.total, lessThan(now.total));
      expect(less.gaps.length > now.gaps.length, isTrue);
    });
  });

  group('three systems', () {
    test('an old design has none, and is not taken for one', () {
      expect(flat.extras.structure.system, isNull);
      expect(flat.extras.structure.approved, isFalse);
      expect(price(flat).gaps, isEmpty);
      expect(encodeHouse(flat).contains('structure'), isFalse);
    });

    test('a frame without sizes keeps what is known and says what is not', () {
      final d = structure(flat, {'system': 'frame'});
      final e = price(d);
      expect(e.gaps, {'column': StructureGap.size, 'beam': StructureGap.size});
      expect(
          e.lines.where((l) => l.key == 'column' || l.key == 'beam'), isEmpty);
      expect(e.lines.where((l) => l.key == 'ringBeam'), isEmpty,
          reason: 'the frame has beams of its own');
      expect(e.lines.firstWhere((l) => l.key == 'concrete').quantity,
          price(flat).lines.firstWhere((l) => l.key == 'concrete').quantity);
      expect(e.complete, isFalse);
    });

    test('confined masonry asks for its ties', () {
      final d = structure(flat, {'system': 'confined'});
      expect(price(d).gaps, {'tieColumn': StructureGap.size});
      expect(price(d).lines.where((l) => l.key == 'ringBeam'), hasLength(1));
    });

    test('columns are what they measure', () {
      final at = places(flat);
      expect(at.length, greaterThanOrEqualTo(4));
      final d = structure(flat, {
        'system': 'frame',
        'members': [member('column', 300, 300, at: at)]
      });
      final g = deriveHouse(d);
      final got = memberTakeoff(d, g);
      expect(got.lost, isEmpty);
      expect(got.members, hasLength(at.length));
      final h = d.floors.first.height;
      final e = price(d);
      final line = e.lines.firstWhere((l) => l.key == 'column');
      expect(line.quantity, closeTo(at.length * .3 * .3 * h / 1000, 1e-9));
      expect(line.stage, 'walls');
      expect(line.total, greaterThan(0));
      expect(e.gaps.keys, ['beam']);
      final bars = materialList(d, g)
          .firstWhere((l) => l.key == 'rebar' && l.lines.containsKey('column'));
      expect(bars.lines['column'], closeTo(at.length * 4 * h / 1000, 1e-6));
    });

    test('what a column takes the wall gives', () {
      final corner = places(flat).first;
      final t = structuralThickness(flat).round();
      HouseDocument made(List<Map<String, dynamic>> m) =>
          structure(flat, {'members': m});
      double laid(HouseDocument d) {
        final g = deriveHouse(d);
        return masonryVolumes(d, wallTakeoff(d, g), structureTakeoff(d, g))
            .exterior;
      }

      final one = laid(made([
        member('tie', t, t, at: [corner])
      ]));
      final all = laid(made([member('tie', t, t, at: places(flat))]));
      final n = places(flat).length;
      final each = (one - all) / (n - 1);
      // One square column in a corner stands wholly in the wall, under the
      // belt.
      final h = flat.floors.first.height - ringBeamHeight;
      expect(each, closeTo(t * t * h / 1e9, 1e-6));
    });

    test('a beam gives the column its part', () {
      final at = places(flat);
      HouseDocument made(List<Map<String, dynamic>> m) =>
          structure(flat, {'system': 'frame', 'members': m});
      double beams(HouseDocument d) => memberTakeoff(d, deriveHouse(d))
          .of(MemberKind.beam)
          .fold(0.0, (s, m) => s + m.volume);
      final alone = beams(made([member('beam', 300, 400, over: 'outside')]));
      final met = beams(made([
        member('column', 300, 300, at: at),
        member('beam', 300, 400, over: 'outside')
      ]));
      expect(met, lessThan(alone));
      final e = price(made([
        member('column', 300, 300, at: at),
        member('beam', 300, 400, over: 'outside')
      ]));
      expect(e.gaps, isEmpty);
      expect(e.complete, isTrue);
    });

    test('a beam is measured under the slab cast with it', () {
      final d = structure(flat, {
        'members': [member('beam', 300, 400, over: 'outside')]
      });
      final m = memberTakeoff(d, deriveHouse(d)).members.first;
      expect(m.body.z1 - m.body.z0, 400 - d.defaults.slabThickness);
    });

    test('bars not given are missing, not none', () {
      final d = structure(flat, {
        'members': [member('tie', 200, 200, at: places(flat), bars: 0)]
      });
      expect(price(d).gaps, {'tieColumn': StructureGap.steel});
      expect(price(d).lines.where((l) => l.key == 'tieColumn'), hasLength(1));
    });

    test('a place that is gone is said to be', () {
      final d = structure(flat, {
        'members': [
          member('tie', 200, 200, at: [places(flat).first, 'nowhere/none'])
        ]
      });
      expect(price(d).gaps, {'tieColumn': StructureGap.place});
    });

    test('lintels are cast or bought, never both', () {
      final d = structure(flat, {'lintels': 'precast'});
      final list = materialList(d, deriveHouse(d));
      final of = [
        for (final l in list)
          if (l.lines.containsKey('lintel')) l.key
      ];
      expect(of.toSet(), {'lintelPrecast'});
      final e = price(d);
      expect(e.missing, {'lintelPrecast'});
      expect(e.complete, isFalse);
      expect(
          price(run(d, 'SetCost', {
            'priceKey': 'lintelPrecast',
            'price': 9000,
          })).missing,
          isEmpty);
    });

    test('another system is not what the engineer looked at', () {
      final d = structure(flat, {'system': 'bearing', 'approved': true});
      expect(d.extras.structure.approved, isTrue);
      expect(
          structure(d, {'system': 'frame'}).extras.structure.approved, isFalse);
      expect(structure(d, {'lintels': 'precast'}).extras.structure.approved,
          isTrue);
    });

    test('it is saved and read back', () {
      final d = structure(flat, {
        'system': 'confined',
        'approved': true,
        'members': [member('tie', 200, 250, at: places(flat))],
        'notNeeded': ['lintel'],
        'concrete': {'strength': 'B25', 'mark': 'M350', 'density': 2400},
        'steel': {
          'grade': 'A500C',
          'barLength': 12000,
          'gramsPerM': {'12': 890}
        },
      });
      final back = reload(d);
      expect(back.extras.structure.toJson(), d.extras.structure.toJson());
      expect(price(back).total, price(d).total);
      final bar = materialList(d, deriveHouse(d))
          .firstWhere((l) => l.stage == 'walls' && l.id == 'rebar/Ø12');
      expect(bar.packSize, 12);
      expect(bar.weight, closeTo(bar.packs! * 12 * .89, 1e-9));
    });

    test('strength and mark are two things', () {
      final c = ConcreteSpec.parse('B20 (M250) · W6 · F150');
      expect((c.strength, c.mark, c.water, c.frost, c.slump),
          ('B20', 'M250', 'W6', 'F150', ''));
      expect(c.text, 'B20 (M250) · W6 · F150');
      expect(ConcreteSpec.parse('M250').strength, '');
      expect(ConcreteSpec.parse('B22.5 P4').strength, 'B22.5');
      expect(const ConcreteSpec(strength: 'M250').problem, isNotNull);
    });
  });

  group('works', () {
    for (final system in [null, ...StructureSystem.values]) {
      test('$system: every line is in one work of its stage', () {
        final d = system == null
            ? flat
            : structure(flat, {
                'system': system.name,
                'members': [
                  for (final k in membersOf(system))
                    member(k.name, 300, 300,
                        at: k == MemberKind.beam ? const [] : places(flat))
                ]
              });
        final e = price(d);
        expect(e.gaps, isEmpty);
        final works = workPackages(d, e);
        for (final s in costJourney(e).stops) {
          expect(
              works
                  .where((w) => w.stage == s.stage)
                  .fold(0.0, (a, w) => a + w.amount),
              closeTo(s.step.amount, 1),
              reason: s.stage);
        }
        final ids = [for (final w in works) w.id];
        for (final w in works) {
          expect(ids, containsAll(w.after));
        }
        // No work waits for itself.
        final done = <String>{};
        var left = works.toList();
        while (left.isNotEmpty) {
          final can = left.where((w) => w.after.every(done.contains)).toList();
          expect(can, isNotEmpty, reason: '${left.map((w) => w.id)}');
          done.addAll(can.map((w) => w.id));
          left = left.where((w) => !done.contains(w.id)).toList();
        }
      });
    }
    test('a frame is filled after it stands, other walls are laid first', () {
      WorkPackage of(String system, String id) {
        final d = structure(flat, {'system': system});
        return workPackages(d, price(d)).firstWhere((w) => w.id == id);
      }

      expect(of('frame', 'column').state, WorkState.noData);
      expect(of('frame', 'column').gap, StructureGap.size);
      expect(of('frame', 'column').amount, 0);
      expect(of('confined', 'tieColumn').after, ['masonry']);
      expect(of('confined', 'ringBeam').after, contains('tieColumn'));
      expect(of('bearing', 'ringBeam').after, contains('masonry'));
    });
    test('the three states', () {
      final d = structure(flat, {
        'notNeeded': ['ringBeam']
      });
      final works = {for (final w in workPackages(d, price(d))) w.id: w.state};
      expect(works['ringBeam'], WorkState.notNeeded);
      expect(works['masonry'], WorkState.needed);
      expect(works['backfill'], WorkState.noData);
    });
  });

  group('seven stages', () {
    String stageOf(HouseDocument d, String key) =>
        price(d).lines.firstWhere((l) => l.key == key).stage;
    test('each work is paid in its own', () {
      expect(stageOf(flat, 'excavation'), 'general');
      expect(stageOf(flat, 'groundFloor'), 'found');
      expect(stageOf(flat, 'facade'), 'openings');
      expect(stageOf(flat, 'doorsInt'), 'finish');
      expect(stageOf(flat, 'floorScreed'), 'mep');
      expect(price(flat).sevenStages, isTrue);
    });
    test('records made by the older grouping stay where they were', () {
      final old = HouseDocument(
          meta: flat.meta,
          mainEntranceOpeningId: flat.mainEntranceOpeningId,
          defaults: flat.defaults,
          footprint: flat.footprint,
          axes: flat.axes,
          floors: flat.floors,
          roof: flat.roof,
          extras: flat.extras.copyWith(
              cost: flat.extras.cost.copyWith(
                  details: flat.extras.cost.details
                      .copyWith(limits: {'walls': 9000000}))));
      expect(bySevenStages(old.extras), isFalse);
      expect(stageOf(old, 'facade'), 'walls');
      expect(stageOf(old, 'excavation'), 'found');
      expect(price(old).lines.where((l) => l.key == 'floorScreed'), isEmpty);
      final more = details(old, {
        'limits': {'roof': 1000}
      });
      expect(stageOf(more, 'facade'), 'walls');
      final works = workPackages(old, price(old));
      expect(works.where((w) => w.id == 'facade').single.stage, 'walls');
    });
    test('the first record says how it was kept', () {
      final d = details(flat, {
        'limits': {'walls': 9000000}
      });
      expect(d.extras.cost.details.sevenStages, isTrue);
      expect(stageOf(d, 'facade'), 'openings');
      final back = reload(d);
      expect(stageOf(back, 'facade'), 'openings');
    });
    test('the floor of a price for the whole finish has its screed', () {
      final d = run(flat, 'SetCost', {'priceKey': 'finishArea', 'price': 9000});
      expect(price(d).lines.where((l) => l.key == 'floorScreed'), isEmpty);
    });
  });

  group('materials', () {
    test('three bricks, six blocks and the cinder block', () {
      int n(MasonryGroup g) =>
          masonryCatalog.values.where((k) => k.group == g).length;
      expect((n(MasonryGroup.brick), n(MasonryGroup.block)), (3, 6));
      expect(masonryCatalog.keys.toSet(), MasonryUnit.values.toSet());
      expect(masonryUnitOf, hasLength(MasonryUnit.values.length));
      for (final u in MasonryUnit.values) {
        expect(BlockSpec.usual(u).problem, isNull);
        expect(priceUnitOf(u.key), isNotNull);
      }
      // Keys people's prices and purchases are kept under.
      expect(MasonryUnit.brick.key, 'brick');
      expect(MasonryUnit.aerated.key, 'blockAerated');
      expect(MasonryUnit.cinder.key, 'blockCinder');
    });

    test('a face three by one of 600 × 250 takes twenty', () {
      const b = BlockSpec(length: 600, height: 250, joint: 0);
      expect(3000 * 1000 / (b.length * b.height), 20);
    });

    test('a unit nobody has a price for needs one', () {
      final d = run(flat, 'SetCost', {'outerUnit': MasonryUnit.claydite});
      final e = price(d);
      expect(e.missing, {'blockClaydite'});
      expect(
          costChoices(flat, deriveHouse(flat))
              .map((c) => c.value),
          isNot(contains(MasonryUnit.claydite)));
      final own =
          run(d, 'SetCost', {'priceKey': 'blockClaydite', 'price': 350});
      expect(price(own).missing, isEmpty);
      expect(price(own).total, greaterThan(e.total));
      expect(
          costChoices(own, deriveHouse(own)).map((c) => c.value),
          contains(MasonryUnit.claydite));
    });

    test('one wall from something else', () {
      final g = deriveHouse(flat);
      final wall = exteriorWallShares(flat, g).first;
      final d = details(flat, {
        'walls': {
          wallId(wall.ref): {'unit': 'brick'}
        }
      });
      final list = materialList(d, deriveHouse(d));
      final brick = list.firstWhere((l) => l.key == 'brick');
      expect(brick.elements.keys, [wallElement(wall.ref)]);
      expect(
          list
              .firstWhere((l) =>
                  l.key == 'blockAerated' && l.parts.containsKey('outerWalls'))
              .elements
              .containsKey(wallElement(wall.ref)),
          isFalse);
      expect(wallCost(d, g, wall.ref)!.unit, MasonryUnit.brick);
      final back = reload(d);
      expect(price(back).total, price(d).total);
      expect(
          details(d, {
            'walls': {wallId(wall.ref): null}
          }).extras.cost.details.walls,
          isEmpty);
    });

    test('sizes and papers a person typed in are kept', () {
      final d = details(flat, {
        'blocks': {
          'aerated': {
            'length': 625,
            'height': 250,
            'joint': 2,
            'spare': 3,
            'passport': {'maker': 'X', 'density': 500, 'glue': 28}
          }
        }
      });
      final b = reload(d).extras.cost.details.block(MasonryUnit.aerated);
      expect((b.length, b.height, b.passport.glue), (625, 250, 28));
      double glue(HouseDocument d) => materialList(d, deriveHouse(d))
          .firstWhere((l) => l.key == 'glue')
          .quantity;
      expect(glue(d) / glue(flat), closeTo(28 / 25, 1e-9));
    });

    test('a price moves the money and not the amounts', () {
      final d = run(flat, 'SetCost', {'priceKey': 'glue', 'price': 9900});
      String amounts(HouseDocument d) => [
            for (final l in materialList(d, deriveHouse(d)))
              '${l.stage} ${l.id} ${l.quantity}'
          ].join('\n');
      expect(amounts(d), amounts(flat));
      expect(price(d).total, isNot(price(flat).total));
    });
  });

  test('a file asks for the newer app only when it needs it', () {
    int schemaVersionOf(HouseDocument d) =>
        (jsonDecode(encodeHouse(d)) as Map)['schemaVersion'] as int;
    expect(schemaVersionOf(flat), lessThan(7));
    expect(
        schemaVersionOf(run(flat, 'SetStructure', {
          'structure': {'system': 'frame'}
        })),
        7);
    expect(
        schemaVersionOf(
            run(flat, 'SetCost', {'outerUnit': MasonryUnit.claydite})),
        7);
  });

  test('a column the project does without takes no place in the walls', () {
    final with_ = run(flat, 'SetStructure', {
      'structure': {
        'system': 'frame',
        'members': [
          {
            'id': 'c',
            'kind': 'column',
            'width': 300,
            'depth': 300,
            'at': [for (final p in columnPlaces(flat, deriveHouse(flat), 0)) p.place],
          }
        ]
      }
    });
    final without = run(with_, 'SetStructure', {
      'structure': {
        'notNeeded': ['column']
      }
    });
    expect(memberTakeoff(with_, deriveHouse(with_)).members, isNotEmpty);
    expect(memberTakeoff(without, deriveHouse(without)).members, isEmpty);
  });
}
