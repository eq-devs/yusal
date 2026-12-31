import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/checks/construction_checks.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';
import 'package:yusal/features/editor/util/roof_layers.dart';
import 'package:yusal/features/editor/util/safety_notes.dart';
import 'package:yusal/service/settings/settings.dart';

/// What a drawing shows is what the lists count, and the house it is of.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => appLang = AppLang.en);
  tearDown(() => appLang = AppLang.zh);

  var n = 0;
  String id() => 'd${n++}';
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final r = executeCommand(extractDesignState(doc), DesignCommand(kind, args),
        CommandContext(newId: id, now: () => '2026-12-31T00:00:00Z'));
    expect(r, isA<Applied>(), reason: '$r');
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  HouseDocument house(String template) =>
      createTemplate(template, '2026-12-31T00:00:00Z', id);

  HouseDocument pitched(HouseDocument d, {String type = 'gable'}) =>
      run(d, 'SetRoof', {
        'roof': {
          'type': type,
          if (type == 'gable') 'ridgeDir': 'H',
          'pitchDeg': 30,
          'overhang': 500
        }
      });

  DrawingInput input(HouseDocument doc) => DrawingInput(
      doc: doc,
      derived: deriveHouse(doc),
      roomName: roomLabel,
      floorName: (s) => s,
      openingLabel: (p, f) => p.opening.id,
      date: '2026-12-31');

  String sheet(HouseDocument doc, String title) {
    final i = input(doc);
    final at = drawingSheetTitles(i).indexOf(title);
    expect(at, isNonNegative, reason: title);
    return drawingSheetTexts(i)[at].join('\n');
  }

  test('both foundations are drawn, and add up to the concrete counted', () {
    final doc = house('three');
    final said = sheet(doc, 'Foundation plan and section');
    expect(said, contains('450 × 800'));
    expect(said, contains('300 × 600'));
    final f = doc.extras.foundation;
    final take = foundationTakeoff(doc, deriveHouse(doc));
    final cut = take.mainLength * f.width * f.height +
        take.partitionLength * f.partitionWidth * f.partitionHeight;
    expect(cut, closeTo(take.concrete, 1));
    for (final m3 in [
      take.mainLength * f.width * f.height,
      take.partitionLength * f.partitionWidth * f.partitionHeight,
      take.concrete * 1.03
    ]) {
      expect(said, contains('${(m3 / 1e9).toStringAsFixed(1)} m³'));
    }
  });

  test('a slab foundation is not drawn as a strip', () {
    final slab = run(house('three'), 'SetFoundation', {'type': FoundationType.slab});
    final said = sheet(slab, 'Foundation plan and section');
    expect(said, isNot(contains('450 × 800')));
    expect(said, contains('${slab.extras.foundation.slabThickness} mm'));
  });

  test('a pitched roof is drawn as built, without the slab of a flat one', () {
    final flat = run(house('three'), 'SetRoof', {
      'roof': {'type': 'flat', 'parapetHeight': 900}
    });
    const title = 'Construction details';
    expect(sheet(flat, title), contains('Reinforced concrete floor slab'));
    for (final type in ['gable', 'hip']) {
      final said = sheet(pitched(flat, type: type), title);
      expect(said, isNot(contains('floor slab')), reason: type);
      expect(said, contains('Rafters 50×150'), reason: type);
      expect(said, contains('Metal tiles'), reason: type);
    }
  });

  test('the wool drawn in a pitched roof is the wool in the list', () {
    final doc = pitched(house('three'));
    final wool = materialList(doc, deriveHouse(doc))
        .firstWhere((m) => m.key == 'wool' && m.stage == 'roof');
    final inside = materialList(doc, deriveHouse(doc))
        .firstWhere((m) => m.detail == '$ceilingBoardMm×150');
    final drawn = builtRoof(doc)
        .firstWhere((l) => l.layer.material == LayerMaterial.ins)
        .layer
        .thickness;
    // Net volume over the ceiling's area (its boards' volume over theirs).
    double net(MaterialLine m) => m.parts.values.fold(0.0, (s, v) => s + v);
    final area = net(inside) / (ceilingBoardMm / 1000);
    expect(net(wool) / area * 1000, closeTo(drawn, 0.5));
  });

  test('the masonry of a drawn parapet is counted', () {
    double masonry(HouseDocument d) {
      final g = deriveHouse(d);
      return masonryVolumes(d, wallTakeoff(d, g), structureTakeoff(d, g))
          .exterior;
    }

    HouseDocument flat(int parapet) => run(house('three'), 'SetRoof', {
          'roof': {'type': 'flat', 'parapetHeight': parapet}
        });
    final doc = flat(900);
    final t = structuralThickness(doc);
    final round = 2 * (doc.footprint.width + doc.footprint.depth) - 4 * t;
    // The model starts the parapet on the roof slab.
    final up = 900 - doc.defaults.slabThickness;
    expect(masonry(doc) - masonry(flat(doc.defaults.slabThickness)),
        closeTo(round * up * t / 1e9, 1e-6));
  });

  group('two floors and no stairs', () {
    bool warned(HouseDocument d) => constructionChecks(d, deriveHouse(d))
        .any((i) => i.code == 'C15' && i.level == IssueLevel.warn);
    test('is said, on screen and on the first sheet', () {
      final one = house('three');
      expect(warned(one), isFalse);
      final two = run(one, 'CopyFloor', {'floorId': one.floors.first.id});
      expect(warned(two), isTrue);
      expect(drawingSheetTexts(input(two)).first.join('\n'),
          contains('No stairs to the upper floor'));
      expect(
          buildingChecks(two, deriveHouse(two), nameOf: roomLabel)
              .any((c) => c.code == 'C15'),
          isTrue);
    });
    test('is not said of a house that has them', () {
      expect(warned(house('two')), isFalse);
    });
  });
}
