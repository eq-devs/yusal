// The Me page as a person's own page: what to do next, and the published
// houses two to a row.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/me/page.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/shell_nav.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';

class _Posts extends MockBackend {
  _Posts(this.count) : super(latency: Duration.zero);
  final int count;
  @override
  Future<List<HousePost>> myPosts() async {
    final mine = await super.myPosts();
    return [for (var i = 0; i < count; i++) mine.first];
  }
}

Future<List<int>> mount(WidgetTester t, MockBackend b,
    {double width = 390}) async {
  appLang = AppLang.zh;
  t.view.physicalSize = Size(width, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final went = <int>[];
  await t.pumpWidget(TestScope(
      repos: b,
      store: ProjectStore(fileSystem: MemoryFiles()),
      child: MaterialApp(
          home: ShellNav(
              go: went.add,
              drafting: ThemeData(),
              newDesign: () {},
              child: const MePage()))));
  await t.pumpAndSettle();
  return went;
}

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('several published houses sit two to a row at $width',
        (t) async {
      await mount(t, _Posts(3)..signInAs(SeedIds.owner), width: width);
      final grid = find.byKey(const Key('me-posts-grid'));
      expect(grid, findsOneWidget);
      final cards = find.descendant(of: grid, matching: find.byType(SizedBox));
      final first = t.getTopLeft(cards.at(0));
      expect(t.getSize(cards.at(0)).width, lessThan(width / 2));
      expect(first.dx, greaterThan(0));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('one published house takes the width, and nothing is asked',
      (t) async {
    await mount(t, _Posts(1)..signInAs(SeedIds.owner));
    expect(find.byKey(const Key('me-posts-grid')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'with nothing published, example plans and the way to My houses '
      'stand where the houses will be', (t) async {
    final went = await mount(t, _Posts(0)..signInAs(SeedIds.owner));
    // Asked once, under My posts, not also in a card at the top.
    expect(find.byKey(const Key('me-next')), findsNothing);
    expect(find.byKey(const Key('me-posts-empty')), findsOneWidget);
    expect(find.text('把你的第一栋房子发出来'), findsOneWidget);
    final go = find.byKey(const Key('me-posts-empty-go'));
    await t.ensureVisible(go);
    await t.pumpAndSettle();
    await t.tap(go);
    await t.pumpAndSettle();
    expect(went, [ShellTab.houses]);
    expect(t.takeException(), isNull);
  });

  testWidgets('unread notices come first and open the notices', (t) async {
    final house =
        (await MockBackend(latency: Duration.zero).feed(const FeedFilter()))
            .first;
    final b = _Posts(0)
      ..signInAs(SeedIds.owner)
      ..notice(SeedIds.owner, NoticeKind.postLiked, RefType.post, house.id);
    await mount(t, b);
    expect(find.byKey(const Key('me-next')), findsOneWidget);
    await t.tap(find.byKey(const Key('me-next')));
    await t.pumpAndSettle();
    expect(find.byType(NoticesPage), findsOneWidget);
  });

  testWidgets('the sheet says how much is behind each row, and ends with '
      'signing out', (t) async {
    appLang = AppLang.zh;
    addTearDown(() => appLang = AppLang.zh);
    final b = _Posts(3)..signInAs(SeedIds.owner);
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: Scaffold(body: MeSheet()))));
    await t.pumpAndSettle();
    String? value(String key) =>
        t.widget<SettingsRow>(find.byKey(Key(key))).value;
    expect(value('me-profile'), '3');
    expect(value('me-favourites'), '${(await b.likedPosts()).length}');
    // The language and the theme, without opening the settings.
    expect(value('me-settings'), contains(' · '));
    // The intro is a setting now; leaving is the last thing on the sheet.
    expect(find.byKey(const Key('me-intro')), findsNothing);
    final rows = [
      for (final k in ['me-profile', 'me-backup', 'me-settings', 'me-feedback', 'me-sign-out'])
        t.getTopLeft(find.byKey(Key(k))).dy
    ];
    expect(rows, orderedEquals([...rows]..sort()));
    await t.tap(find.byKey(const Key('me-settings')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.byKey(const Key('me-intro')), 300,
        scrollable: find.byType(Scrollable).last);
    expect(find.byKey(const Key('me-intro')), findsOneWidget);
    expect(find.byKey(const Key('me-sign-out')), findsNothing);
    expect(t.takeException(), isNull);
  });
}
