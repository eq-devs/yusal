import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../ui_shots/editor_shots_test.dart' show loadFont, shotKey;

/// The price of the house in two depths: the whole of it and its stages.
/// With SHOTS_OUT set each page is also drawn to a file, top to bottom.
void main() {
  // These are the pages before the price became one page: kept whole to
  // go back to, and tested as they were.
  setUp(() => priceWorkFirst = false);
  tearDown(() => priceWorkFirst = true);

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
  Future<void> open(WidgetTester t,
      {String tab = 'cost',
      int storeys = 1,
      bool gable = false,
      double high = 844}) async {
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    appLang = lang;
    addTearDown(() => appLang = AppLang.zh);
    t.view.physicalSize = Size(width, high);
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
                    initialTab: tab)))));
    await t.pumpAndSettle();
    editor = t.state<HouseEditorState>(find.byType(HouseEditor));
    if (gable) {
      editor.action('SetRoof', {'roof': {'type': 'gable', 'pitchDeg': 30, 'ridgeDir': 'H', 'overhang': 500}});
      expect(editor.history.present.roof.type, RoofType.gable);
      await t.pumpAndSettle();
    }
    if (storeys > 1) {
      editor.action('CopyFloor', {'floorId': doc.floors.first.id});
      await t.pumpAndSettle();
      expect(editor.history.present.floors, hasLength(2));
      editor.update(() => editor
        ..changeNote = null
        ..quoteWas = null);
      await t.pumpAndSettle();
    }
  }

  Finder at(String k) => find.byKey(Key(k));

  Future<void> snap(WidgetTester t, String name) async {
    if (out != null) {
      // Pictures are decoded outside of the clock of the test.
      await t.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
    }
    await t.pumpAndSettle();
    final wrong = t.takeException();
    if (wrong is FlutterError) debugPrint(wrong.toStringDeep());
    expect(wrong, isNull, reason: name);
    if (out == null) return;
    Directory(out).createSync(recursive: true);
    final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(shotKey));
    await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$out/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    if (f.evaluate().isEmpty) {
      await t.scrollUntilVisible(f, 120,
          scrollable: find
              .descendant(
                  of: find.byKey(const PageStorageKey('quote-rows')),
                  matching: find.byType(Scrollable))
              .first);
    }
    await Scrollable.ensureVisible(t.element(f.first), alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(f.first);
    await t.pumpAndSettle();
  }

  for (final (storeys, gable) in [(1, false), (1, true), (2, false), (2, true)]) {
    final house = '$storeys${gable ? 'g' : 'f'}';
    testWidgets('$house: every stage says all it costs', (t) async {
      await open(t, storeys: storeys, gable: gable);
      await snap(t, '$house-0-home');
      final e = editor.estimate;
      final j = editor.journeyFor(0);
      expect(at('cost-total'), findsOneWidget);
      expect(find.byType(Slider), findsNothing);
      expect(j.stops.fold(0.0, (s, o) => s + o.step.amount),
          closeTo(e.total, 1));
      for (final o in j.stops) {
        final s = o.stage;
        expect(at('cost-stage-$s'), findsOneWidget);
        // All that is bought and paid for, with the hands and the reserve,
        // is the sum of the stage.
        final items = editor.stageItems(s);
        final made = costMakeup(e, stageCosts[s]);
        expect(
            items.fold(0.0, (v, i) => v + i.amount) +
                made.labour +
                made.reserve,
            closeTo(o.step.amount, 1),
            reason: s);
        await tap(t, at('cost-stage-$s'));
        expect(at('cost-inside-name'), findsOneWidget);
        // Everything is on the page, once.
        for (final i in items) {
          final own = find.byKey(ValueKey('stage-item-${i.id}'));
          final kit = find.byKey(ValueKey('stage-item-${i.id}-kit'));
          expect(own.evaluate().length + kit.evaluate().length,
              inInclusiveRange(1, 2),
              reason: '$s ${i.id}');
          expect(own.evaluate().length, lessThan(2), reason: '$s ${i.id}');
        }
        if (out != null) {
          final page = t
              .state<ScrollableState>(find
                  .descendant(
                      of: at('stage-page-$s'),
                      matching: find.byType(Scrollable))
                  .first)
              .position;
          final long = page.maxScrollExtent;
          await t.binding.setSurfaceSize(null);
          t.view.physicalSize = Size(width, 844 + long);
          await snap(t, '$house-${stageNumber(s)}-$s');
          t.view.physicalSize = Size(width, 844);
        }
        await snap(t, '$house-${stageNumber(s)}-$s-top');
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(at('cost-total'), findsOneWidget);
      }
      await end(t);
    }, timeout: const Timeout(Duration(minutes: 5)));
  }

  testWidgets('buying and paying is one tap from the price', (t) async {
    await open(t);
    expect(at('price-paid'), findsNothing);
    await tap(t, at('price-payments'));
    expect(editor.costOpen, 'site');
    await end(t);
  });

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  SceneView house(WidgetTester t) =>
      t.widget<SceneView>(find.byKey(const Key('cost-model')));

  Future<void> press(WidgetTester t, String k) => tap(t, at(k));

  StageItem item(String stage, String id) =>
      editor.stageItems(stage).firstWhere((i) => i.id == id);

  Future<void> openItem(WidgetTester t, String stage, String id) async {
    editor.openCostPage('stage:$stage');
    await t.pumpAndSettle();
    await tap(t, find.byKey(ValueKey('stage-item-$id')));
  }

  testWidgets('the numbers lead from stage to stage, back is the first page',
      (t) async {
    await open(t);
    await press(t, 'cost-stage-roof');
    expect(editor.costOpen, 'stage:roof');
    expect(house(t).cost!.built, contains('outerWalls'));
    await t.tap(at('stage-number-found'));
    await t.pumpAndSettle();
    expect(editor.costOpen, 'stage:found');
    await press(t, 'stage-next');
    expect(editor.costOpen, 'stage:walls');
    await t.tap(at('stage-number-finish'));
    await t.pumpAndSettle();
    await press(t, 'stage-next');
    expect(editor.costOpen, isNull);
    await end(t);
  });

  testWidgets('the way back of the price is the drawing it was opened from',
      (t) async {
    await open(t, tab: 'ext');
    editor.showTab('cost');
    await t.pumpAndSettle();
    await press(t, 'cost-stage-roof');
    await back(t);
    expect(editor.costOpen, isNull);
    await t.tap(at('price-back'));
    await t.pumpAndSettle();
    expect(editor.tab, 'ext');
    editor.showTab('cost');
    await t.pumpAndSettle();
    await back(t);
    expect(editor.tab, 'ext');
    await end(t);
  });

  testWidgets('a number on the house and a tap on the house open the stage',
      (t) async {
    await open(t);
    for (final s in ['roof', 'walls', 'found']) {
      await t.tap(at('house-stage-$s'));
      await t.pumpAndSettle();
      expect(editor.costOpen, 'stage:$s');
      await back(t);
    }
    house(t).onPick!(const PartSource('roof'));
    await t.pumpAndSettle();
    expect(editor.costOpen, 'stage:roof');
    await back(t);
    final wall = editor.derived.floors.first.base.wallSegments.first.ref;
    house(t).onPick!(WallSource(wall));
    await t.pumpAndSettle();
    expect(editor.costOpen, 'stage:walls');
    // On the page of the walls the wall itself opens, over the page.
    house(t).onPick!(WallSource(wall));
    await t.pumpAndSettle();
    expect(at('wall-sheet'), findsOneWidget);
    expect(editor.costOpen, 'stage:walls');
    await snap(t, '3-wall-sheet');
    await t.tap(at('cost-wall-plan'));
    await t.pumpAndSettle();
    expect(editor.tab, 'plan');
    await end(t);
  });

  testWidgets('the lintels and blocks on the page are those of the take-off',
      (t) async {
    await open(t, storeys: 2, gable: true);
    final by = structureTakeoff(editor.history.present, editor.derived)
        .lintelByOpening;
    editor.openCostPage('stage:walls');
    await t.pumpAndSettle();
    expect(find.textContaining('${by.length}\u00a0'), findsWidgets);
    final counts = [
      for (final w in t.widgetList<Text>(find.textContaining(RegExp(r'^× \d'))))
        int.parse(w.data!.substring(2))
    ];
    expect(counts.fold(0, (a, b) => a + b), by.length);
    await end(t);
  });

  testWidgets('a product opens over its stage: price, bought, back',
      (t) async {
    await open(t);
    final before = editor.estimate.total;
    await openItem(t, 'found', 'rebar/Ø12');
    expect(at('good-name'), findsOneWidget);
    expect(item('found', 'rebar/Ø12').count, '33');
    await snap(t, '3-good-sheet');
    await press(t, 'good-bought');
    expect(item('found', 'rebar/Ø12').done, isTrue);
    // Bought is not a change of the price.
    expect(editor.estimate.total, before);
    await press(t, 'good-bought');
    expect(item('found', 'rebar/Ø12').done, isFalse);
    await press(t, 'quote-price');
    await t.enterText(find.byType(TextField).first, '9000');
    await t.pumpAndSettle();
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(editor.estimate.total, isNot(closeTo(before, 1)));
    // The sheet and the page under it say the new sum.
    expect(t.widget<Text>(at('good-amount')).data,
        item('found', 'rebar/Ø12').money);
    await back(t);
    expect(at('good-name'), findsNothing);
    expect(editor.costOpen, 'stage:found');
    await end(t);
  });

  testWidgets('done by the family, a stage has no labour to pay', (t) async {
    await open(t);
    editor.openCostPage('stage:walls');
    await t.pumpAndSettle();
    final before = editor.journeyFor(0).of('walls')!.step.amount;
    final labour = costMakeup(editor.estimate, stageCosts['walls']).labour;
    expect(labour, greaterThan(0));
    await press(t, 'cost-self');
    expect(costMakeup(editor.estimate, stageCosts['walls']).labour, 0);
    expect(editor.journeyFor(0).of('walls')!.step.amount, lessThan(before));
    await press(t, 'cost-self');
    expect(editor.journeyFor(0).of('walls')!.step.amount, closeTo(before, 1));
    await end(t);
  });

  testWidgets('another way of building is looked at before it is chosen',
      (t) async {
    await open(t);
    final total = editor.estimate.total;
    await press(t, 'cost-stage-walls');
    await press(t, 'cost-stage-ways');
    final way = find
        .byWidgetPredicate((w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('try-'));
    await snap(t, '3-ways');
    await tap(t, way);
    expect(editor.quoteTrial, isNotNull);
    expect(editor.estimate.total, total);
    await snap(t, '3-try');
    await press(t, 'cost-cancel-choice');
    expect(editor.costOpen, 'stage:walls');
    expect(editor.estimate.total, total);
    expect(editor.history.canUndo, isFalse);
    await end(t);
  });

  testWidgets('the plan changed: before, after, put back', (t) async {
    await open(t, tab: 'plan');
    final was = editor.estimate.total;
    editor.action('SetFootprintSize', {'width': 12000, 'side': 'left'});
    await t.pumpAndSettle();
    final now = editor.estimate.total;
    expect(now, isNot(closeTo(was, 1000)));
    editor.showTab('cost');
    await t.pumpAndSettle();
    await snap(t, '4-changed');
    await press(t, 'quote-changed');
    await snap(t, '4-change');
    await press(t, 'quote-before');
    await snap(t, '4-before');
    await press(t, 'quote-revert');
    expect(editor.costOpen, isNull);
    expect(editor.estimate.total, closeTo(was, 0.5));
    await end(t);
  });

  testWidgets('what the price includes', (t) async {
    await open(t);
    await press(t, 'cost-scope-open');
    await snap(t, '4-scope');
    await end(t);
  });

  testWidgets('bars bought are taken from what is left to buy, there and in '
      'the message, and stay when the plan is put back', (t) async {
    await open(t);
    final c = editor.estimate.purchases.firstWhere(
        (c) => c.line.id == 'rebar/Ø12' && c.line.stage == 'found');
    editor.openCostPage(editor.buyId(c));
    await t.pumpAndSettle();
    await Scrollable.ensureVisible(t.element(at('buy-bought')), alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(at('buy-bought'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '20');
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('记下'));
    await t.tap(find.text('记下'));
    await t.pumpAndSettle();
    // The sheet over the stage says so too.
    editor.openCost(null);
    await t.pumpAndSettle();
    await openItem(t, 'found', 'rebar/Ø12');
    expect(
        find.descendant(
            of: at('good-got'), matching: find.textContaining('20')),
        findsOneWidget);
    await back(t);
    expect(editor.sellerText('found'), contains('Ø12 — 13 根'));
    editor.action('SetCost', {'priceKey': 'concrete', 'price': 99000});
    await t.pumpAndSettle();
    editor.openCostPage('change');
    await t.pumpAndSettle();
    await press(t, 'quote-revert');
    expect(editor.sellerText('found'), contains('Ø12 — 13 根'));
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('a price typed after the plan changed goes back with it',
      (t) async {
    await open(t, tab: 'plan');
    final was = editor.estimate.total;
    editor.action('SetFootprintSize', {'width': 12000, 'side': 'left'});
    await t.pumpAndSettle();
    editor.showTab('cost');
    await t.pumpAndSettle();
    editor.action('SetCost', {'priceKey': 'concrete', 'price': 99000});
    await t.pumpAndSettle();
    await press(t, 'quote-changed');
    await press(t, 'quote-revert');
    expect(editor.estimate.total, closeTo(was, 0.5));
    editor.undo();
    await t.pumpAndSettle();
    expect(editor.estimate.total, isNot(closeTo(was, 1000)));
    await end(t);
  });

  testWidgets('the change is told until it is seen', (t) async {
    await open(t, tab: 'plan');
    editor.action('SetFootprintSize', {'width': 12000, 'side': 'left'});
    await t.pumpAndSettle();
    final now = editor.estimate.total;
    editor.showTab('cost');
    await t.pumpAndSettle();
    await press(t, 'quote-changed');
    await press(t, 'quote-seen');
    expect(editor.costOpen, isNull);
    expect(at('quote-changed'), findsNothing);
    expect(editor.estimate.total, now);
    await end(t);
  });

  testWidgets('from the shopping and back is the shopping, not the price',
      (t) async {
    await open(t);
    await t.tap(at('cost-lens-list'));
    await t.pumpAndSettle();
    expect(editor.costOpen, 'list');
    await snap(t, '4-list');
    editor.openCostPage(editor.buyId(editor.estimate.purchases.first));
    await t.pumpAndSettle();
    await back(t);
    expect(editor.costOpen, 'list');
    await back(t);
    expect(editor.costOpen, isNull);
    await end(t);
  });

  testWidgets('what is not in the price is named, never shown as nought',
      (t) async {
    await open(t);
    editor.patchCost({'scope': 'shell'});
    await t.pumpAndSettle();
    expect(
        find.descendant(
            of: at('cost-stage-finish'), matching: find.text('不包含')),
        findsOneWidget);
    await press(t, 'cost-scope-open');
    expect(t.widget<Text>(at('cost-left-out')).data, contains('装修'));
    await end(t);
  }, skip: lang != AppLang.zh);

  testWidgets('a wall counts the same blocks on its card and on the list',
      (t) async {
    await open(t);
    var laid = 0;
    for (final wall in editor.derived.floors.first.base.wallSegments) {
      final c = editor.costFor(wall.ref);
      if (c.cost == null) continue;
      final n = editor.laidBlocks(wall.ref, editor.history.present);
      if (!c.cost!.wall.inner) laid += n;
      // ignore: unawaited_futures
      showDialog<void>(
          context: editor.context,
          builder: (context) => Dialog(
              child: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: editor.wallCostRows(
                          c.cost!, c.swaps, Tokens.of(context))))));
      await t.pumpAndSettle();
      expect(
          find.descendant(
              of: at('cost-main'), matching: find.textContaining('$n ')),
          findsOneWidget);
      await back(t);
    }
    final need = editor.estimate.purchases
        .where((c) =>
            c.line.key == 'blockAerated' && c.line.detail.endsWith('270'))
        .fold(0.0, (s, c) => s + c.line.quantity / (1 + c.line.waste / 100));
    // The parapet over them takes blocks of its own.
    final above = editor.estimate.purchases
        .where((c) => c.line.key == 'blockAerated')
        .fold(0.0, (s, c) => s + (c.line.elements['gable'] ?? 0));
    expect(above, greaterThan(0));
    expect(laid + above, closeTo(need, 1));
    await end(t);
  });

  testWidgets('the walls stage shows the walls inside the house too',
      (t) async {
    await open(t);
    editor.openCostPage('stage:walls');
    await t.pumpAndSettle();
    final view = t.widget<SceneView>(at('cost-model'));
    final doc = editor.history.present;
    final shown = costScene(
        buildScene(doc, editor.derived, const SceneOptions(), (r) => r.name),
        doc, editor.derived, view.cost!);
    final inside = {
      for (final w in editor.derived.floors.last.base.wallSegments)
        if (w.kind != 'exterior') WallSource(w.ref)
    };
    expect(inside, isNotEmpty);
    // Nothing of them is kept back as under a roof.
    for (final w in inside) {
      final faces = shown.faces.where((f) => f.source == w);
      expect(faces, isNotEmpty);
      expect(faces.every((f) => !f.interior && !f.enclosed), isTrue);
    }
    await end(t);
  });
}
