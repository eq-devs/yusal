import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// A phone's cost page: the house taken apart with its prices beside it, the
/// total, the stages under it, and the bar for the price and the shopping.
void main() {
  Future<void> mount(WidgetTester t, {Size size = const Size(390, 844)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc =
        createTemplate('three', '2026-11-15T00:00:00Z', () => 'id${n++}');
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                entry: ProjectEntry('project', doc),
                store: ProjectStore(fileSystem: MemoryFiles()),
                initialTab: 'cost'))));
    await t.pumpAndSettle();
  }

  /// Reads down the page open until [f] is there. The page is moved itself:
  /// a finger in the middle of it is on the house.
  Future<void> readTo(WidgetTester t, Finder f) async {
    final p = t
        .state<ScrollableState>(find
            .descendant(
                of: find.byWidgetPredicate(
                    (w) => w is ListView && w.key is PageStorageKey),
                matching: find.byType(Scrollable))
            .first)
        .position;
    for (var i = 0; i < 200 && f.evaluate().isEmpty; i++) {
      p.jumpTo((p.pixels + 60).clamp(0, p.maxScrollExtent));
      await t.pumpAndSettle();
    }
    await Scrollable.ensureVisible(f.evaluate().first, alignment: 0.5);
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    // The rows are built as they scroll in.
    if (f.evaluate().isEmpty) {
      final list = find
          .descendant(
              of: find.byWidgetPredicate(
                  (w) => w is ListView && w.key is PageStorageKey),
              matching: find.byType(Scrollable))
          .first;
      t.state<ScrollableState>(list).position.jumpTo(0);
      await t.pumpAndSettle();
      await readTo(t, f);
    }
    // Clear of the bar at the foot, which lies over the page.
    await Scrollable.ensureVisible(f.evaluate().first, alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> end(WidgetTester t) async {
    expect(t.takeException(), isNull);
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await t.pumpAndSettle();
  }

  // The works of a stage wait behind a row at its foot.
  Future<void> openWorks(WidgetTester t, String stage) async {
    await tap(t, find.byKey(ValueKey('cost-stage-$stage')));
    await tap(t, find.byKey(const Key('cost-stage-more')));
  }

  Finder key(String k) => find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey).value == k);

  testWidgets('the house is never out of sight, however far the page is '
      'pulled', (t) async {
    await mount(t);
    final screen = t.getRect(find.byType(HouseEditor));
    final house = t.getRect(find.byType(SceneView));
    final bar = t.getRect(key('cost-lens-parts'));
    // Half of the page, with the prices of its stages beside it and the
    // total under it.
    expect(house.height, greaterThan(screen.height / 2));
    expect(t.getRect(key('cost-total')).top, greaterThan(house.bottom - 1));
    expect(t.getRect(key('cost-total')).bottom, lessThan(bar.top));
    for (final s in ['found', 'walls', 'roof', 'finish']) {
      final price = t.getRect(key('house-label-$s'));
      expect(house.intersect(screen).contains(price.topLeft), isTrue,
          reason: s);
      expect(price.right, lessThanOrEqualTo(screen.right), reason: s);
    }
    // It gives way to the rows down to a part of its height, and stays there.
    await t.dragFrom(Offset(190, bar.top - 60), const Offset(0, -600));
    await t.pumpAndSettle();
    final small = t.getRect(find.byType(SceneView));
    expect(small.top, closeTo(house.top, 0.5));
    expect(small.height, inInclusiveRange(150, house.height / 2));
    expect(t.getRect(key('cost-lens-parts')), bar);
    await t.dragFrom(Offset(190, bar.top - 60), const Offset(0, 900));
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(SceneView)), house);
    // Pulling the house itself down turns it and moves nothing.
    await t.dragFrom(house.center, const Offset(0, 400));
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(SceneView)), house);
    // Turned, it can be put right with one tap.
    expect(t.getRect(key('quote-view-home')).height, greaterThanOrEqualTo(44));
    await t.tap(key('quote-view-home'));
    await t.pumpAndSettle();
    expect(key('quote-view-home'), findsNothing);
    await end(t);
  });

  testWidgets('the house stands taken apart, its prices those of the rows, '
      'and a price opens its stage', (t) async {
    await mount(t);
    SceneView scene() => t.widget<SceneView>(find.byType(SceneView));
    expect(scene().cost!.lift, 1);
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    for (final l in state.quoteLabels()) {
      final price = key('house-label-${l.id}');
      if (price.evaluate().isEmpty) continue;
      expect(find.descendant(of: price, matching: find.text(l.value)),
          findsOneWidget);
      expect(l.amount,
          closeTo(state.journeyFor(0).of(l.id)!.step.amount, 0.5));
      expect(t.getSize(price).shortestSide, greaterThanOrEqualTo(44));
    }
    await t.tap(key('house-label-roof'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(key('cost-inside-name')).data, '楼板与屋顶');
    // Built up to there, it is whole again.
    expect(scene().cost!.lift, 0);
    expect(scene().cost!.lit, contains('roof'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(scene().cost!.lift, 1);
    expect(key('cost-total'), findsOneWidget);
    await end(t);
  });

  testWidgets('the page opens on the house and its total; the road under it '
      'names every stage, and they add up to it', (t) async {
    await mount(t);
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    expect(key('cost-total'), findsOneWidget);
    final road = state.journeyFor(0);
    var sum = 0.0;
    for (final s in road.stops) {
      final row = key('cost-stage-${s.stage}');
      await readTo(t, row);
      expect(
          find.descendant(
              of: row,
              matching: find.textContaining(state.shortCash(s.step.amount))),
          findsOneWidget);
      sum += s.step.amount;
    }
    // Those that stand nowhere in the house too.
    expect(road.of('finish'), isNotNull);
    expect(sum, closeTo(state.estimate.total, 1));
    await end(t);
  });

  testWidgets('nobody is asked what money they have, and what the assistant '
      'is told is shown and let go of', (t) async {
    await mount(t);
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    SceneView scene() => t.widget<SceneView>(find.byType(SceneView));
    expect(find.byType(Slider), findsNothing);
    for (final k in ['cost-try', 'cost-funds', 'cost-funds-slider']) {
      expect(key(k), findsNothing);
    }
    final doc = state.history.present;
    expect(scene().cost!.built, isNull);
    expect(key('quote-reach'), findsNothing);
    // Asked how far a sum goes, the assistant shows it on the house.
    state.voiceFunds(state.estimate.total / 2);
    await t.pumpAndSettle();
    final road = state.journeyFor(state.costHeld.value!);
    expect(scene().cost!.built, road.standing);
    expect(scene().cost!.ghosts, isTrue);
    expect(
        find.descendant(
            of: key('quote-reach'),
            matching: find.textContaining(state.costVerdict(road))),
        findsOneWidget);
    await t.tap(key('quote-reach'));
    await t.pumpAndSettle();
    expect(scene().cost!.built, isNull);
    expect(state.history.present, same(doc));
    await end(t);
  });

  testWidgets('a tap on the lens already open closes what was opened in it',
      (t) async {
    await mount(t);
    t
        .widget<SceneView>(find.byType(SceneView))
        .onPick!(const PartSource('roof'));
    await t.pumpAndSettle();
    expect(key('cost-inside-name'), findsOneWidget);
    await t.tap(key('cost-lens-parts'));
    await t.pumpAndSettle();
    expect(key('cost-inside-name'), findsNothing);
    expect(key('cost-total'), findsOneWidget);
    await end(t);
  });

  testWidgets('a tap on the house opens the part under the finger', (t) async {
    await mount(t);
    final scene = t.widget<SceneView>(find.byType(SceneView));
    scene.onPick!(const PartSource('roof'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(key('cost-inside-name')).data, '楼板与屋顶');
    expect(t.widget<SceneView>(find.byType(SceneView)).cost!.lit,
        contains('roof'));
    // A tap beside the house is back at the whole of it.
    t.widget<SceneView>(find.byType(SceneView)).onPick!(null);
    await t.pumpAndSettle();
    expect(key('cost-inside-name'), findsNothing);
    expect(key('cost-total'), findsOneWidget);
    await end(t);
  });

  testWidgets(
      'the bar is two places to go, a thumb wide and clear of the edge',
      (t) async {
    await mount(t);
    final screen = t.getRect(find.byType(HouseEditor));
    for (final ask in ['cost-lens-parts', 'cost-lens-list']) {
      final r = t.getRect(key(ask));
      expect(r.height, greaterThanOrEqualTo(44));
      expect(r.left, greaterThanOrEqualTo(16));
      expect(screen.bottom - r.bottom, greaterThanOrEqualTo(12));
    }
    await end(t);
  });

  testWidgets('another way of building is tried, and only a choice changes '
      'the plan', (t) async {
    await mount(t);
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    await tap(t, key('cost-stage-walls'));
    final doc = state.history.present;
    await tap(t, key('try-outerUnit-brick'));
    // The house and the sums are those of the other way; the plan is not.
    expect(state.history.present, same(doc));
    expect(t.widget<SceneView>(find.byType(SceneView)).doc.extras.cost.outerUnit
        .name, 'brick');
    await tap(t, key('quote-before'));
    expect(t.widget<SceneView>(find.byType(SceneView)).doc, same(doc));
    await tap(t, key('cost-cancel-choice'));
    expect(state.history.present, same(doc));
    expect(state.costOpen, 'stage:walls');
    await tap(t, key('try-outerUnit-brick'));
    await tap(t, key('cost-apply-choice'));
    expect(state.history.present.extras.cost.outerUnit.name, 'brick');
    expect(state.costOpen, 'stage:walls');
    await end(t);
  });

  testWidgets('back is the page before, read to where it was left',
      (t) async {
    await mount(t);
    double read() => t
        .state<ScrollableState>(find
            .descendant(
                of: find.byKey(const PageStorageKey('quote-rows')),
                matching: find.byType(Scrollable))
            .first)
        .position
        .pixels;
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    await tap(t, key('cost-stage-finish'));
    // A page is read from its beginning.
    expect(read(), 0);
    await tap(t, key('quote-goods-rest'));
    final good = 'quote-good-${quoteGoods(state.estimate, 'finish')[6].id}';
    await tap(t, key(good));
    expect(state.quoteGood, isNotNull);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(state.costOpen, 'stage:finish');
    expect(read(), greaterThan(0));
    expect(key(good).hitTestable(), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(key('cost-inside-name'), findsNothing);
    expect(key('cost-stage-finish').hitTestable(), findsOneWidget);
    await end(t);
  });

  testWidgets('a stage lists its works, and a price is changed on its row',
      (t) async {
    await mount(t);
    await openWorks(t, 'found');
    String? inside() => t
        .state<HouseEditorState>(find.byType(HouseEditor))
        .journeyFor(0)
        .of('found')
        ?.step
        .amount
        .toStringAsFixed(0);
    final before = inside();
    await tap(t, key('cost-line-concrete'));
    await t.enterText(find.byType(TextField).last, '99000');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(inside(), isNot(before));
    // Done by the family itself, a stage costs its materials alone.
    await readTo(t, key('cost-work-concrete'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    // The house stands as far as that stage builds it.
    expect(t.widget<SceneView>(find.byType(SceneView)).cost!.built,
        isNot(contains('roof')));
    expect(key('cost-stage-labour'), findsOneWidget);
    await tap(t, key('cost-self'));
    expect(key('cost-stage-labour'), findsNothing);
    await tap(t, key('cost-stage-more'));
    expect(key('cost-work-concrete'), findsNothing);
    await end(t);
  });

  testWidgets(
      'a price is read as it is written: thousands marked, or not a number',
      (t) async {
    await mount(t);
    await openWorks(t, 'found');
    String? inside() => t
        .state<HouseEditorState>(find.byType(HouseEditor))
        .journeyFor(0)
        .of('found')
        ?.step
        .amount
        .toStringAsFixed(0);
    await tap(t, key('cost-line-concrete'));
    await t.enterText(find.byType(TextField).last, '99000');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    final plain = inside();
    // 99,000 used to be read as 99: the stage came to a fraction of it.
    for (final written in ['99,000', '99 000', '99 000 ₸']) {
      await tap(t, key('cost-line-concrete'));
      await t.enterText(find.byType(TextField).last, '1');
      await t.tap(find.text('确定'));
      await t.pumpAndSettle();
      expect(inside(), isNot(plain));
      await tap(t, key('cost-line-concrete'));
      await t.enterText(find.byType(TextField).last, written);
      await t.tap(find.text('确定'));
      await t.pumpAndSettle();
      expect(inside(), plain, reason: written);
    }
    // What is not a price stays in the field, and the price as it was.
    await tap(t, key('cost-line-concrete'));
    await t.enterText(find.byType(TextField).last, '99..5');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(find.text('请输入数字'), findsOneWidget);
    expect(inside(), plain);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    await end(t);
  });

  testWidgets('a price changed says what it came to, with the way back',
      (t) async {
    await mount(t);
    await openWorks(t, 'found');
    expect(key('change-note'), findsNothing);
    String? inside() => t
        .state<HouseEditorState>(find.byType(HouseEditor))
        .journeyFor(0)
        .of('found')
        ?.step
        .amount
        .toStringAsFixed(0);
    final before = inside();
    await tap(t, key('cost-line-concrete'));
    await t.enterText(find.byType(TextField).last, '99000');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    // Dearer concrete: the house costs that much more.
    expect(t.widget<Text>(key('change-note')).data, contains('+'));
    await t.tap(key('phone-undo'));
    await t.pumpAndSettle();
    expect(inside(), before);
    expect(key('change-note'), findsNothing);
    // Left alone, the note goes by itself.
    await tap(t, key('cost-line-concrete'));
    await t.enterText(find.byType(TextField).last, '1000');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(key('change-note')).data, contains('−'));
    // Long enough to read it and reach for the way back.
    await t.pump(const Duration(seconds: 5));
    expect(key('change-note'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect(key('change-note'), findsNothing);
    await end(t);
  });

  testWidgets('every amount says whose price it is', (t) async {
    await mount(t);
    Finder mark(String row, String source) =>
        find.descendant(of: key(row), matching: key('price-$source'));
    // No region is chosen: every price is the built-in example, which is
    // said once, behind the total; no amount carries a mark.
    await tap(t, key('cost-scope-open'));
    expect(key('sure-example'), findsOneWidget);
    expect(key('sure-own'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await openWorks(t, 'found');
    await tap(t, key('cost-line-concrete'));
    expect(key('cost-line-concrete'), findsOneWidget);
    expect(key('price-example'), findsNothing);
    await t.enterText(find.byType(TextField).last, '99000');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    // Now the prices are of two kinds, and every amount says which.
    expect(mark('cost-line-concrete', 'own'), findsOneWidget);
    expect(mark('cost-line-concrete', 'example'), findsNothing);
    expect(key('price-example'), findsWidgets);
    // The mark is said, not only drawn.
    expect(find.bySemanticsLabel(RegExp('你的报价')), findsWidgets);
    // What to buy carries the same marks.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(key('cost-lens-list'));
    await t.pumpAndSettle();
    expect(key('price-own'), findsWidgets);
    expect(key('price-example'), findsWidgets);
    // Where the prices are kept, the marks are named.
    await t.tap(key('cost-lens-parts'));
    await t.pumpAndSettle();
    // The price is where it was left; the whole house is one step back.
    expect(t.state<HouseEditorState>(find.byType(HouseEditor)).costOpen,
        'stage:found');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, key('cost-scope-open'));
    expect(key('sure-example'), findsOneWidget);
    expect(key('sure-own'), findsOneWidget);
    await tap(t, key('cost-basis'));
    await tap(t, key('price-legend'));
    expect(find.descendant(of: key('price-legend'), matching: find.text('地区价')),
        findsOneWidget);
    await end(t);
  });

  testWidgets('the shopping list is rows, narrowed by stage', (t) async {
    await mount(t);
    await t.tap(key('cost-lens-list'));
    await t.pumpAndSettle();
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(Table), findsNothing);
    expect(key('editor-send'), findsOneWidget);
    String sum() => t.widget<Text>(key('cost-sum')).data!;
    await tap(t, key('shopping-all'));
    final all = sum();
    await tap(t, key('shopping-roof'));
    expect(sum(), isNot(all));
    final rows = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('buy-'));
    expect(rows, findsWidgets);
    for (final e in rows.evaluate()) {
      expect(
          (e.widget.key! as ValueKey<String>).value, startsWith('buy-roof-'));
    }
    await t.tap(key('cost-lens-parts'));
    await t.pumpAndSettle();
    expect(key('cost-total'), findsOneWidget);
    await end(t);
  });

  testWidgets('my price stands beside the reference price', (t) async {
    await mount(t);
    await tap(t, key('cost-scope-open'));
    await tap(t, key('cost-basis'));
    final row = find.byKey(const ValueKey('price-concrete'));
    await t.scrollUntilVisible(row, 200,
        scrollable: find
            .descendant(
                of: find.byKey(const PageStorageKey('cost-basis')),
                matching: find.byType(Scrollable))
            .first);
    final mine = find.byKey(const ValueKey('price-mine-concrete'));
    final reference = find.byKey(const ValueKey('price-ref-concrete'));
    // Nothing of mine yet: the reference alone.
    expect(t.widget<Text>(mine).data, '');
    final before = t.widget<Text>(reference).data!;
    expect(before, matches(r'\d'));
    await tap(t, row);
    await t.enterText(find.byType(TextField).last, '12345');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(mine).data, '12 345');
    // The reference stays what it was.
    expect(t.widget<Text>(reference).data, before);
    await end(t);
  });

  testWidgets('every page of it fits a 320-wide phone in Kazakh, text large',
      (t) async {
    appLang = AppLang.kk;
    addTearDown(() => appLang = AppLang.zh);
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(t, size: const Size(320, 640));
    expect(key('cost-total'), findsOneWidget);
    Future<void> back() async {
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
    }

    await tap(t, key('cost-stage-walls'));
    await tap(t, key('quote-part-outerWalls'));
    await tap(t, key('cost-wall-0'));
    await tap(t, key('quote-wall-insulation'));
    await back();
    await back();
    await tap(t, key('try-outerUnit-brick'));
    await back();
    await tap(t, key('cost-stage-more'));
    await back();
    await back();
    await tap(t, key('quote-by-goods'));
    await tap(t, key('quote-goods-rest'));
    await tap(
        t,
        key('quote-good-'
            '${quoteGoods(t.state<HouseEditorState>(find.byType(HouseEditor)).estimate).last.id}'));
    await back();
    await tap(t, key('cost-lens-list'));
    await tap(t, key('editor-send'));
    await back();
    await tap(t, key('cost-lens-parts'));
    await tap(t, key('cost-scope-open'));
    await tap(t, key('cost-basis'));
    await end(t);
  });
}
