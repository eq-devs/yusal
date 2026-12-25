import 'dart:convert';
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
  String next() => 'bc${n++}';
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

  final one = createKazakhTemplate(stamp, next);
  final two = run(one, 'CopyFloor', {'floorId': one.floors.first.id});
  final upper = two.floors[1].id;

  test('balconies go on upper floors, canopies on the ground floor', () {
    expect(exec(one, 'AddBalcony', {'kind': BalconyKind.balcony}).error,
        isNotNull);
    expect(
        exec(two, 'AddBalcony', {'kind': BalconyKind.canopy, 'floorId': upper})
            .error,
        isNotNull);
    var doc = run(two, 'AddBalcony', {'kind': BalconyKind.balcony});
    final b = doc.extras.balconies.single;
    expect(b.floorId, upper);
    expect(b.offset + b.length / 2, two.footprint.width / 2);
    expect(exec(doc, 'UpdateBalcony', {'balconyId': b.id, 'depth': 2500}).error,
        isNotNull);
    expect(
        exec(doc, 'UpdateBalcony', {'balconyId': b.id, 'offset': 9000}).error,
        isNotNull);
    doc = run(doc, 'UpdateBalcony',
        {'balconyId': b.id, 'side': HouseSide.back, 'depth': 1500});
    expect(validateHouse(doc), isEmpty);
    final loaded = loadHouse(utf8.encode(encodeHouse(doc)));
    expect(loaded.isSuccess, true);
    expect(loaded.document!.extras.balconies, doc.extras.balconies);
    expect(balconyRect(doc, doc.extras.balconies.single)!.bottom,
        two.footprint.depth);
    doc = run(doc, 'DeleteBalcony', {'balconyId': b.id});
    expect(doc.extras.balconies, isEmpty);
  });

  test('removing its floor removes the balcony', () {
    final doc = run(two, 'AddBalcony', {'kind': BalconyKind.balcony});
    final gone = run(doc, 'DeleteFloor', {'floorId': upper});
    expect(gone.extras.balconies, isEmpty);
  });

  test('a balcony with no door onto it is flagged', () {
    bool flagged(HouseDocument d) =>
        constructionChecks(d, deriveHouse(d)).any((i) => i.code == 'C13');
    // The copied entrance came up as a window, 4.6–5.6 m along the front;
    // made a door again, it opens onto the balcony.
    final entrance = two.floors.first.openings
        .firstWhere((o) => o.id == two.mainEntranceOpeningId);
    final window = two.floors[1].openings.firstWhere((o) =>
        o.anchor.axisId == entrance.anchor.axisId &&
        o.position == entrance.position);
    expect(window, isA<WindowOpening>());
    final door = run(two, 'SetOpeningKind',
        {'openingId': window.id, 'kind': OpeningKind.door});
    final withDoor = run(door, 'AddBalcony',
        {'kind': BalconyKind.balcony, 'offset': 4000, 'length': 2400});
    expect(flagged(withDoor), false);
    final noDoor = run(two, 'AddBalcony',
        {'kind': BalconyKind.balcony, 'side': HouseSide.back});
    expect(flagged(noDoor), true);
  });

  test('the estimate, shopping list and 3D carry them', () {
    var doc = run(two, 'AddBalcony',
        {'kind': BalconyKind.balcony, 'length': 3000, 'depth': 1200});
    doc = run(doc, 'AddBalcony',
        {'kind': BalconyKind.canopy, 'length': 2000, 'depth': 1500});
    final t = balconyTakeoff(doc);
    expect(t.slab / 1e6, closeTo(3.6, 1e-9));
    expect(t.railing / 1000, closeTo(5.4, 1e-9));
    expect(t.canopy / 1e6, closeTo(3, 1e-9));
    final e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
    final base = estimateCost(two, deriveHouse(two), currency: Currency.kzt);
    double q(CostEstimate x, String k) =>
        x.lines.where((l) => l.key == k).fold(0.0, (s, l) => s + l.quantity);
    expect(q(e, 'railing'), closeTo(5.4, 1e-9));
    expect(q(e, 'canopy'), closeTo(3, 1e-9));
    expect(q(e, 'floorSlab') - q(base, 'floorSlab'),
        closeTo(3.6 * two.defaults.slabThickness / 1000, 1e-9));
    final keys = materialList(doc, deriveHouse(doc)).map((l) => l.key).toSet();
    expect(keys, containsAll(['railing', 'profiledSheet']));
    for (final k in ['railing', 'canopy']) {
      expect(costUnit(k), k == 'railing' ? 'm' : 'm2');
    }
    final scene =
        buildScene(doc, deriveHouse(doc), const SceneOptions(), (r) => r.name);
    final plain =
        buildScene(two, deriveHouse(two), const SceneOptions(), (r) => r.name);
    bool at(SceneModel s, double y) =>
        s.faces.expand((f) => f.points).any((p) => (p.y - y).abs() < 1e-6);
    expect(scene.faces.length, greaterThan(plain.faces.length));
    // The canopy's top and the balcony's railing.
    final rail = two.floors.first.height / 1000 + Balcony.railing / 1000;
    const canopyTop = Balcony.canopyHeight / 1000 + 0.12;
    expect(at(scene, canopyTop) && at(scene, rail), true);
  });
}
