import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/engine/core/analysis/opening_marks.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/checks/construction_checks.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';
import 'package:yusal/features/editor/util/foundation_sections.dart';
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

  test('every door and window has its name and its place on the plan', () {
    final doc = house('two');
    final g = deriveHouse(doc);
    final marks = openingMarks(g);
    final all = [for (final f in g.floors) ...f.openings];
    expect(marks.values.toSet(), hasLength(all.length));
    // The schedule calls them the same.
    final schedule = sheet(doc, 'Windows, doors and room areas');
    for (final m in marks.values) {
      expect(schedule, contains(m));
    }
    for (final f in g.floors) {
      final plan = FloorPlanPainter(f.base, const {}, const {},
          openings: f.openings, openingMarks: marks);
      const size = Size(1200, 900);
      final inside = plan.openingPlaces();
      for (final p in f.openings) {
        final side = plan.sideOf(p);
        if (side == null) {
          // From the wall that crosses to the near edge.
          final at = inside.singleWhere((i) => i.opening == p);
          final (lo, hi) = openingClearance(f.base, p);
          expect([(lo, p.start), (p.end, hi)], contains((at.from, at.to)));
          continue;
        }
        // Its own width is a figure of the chain on that side, and the
        // figures before it lead there from the corner of the house.
        final chain = [
          for (final s in plan.dimensionSpans(size))
            if (s.side == side && !s.overall) s
        ];
        final own = chain.singleWhere((s) => s.a == p.start && s.b == p.end);
        expect(own.labelled, isTrue);
        var from = 0.0;
        while (from < p.start) {
          final next = chain.where((s) =>
              s.a == from && s.labelled && (s.from - own.from).dy.abs() < 1 ||
              s.a == from && s.labelled && (s.from - own.from).dx.abs() < 1);
          expect(next, isNotEmpty, reason: '${p.opening.id} from $from');
          from = next.map((s) => s.b).reduce((a, b) => a < b ? a : b);
        }
      }
      // The plan on the screen keeps its two chains.
      final screen = FloorPlanPainter(f.base, const {}, const {},
          openings: f.openings);
      expect(screen.dimensionSpans(size).length,
          lessThan(plan.dimensionSpans(size).length));
    }
  });

  test('on a house with a corner cut out, places are from walls that are there',
      () {
    var doc = createHouse(
        name: 'L',
        width: 12000,
        depth: 10000,
        columns: 3,
        rows: 2,
        initialRoom: true,
        timestamp: 'x',
        newId: id);
    doc = run(doc, 'CutOutline', {'corner': 'tr', 'width': 4000, 'depth': 3000});
    final floor = doc.floors.first.id;
    for (final s in deriveHouse(doc).floors.first.base.wallSegments) {
      if (s.kind != 'exterior') continue;
      final r = executeCommand(
          extractDesignState(doc),
          DesignCommand('AddOpening', {
            'floorId': floor,
            'kind': OpeningKind.window,
            'anchor': s.ref.anchor,
            'tapT': (s.end.pos - s.start.pos) ~/ 4,
            'centerAtTap': true
          }),
          CommandContext(newId: id, now: () => 'x'));
      if (r is Applied) doc = composeDocument(doc.meta, r.newState);
    }
    final g = deriveHouse(doc);
    final f = g.floors.first;
    final plan = FloorPlanPainter(f.base, const {}, const {},
        openings: f.openings, openingMarks: openingMarks(g));
    const size = Size(1200, 900);
    double reach(String side) {
      final own = plan.dimensionSpans(size).where((s) =>
          s.side == side &&
          f.openings.any((p) => p.start == s.a && p.end == s.b));
      expect(own, isNotEmpty, reason: side);
      final line = own.first;
      return plan
          .dimensionSpans(size)
          .where((s) =>
              s.side == side &&
              (line.horizontal
                  ? (s.from.dy - line.from.dy).abs() < 1
                  : (s.from.dx - line.from.dx).abs() < 1))
          .map((s) => s.b)
          .reduce((a, b) => a > b ? a : b);
    }

    expect(reach('right'), 7000);
    expect(reach('top'), 8000);
    expect(reach('left'), 10000);
    // The two walls in the corner: each window has a figure long enough to
    // stand clear of the other's.
    final inner = plan
        .openingPlaces()
        .where((i) => i.opening.host!.kind == 'exterior')
        .toList();
    expect(inner, isNotEmpty);
    for (final i in inner) {
      expect(i.to - i.from, greaterThanOrEqualTo(600));
    }
  });

  test('the drawings name the foundation the house has', () {
    for (final (type, name, size) in [
      (FoundationType.strip, 'Strip', '450 × 800'),
      (FoundationType.slab, 'Slab', '300 mm'),
      (FoundationType.pile, 'Piles', 'Ø300 × 2500'),
    ]) {
      final doc = run(house('three'), 'SetFoundation', {'type': type});
      expect(sheet(doc, 'Overview and rendering'), contains('$name · $size *'));
      // No strip is drawn for a house that stands on something else.
      expect(foundationSections(doc, partitions: true),
          type == FoundationType.strip ? hasLength(2) : isEmpty);
    }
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
