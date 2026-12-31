import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/utility_plan.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';

import 'perf/engine_bench.dart' show largePlan;
import 'ui_shots/editor_shots_test.dart' show loadFont;

void main() {
  if (Platform.environment['PAPERS_OUT'] != null) {
    setUpAll(() async {
      await loadFont('Inter', [
        for (final w in [400, 500, 600, 700]) 'assets/fonts/Inter-$w.otf'
      ]);
      const cjk = '/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc';
      if (File(cjk).existsSync()) await loadFont('Noto Sans SC', [cjk]);
    });
  }
  var n = 0;
  String next() => 'dx${n++}';
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final result = executeCommand(extractDesignState(doc),
        DesignCommand(kind, args), CommandContext(newId: next, now: () => 'x'));
    expect(result, isA<Applied>(),
        reason: result is Rejected ? result.message : kind);
    return composeDocument(doc.meta, (result as Applied).newState);
  }

  DrawingInput input(HouseDocument doc) => DrawingInput(
      doc: doc,
      derived: deriveHouse(doc),
      roomName: (r) => r.name,
      floorName: (s) => s,
      openingLabel: (p, f) => p.opening.id,
      date: '2026-10-19');

  test('the set grows with the design: utilities and plot add sheets', () {
    var doc = createKazakhTemplate('2026-10-19T00:00:00Z', next);
    final plain = drawingSheetTitles(input(doc));
    // First the warnings, then the sheets with the walls block by block.
    final walls = plain.where((t) => t.startsWith('排砖图')).length;
    expect(walls, greaterThan(0));
    expect(plain, hasLength(11 + walls));
    final spots = suggestUtilities(doc, deriveHouse(doc), 0);
    doc = run(doc, 'AddUtilities', {
      'floorId': doc.floors.first.id,
      'points': [
        for (final s in spots) {'kind': s.kind, 'x': s.x, 'y': s.y}
      ]
    });
    doc = run(doc, 'SetSite', {});
    final full = drawingSheetTitles(input(doc));
    expect(full, hasLength(13 + walls));
    expect(full.toSet().length, full.length);
  });

  testWidgets('the PDF has one page per sheet and a PNG plan comes out',
      (tester) async {
    await tester.runAsync(() async {
      var doc = createKazakhTemplate('2026-10-19T00:00:00Z', next);
      doc = run(doc, 'SetSite', {});
      final pdf = await buildDrawingPdf(input(doc));
      expect(ascii.decode(pdf.sublist(0, 5)), '%PDF-');
      final text = latin1.decode(pdf);
      expect(RegExp(r'/Type\s*/Page\b').allMatches(text).length,
          drawingSheetTitles(input(doc)).length);
      final png = await buildPlanPng(input(doc), 0);
      expect(png.sublist(1, 4), [0x50, 0x4E, 0x47]);
    });
  });

  test('a pitched roof brings its sheets and cuts, and prices only if asked',
      () {
    final doc = run(createKazakhTemplate('2026-10-19T00:00:00Z', next),
        'SetRoof', {
      'roof': {'type': 'gable', 'ridgeDir': 'H', 'pitchDeg': 30, 'overhang': 500}
    });
    final all = drawingSheetTitles(input(doc));
    expect(all.where((t) => t.startsWith('屋面排版')), hasLength(2));
    expect(all.where((t) => t.startsWith('木材下料')), isNotEmpty);
    final money = all.where((t) => t.startsWith('造价预算')).toList();
    expect(money, isNotEmpty);
    expect(
        drawingSheetTitles(DrawingInput(
            doc: doc,
            derived: deriveHouse(doc),
            roomName: (r) => r.name,
            floorName: (s) => s,
            openingLabel: (p, f) => p.opening.id,
            date: '2026-10-19',
            prices: false)),
        [for (final t in all) if (!money.contains(t)) t]);
  });

  final out = Platform.environment['PAPERS_OUT'];
  testWidgets('the layout sheets drawn to be looked at', (t) async {
    await t.runAsync(() async {
      final doc = run(createKazakhTemplate('2026-10-19T00:00:00Z', next),
          'SetRoof', {
        'roof': {'type': 'hip', 'pitchDeg': 30, 'overhang': 500}
      });
      final i = input(doc);
      for (final (k, s) in drawingSheets(i).indexed) {
        if (!RegExp('屋面排版|排砖图|木材下料').hasMatch(s.title)) continue;
        final recorder = ui.PictureRecorder();
        s.paint(ui.Canvas(recorder));
        final image = await recorder
            .endRecording()
            .toImage(sheetWidth.round(), sheetHeight.round());
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/sheet_$k.png').writeAsBytesSync(png!.buffer.asUint8List());
      }
    });
  }, skip: out == null);

  test('a house too big for the heat sheet gets a heat schedule (R12)', () {
    final doc = composeDocument(
        const Meta(name: 'L', createdAt: 'x', updatedAt: 'x'), largePlan());
    final titles = drawingSheetTitles(input(doc));
    expect(titles.where((t) => t.startsWith('房间热负荷表')), isNotEmpty);
    expect(titles.toSet().length, titles.length);
  });
}
