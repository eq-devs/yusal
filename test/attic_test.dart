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
  String next() => 'at${n++}';
  const stamp = '2026-12-03T00:00:00Z';
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final result = executeCommand(
        extractDesignState(doc),
        DesignCommand(kind, args),
        CommandContext(newId: next, now: () => stamp));
    expect(result, isA<Applied>(),
        reason: result is Rejected ? result.message : kind);
    return composeDocument(doc.meta, (result as Applied).newState);
  }

  String? reject(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final result = executeCommand(
        extractDesignState(doc),
        DesignCommand(kind, args),
        CommandContext(newId: next, now: () => stamp));
    return result is Rejected ? result.message : null;
  }

  /// The Kazakh template with a copy of its floor above, under a gable.
  HouseDocument twoStorey({String type = 'gable'}) {
    var doc = createKazakhTemplate(stamp, next);
    doc = run(doc, 'CopyFloor', {'floorId': doc.floors.first.id});
    return run(doc, 'SetRoof', {
      'roof': {
        'type': type,
        if (type == 'gable') 'ridgeDir': 'H',
        'pitchDeg': 40,
        'overhang': 500
      }
    });
  }

  test('an attic needs a pitched roof and a floor under it', () {
    final one = run(createKazakhTemplate(stamp, next), 'SetRoof', {
      'roof': {'type': 'gable', 'ridgeDir': 'H', 'pitchDeg': 40, 'overhang': 500}
    });
    expect(reject(one, 'SetAttic', {'knee': 1200}), isNotNull);
    final flat = run(twoStorey(), 'SetRoof', {
      'roof': {'type': 'flat', 'parapetHeight': 600}
    });
    expect(reject(flat, 'SetAttic', {'knee': 1200}), isNotNull);
  });

  test('saves, loads, and outlives a change of pitch', () {
    var doc = run(twoStorey(), 'SetAttic', {'knee': 1200});
    expect(doc.roof.knee, 1200);
    expect(validateHouse(doc), isEmpty);
    final loaded = loadHouse(utf8.encode(encodeHouse(doc)));
    expect(loaded.isSuccess, true);
    expect(loaded.document!.roof, doc.roof);
    doc = run(doc, 'SetRoof', {
      'roof': {'type': 'hip', 'pitchDeg': 35, 'overhang': 400}
    });
    expect(doc.roof.knee, 1200);
    doc = run(doc, 'SetAttic', {'knee': null});
    expect(doc.roof.attic, false);
  });

  test('the roof springs from the knee walls, so the house is lower', () {
    final plain = twoStorey();
    final attic = run(plain, 'SetAttic', {'knee': 1200});
    final hPlain = deriveHouse(plain).height;
    final hAttic = deriveHouse(attic).height;
    final drop = plain.floors.last.height - 1200;
    expect(hPlain - hAttic, closeTo(drop, 1));
    // Every wall of the attic stays under the roof.
    final top = deriveHouse(attic).floors.last.elevation;
    for (final e in deriveHouse(attic)
        .scene3d
        .where((e) => e.kind == 'WallPiece' && e.floorIndex == 1)) {
      // A piece over a window the roof comes down past keeps no height
      // there: only its foot is left.
      final foot = e.vertices.map((v) => v.z).reduce((a, b) => a < b ? a : b);
      for (final v in e.vertices.where((v) => v.z > foot)) {
        expect(v.z,
            lessThanOrEqualTo(top + 1200 + roofRise(attic, v.x, v.y) + 1));
      }
    }
    // The attic has no ceiling slab of its own.
    expect(
        deriveHouse(attic)
            .scene3d
            .where((e) => e.kind == 'Slab' && e.floorIndex == 1),
        isEmpty);
  });

  test('both roof styles draw in 3D without broken faces', () {
    for (final type in ['gable', 'hip']) {
      final doc = run(twoStorey(type: type), 'SetAttic', {'knee': 1000});
      final scene =
          buildScene(doc, deriveHouse(doc), const SceneOptions(), (r) => r.name);
      expect(scene.faces, isNotEmpty);
      for (final f in scene.faces) {
        expect(f.normal.length, closeTo(1, 1e-6));
      }
    }
  });

  test('low strips along the eaves are measured', () {
    final doc = run(twoStorey(), 'SetAttic', {'knee': 1000});
    expect(atticLowDepth(doc), greaterThan(0));
    final zones = atticLowZones(doc);
    expect(zones, hasLength(2));
    final g = deriveHouse(doc).floors.last.base;
    final low = g.roomGeometry
        .fold(0.0, (s, r) => s + atticLowArea(doc, r.clearRects));
    expect(low, greaterThan(0));
    // Tall knee walls leave nothing low.
    final tall = run(doc, 'SetAttic', {'knee': 1800});
    expect(atticLowZones(tall), isEmpty);
  });

  test('outside walls are bought knee high; the slopes are insulated', () {
    final plain = twoStorey();
    final attic = run(plain, 'SetAttic', {'knee': 1200});
    final wp = wallTakeoff(plain, deriveHouse(plain));
    final wa = wallTakeoff(attic, deriveHouse(attic));
    expect(wa.exteriorGross, lessThan(wp.exteriorGross));
    final e = estimateCost(attic, deriveHouse(attic), currency: Currency.kzt);
    expect(e.lines.map((l) => l.key), contains('atticLining'));
    final keys =
        materialList(attic, deriveHouse(attic)).map((l) => l.key).toSet();
    expect(keys, containsAll(['vaporBarrier', 'gypsumBoard', 'wool']));
  });
}
