import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_layers.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_spread.dart';

void main() {
  HouseDocument kz() {
    var n = 0;
    return createKazakhTemplate('2026-11-17T00:00:00Z', () => 'id${n++}');
  }

  group('taken apart', () {
    test('the roof goes first, then the walls, last the ground', () {
      Vec3 at(String part, double open, [Vec3? out]) =>
          spreadShift(part, part == 'roof' ? -1 : 0, 1, out, open, 1);
      const out = Vec3(1, 0, 0);
      expect(at('roof', 0.2).y, greaterThan(0));
      expect(at('outerWalls', 0.2, out).length, 0);
      expect(at('foundation', 0.45).length, 0);
      expect(at('outerWalls', 0.6, out).x, greaterThan(0));
      expect(at('foundation', 1).y, lessThan(at('floors', 1).y));
      // Windows stand in front of the wall they came out of.
      expect(at('openings', 1, out).x, greaterThan(at('outerWalls', 1, out).x));
      for (final p in ['roof', 'outerWalls', 'floors', 'foundation']) {
        expect(at(p, 0, out).length, 0);
      }
    });

    test('every outside wall steps away from the rooms', () {
      final doc = kz();
      final derived = deriveHouse(doc);
      final outs = outwardOf(doc, derived);
      final model = buildScene(
          doc, derived, const SceneOptions(foundation: true), (r) => r.name);
      final (lo, hi) = model.bounds;
      final mid = (lo + hi) * 0.5;
      var walls = 0;
      for (final f in derived.floors) {
        for (final w in f.base.wallSegments) {
          if (w.kind != 'exterior') continue;
          final box = partBounds(model, doc, derived, 'outerWalls',
              source: WallSource(w.ref));
          if (box == null) continue;
          walls++;
          final c = (box.low + box.high) * 0.5;
          expect(outs[WallSource(w.ref)]!.dot(c - mid), greaterThan(0));
        }
      }
      expect(walls, greaterThan(3));
    });

    test('a part said to be gone is not drawn', () {
      final doc = kz();
      final derived = deriveHouse(doc);
      final model = buildScene(
          doc, derived, const SceneOptions(foundation: true), (r) => r.name);
      final m = costScene(
          model, doc, derived, const CostLook(natural: true, gone: {'roof'}));
      expect(m.faces.where((f) => f.roof), isEmpty);
      expect(m.faces, isNotEmpty);
    });
  });

  group('inside', () {
    test('the layers of the roof lie on one another at their thickness', () {
      final doc = kz();
      final layers = roofBuildUp(doc, deriveHouse(doc));
      expect([for (final l in layers) l.line],
          containsAllInOrder(['roofSlab', 'roofIns', 'roofMembrane']));
      final (_, slab) = layers[0].box(0);
      final (low, high) = layers[1].box(0);
      expect(low.y, closeTo(slab.y, 1e-6));
      final wool = doc.extras.roofLayers
          .where((l) => l.material == LayerMaterial.ins)
          .fold(0, (s, l) => s + l.thickness);
      expect(high.y - low.y, closeTo(wool / 1000, 1e-6));
      // Apart, each is over the one under it.
      expect(layers[1].box(1).$1.y, greaterThan(layers[0].box(1).$2.y));
    });

    test('bars are drawn only where the design counts them', () {
      final doc = kz();
      final derived = deriveHouse(doc);
      final spec = doc.extras.foundation;
      final bars = barLines(doc, derived, 'found', spec.barDia);
      final drawn = bars.fold(0.0, (s, b) => s + (b.$2 - b.$1).length);
      final counted = foundationTakeoff(doc, derived).mainBarLength / 1000;
      // Drawn along each strip; counted with laps and corners.
      expect(drawn, inInclusiveRange(counted * 0.8, counted * 1.1));
      // The bars of the slab are an allowance: they have no place.
      expect(barLines(doc, derived, 'roof', 12), isEmpty);
    });
  });
}
