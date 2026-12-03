import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';

void main() {
  var n = 0;
  String next() => 'bs${n++}';
  const stamp = '2026-12-03T00:00:00Z';
  ({HouseDocument? doc, String? error}) exec(
      HouseDocument doc, String kind, Map<String, dynamic> args) {
    final result = executeCommand(
        extractDesignState(doc),
        DesignCommand(kind, args),
        CommandContext(newId: next, now: () => stamp));
    return result is Applied
        ? (doc: composeDocument(doc.meta, result.newState), error: null)
        : (doc: null, error: (result as Rejected).message);
  }

  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> a) {
    final r = exec(doc, kind, a);
    expect(r.error, isNull, reason: r.error);
    return r.doc!;
  }

  final house = createKazakhTemplate(stamp, next);
  final w = house.footprint.width;
  final d = house.footprint.depth;

  test('a new basement takes the footprint; it is checked and removed', () {
    var doc = run(house, 'SetBasement', {});
    final b = doc.extras.basement!;
    expect([b.x0, b.y0, b.x1, b.y1, b.height], [0, 0, w, d, 2200]);
    expect(exec(doc, 'SetBasement', {'x1': w + 100}).error, isNotNull);
    expect(exec(doc, 'SetBasement', {'x1': 1000}).error, isNotNull);
    expect(exec(doc, 'SetBasement', {'height': 1200}).error, isNotNull);
    doc = run(doc, 'SetBasement', {'x1': 4000, 'y1': 3000, 'height': 2000});
    expect(doc.extras.basement!.x1, 4000);
    expect(validateHouse(doc), isEmpty);
    final loaded = loadHouse(utf8.encode(encodeHouse(doc)));
    expect(loaded.isSuccess, true);
    expect(loaded.document!.extras.basement, doc.extras.basement);
    doc = run(doc, 'SetBasement', {'remove': true});
    expect(doc.extras.basement, isNull);
    expect(basementTakeoff(doc), isNull);
  });

  test('quantities of a 4 × 3 m cellar', () {
    final doc = run(house, 'SetBasement',
        {'x1': 4000, 'y1': 3000, 'height': 2000, 'insulated': false});
    final q = basementTakeoff(doc)!;
    expect(q.floorArea / 1e6, closeTo(3.6 * 2.6, 1e-6));
    // Walls (12 − 9.36 m² ring) 2 m tall plus a 0.15 m floor of 12 m².
    expect(q.concrete / 1e9, closeTo(2.64 * 2 + 12 * 0.15, 1e-6));
    expect(q.xps, 0);
    expect(q.digDepth, greaterThan(2000));
    // One left larger than the house is clipped to it.
    final wide = withExtras(
        doc,
        doc.extras.copyWith(
            basement: BasementSpec(x0: -500, y0: 0, x1: w + 900, y1: 3000)));
    expect(basementRect(wide)!.left, 0);
    expect(basementRect(wide)!.right, w);
  });

  test('the estimate, shopping list and 3D foundation view carry it', () {
    final doc = run(house, 'SetBasement', {});
    double qty(HouseDocument x, String key) =>
        estimateCost(x, deriveHouse(x), currency: Currency.kzt)
            .lines
            .where((l) => l.key == key)
            .fold(0.0, (s, l) => s + l.quantity);
    for (final key in ['excavation', 'concrete', 'rebar', 'dampproof', 'xps']) {
      expect(qty(doc, key), greaterThan(qty(house, key)), reason: key);
    }
    double gravel(HouseDocument x) => materialList(x, deriveHouse(x))
        .where((l) => l.key == 'gravel')
        .fold(0.0, (s, l) => s + l.quantity);
    expect(gravel(doc), greaterThan(gravel(house)));
    double lowest(HouseDocument x) => buildScene(x, deriveHouse(x),
            const SceneOptions(foundation: true), (r) => r.name)
        .faces
        .expand((f) => f.points)
        .fold(0.0, (m, p) => p.y < m ? p.y : m);
    final floor = basementTakeoff(doc)!.floorTop / 1000;
    expect(lowest(doc), lessThan(floor));
    expect(lowest(house), greaterThan(floor));
  });
}
