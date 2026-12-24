import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/service/storage/ui_prefs.dart';

import 'home_loading_test.dart' show CountingBackend, mount;

/// The district chosen on Discover belongs to the phone, like the choice
/// of list or grid: it is still chosen the next time the app opens.
void main() {
  final district = find.byKey(const Key('feed-region'));

  Future<void> pick(WidgetTester t, String name) async {
    await t.tap(district);
    await t.pumpAndSettle();
    await t.tap(find.text(name).last);
    await t.pumpAndSettle();
  }

  testWidgets('the district chosen is still chosen when the app opens again',
      (t) async {
    // The phone's box of page preferences, held in memory: opened before
    // the app, as the app's start opens it.
    final box =
        await Hive.openBox<dynamic>(UiPrefs.boxName, bytes: Uint8List(0));
    addTearDown(box.close);
    await mount(t, CountingBackend());
    final all = find.byType(HouseCard).evaluate().length;
    await pick(t, '塔尔加尔');
    expect(find.byType(HouseCard).evaluate().length, lessThan(all));
    expect(box.get(HomePage.regionKey), 'talgar');

    // Closed and opened again: the same district, and only its houses.
    await t.pumpWidget(const SizedBox());
    final backend = CountingBackend();
    await mount(t, backend);
    expect(find.descendant(of: district, matching: find.text('塔尔加尔')),
        findsOneWidget);
    expect(find.text('给父母盖的一层砖房'), findsWidgets);
    expect(find.byType(HouseCard).evaluate().length, lessThan(all));
    // The houses of every district were not asked for on the way.
    expect(backend.feedCalls, 1);

    // "All" is kept the same way.
    await pick(t, '全部');
    await t.pumpWidget(const SizedBox());
    await mount(t, CountingBackend());
    expect(find.descendant(of: district, matching: find.text('地区')),
        findsOneWidget);
    expect(find.byType(HouseCard).evaluate().length, all);

    // A district the app no longer knows is no district.
    await box.put(HomePage.regionKey, 'atlantis');
    await t.pumpWidget(const SizedBox());
    await mount(t, CountingBackend());
    expect(find.byType(HouseCard).evaluate().length, all);
    expect(t.takeException(), isNull);
  });
}
