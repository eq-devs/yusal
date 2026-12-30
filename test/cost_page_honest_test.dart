// T40, T41, T42 on the phone's cost page.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

void main() {
  tearDown(() => appLang = AppLang.zh);

  Future<void> mount(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844);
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

  Finder key(String k) => find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey).value == k);

  Future<void> end(WidgetTester t) async {
    expect(t.takeException(), isNull);
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await t.pumpAndSettle();
  }

  testWidgets(
      'the total says furniture is not in it and that the prices are '
      'examples, and its rows add up to it with the reserve', (t) async {
    await mount(t);
    await t.tap(key('cost-scope-open'));
    await t.pumpAndSettle();
    expect(find.textContaining('不含家具'), findsOneWidget);
    expect(key('sure-example'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    // The two readings, the reserve in both, are the total to the tenge.
    final e = t.state<HouseEditorState>(find.byType(HouseEditor)).estimate;
    expect(stageBudgets(e).values.fold(0.0, (a, b) => a + b),
        closeTo(e.total, 1));
    final made = costMakeup(e);
    expect(made.reserve, greaterThan(0));
    expect(
        quoteGoods(e).fold(0.0, (a, g) => a + g.total) +
            made.labour +
            made.services +
            made.reserve,
        closeTo(e.total, 1));
    final page = t
        .state<ScrollableState>(find
            .descendant(
                of: find.byKey(const PageStorageKey('quote-rows')),
                matching: find.byType(Scrollable))
            .first)
        .position;
    await Scrollable.ensureVisible(t.element(key('quote-by-goods')),
        alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(key('quote-by-goods'));
    await t.pumpAndSettle();
    page.jumpTo(page.maxScrollExtent);
    await t.pumpAndSettle();
    expect(key('cost-stage-reserve'), findsOneWidget);
    await end(t);
  });

  testWidgets('a switch of language writes the total again at once',
      (t) async {
    await mount(t);
    final zh = t.widget<Text>(key('cost-total')).data;
    expect(zh, contains('万'));
    appLang = AppLang.en;
    t.state<HouseEditorState>(find.byType(HouseEditor)).update(() {});
    await t.pumpAndSettle();
    final en = t.widget<Text>(key('cost-total')).data;
    expect(en, isNot(zh));
    expect(en, contains('M'));
    await end(t);
  });

  testWidgets('a cost of my own reads 1,200 as twelve hundred, and says so',
      (t) async {
    await mount(t);
    await t.tap(key('cost-scope-open'));
    await t.pumpAndSettle();
    await t.ensureVisible(key('cost-basis'));
    await t.tap(key('cost-basis'));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(key('basis-add'), 200,
        scrollable: find.byType(Scrollable).last);
    await t.tap(key('basis-add'));
    await t.pumpAndSettle();
    Future<void> answer(String text) async {
      await t.enterText(find.byType(TextField).last, text);
      await t.pump();
    }

    await answer('水井');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    await answer('1');
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    await answer('1,200');
    // How it is read, before it is kept.
    expect(find.text('= 1 200'), findsOneWidget);
    await t.tap(find.text('确定'));
    await t.pumpAndSettle();
    final editor = t.state<HouseEditorState>(find.byType(HouseEditor));
    final items = editor.history.present.extras.cost.items as List;
    expect(items.single.price, 1200);
    await end(t);
  });
}
