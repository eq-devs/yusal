import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// A phone's cost page: the house taken apart with what each part comes
/// to, a part opened by a tap, and the bar under it asking where the money
/// goes, when it is paid and what to buy.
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
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> end(WidgetTester t) async {
    expect(t.takeException(), isNull);
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await t.pumpAndSettle();
  }

  Finder key(String k) => find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey).value == k);

  testWidgets('the house and its total stay however far the page is pulled',
      (t) async {
    await mount(t);
    final total = key('cost-total');
    final screen = t.getRect(find.byType(HouseEditor));
    final bar = t.getRect(key('cost-lens-parts'));
    for (final by in [-600.0, 900.0, 300.0, -300.0]) {
      await t.dragFrom(t.getCenter(total), Offset(0, by));
      await t.pumpAndSettle();
      // The sheet stops at one of its two heights: the total is never
      // under the bar, and the house keeps a third of the screen.
      expect(t.getRect(total).bottom, lessThan(bar.top));
      expect(t.getRect(find.byType(SceneView)).height,
          greaterThan(screen.height / 3 - 60));
    }
    // Pulling the house itself down does nothing.
    final at = t.getRect(total);
    await t.dragFrom(const Offset(190, 200), const Offset(0, 400));
    await t.pumpAndSettle();
    expect(t.getRect(total), at);
    await end(t);
  });

  testWidgets('the house comes apart, a label by each part, and goes back',
      (t) async {
    await mount(t);
    SceneView scene() => t.widget<SceneView>(find.byType(SceneView));
    expect(scene().cost!.lift, 1);
    expect(
        scene().tags.map((x) => x.part), containsAll(['roof', 'foundation']));
    // The button is where a thumb is, by the sheet.
    final screen = t.getRect(find.byType(HouseEditor));
    expect(
        t.getRect(key('cost-apart')).center.dy, greaterThan(screen.center.dy));
    await t.tap(key('cost-apart'));
    await t.pumpAndSettle();
    expect(scene().cost!.lift, 0);
    expect(scene().tags, isEmpty);
    await end(t);
  });

  testWidgets(
      'the page opens on the house and its total; the parts are a pull away',
      (t) async {
    await mount(t);
    SceneView scene() => t.widget<SceneView>(find.byType(SceneView));
    expect(key('cost-total'), findsOneWidget);
    expect(key('cost-part-finish'), findsNothing);
    await t.tap(key('cost-grab'));
    await t.pumpAndSettle();
    // Every part, those that stand nowhere in the house too; the house
    // goes together to make room.
    expect(key('cost-part-roof'), findsOneWidget);
    expect(key('cost-part-finish'), findsOneWidget);
    expect(scene().cost!.lift, 0);
    // Taking it apart again lets the sheet down.
    await t.tap(key('cost-apart'));
    await t.pumpAndSettle();
    expect(scene().cost!.lift, 1);
    expect(key('cost-part-roof'), findsNothing);
    // A drag does what the tap does.
    await t.drag(key('cost-grab'), const Offset(0, -80));
    await t.pumpAndSettle();
    expect(key('cost-part-roof'), findsOneWidget);
    await end(t);
  });

  testWidgets('the steps are a slider: named, dragged, or a step at a time',
      (t) async {
    await mount(t);
    SceneView scene() => t.widget<SceneView>(find.byType(SceneView));
    String name() => t.widget<Text>(key('cost-inside-name')).data!;
    await t.tap(key('cost-lens-stage'));
    await t.pump();
    // The first time, the house is built once before the eyes.
    expect(name(), '准备与手续');
    await t.pump(const Duration(milliseconds: 450));
    expect(name(), '地基');
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    // It comes to rest where something already stands.
    expect(name(), '地基');
    expect(scene().cost!.built, contains('foundation'));
    // Each step has its name under it.
    expect(
        find.descendant(of: key('cost-stage-roof'), matching: find.text('屋顶')),
        findsOneWidget);
    expect(key('cost-stage-knob'), findsOneWidget);
    await t.tap(key('cost-stage-next'));
    await t.pumpAndSettle();
    expect(name(), '墙体与楼板');
    await t.tap(key('cost-stage-prev'));
    await t.pumpAndSettle();
    expect(name(), '地基');
    // Dragged to the end, the house is finished.
    final track = t.getRect(key('cost-stage-track'));
    await t.dragFrom(
        track.centerLeft + const Offset(30, 0), Offset(track.width, 0));
    await t.pumpAndSettle();
    expect(name(), '地面与装修');
    // The second time it is where it was left.
    await t.tap(key('cost-lens-parts'));
    await t.pumpAndSettle();
    await t.tap(key('cost-lens-stage'));
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(name(), '地面与装修');
    // A tap on the lens already open is back at its start.
    await t.tap(key('cost-lens-stage'));
    await t.pumpAndSettle();
    expect(name(), '准备与手续');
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
      'the bar is three things to ask, a thumb wide and clear of the edge',
      (t) async {
    await mount(t);
    final screen = t.getRect(find.byType(HouseEditor));
    for (final lens in ['parts', 'stage', 'list']) {
      final r = t.getRect(key('cost-lens-$lens'));
      expect(r.height, greaterThanOrEqualTo(44));
      expect(r.left, greaterThanOrEqualTo(16));
      expect(screen.bottom - r.bottom, greaterThanOrEqualTo(12));
    }
    await end(t);
  });

  testWidgets('holding previews and only confirmation changes the plan',
      (t) async {
    await mount(t);
    await tap(t, key('cost-grab'));
    await t.scrollUntilVisible(key('cost-reconciliation'), 100,
        scrollable: find
            .descendant(
                of: find.byKey(const PageStorageKey('cost-whole')),
                matching: find.byType(Scrollable))
            .first);
    expect(key('cost-reconciliation'), findsOneWidget);
    await tap(t, key('cost-part-outerWalls'));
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
    await tap(t, key('cost-grab'));
    await tap(t, key('cost-part-roof'));
    expect(key('cost-inside-name'), findsOneWidget);
    // What it is made of follows how it is worked out.
    await t.scrollUntilVisible(key('cost-main'), 100,
        scrollable: find
            .descendant(
                of: find.byKey(const PageStorageKey('cost-part:roof')),
                matching: find.byType(Scrollable))
            .first);
    expect(key('cost-main'), findsOneWidget);
    expect(t.widget<SceneView>(find.byType(SceneView)).cost!.focus, 'roof');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(key('cost-inside-name'), findsNothing);
    expect(key('cost-total'), findsOneWidget);
    expect(t.widget<SceneView>(find.byType(SceneView)).cost!.focus, isNull);
    await end(t);
  });

  testWidgets('a stage lists its works, and a price is changed on its row',
      (t) async {
    await mount(t);
    await t.tap(key('cost-lens-stage'));
    await t.pumpAndSettle();
    expect(key('cost-part-roof'), findsNothing);
    await tap(t, key('cost-stage-found'));
    // The house stands as far as that stage builds it.
    expect(t.widget<SceneView>(find.byType(SceneView)).cost!.built,
        isNot(contains('roof')));
    final before = t.widget<Text>(key('cost-inside-amount')).data;
    await tap(t, key('cost-line-concrete'));
    await t.enterText(find.byType(TextField).last, '99000');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(key('cost-inside-amount')).data, isNot(before));
    // Done by the family itself, a stage costs its materials alone.
    await tap(t, key('cost-self'));
    expect(key('cost-work-concrete'), findsNothing);
    await end(t);
  });

  testWidgets(
      'a price is read as it is written: thousands marked, or not a number',
      (t) async {
    await mount(t);
    await t.tap(key('cost-lens-stage'));
    await t.pumpAndSettle();
    await tap(t, key('cost-stage-found'));
    String? inside() => t.widget<Text>(key('cost-inside-amount')).data;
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
    await t.tap(key('cost-lens-stage'));
    await t.pumpAndSettle();
    await tap(t, key('cost-stage-found'));
    expect(key('change-note'), findsNothing);
    final before = t.widget<Text>(key('cost-inside-amount')).data;
    await tap(t, key('cost-line-concrete'));
    await t.enterText(find.byType(TextField).last, '99000');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    // Dearer concrete: the house costs that much more.
    expect(t.widget<Text>(key('change-note')).data, startsWith('+'));
    await t.tap(key('phone-undo'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(key('cost-inside-amount')).data, before);
    expect(key('change-note'), findsNothing);
    // Left alone, the note goes by itself.
    await tap(t, key('cost-line-concrete'));
    await t.enterText(find.byType(TextField).last, '1000');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    expect(t.widget<Text>(key('change-note')).data, startsWith('−'));
    await t.pump(const Duration(seconds: 5));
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
    expect(
        find.descendant(of: key('cost-sources'), matching: find.text('全部按示例价')),
        findsOneWidget);
    await t.tap(key('cost-lens-stage'));
    await t.pumpAndSettle();
    await tap(t, key('cost-stage-found'));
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
    await t.tap(key('cost-basis'));
    await t.pumpAndSettle();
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
    expect(key('shopping-share'), findsOneWidget);
    String sum() => t.widget<Text>(key('cost-sum')).textSpan!.toPlainText();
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
    await t.tap(key('cost-basis'));
    await t.pumpAndSettle();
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
    await tap(t, key('cost-grab'));
    await tap(t, key('cost-part-roof'));
    await tap(t, key('cost-inside-back'));
    await tap(t, key('cost-lens-stage'));
    await tap(t, key('cost-stage-walls'));
    await tap(t, key('cost-lens-list'));
    await tap(t, key('cost-lens-parts'));
    await tap(t, key('cost-apart'));
    await tap(t, key('cost-basis'));
    await end(t);
  });
}
