import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/features/shared/ui/components.dart';

import 'home_loading_test.dart' show CountingBackend, mount;

/// A search that finds nothing is not a dead end.
void main() {
  final rescue = find.byKey(const Key('feed-rescue'));
  final district = find.byKey(const Key('feed-region'));

  Future<void> pick(WidgetTester t, String name) async {
    await t.tap(district);
    await t.pumpAndSettle();
    await t.tap(find.text(name).last);
    await t.pumpAndSettle();
  }

  Future<void> look(WidgetTester t, String words) async {
    await t.tap(find.byKey(const Key('explore-search')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, words);
    await t.pump(const Duration(milliseconds: 301));
    await t.pumpAndSettle();
  }

  testWidgets('a district with no houses offers every district', (t) async {
    await mount(t, CountingBackend());
    expect(find.byType(HouseCard), findsWidgets);
    expect(rescue, findsNothing);
    await pick(t, '科纳耶夫');
    expect(find.byType(HouseCard), findsNothing);
    expect(find.descendant(of: rescue, matching: find.text('全部地区')),
        findsOneWidget);
    await t.tap(rescue);
    await t.pumpAndSettle();
    expect(find.byType(HouseCard), findsWidgets);
    expect(find.descendant(of: district, matching: find.text('地区')),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('words not found in a district are looked for in every one',
      (t) async {
    await mount(t, CountingBackend());
    // The brick house is in Talgar.
    await pick(t, '阿拉木图');
    await look(t, '砖房');
    expect(find.byType(HouseCard), findsNothing);
    expect(find.descendant(of: rescue, matching: find.text('全部地区')),
        findsOneWidget);
    await t.tap(rescue);
    await t.pumpAndSettle();
    expect(find.text('给父母盖的一层砖房'), findsWidgets);
    // What was typed is still what is looked for.
    expect(find.byType(SearchField), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField).first).controller!.text,
        '砖房');
    expect(t.takeException(), isNull);
  });

  testWidgets('words found nowhere: one tap brings every house back',
      (t) async {
    await mount(t, CountingBackend());
    await look(t, 'zzzz');
    expect(find.byType(HouseCard), findsNothing);
    expect(find.descendant(of: rescue, matching: find.text('清除搜索')),
        findsOneWidget);
    await t.tap(rescue);
    await t.pumpAndSettle();
    expect(find.byType(HouseCard), findsWidgets);
    expect(find.byType(SearchField), findsNothing);
    expect(t.takeException(), isNull);
  });
}
