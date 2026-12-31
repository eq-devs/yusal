import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// A phone's cost page: the house taken apart with its prices beside it, the
/// total, the stages under it, and the bar for the price and the shopping.
void main() {
  // These are the pages before the price became one page: kept whole to
  // go back to, and tested as they were.
  setUp(() => priceWorkFirst = false);
  tearDown(() => priceWorkFirst = true);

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
                    (w) => w is ScrollView && w.key is PageStorageKey ||
                    w is SingleChildScrollView && w.key is PageStorageKey),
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
                  (w) => w is ScrollView && w.key is PageStorageKey ||
                    w is SingleChildScrollView && w.key is PageStorageKey),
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

  testWidgets('the total, the house and all seven stages are on one '
      'screen', (t) async {
    await mount(t);
    final screen = t.getRect(find.byType(HouseEditor));
    final house = t.getRect(find.byType(SceneView));
    // The total, the house with its numbers and all seven stages are on one
    // screen, one under the other.
    expect(t.getRect(key('cost-total')).bottom, lessThanOrEqualTo(house.top));
    expect(house.height, greaterThanOrEqualTo(250));
    expect(house.bottom, lessThan(t.getRect(key('cost-stage-prep')).top + 1));
    expect(t.getRect(key('cost-stage-finish')).bottom,
        lessThanOrEqualTo(screen.bottom + 1));
    for (final s in ['found', 'walls', 'roof', 'finish']) {
      final number = t.getRect(key('house-stage-$s'));
      expect(house.contains(number.center), isTrue, reason: s);
    }
    // Moved sideways the house turns and stays where it is.
    await t.dragFrom(house.center, const Offset(120, 0));
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(SceneView)), house);
    // Turned, it can be put right with one tap.
    expect(t.getRect(key('quote-view-home')).height, greaterThanOrEqualTo(44));
    await t.tap(key('quote-view-home'));
    await t.pumpAndSettle();
    expect(key('quote-view-home'), findsNothing);
    await end(t);
  });

  testWidgets('the house stands taken apart, and its numbers open the stages',
      (t) async {
    await mount(t);
    SceneView scene() => t.widget<SceneView>(find.byType(SceneView));
    expect(scene().cost!.lift, 1);
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    for (final s in state.journeyFor(0).stops) {
      final number = key('house-stage-${s.stage}');
      if (number.evaluate().isEmpty) continue;
      expect(
          find.descendant(
              of: number, matching: find.text('${stageNumber(s.stage)}')),
          findsOneWidget);
      expect(t.getSize(number).shortestSide, greaterThanOrEqualTo(44));
    }
    await t.tap(key('house-stage-roof'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(key('cost-inside-name')).data, '楼板与屋顶');
    // Built up to there, it is whole again, its roof in layers.
    expect(scene().cost!.lift, 0);
    expect(scene().study!.id, contains('roof'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(scene().cost!.lift, 1);
    await end(t);
  });

  testWidgets('another way of building is tried, and only a choice changes '
      'the plan', (t) async {
    await mount(t);
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    await tap(t, key('cost-stage-walls'));
    final doc = state.history.present;
    await tap(t, key('cost-stage-ways'));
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
    await tap(t, key('cost-stage-ways'));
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
    await tap(t, key('cost-stage-more'));
    expect(state.costOpen, 'works:finish');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(state.costOpen, 'stage:finish');
    expect(read(), greaterThan(0));
    expect(key('cost-stage-more').hitTestable(), findsOneWidget);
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
    expect(t.widget<StageFact>(key('cost-stage-labour')).value, endsWith('\u00a00'));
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
    await tap(t, key('cost-stage-materials'));
    expect(key('price-own'), findsWidgets);
    expect(key('price-example'), findsWidgets);
    // Where the prices are kept, the marks are named.
    await t.binding.handlePopRoute();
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
    await t.binding.handlePopRoute();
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
    expect(t.widget<Text>(mine).data, '12\u00a0345');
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
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    final good = state.stageItems('walls').first.id;
    await tap(t, key('stage-item-$good'));
    await back();
    t.widget<SceneView>(find.byType(SceneView)).onPick!(
        WallSource(state.derived.floors.first.base.wallSegments.first.ref));
    await t.pumpAndSettle();
    expect(key('wall-sheet'), findsOneWidget);
    await back();
    await tap(t, key('cost-stage-ways'));
    await tap(t, key('try-outerUnit-brick'));
    await back();
    await tap(t, key('cost-stage-more'));
    await back();
    await back();
    for (final s in ['prep', 'found', 'roof', 'openings', 'mep', 'finish']) {
      await tap(t, key('cost-stage-$s'));
      await tap(t, key('stage-next'));
      if (state.costOpen != null) await back();
    }
    await tap(t, key('cost-lens-list'));
    await tap(t, key('editor-send'));
    await back();
    await back();
    await tap(t, key('cost-scope-open'));
    await tap(t, key('cost-basis'));
    await end(t);
  });
}
