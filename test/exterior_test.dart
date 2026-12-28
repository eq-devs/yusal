import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';

void main() {
  var n = 0;
  String next() => 'ex${n++}';
  const stamp = '2026-12-03T00:00:00Z';
  HouseDocument kz() => createKazakhTemplate(stamp, next);
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final result = executeCommand(
        extractDesignState(doc),
        DesignCommand(kind, args),
        CommandContext(newId: next, now: () => stamp));
    expect(result, isA<Applied>(),
        reason: result is Rejected ? result.message : kind);
    return composeDocument(doc.meta, (result as Applied).newState);
  }

  CostLine? lineOf(HouseDocument doc, String key) =>
      estimateCost(doc, deriveHouse(doc), currency: Currency.kzt)
          .lines
          .where((l) => l.key == key)
          .firstOrNull;

  test('a new design is rendered and painted, with a metal tile roof', () {
    final doc = kz();
    expect(doc.extras.exterior, const ExteriorSpec());
    expect(doc.extras.toJson().containsKey('exterior'), false);
  });

  test('materials and colours save and load', () {
    final doc = run(kz(), 'SetExterior', {
      'facade': FacadeFinish.brickTile,
      'facadeColor': 0x8A4A33,
      'roof': RoofCovering.clayTile,
      'roofColor': 0x7A2E26,
    });
    final e = doc.extras.exterior;
    expect(e.facade, FacadeFinish.brickTile);
    expect(e.facadeColor, 0x8A4A33);
    expect(e.roof, RoofCovering.clayTile);
    expect(validateHouse(doc), isEmpty);
    final loaded = loadHouse(utf8.encode(encodeHouse(doc)));
    expect(loaded.isSuccess, true);
    expect(loaded.document!.extras.exterior, e);
    // Null takes the colour back to the material's own.
    final plain = run(doc, 'SetExterior', {'facadeColor': null});
    expect(plain.extras.exterior.facadeColor, isNull);
    expect(plain.extras.exterior.roofColor, 0x7A2E26);
  });

  test('a colour out of range is refused', () {
    final result = executeCommand(
        extractDesignState(kz()),
        DesignCommand('SetExterior', {'facadeColor': 0x1000000}),
        CommandContext(newId: next, now: () => stamp));
    expect(result, isA<Rejected>());
  });

  test('the facade and roof lines are priced as the material chosen', () {
    final base = run(kz(), 'SetRoof', {
      'roof': {
        'type': 'gable',
        'ridgeDir': 'H',
        'pitchDeg': 30,
        'overhang': 500
      }
    });
    final render = lineOf(base, 'facade')!;
    final cover = lineOf(base, 'roofCover')!;
    final dressed = run(base, 'SetExterior',
        {'facade': FacadeFinish.stone, 'roof': RoofCovering.clayTile});
    expect(lineOf(dressed, 'facade'), isNull);
    final stone = lineOf(dressed, 'facade_stone')!;
    expect(stone.quantity, closeTo(render.quantity, 1e-9));
    // What the stone and its glue come to, a square metre.
    expect(stone.recipe, isTrue);
    expect(stone.price, greaterThan(render.price));
    expect(stone.unit, 'm2');
    final clay = lineOf(dressed, 'roofCover_clayTile')!;
    expect(clay.quantity, closeTo(cover.quantity, 1e-9));
    expect(clay.price, greaterThan(cover.price));
    expect(
        estimateCost(dressed, deriveHouse(dressed), currency: Currency.kzt)
            .total,
        greaterThan(
            estimateCost(base, deriveHouse(base), currency: Currency.kzt)
                .total));
  });

  test("the user's own price for a material is kept under its key", () {
    var doc = run(kz(), 'SetExterior', {'facade': FacadeFinish.siding});
    doc = run(doc, 'SetCost', {'priceKey': 'facade_siding', 'price': 5000});
    expect(lineOf(doc, 'facade_siding')!.price, 5000);
    expect(lineOf(doc, 'facade_siding')!.source, PriceSource.own);
    // Back on render, the siding price does not leak onto it.
    doc = run(doc, 'SetExterior', {'facade': FacadeFinish.render});
    expect(lineOf(doc, 'facade')!.source, isNot(PriceSource.own));
  });

  test('the shopping list buys what the finish is made of', () {
    var doc = run(kz(), 'SetRoof', {
      'roof': {
        'type': 'gable',
        'ridgeDir': 'H',
        'pitchDeg': 30,
        'overhang': 500
      }
    });
    Set<String> keys(HouseDocument d) =>
        materialList(d, deriveHouse(d)).map((l) => l.key).toSet();
    expect(keys(doc), containsAll(['render', 'roofSheet', 'screw']));
    doc = run(doc, 'SetExterior',
        {'facade': FacadeFinish.wood, 'roof': RoofCovering.shingle});
    final k = keys(doc);
    expect(k, containsAll(['woodCladding', 'woodStain', 'osb', 'shingle']));
    expect(k, isNot(contains('render')));
    expect(k, isNot(contains('roofSheet')));
    expect(k, isNot(contains('screw')));
  });

  test('3D: the finish colours the outside faces and the roof planes', () {
    var doc = run(kz(), 'SetRoof', {
      'roof': {
        'type': 'gable',
        'ridgeDir': 'H',
        'pitchDeg': 30,
        'overhang': 500
      }
    });
    doc = run(doc, 'SetExterior', {
      'facade': FacadeFinish.brickTile,
      'roof': RoofCovering.clayTile,
    });
    final scene =
        buildScene(doc, deriveHouse(doc), const SceneOptions(), (r) => r.name);
    final facade = facadeColorOf(doc.extras.exterior);
    final roof = roofColorOf(doc.extras.exterior);
    expect(scene.faces.where((f) => f.color == facade), isNotEmpty);
    expect(scene.faces.where((f) => f.roof && f.color == roof), isNotEmpty);
    // Inside, the outer walls stay plastered.
    expect(
        scene.faces.where(
            (f) => !f.roof && f.normal.y.abs() < 0.5 && f.color == Mat.wall),
        isNotEmpty);
  });
}
