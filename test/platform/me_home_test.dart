// The houses a person published, two to a row, and the sheet that leads
// to them.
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
    // The language and the theme are changed right here.
    expect(find.byKey(const Key('me-theme')), findsOneWidget);
    expect(find.byKey(const Key('me-language')), findsOneWidget);
    // The intro is a setting now; leaving is the last thing on the sheet.
    expect(find.byKey(const Key('me-intro')), findsNothing);
    final rows = [
      for (final k in ['me-settings', 'me-notices', 'me-theme', 'me-profile', 'me-backup', 'me-feedback', 'me-sign-out'])
        t.getTopLeft(find.byKey(Key(k))).dy
    ];
    expect(rows, orderedEquals([...rows]..sort()));
    await t.tap(find.byKey(const Key('me-settings')));
    await t.pumpAndSettle();
    // Five rows at most, each a page of its own.
    expect(find.byType(SettingsRow).evaluate().length, lessThanOrEqualTo(5));
    // Theme and language are on the sheet; only what is not is here.
    expect(find.byKey(const Key('me-theme')).hitTestable(), findsNothing);
    expect(find.byKey(const Key('me-haptics')), findsOneWidget);
    await t.tap(find.byKey(const Key('me-about')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('me-intro')), findsOneWidget);
    expect(find.byKey(const Key('me-sign-out')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('opened again, the sheet has its figures at once and freshens '
      'them', (t) async {
    appLang = AppLang.zh;
    final b = _Posts(3)..signInAs(SeedIds.owner);
    final open = ValueNotifier(true);
    addTearDown(open.dispose);
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            home: Scaffold(
                body: ValueListenableBuilder(
                    valueListenable: open,
                    builder: (context, on, _) =>
                        on ? const MeSheet() : const SizedBox.shrink())))));
    await t.pumpAndSettle();
    String? value() =>
        t.widget<SettingsRow>(find.byKey(const Key('me-profile'))).value;
    expect(value(), '3');
    open.value = false;
    await t.pumpAndSettle();
    // A slow network: the second opening does not wait for it.
    b.latency = const Duration(seconds: 2);
    open.value = true;
    await t.pump();
    expect(value(), '3');
    // The fresh figures, three slow answers asked together.
    await t.pump(const Duration(seconds: 30));
    await t.pump(const Duration(seconds: 30));
    await t.pumpAndSettle();
    expect(value(), '3');
    expect(t.takeException(), isNull);
  });

  testWidgets('the avatar carries the unread count, and the sheet says what '
      'they are', (t) async {
    final house =
        (await MockBackend(latency: Duration.zero).feed(const FeedFilter()))
            .first;
    final b = _Posts(0)
      ..signInAs(SeedIds.owner)
      ..notice(SeedIds.owner, NoticeKind.postLiked, RefType.post, house.id)
      ..notice(SeedIds.owner, NoticeKind.postLiked, RefType.post, house.id);
    appLang = AppLang.zh;
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            home: Scaffold(
                body: ShellNav(
                    go: (_) {},
                    drafting: ThemeData(),
                    newDesign: () {},
                    openMe: () {},
                    child: const Column(children: [
                      MeButton(mark: UnreadBadge.new),
                      Expanded(child: MeSheet()),
                    ]))))));
    await t.pumpAndSettle();
    final unread = await b.unreadNotifications();
    expect(unread, greaterThanOrEqualTo(2));
    expect(
        find.descendant(
            of: find.byKey(const Key('me-button')),
            matching: find.text('$unread')),
        findsOneWidget);
    final card = find.byKey(const Key('me-notices'));
    expect(find.descendant(of: card, matching: find.text('$unread 条未读')),
        findsOneWidget);
    // The newest two, each on a line; the rest are behind the card.
    expect(
        find.descendant(
            of: card, matching: find.byType(Row)).evaluate().length,
        3);
    await t.tap(card);
    await t.pumpAndSettle();
    expect(find.byType(NoticesPage), findsOneWidget);
  });
}
