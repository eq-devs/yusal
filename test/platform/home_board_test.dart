import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/backup/page.dart' show PlatformReload;
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shell/widgets/home_board.dart';
import 'package:yusal/features/shell/widgets/home_capsule.dart';
import 'package:yusal/service/settings/settings.dart';

import '../support/mock/mock_seed.dart';
import 'explore_test.dart' show launch;
import 'ux_round_test.dart' show addDesign, phone;

/// A phone's home page: my house and what it is opened for, the floating
/// corner with notices and my profile, and the way to all my houses.
void main() {
  setUp(() => HomeCapsule.previewed = null);

  testWidgets('with no house the page offers the ways to start', (t) async {
    await launch(t, size: phone);
    expect(find.byKey(const Key('home-start')), findsOneWidget);
    expect(find.byKey(const Key('home-new')), findsOneWidget);
    expect(find.byKey(const Key('home-example')), findsOneWidget);
    expect(find.byKey(const Key('home-price')), findsNothing);
    // Discover follows on the same page.
    expect(find.byKey(const Key('explore-search')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('one house shows its price, part costs and issue list',
      (t) async {
    final (_, store) = await launch(t, size: phone);
    await addDesign(t, store);
    expect(find.text('我的测试设计'), findsOneWidget);
    expect(find.text('房子价格'), findsOneWidget);
    expect(find.text('构件造价'), findsOneWidget);
    expect(find.text('问题清单'), findsOneWidget);
    // One house: nothing to choose from.
    expect(find.byKey(const Key('home-new')), findsNothing);
    // The figures are the design tool's own.
    final doc = (await store.listProjects()).single.document;
    final figures = HouseFigures.of(doc)!;
    expect(figures.estimate.total, greaterThan(0));
    expect(figures.parts, isNotEmpty);
    expect(
        figures.parts.fold(0.0, (s, p) => s + p.budget),
        closeTo(figures.estimate.materials + figures.estimate.labour,
            figures.estimate.total * 0.001));
    expect(t.takeException(), isNull);
  });

  testWidgets('the price opens the design on its cost page', (t) async {
    final (_, store) = await launch(t, size: phone);
    await addDesign(t, store);
    await t.tap(find.byKey(const Key('home-price')));
    await t.pumpAndSettle();
    expect(find.byType(HouseEditor), findsOneWidget);
    expect(t.widget<HouseEditor>(find.byType(HouseEditor)).initialTab, 'cost');
    expect(t.takeException(), isNull);
  });

  testWidgets('the house menu opens My houses, and the pill leads home',
      (t) async {
    final (_, store) = await launch(t, size: phone);
    await addDesign(t, store);
    await t.tap(find.byKey(const Key('home-houses')));
    await t.pumpAndSettle();
    expect(find.text('继续设计'), findsOneWidget);
    expect(find.byTooltip('项目操作'), findsOneWidget);
    await t.tap(find.byKey(const Key('shell-home')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('home-price')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('several houses add a row to choose from', (t) async {
    final (_, store) = await launch(t, size: phone);
    await addDesign(t, store);
    var id = 0;
    await store.createProject(createHouse(
        name: '第二栋',
        width: 8000,
        depth: 8000,
        columns: 1,
        rows: 1,
        timestamp: '2026-11-05T00:00:00Z',
        newId: () => 'second_${id++}'));
    t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
    await t.pumpAndSettle();
    expect((await store.listProjects()).length, 2);
    expect(find.byKey(const Key('home-new')), findsOneWidget);
    expect(find.text('第二栋'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('unread notices open as a preview once, then fold back',
      (t) async {
    final (b, _) = await launch(t, size: phone);
    b.signInAs(SeedIds.mason);
    await b.reusePost('post_aigerim');
    b.signInAs(SeedIds.owner);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('notices-button')), findsNothing,
        reason: "the preview takes the bell's place while it is open");
    await t.pump(HomeCapsule.stay + const Duration(milliseconds: 50));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('notices-button')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  // A narrow phone, every language, the largest text: the house, its
  // figures, the row of houses and the open notice preview all fit.
  for (final lang in AppLang.values) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('the home page fits at 360 wide, $lang, text $scale',
          (t) async {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final (b, store) =
            await launch(t, size: const Size(360, 780), lang: lang);
        expect(t.takeException(), isNull, reason: 'no house');
        await addDesign(t, store);
        expect(t.takeException(), isNull, reason: 'one house');
        var id = 0;
        await store.createProject(createHouse(
            name: 'A second house with a long name',
            width: 8000,
            depth: 8000,
            columns: 1,
            rows: 1,
            timestamp: '2026-11-05T00:00:00Z',
            newId: () => 'second_${id++}'));
        t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'two houses');
        b.signInAs(SeedIds.mason);
        await b.reusePost('post_aigerim');
        b.signInAs(SeedIds.owner);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'notice preview');
        await t.pump(HomeCapsule.stay + const Duration(milliseconds: 50));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  }
}
