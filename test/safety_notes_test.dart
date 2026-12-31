import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/analysis/seismic.dart';
import 'package:yusal/features/editor/engine/core/checks/construction_checks.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/features/editor/tabs/builder_link.dart';
import 'package:yusal/features/editor/util/cost_workbook.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';
import 'package:yusal/features/editor/util/safety_notes.dart';
import 'package:yusal/service/settings/settings.dart';

/// What leaves the app for a builder says it is not a project to build
/// from (P0-1 of the deep review).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var n = 0;
  HouseDocument house(String template, {String? region}) {
    String id() => 'sn${n++}';
    final doc = createTemplate(template, '2026-12-31T00:00:00Z', id);
    if (region == null) return doc;
    final r = executeCommand(
        extractDesignState(doc),
        DesignCommand('SetCost', {'region': region}),
        CommandContext(newId: id, now: () => 'x'));
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  DrawingInput input(HouseDocument doc) => DrawingInput(
      doc: doc,
      derived: deriveHouse(doc),
      roomName: roomLabel,
      floorName: (s) => s,
      openingLabel: (p, f) => p.opening.id,
      date: '2026-12-31');

  tearDown(() => appLang = AppLang.zh);

  test("the warning is the one on the builder's page, in every language", () {
    final same = jsonDecode(File('docs/safety_warning.json').readAsStringSync())
        as Map<String, dynamic>;
    for (final lang in AppLang.values) {
      appLang = lang;
      expect(safetyWarning, same[lang.name]);
    }
  });

  for (final lang in AppLang.values) {
    test('every PDF page says the drawings are not to build from, $lang', () {
      appLang = lang;
      for (final t in ['three', 'two']) {
        final pages = drawingSheetTexts(input(house(t)));
        expect(pages.length, greaterThan(8));
        for (final (i, page) in pages.indexed) {
          expect(page, contains(safetyWarning), reason: '$t, page ${i + 1}');
        }
      }
    });
  }

  test('every warning of the house is on the first page of the PDF', () {
    appLang = AppLang.ru;
    for (final t in ['three', 'five', 'two']) {
      final doc = house(t);
      final derived = deriveHouse(doc);
      final warnings = houseWarnings(doc, derived, nameOf: roomLabel);
      final first = drawingSheetTexts(input(doc)).first.join('\n');
      for (final w in warnings) {
        expect(first, contains(w.title), reason: t);
      }
      // The same checks as on the screen.
      for (final c in constructionChecks(doc, derived, nameOf: roomLabel)) {
        expect(warnings.any((w) => w.title == c.title.$3),
            c.level != IssueLevel.ok,
            reason: c.code);
      }
    }
  });

  test('foundation sizes and steel are marked as assumed', () {
    appLang = AppLang.ru;
    final pages = drawingSheetTexts(input(house('three')));
    final titles = drawingSheetTitles(input(house('three')));
    expect(pages[titles.indexOf('План и разрез фундамента')].join('\n'),
        contains(assumedNote));
  });

  test('a seismic town is named with its source, any other is to be checked',
      () {
    appLang = AppLang.ru;
    expect(seismicPoints.keys, everyElement(isIn(priceRegions)));
    String first(String? region) =>
        drawingSheetTexts(input(house('three', region: region)))
            .first
            .join('\n');
    expect(first('almaty'), contains('Алматы — сейсмическая зона: 9 баллов'));
    expect(first('almaty'), contains(seismicSource));
    expect(first('astana'), contains('Сейсмические условия участка нужно'));
    expect(first(null), contains('Сейсмические условия участка нужно'));
  });

  test('every Excel paper opens with the warning', () {
    appLang = AppLang.ru;
    final doc = house('three', region: 'almaty');
    final derived = deriveHouse(doc);
    for (final paper in CostPaper.values) {
      final input = WorkbookInput(
          doc: doc,
          derived: derived,
          split: costBreakdown(doc, derived),
          date: '2026-12-31',
          sourceName: (s) => s.name,
          eventName: (k) => k.name);
      final sheets = costSheets(input, paper);
      expect(sheets.first.rows[1].first, safetyWarning);
      expect(sheets.first.rows[2].first, contains('сейсмическая зона'));
      final steel = [
        for (final s in sheets)
          for (final r in s.rows)
            if (r.any((c) => '$c'.contains(assumedNote))) r
      ];
      expect(steel, isNotEmpty, reason: '$paper');
      // Each sheet can be printed and handed on by itself.
      final file = ZipDecoder().decodeBytes(buildCostWorkbook(input, paper));
      final pages = [
        for (final f in file.files)
          if (f.name.startsWith('xl/worksheets/'))
            utf8.decode(f.content as List<int>)
      ];
      expect(pages, hasLength(sheets.length));
      for (final x in pages) {
        expect(x, contains('<oddHeader>&amp;C$safetyWarning</oddHeader>'));
      }
    }
  });

  test('all steel on the lists for buying is marked as assumed', () {
    appLang = AppLang.en;
    final doc = house('two');
    final derived = deriveHouse(doc);
    final e = estimateCost(doc, derived);
    expect(e.purchases.where((c) => c.line.key == 'rebar'), isNotEmpty);
    for (final c in e.purchases.where((c) => c.line.key == 'rebar')) {
      expect(assumedLine(c.line.stage, c.line.key), isTrue,
          reason: c.line.stage);
    }
    final said = {
      for (final l in builderLines(e, doc, heatLoss(doc, derived)))
        l.key: l.spec
    };
    for (final key in ['concrete', 'rebar', 'ringBeam', 'lintel', 'floorSlab']) {
      expect(said[key], endsWith(assumedNote), reason: key);
    }
  });

  test('no check calls the foundation enough', () {
    addTearDown(() => appLang = AppLang.zh);
    for (final (lang, word) in [
      (AppLang.zh, '可行'),
      (AppLang.kk, 'жарайды'),
      (AppLang.ru, 'достаточно'),
      (AppLang.en, 'enough'),
      (AppLang.ky, 'жетиштүү'),
      (AppLang.uz, 'yetarli'),
    ]) {
      appLang = lang;
      final doc = house('three');
      final depth = drawingSheetTexts(input(doc)).first.join(' ');
      expect(depth, isNot(contains(word)), reason: lang.name);
    }
  });

  test('the estimate sheet marks what nobody calculated', () {
    appLang = AppLang.en;
    final doc = house('two');
    final words = drawingSheetTexts(input(doc))
        .firstWhere((s) => s.any((w) => w.startsWith('Construction estimate')));
    final starred = [
      for (final w in words)
        if (w.startsWith('   ') && w.endsWith(' *')) w.trim()
    ];
    // Foundation, then whatever else has steel nobody calculated.
    for (final key in ['concrete', 'rebar', 'ringBeam', 'lintel', 'floorSlab']) {
      expect(starred, contains('${costLineName(key)} *'));
    }
    expect(starred, isNot(contains('${costLineName('xps')} *')));
    expect(words, contains(starNote));
  });
}
