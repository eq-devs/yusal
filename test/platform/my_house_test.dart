import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/backup/page.dart' show PlatformReload;
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/projects/page.dart';
import 'package:yusal/features/shell/widgets/my_house.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'explore_test.dart' show launch, showing;
import 'ux_round_test.dart' show phone;

Future<void> _add(WidgetTester t, ProjectStore store, String name) async {
  var id = 0;
  await store.createProject(createHouse(
      name: name,
      width: 10000,
      depth: 13000,
      columns: 1,
      rows: 1,
      timestamp: '2026-11-04T00:00:00Z',
      newId: () => '${name.hashCode}_${id++}'));
  // A design put in the store behind the shell's back is announced, as a
  // restored backup is.
  t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
  await t.pumpAndSettle();
}

/// The home page's card for my own house, above the feed.
void main() {
  testWidgets('with no house the home page offers the ways to start',
      (t) async {
    await launch(t, size: phone);
    expect(find.byKey(const Key('home-start')), findsOneWidget);
    expect(find.byKey(const Key('home-new')), findsOneWidget);
    expect(find.byKey(const Key('home-example')), findsOneWidget);
    expect(find.byKey(const Key('home-price')), findsNothing);
    // The feed and its bar are as before.
    expect(find.byKey(const Key('explore-search')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('my house shows its price, dearest part and issue count',
      (t) async {
    final (_, store) = await launch(t, size: phone);
    await _add(t, store, '我的测试设计');
    expect(find.byKey(const Key('home-edit')), findsOneWidget);
    expect(find.text('房子价格'), findsOneWidget);
    expect(find.text('构件造价'), findsOneWidget);
    expect(find.text('问题清单'), findsOneWidget);
    // One house: no link to the others.
    expect(find.byKey(const Key('home-houses')), findsNothing);
    final figures =
        HouseFigures.of((await store.listProjects()).single.document)!;
    expect(figures.estimate.total, greaterThan(0));
    expect(figures.parts, isNotEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('a line of the card opens the design on that page', (t) async {
    final (_, store) = await launch(t, size: phone);
    await _add(t, store, '我的测试设计');
    await t.ensureVisible(find.byKey(const Key('home-issues')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-issues')));
    await t.pumpAndSettle();
    expect(t.widget<HouseEditor>(find.byType(HouseEditor)).initialTab, 'iss');
    expect(t.takeException(), isNull);
  });

  testWidgets('with several houses the card leads to My houses', (t) async {
    final (_, store) = await launch(t, size: phone);
    await _add(t, store, '第一栋');
    await _add(t, store, '第二栋');
    await t.tap(find.byKey(const Key('home-houses')));
    await t.pumpAndSettle();
    expect(showing<ProjectsPage>(t), isTrue);
    expect(
        find.descendant(
            of: find.byType(ProjectsPage), matching: find.text('第二栋')),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the card steps aside while a search is open', (t) async {
    final (_, store) = await launch(t, size: phone);
    await _add(t, store, '我的测试设计');
    await t.tap(find.byKey(const Key('explore-search')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('home-edit')), findsNothing);
    await t.tap(find.byKey(const Key('explore-search')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('home-edit')), findsOneWidget);
  });

  // A narrow phone, every language, large text: nothing overflows.
  for (final lang in AppLang.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('the card fits at 360 wide, $lang, text $scale', (t) async {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final (_, store) =
            await launch(t, size: const Size(360, 780), lang: lang);
        expect(t.takeException(), isNull, reason: 'no house');
        await _add(t, store, 'A house with quite a long name to wrap');
        await _add(t, store, 'Second');
        expect(t.takeException(), isNull, reason: 'two houses');
      });
    }
  }
}
