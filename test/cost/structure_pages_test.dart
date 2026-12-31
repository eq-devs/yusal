import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/analysis/structure_members.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/document/structure_spec.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../ui_shots/editor_shots_test.dart' show loadFont, shotKey;

/// What carries the house is chosen, its sizes and places are written from
/// the drawing, and what is not given is said to be missing everywhere the
/// sum is read. With SHOTS_OUT set each page is also drawn to a file.
void main() {
  final out = Platform.environment['SHOTS_OUT'];
  final lang =
      AppLang.values.byName(Platform.environment['SHOTS_LANG'] ?? 'zh');
  final width = double.parse(Platform.environment['SHOTS_WIDTH'] ?? '390');
  final text = double.parse(Platform.environment['SHOTS_TEXT'] ?? '1');
  final dark = Platform.environment['SHOTS_DARK'] != null;

  if (out != null) {
    setUpAll(() async {
      await loadFont('Inter', [
        for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Inter-$w.otf'
      ]);
      await loadFont('YusalIcons', ['assets/fonts/YusalIcons.ttf']);
      const cjk = '/System/Library/Fonts/Hiragino Sans GB.ttc';
      if (File(cjk).existsSync()) await loadFont('Noto Sans SC', [cjk]);
    });
  }

  late HouseEditorState editor;
  Future<void> open(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    appLang = lang;
    addTearDown(() => appLang = AppLang.zh);
    t.view.physicalSize = Size(width, 844);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(t.view.reset);
    var n = 0;
    final doc = createKazakhTemplate('2026-11-17T00:00:00Z', () => 'id${n++}');
    await t.pumpWidget(ProviderScope(
        child: RepaintBoundary(
            key: shotKey,
            child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: buildTheme(dark ? Tokens.night : Tokens.light),
                home: HouseEditor(
                    entry: ProjectEntry('project', doc),
                    store: ProjectStore(fileSystem: MemoryFiles()),
                    initialTab: 'cost')))));
    await t.pumpAndSettle();
    editor = t.state<HouseEditorState>(find.byType(HouseEditor));
  }

  Future<void> snap(WidgetTester t, String name) async {
    await t.pumpAndSettle();
    final wrong = t.takeException();
    if (wrong is FlutterError) debugPrint(wrong.toStringDeep());
    expect(wrong, isNull);
    if (out == null) return;
    Directory(out).createSync(recursive: true);
    final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(shotKey));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Finder at(String k) => find.byKey(ValueKey<String>(k));
  Future<void> go(WidgetTester t, String page) async {
    editor.openCostPage(page);
    await t.pumpAndSettle();
  }

  /// The list the page is in: whichever scrolls up and down.
  Future<void> to(WidgetTester t, Finder f) async {
    if (f.evaluate().isEmpty) {
      final lists = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      for (final e in lists.evaluate().toList()) {
        final p = ((e as StatefulElement).state as ScrollableState).position..jumpTo(0);
        await t.pumpAndSettle();
        for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
          p.jumpTo(math.min(p.pixels + 150, p.maxScrollExtent));
          await t.pumpAndSettle();
        }
        if (f.evaluate().isNotEmpty) break;
      }
    }
    await Scrollable.ensureVisible(t.element(f.first), alignment: 0.5);
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String k) async {
    await to(t, at(k));
    await t.tap(at(k).first);
    await t.pumpAndSettle();
  }

  Future<void> write(WidgetTester t, String field, String v) async {
    await t.enterText(at('form-$field'), v);
    await t.pumpAndSettle();
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  StructureSpec spec() => editor.history.present.extras.structure;

  testWidgets('a frame is missing its columns until the drawing gives them',
      (t) async {
    await open(t);
    final before = editor.estimate.total;
    expect(editor.estimate.gaps, isEmpty);
    if (editor.phone) await go(t, 'stage:walls');
    await tap(t, 'cost-structure');
    expect(spec().system, isNull);
    await snap(t, '01-structure');
    await tap(t, 'structure-frame');
    expect(spec().system, StructureSystem.frame);
    expect(editor.estimate.gaps.keys, containsAll(['column', 'beam']));
    expect(editor.estimate.complete, isFalse);
    await snap(t, '02-frame');

    // The sum says so wherever it is read.
    if (editor.phone) {
      await go(t, 'stage:walls');
      expect(at('cost-stage-structure'), findsOneWidget);
      await snap(t, '03-stage');
    }
    editor.openCost(null);
    await t.pumpAndSettle();
    await to(t, at('cost-structure-gaps'));
    await snap(t, '04-home');

    // A size alone is not a column: it is asked where they stand.
    await go(t, 'structure');
    await tap(t, 'member-add-column');
    await write(t, 'width', '300');
    expect(t.widget<FilledButton>(at('form-ok')).onPressed, isNull);
    await write(t, 'depth', '300');
    await write(t, 'bars', '4');
    await snap(t, '05-column-form');
    await tap(t, 'form-ok');
    expect(at('column-plan'), findsOneWidget);
    final all = columnPlaces(editor.history.present, editor.derived, 0);
    await tap(t, 'columns-corners');
    await snap(t, '06-places');
    await tap(t, 'columns-ok');
    final corners = all.where((p) => p.corner).length;
    expect(corners, greaterThan(3));
    expect(spec().members.single.at, hasLength(corners));
    expect(editor.estimate.gaps.keys, isNot(contains('column')));

    // One of them by a tap on the plan.
    await tap(t, 'member-at-column');
    final spot = all.firstWhere((p) => p.corner);
    await t.tap(at('column-at-${spot.place}'));
    await t.pumpAndSettle();
    await tap(t, 'columns-ok');
    expect(spec().members.single.at, hasLength(corners - 1));

    await tap(t, 'member-add-beam');
    await write(t, 'width', '300');
    await write(t, 'depth', '400');
    await write(t, 'bars', '6');
    await tap(t, 'form-ok');
    expect(editor.estimate.gaps, isEmpty);
    expect(editor.estimate.total, isNot(before));
    await snap(t, '07-given');

    if (!editor.phone) return end(t);

    // And the house shows them where they stand.
    await tap(t, 'member-show-column');
    expect(find.byKey(const Key('cost-model')), findsOneWidget);
    expect(
        t
            .widget<SceneView>(find.byKey(const Key('cost-model')))
            .study
            ?.faces
            ?.call(1),
        // With the lintels over the openings.
        hasLength(editor.lintelFaces().length +
            6 *
                [
                  for (final k in MemberKind.values)
                    ...memberTakeoff(editor.history.present, editor.derived)
                        .of(k)
                ].length));
    await snap(t, '08-columns');
    await end(t);
  });

  testWidgets('sizes of another system are no longer checked by an engineer',
      (t) async {
    await open(t);
    await go(t, 'structure');
    await tap(t, 'structure-confined');
    await tap(t, 'structure-approved');
    expect(spec().approved, isTrue);
    await tap(t, 'structure-bearing');
    expect(spec().approved, isFalse);
    // Lintels are cast or bought, never both.
    await tap(t, 'structure-lintel');
    expect(spec().notNeeded, contains('lintel'));
    await tap(t, 'structure-lintel');
    await t.tap(find.text('买预制的'));
    await t.pumpAndSettle();
    expect(spec().lintels, LintelKind.precast);
    expect(editor.estimate.purchases.map((c) => c.line.key),
        contains('lintelPrecast'));
    await tap(t, 'structure-concrete');
    await write(t, 'strength', 'x9');
    expect(at('form-problem'), findsOneWidget);
    await write(t, 'strength', 'b25');
    await tap(t, 'form-ok');
    expect(spec().concrete.strength, 'B25');
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('one wall is laid from something else, the rest stay', (t) async {
    await open(t);
    if (editor.phone) {
      await go(t, 'stage:walls');
      // A tap on a wall of the house brings up what it is made of, and
      // from there the wall alone opens over the page.
      final w = houseWalls(editor.history.present, editor.derived, inner: false);
      t.widget<SceneView>(at('cost-model')).onPick!(WallSource(w.first.ref));
      await t.pumpAndSettle();
      await tap(t, 'pick-wall');
      expect(at('wall-sheet'), findsOneWidget);
    } else {
      final w = houseWalls(editor.history.present, editor.derived, inner: false);
      await go(t, editor.wallPageOf(w.first.ref));
    }
    await snap(t, '10-wall');
    final wall =
        houseWalls(editor.history.present, editor.derived, inner: false).first;
    await tap(t, 'wall-masonry');
    await snap(t, '11-picker');
    await tap(t, 'masonry-brick');
    if (at('size-250×120×65').evaluate().isNotEmpty) {
      await tap(t, 'size-250×120×65');
    }
    final cost = editor.history.present.extras.cost;
    expect(cost.details.walls, hasLength(wall.refs.length));
    expect(cost.outerUnit.name, 'aerated');
    expect(editor.estimate.purchases.map((c) => c.line.key),
        containsAll(['brick', 'blockAerated']));
    await snap(t, '12-wall-brick');
    await tap(t, 'wall-masonry-reset');
    expect(editor.history.present.extras.cost.details.walls, isEmpty);
    await end(t);
  });

  testWidgets('the works of a stage say what is needed, what is not and what '
      'is not known', (t) async {
    await open(t);
    await go(t, 'structure');
    await tap(t, 'structure-confined');
    await go(t, 'works:walls');
    await to(t, at('work-tieColumn'));
    await snap(t, '13-works');
    await tap(t, 'work-tieColumn');
    expect(editor.costOpen, 'structure');
    await tap(t, 'structure-has-tie');
    expect(spec().notNeeded, contains('tieColumn'));
    expect(editor.estimate.gaps, isEmpty);
    await go(t, 'works:walls');
    await to(t, at('work-tieColumn'));
    await end(t);
  });

  testWidgets('the parts of a stage come to no more than the stage', (t) async {
    await open(t);
    await go(t, 'stage:walls');
    final stage = editor.journeyFor(0).of('walls')!.step.amount;
    final items = editor.stageItems('walls');
    final made = costMakeup(editor.estimate, stageCosts['walls']);
    expect(items.every((i) => i.amount > 0), isTrue);
    expect(
        items.fold(0.0, (a, i) => a + i.amount) + made.labour + made.reserve,
        closeTo(stage, 1));
    await end(t);
  });
}
