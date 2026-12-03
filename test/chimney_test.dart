import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/checks/construction_checks.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';

void main() {
  var n = 0;
  String next() => 'ch${n++}';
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
    if (r.error != null) throw StateError('$kind: ${r.error}');
    return r.doc!;
  }

  final flat = createKazakhTemplate(stamp, next);
  // 10 × 13 m under a gable whose ridge runs along x at y = 6.5 m.
  final gable = run(flat, 'SetRoof', {
    'roof': {'type': 'gable', 'ridgeDir': 'H', 'pitchDeg': 30, 'overhang': 500}
  });

  test('add, move, change, save and remove a chimney', () {
    var doc = run(gable, 'AddChimney', {});
    final c = doc.extras.chimneys.single;
    expect((c.x, c.y, c.kind, c.stove),
        (5000, 6500, ChimneyKind.brick, StoveKind.none));
    expect(exec(doc, 'UpdateChimney', {'chimneyId': c.id, 'x': 100}).error,
        isNotNull);
    doc = run(doc, 'UpdateChimney', {
      'chimneyId': c.id,
      'x': 2000,
      'kind': ChimneyKind.steel,
      'stove': StoveKind.fireplace
    });
    expect(validateHouse(doc), isEmpty);
    final loaded = loadHouse(utf8.encode(encodeHouse(doc)));
    expect(loaded.isSuccess, true);
    expect(loaded.document!.extras.chimneys, doc.extras.chimneys);
    doc = run(doc, 'DeleteChimney', {'chimneyId': c.id});
    expect(doc.extras.chimneys, isEmpty);
  });

  test('its height follows the ridge', () {
    final slope = math.tan(30 * math.pi / 180);
    final eaves = roofSpring(gable);
    final ridge = eaves + 6500 * slope;
    // At the ridge: half a metre over it.
    expect(chimneyTop(gable, 5000, 6500), closeTo(ridge + 500, 1e-6));
    // 2 m from it: level with it.
    expect(chimneyTop(gable, 5000, 4500), closeTo(ridge, 1e-6));
    // 5 m out: 10° down from the ridge, still 0.5 m over the slope.
    final far = chimneyTop(gable, 5000, 1500);
    expect(
        far,
        closeTo(
            math.max(ridge - 5000 * math.tan(math.pi / 18),
                eaves + 1500 * slope + 500),
            1e-6));
    // A flat roof: a metre over it.
    expect(chimneyTop(flat, 5000, 6500),
        greaterThanOrEqualTo(roofSpring(flat) + 1000));
  });

  test('coal heating without a chimney is flagged', () {
    bool flagged(HouseDocument d) =>
        constructionChecks(d, deriveHouse(d)).any((i) => i.code == 'C14');
    expect(gable.extras.heat.fuel, FuelKind.coal);
    expect(flagged(gable), true);
    expect(flagged(run(gable, 'AddChimney', {})), false);
  });

  test('the estimate, shopping list and 3D carry it', () {
    var doc = run(gable, 'AddChimney', {'stove': StoveKind.stove});
    doc = run(
        doc, 'AddChimney', {'x': 2000, 'y': 2000, 'kind': ChimneyKind.steel});
    final t = chimneyTakeoff(doc);
    expect(t.brick, closeTo(chimneyTop(doc, 5000, 6500), 1e-6));
    expect(t.steel, closeTo(chimneyTop(doc, 2000, 2000), 1e-6));
    final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
    double q(String k) =>
        e.lines.where((l) => l.key == k).fold(0.0, (s, l) => s + l.quantity);
    expect(q('chimney'), closeTo(t.brick / 1000, 1e-9));
    expect(q('chimney_steel'), closeTo(t.steel / 1000, 1e-9));
    expect(q('stove'), 1);
    expect(q('fireplace'), 0);
    final keys = materialList(doc, deriveHouse(doc)).map((l) => l.key).toSet();
    expect(
        keys,
        containsAll(
            ['brick', 'fireBrick', 'stoveKit', 'sandwichPipe', 'chimneyCap']));
    final scene =
        buildScene(doc, deriveHouse(doc), const SceneOptions(), (r) => r.name);
    final top = chimneyTop(doc, 5000, 6500) / 1000;
    expect(
        scene.faces
            .expand((f) => f.points)
            .any((p) => (p.y - top).abs() < 1e-6),
        true);
  });
}
