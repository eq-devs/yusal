import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../ui_shots/editor_shots_test.dart' show loadFont, shotKey;

/// The house as its own quotation: the house and its rows look at one thing
/// together, every sum adds up to the same total, and the way back leads to
/// where one was. With SHOTS_OUT set each page is also drawn to a file.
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
  Future<void> open(WidgetTester t, {String tab = 'cost'}) async {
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
                    initialTab: tab)))));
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

  Finder at(String k) => find.byKey(Key(k));
  ScrollPosition page(WidgetTester t) => t
      .state<ScrollableState>(find
          .descendant(
              of: find.byKey(const PageStorageKey('quote-rows')),
              matching: find.byType(Scrollable))
          .first)
      .position;
  Future<void> to(WidgetTester t, Finder f) async {
    final p = page(t)..jumpTo(0);
    await t.pumpAndSettle();
    for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
      p.jumpTo(math.min(p.pixels + 150, p.maxScrollExtent));
      await t.pumpAndSettle();
    }
    // Clear of the house over the page and of the bar under it.
    await Scrollable.ensureVisible(t.element(f.first), alignment: 0.5);
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String k) async {
    await to(t, at(k));
    await t.tap(at(k));
    await t.pumpAndSettle();
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  }

  SceneView house(WidgetTester t) =>
      t.widget<SceneView>(find.byKey(const Key('cost-model')));

  testWidgets('the home reads the same total by stage and by material',
      (t) async {
    await open(t);
    await snap(t, '01-home');
    expect(at('cost-total'), findsOneWidget);
    // Nobody is asked what money they have.
    expect(at('cost-funds'), findsNothing);
    expect(find.byType(Slider), findsNothing);
    final e = editor.estimate;
    final stages = stageBudgets(e).values.fold(0.0, (a, b) => a + b);
    final made = costMakeup(e);
    final goods = quoteGoods(e).fold(0.0, (a, g) => a + g.total);
    expect(stages, closeTo(e.total, 1));
    expect(goods + made.labour + made.services + made.reserve,
        closeTo(e.total, 1));
    // What stands beside the house is the whole price: the stages it
    // names and the rest add up to it.
    final labels = editor.quoteLabels();
    expect(labels.fold(0.0, (s, l) => s + l.amount), closeTo(e.total, 1));
    for (final l in labels.where((l) => l.place != null)) {
      expect(l.amount, closeTo(stageBudgets(e)[l.id]!, 0.5));
    }
    expect(at('house-label-roof'), findsOneWidget);
    expect(at('house-label-rest'), findsOneWidget);
    page(t).jumpTo(page(t).maxScrollExtent);
    await snap(t, '02-home-end');
    await tap(t, 'quote-by-goods');
    await snap(t, '03-goods');
    page(t).jumpTo(page(t).maxScrollExtent);
    await snap(t, '04-goods-end');
    await end(t);
  });

  testWidgets('turned by hand whole, the house opens in full view',
      (t) async {
    await open(t);
    await tap(t, 'quote-by-goods');
    page(t).jumpTo(0);
    await t.pumpAndSettle();
    await t.dragFrom(
        t.getCenter(find.byKey(const Key('cost-model'))), const Offset(60, 10));
    await t.pumpAndSettle();
    final s = t.state<SceneViewState>(find.byKey(const Key('cost-model')));
    final side = s.yaw;
    expect(s.turned, isTrue);
    await tap(t, 'quote-by-stage');
    page(t).jumpTo(0);
    await t.pumpAndSettle();
    expect(s.shownLift, greaterThan(0));
    // From the side it was turned to, with nothing cut off.
    expect(s.yaw, closeTo(side, 1e-6));
    final cam = orbitCamera(s.target, s.yaw, s.pitch, s.distance);
    final f = s.viewSize.height / 2 / math.tan(cam.fov / 2);
    for (final p in s.model.faces.expand((f) => f.points)) {
      final c = cam.toCamera(p);
      expect((c.x / c.z * f).abs(), lessThanOrEqualTo(s.viewSize.width / 2));
      expect((c.y / c.z * f).abs(), lessThanOrEqualTo(s.viewSize.height / 2));
    }
    await end(t);
  });

  testWidgets('a stage: the house built so far, the rail, the way back',
      (t) async {
    await open(t);
    await tap(t, 'cost-stage-roof');
    expect(editor.costOpen, 'stage:roof');
    expect(house(t).cost!.built, contains('outerWalls'));
    expect(house(t).cost!.lit, contains('roof'));
    await snap(t, '05-roof');
    page(t).jumpTo(page(t).maxScrollExtent);
    await snap(t, '06-roof-end');
    page(t).jumpTo(0);
    await t.pumpAndSettle();
    // Along the rail the way back stays one step.
    await t.tap(at('rail-found'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(editor.costOpen, 'stage:found');
    await snap(t, '07-found');
    await back(t);
    expect(editor.costOpen, isNull);
    for (final s in ['walls', 'openings', 'finish', 'prep']) {
      await tap(t, 'cost-stage-$s');
      await snap(t, '08-$s');
      await back(t);
    }
    await end(t);
  });

  testWidgets('pulled, the house closes under the finger and opens again',
      (t) async {
    await open(t);
    final s = t.state<SceneViewState>(find.byKey(const Key('cost-model')));
    expect(s.shownLift, 1);
    final g = await t.startGesture(t.getCenter(at('quote-pull')));
    await g.moveBy(const Offset(0, 30));
    await g.moveBy(const Offset(0, 40));
    await t.pump();
    // At once, not after a moment.
    expect(s.shownLift, editor.quoteOpen.value);
    expect(s.shownLift, inExclusiveRange(0, 1));
    await g.moveBy(const Offset(0, 200));
    await g.up();
    await t.pumpAndSettle();
    expect(s.shownLift, 0);
    await snap(t, '02-closed');
    await t.tap(at('quote-pull'));
    await t.pumpAndSettle();
    expect(s.shownLift, 1);
    await end(t);
  });

  testWidgets('a price beside the house opens what it is of', (t) async {
    await open(t);
    await t.tap(at('house-label-roof'));
    await t.pumpAndSettle();
    expect(editor.costOpen, 'stage:roof');
    final amount = editor.journeyFor(0).of('roof')!.step.amount;
    expect(editor.quoteLabels().fold(0.0, (s, l) => s + l.amount),
        closeTo(amount, 1));
    await t.tap(find
        .byWidgetPredicate((w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('house-label-roof'))
        .first);
    await t.pumpAndSettle();
    final (:stage, :line) = editor.quoteLine!;
    expect(stage, 'roof');
    expect(editor.linesOf('roof'), contains(line));
    await snap(t, '06-roof-line');
    await back(t);
    expect(editor.costOpen, 'stage:roof');
    await back(t);
    expect(editor.costOpen, isNull);
    await end(t);
  });

  testWidgets('a finger along the price builds the house', (t) async {
    await open(t);
    final g = await t.startGesture(t.getCenter(at('rail-found')));
    await g.moveBy(const Offset(12, 0));
    await g.moveBy(const Offset(12, 0));
    await t.pumpAndSettle();
    expect(editor.quoteStage, isNotNull);
    await g.moveTo(t.getCenter(at('rail-roof')));
    await t.pumpAndSettle();
    expect(editor.costOpen, 'stage:roof');
    await g.up();
    await t.pumpAndSettle();
    await back(t);
    expect(editor.costOpen, isNull);
    await end(t);
  });

  testWidgets('one wall close, its area and its layers', (t) async {
    await open(t);
    await tap(t, 'cost-stage-walls');
    await tap(t, 'quote-part-outerWalls');
    await snap(t, '10-walls');
    await tap(t, 'cost-wall-0');
    expect(editor.costOpen, startsWith('wall:'));
    expect(house(t).study, isNotNull);
    await snap(t, '11-wall');
    page(t).jumpTo(page(t).maxScrollExtent);
    await snap(t, '12-wall-end');
    await tap(t, 'quote-wall-insulation');
    page(t).jumpTo(0);
    await snap(t, '13-layers');
    await back(t);
    expect(editor.costOpen, 'part:outerWalls');
    await back(t);
    expect(editor.costOpen, 'stage:walls');
    await end(t);
  });

  testWidgets('a product over the house and in one stage', (t) async {
    await open(t);
    await tap(t, 'cost-stage-found');
    await tap(t, 'quote-goods-rest');
    await tap(t, 'quote-good-rebar/Ø12');
    expect(editor.quoteGood!.stage, 'found');
    expect(editor.quoteGood!.good.at('found')!.count, 33);
    await snap(t, '14-rebar-found');
    await tap(t, 'quote-goes-all');
    expect(editor.quoteGood!.stage, isNull);
    await snap(t, '15-rebar');
    page(t).jumpTo(page(t).maxScrollExtent);
    await snap(t, '16-rebar-end');
    await back(t);
    expect(editor.costOpen, 'stage:found');
    await end(t);
  });

  testWidgets('another way of building is looked at before it is chosen',
      (t) async {
    await open(t);
    final total = editor.estimate.total;
    await tap(t, 'cost-stage-walls');
    final way = find
        .byWidgetPredicate((w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('try-'));
    await to(t, way);
    await t.tap(way.first);
    await t.pumpAndSettle();
    expect(editor.quoteTrial, isNotNull);
    expect(editor.estimate.total, total);
    await snap(t, '17-try');
    await tap(t, 'cost-cancel-choice');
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
    await snap(t, '18-changed');
    await tap(t, 'quote-changed');
    await snap(t, '19-change');
    await tap(t, 'quote-before');
    await snap(t, '20-before');
    await tap(t, 'quote-revert');
    expect(editor.costOpen, isNull);
    expect(editor.estimate.total, closeTo(was, 0.5));
    await end(t);
  });

  testWidgets('what the price includes', (t) async {
    await open(t);
    await tap(t, 'cost-scope-open');
    await snap(t, '21-scope');
    await end(t);
  });

  testWidgets('a tap on the house opens it, a tap beside it goes back',
      (t) async {
    await open(t);
    final wall = editor.derived.floors.first.base.wallSegments.first.ref;
    house(t).onPick!(const PartSource('roof'));
    await t.pumpAndSettle();
    expect(editor.costOpen, 'stage:roof');
    house(t).onPick!(null);
    await t.pumpAndSettle();
    expect(editor.costOpen, isNull);
    house(t).onPick!(WallSource(wall));
    await t.pumpAndSettle();
    expect(editor.costOpen, 'stage:walls');
    house(t).onPick!(WallSource(wall));
    await t.pumpAndSettle();
    expect(editor.quoteWall, isNotNull);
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
    editor.openCost('mat:/rebar/Ø12');
    await t.pumpAndSettle();
    await to(t, at('quote-to-buy'));
    expect(t.widget<QuoteNotice>(at('quote-to-buy')).text,
        allOf(contains('20'), contains('335')));
    expect(editor.sellerText('found'), contains('Ø12 — 13 根'));
    editor.action('SetCost', {'priceKey': 'concrete', 'price': 99000});
    await t.pumpAndSettle();
    editor.openCostPage('change');
    await t.pumpAndSettle();
    await tap(t, 'quote-revert');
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
    await tap(t, 'quote-changed');
    await tap(t, 'quote-revert');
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
    await tap(t, 'quote-changed');
    await tap(t, 'quote-seen');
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
    editor.openCostPage(editor.buyId(editor.estimate.purchases.first));
    await t.pumpAndSettle();
    await back(t);
    expect(editor.costOpen, isNull);
    expect(editor.costLens, 'list');
    expect(at('cost-sum'), findsOneWidget);
    await end(t);
  });

  testWidgets('what is not in the price is named, never shown as nought',
      (t) async {
    await open(t);
    editor.patchCost({'scope': 'shell'});
    await t.pumpAndSettle();
    await to(t, at('cost-stage-finish'));
    expect(t.widget<QuoteRow>(at('cost-stage-finish')).value, '不包含');
    await tap(t, 'cost-scope-open');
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
    expect(laid, closeTo(need, 1));
    await end(t);
  });
}
