import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// A phone's cost page: the house as far as the money in hand builds it,
/// the total, the road of stages under it, and the bar for the road, the
/// shopping list and sending.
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

  Future<void> tap(WidgetTester t, Finder f) async {
    // The rows are built as they scroll in.
    if (f.evaluate().isEmpty) {
      await t.drag(find.byType(ListView).last, const Offset(0, 3000));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(f, 60,
          scrollable: find
              .descendant(
                  of: find.byWidgetPredicate(
                      (w) => w is ListView && w.key is PageStorageKey),
                  matching: find.byType(Scrollable))
              .first);
    }
    // Clear of the bar at the foot, which lies over the page.
    await Scrollable.ensureVisible(f.evaluate().first, alignment: 0.3);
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

  testWidgets('the house stays however far the page is pulled, and the total '
      'is never out of sight', (t) async {
    await mount(t);
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    final screen = t.getRect(find.byType(HouseEditor));
    final house = t.getRect(find.byType(SceneView));
    final bar = t.getRect(key('cost-lens-parts'));
    // A quarter of the page under the bar, so the road shows under it too.
    expect(house.height, greaterThan(screen.height / 5));
    for (final s in state.journeyFor(0).stops.take(2)) {
      expect(t.getRect(key('cost-stage-${s.stage}')).bottom,
          lessThan(bar.top + 4),
          reason: s.stage);
    }
    expect(t.getRect(key('cost-total')).top, greaterThan(house.bottom - 1));
    expect(t.getRect(key('cost-total')).bottom, lessThan(bar.top));
    for (final by in [-600.0, 900.0, 300.0, -300.0]) {
      await t.dragFrom(Offset(190, bar.top - 60), Offset(0, by));
      await t.pumpAndSettle();
      expect(t.getRect(find.byType(SceneView)), house);
      expect(t.getRect(key('cost-lens-parts')), bar);
      // The tab over the house says the same sum all the while.
      final tab = find.descendant(
          of: key('quick-cost'),
          matching: find.textContaining(state.shortCash(state.estimate.total)));
      expect(tab.hitTestable(), findsOneWidget);
    }
    // Pulling the house itself down turns it and moves nothing.
    await t.dragFrom(house.center, const Offset(0, 400));
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(SceneView)), house);
    await end(t);
  });

  testWidgets('the house comes apart, a label by each part, and goes back',
      (t) async {
    await mount(t);
    SceneView scene() => t.widget<SceneView>(find.byType(SceneView));
    expect(scene().cost!.lift, 0);
    expect(scene().tags, isEmpty);
    // The button is on the house and wide enough for a thumb.
    final button = t.getRect(key('cost-apart'));
    expect(button.height, greaterThanOrEqualTo(44));
    expect(button.width, greaterThanOrEqualTo(44));
    await t.tap(key('cost-apart'));
    await t.pumpAndSettle();
    expect(scene().cost!.lift, 1);
    expect(
        scene().tags.map((x) => x.part), containsAll(['roof', 'foundation']));
    // The phone's own back puts it together too.
    await t.tap(key('cost-apart'));
    await t.pumpAndSettle();
    expect(scene().cost!.lift, 0);
    expect(scene().tags, isEmpty);
    await t.tap(key('cost-apart'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(scene().cost!.lift, 0);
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
      await t.scrollUntilVisible(row, 60,
          scrollable: find
              .descendant(
                  of: find.byKey(const PageStorageKey('cost-road')),
                  matching: find.byType(Scrollable))
              .first);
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

  testWidgets('the money in hand is a slider: the house stands as far as it '
      'goes, and the rest is a hologram', (t) async {
    await mount(t);
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    SceneView scene() => t.widget<SceneView>(find.byType(SceneView));
    String verdict() => t.widget<Text>(key('cost-verdict')).data!;
    // Nobody said what money there is: the house stands whole, and no sum
    // is put in their mouth.
    expect(scene().cost!.built, isNull);
    expect(key('cost-funds-value'), findsNothing);
    expect(key('cost-reach'), findsNothing);
    await t.tap(key('cost-try'));
    await t.pumpAndSettle();
    // The trial starts where the first thing stands; it is not kept.
    expect(scene().cost!.ghosts, isTrue);
    expect(scene().cost!.built, contains('foundation'));
    expect(scene().cost!.built, isNot(contains('roof')));
    expect(state.history.present.extras.cost.funds, isNull);
    final track = t.getRect(key('cost-funds-slider'));
    final press =
        await t.startGesture(track.centerLeft + const Offset(15, 0));
    await press.moveBy(const Offset(40, 0));
    await press.moveTo(track.centerLeft + Offset(15 + track.width * 0.5, 0));
    await t.pump();
    // Followed while the finger is down; nothing is kept yet.
    expect(scene().cost!.built, contains('foundation'));
    expect(scene().cost!.built, isNot(contains('finish')));
    expect(state.history.present.extras.cost.funds, isNull);
    expect(verdict(), contains('能盖完'));
    await press.up();
    await t.pumpAndSettle();
    final funds = state.history.present.extras.cost.funds!;
    expect(funds, closeTo(state.estimate.total / 2, state.estimate.total / 20));
    // What the sentence, the road and the house say is one thing.
    final road = state.journeyFor(funds);
    expect(verdict(), contains(state.costStageName(road.stops[road.last].stage)));
    final more = t.widget<Text>(key('cost-verdict-next')).data!;
    expect(more, contains(state.costStageName(road.next!.stage)));
    // What is left and what is wanted are the price of the next stage.
    final left =
        funds - road.stops.take(road.last + 1).fold(0.0, (s, x) => s + x.left);
    expect(left + road.short, closeTo(road.next!.left, 1));
    expect(scene().cost!.built, road.standing);
    // To the end, the house is finished and nothing glows.
    await t.dragFrom(track.center, Offset(track.width, 0));
    await t.pumpAndSettle();
    expect(state.journeyFor(state.costFunds).done, isTrue);
    expect(verdict(), contains('够把整栋房子盖完'));
    // Each letting go is one step back.
    state.undo();
    await t.pumpAndSettle();
    expect(state.history.present.extras.cost.funds, funds);
    state.undo();
    await t.pumpAndSettle();
    expect(state.history.present.extras.cost.funds, isNull);
    expect(key('cost-try'), findsOneWidget);
    await end(t);
  });

  testWidgets('a trial of the money left alone is not kept, and one kept is '
      'cleared', (t) async {
    await mount(t);
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    await t.tap(key('cost-try'));
    await t.pumpAndSettle();
    await t.tap(key('cost-lens-list'));
    await t.pumpAndSettle();
    expect(state.history.present.extras.cost.funds, isNull);
    await t.tap(key('cost-lens-parts'));
    await t.pumpAndSettle();
    state.action('SetCost', {'funds': 9000000});
    await t.pumpAndSettle();
    expect(key('cost-funds-value'), findsOneWidget);
    await tap(t, key('cost-funds-clear'));
    expect(state.history.present.extras.cost.funds, isNull);
    expect(key('cost-funds-value'), findsNothing);
    await end(t);
  });

  testWidgets('the money can be typed exactly', (t) async {
    await mount(t);
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    await t.tap(key('cost-try'));
    await t.pumpAndSettle();
    await t.tap(key('cost-funds'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, '7 345 678');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(state.history.present.extras.cost.funds, 7345678);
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
    expect(t.widget<Text>(key('cost-inside-name')).data, '屋顶');
    expect(key('cost-part-materials'), findsOneWidget);
    expect(t.widget<SceneView>(find.byType(SceneView)).cost!.focus, 'roof');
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

  testWidgets('holding previews and only confirmation changes the plan',
      (t) async {
    await mount(t);
    await tap(t, key('cost-stage-walls'));
    await tap(t, key('cost-way-outerWalls'));
    final state = t.state<HouseEditorState>(find.byType(HouseEditor));
    final doc = state.history.present;
    final choice = key('cost-choice-outerUnit-brick');
    await t.ensureVisible(choice);
    await t.pumpAndSettle();
    final press = await t.startGesture(t.getCenter(choice));
    await t.pump(const Duration(milliseconds: 650));
    await t.pump();
    expect(key('cost-preview-house'), findsOneWidget);
    expect(state.history.present, same(doc));
    await press.up();
    await t.pumpAndSettle();
    expect(key('cost-preview-house'), findsNothing);
    await tap(t, choice);
    expect(state.history.present, same(doc));
    await tap(t, key('cost-confirm-outerUnit'));
    expect(state.history.present.extras.cost.outerUnit.name, 'brick');
    await end(t);
  });

  testWidgets('a part opens in its place and back shows the whole house',
      (t) async {
    await mount(t);
    await tap(t, key('cost-stage-roof'));
    await tap(t, key('cost-way-roof'));
    expect(key('cost-part-materials'), findsOneWidget);
    // What it is made of follows how it is worked out.
    await t.scrollUntilVisible(key('cost-main'), 100,
        scrollable: find
            .descendant(
                of: find.byKey(const PageStorageKey('cost-part:roof')),
                matching: find.byType(Scrollable))
            .first);
    expect(key('cost-main'), findsOneWidget);
    expect(t.widget<SceneView>(find.byType(SceneView)).cost!.focus, 'roof');
    // Back is the stage it was opened from, then the whole house.
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byKey(const PageStorageKey('cost-stage-rows-roof')),
        findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(key('cost-inside-name'), findsNothing);
    expect(find.byKey(const PageStorageKey('cost-road')), findsOneWidget);
    expect(t.widget<SceneView>(find.byType(SceneView)).cost!.focus, isNull);
    await end(t);
  });

  testWidgets('a stage lists its works, and a price is changed on its row',
      (t) async {
    await mount(t);
    await openWorks(t, 'found');
    // The house stands as far as that stage builds it.
    expect(t.widget<SceneView>(find.byType(SceneView)).cost!.built,
        isNot(contains('roof')));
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
    await tap(t, key('cost-self'));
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
    // No region is chosen: every price is the built-in example, which the
    // house's head says once; no amount carries a mark.
    expect(t.widget<Text>(key('cost-total-is')).data, '按示例价算的');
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
    await t.tap(key('cost-lens-list'));
    await t.pumpAndSettle();
    expect(key('price-own'), findsWidgets);
    expect(key('price-example'), findsWidgets);
    // Where the prices are kept, the marks are named.
    await t.tap(key('cost-lens-parts'));
    await t.pumpAndSettle();
    // The road is where it was left; its head is a pull away.
    await t.drag(find.byKey(const PageStorageKey('cost-road')),
        const Offset(0, 3000));
    await t.pumpAndSettle();
    expect(t.widget<Text>(key('cost-total-is')).data, '一部分是示例价');
    await tap(t, key('cost-makeup'));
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
    await tap(t, key('cost-makeup'));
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
    await tap(t, key('cost-stage-roof'));
    await tap(t, key('cost-way-roof'));
    await tap(t, key('cost-inside-back'));
    await tap(t, key('cost-stage-more'));
    await tap(t, key('cost-inside-back'));
    await tap(t, key('cost-lens-list'));
    await tap(t, key('editor-send'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, key('cost-lens-parts'));
    await tap(t, key('cost-for'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await tap(t, key('cost-apart'));
    await tap(t, key('cost-apart'));
    await tap(t, key('cost-makeup'));
    await tap(t, key('cost-basis'));
    await end(t);
  });
}
