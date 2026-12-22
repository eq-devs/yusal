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
    final at = t.getRect(total);
    final model = t.getRect(find.byType(SceneView));
    for (final by in [-600.0, 900.0, 300.0]) {
      await t.dragFrom(const Offset(190, 640), Offset(0, by));
      await t.pumpAndSettle();
      expect(t.getRect(total), at);
      expect(t.getRect(find.byType(SceneView)), model);
    }
    // Pulling the top itself down does nothing either.
    await t.dragFrom(const Offset(190, 300), const Offset(0, 400));
    await t.pumpAndSettle();
    expect(t.getRect(total), at);
    await end(t);
  });

  testWidgets('the house comes apart, a label by each part, and goes back',
      (t) async {
    await mount(t);
    SceneView scene() => t.widget<SceneView>(find.byType(SceneView));
    expect(scene().cost!.lift, 1);
    expect(scene().tags.map((x) => x.part), containsAll(['roof', 'foundation']));
    // What stands nowhere in the house is still one tap away.
    expect(key('cost-part-finish'), findsOneWidget);
    await t.tap(key('cost-apart'));
    await t.pumpAndSettle();
    expect(scene().cost!.lift, 0);
    expect(scene().tags, isEmpty);
    expect(key('cost-part-roof'), findsOneWidget);
    await end(t);
  });

  testWidgets('a tap on the house opens the part under the finger',
      (t) async {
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

  testWidgets('the bar is three things to ask, a thumb wide and clear of the edge',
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

  testWidgets('a part opens in its place and back shows the whole house',
      (t) async {
    await mount(t);
    await tap(t, key('cost-part-roof'));
    expect(key('cost-inside-name'), findsOneWidget);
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

  testWidgets('the shopping list is rows, narrowed by stage', (t) async {
    await mount(t);
    await t.tap(key('cost-lens-list'));
    await t.pumpAndSettle();
    expect(find.byType(DataTable), findsNothing);
    expect(find.byType(Table), findsNothing);
    expect(key('shopping-share'), findsOneWidget);
    final all = t.widget<Text>(key('cost-sum')).data;
    await tap(t, key('shopping-roof'));
    expect(t.widget<Text>(key('cost-sum')).data, isNot(all));
    final rows = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('buy-'));
    expect(rows, findsWidgets);
    for (final e in rows.evaluate()) {
      expect((e.widget.key! as ValueKey<String>).value, startsWith('buy-roof-'));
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
