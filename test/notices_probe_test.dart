// ignore_for_file: cascade_invocations
// Probe tests for the notifications message centre : groups, counts, pushes, links, sizes.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/app.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/notices/repository/notice_repository.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/links.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/trust/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'support/notices_button.dart';
import 'support/mock/mock_clock.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';
import 'support/mock/mock_backend.dart';
import 'storage_test.dart' show MemoryFiles;

const me = SeedIds.owner2;

MockBackend backend() {
  final b = MockBackend(
      clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
      latency: Duration.zero,
      autoReviewDelay: Duration.zero)
    ..signInAs(me);
  b.notices.clear();
  return b;
}

/// A host page with the bell in its app bar.
class _Host extends StatelessWidget {
  const _Host();
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(actions: const [NoticesButton()]), body: const SizedBox());
}

final nav = GlobalKey<NavigatorState>();

Future<void> pump(WidgetTester t, MockBackend b,
    {Widget home = const _Host()}) async {
  await t.pumpWidget(TestScope(
      repos: b,
      store: ProjectStore(fileSystem: MemoryFiles()),
      child: MaterialApp(navigatorKey: nav, home: home)));
  await t.pumpAndSettle();
}

String bellLabel(WidgetTester t) {
  final badge = t.widget<Badge>(find.descendant(
      of: find.byKey(const Key('notices-button')), matching: find.byType(Badge)));
  if (!badge.isLabelVisible) return '0';
  return (badge.label! as Text).data!;
}

String groupLabel(WidgetTester t, NoticeGroup g) {
  // A group row shows its count only when something is unread.
  final found = find.descendant(
      of: find.byKey(Key('notice-group-${g.name}')),
      matching: find.byType(Badge));
  if (found.evaluate().isEmpty) return '0';
  final badge = t.widget<Badge>(found);
  if (!badge.isLabelVisible) return '0';
  return (badge.label! as Text).data!;
}

/// Scrolls the front list from the top until [f] is built, then into view.
Future<void> reveal(WidgetTester t, Finder f) async {
  final list = find.byType(Scrollable).last;
  await t.drag(list, const Offset(0, 5000));
  await t.pumpAndSettle();
  for (var i = 0; i < 40 && f.evaluate().isEmpty; i++) {
    await t.drag(list, const Offset(0, -150));
    await t.pumpAndSettle();
  }
  await t.ensureVisible(f);
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
  });

  // Each shown kind: group, and where the detail's main button leads.
  final cases = <(NoticeKind, RefType, String, NoticeGroup, Type?)>[
    (NoticeKind.postLiked, RefType.post, 'post_erlan', NoticeGroup.interactions, PostPage),
    (NoticeKind.postCommented, RefType.post, 'post_erlan', NoticeGroup.comments, PostPage),
    (NoticeKind.commentReplied, RefType.post, 'post_erlan', NoticeGroup.comments, PostPage),
    (NoticeKind.commentHelpful, RefType.post, 'post_erlan', NoticeGroup.interactions, PostPage),
    (NoticeKind.postReused, RefType.post, 'post_erlan', NoticeGroup.interactions, PostPage),
    (NoticeKind.contentRemoved, RefType.post, 'post_erlan', NoticeGroup.system, null),
    (NoticeKind.reportResolved, RefType.report, 'r1', NoticeGroup.system, null),
    (NoticeKind.accountRestricted, RefType.account, me, NoticeGroup.system, null),
    (NoticeKind.accountRestored, RefType.account, me, NoticeGroup.system, MyAppealsPage),
    (NoticeKind.appealAnswered, RefType.appeal, 'ap1', NoticeGroup.system, MyAppealsPage),
  ];

  test('every shown kind is covered by the cases', () {
    expect({for (final c in cases) c.$1}, shownNotices);
  });

  for (final (kind, ref, refId, group, page) in cases) {
    testWidgets('$kind lands in ${group.name} and opens $page', (t) async {
      final b = backend();
      final comment = kind == NoticeKind.postCommented ||
          kind == NoticeKind.commentReplied;
      b.notice(me, kind, ref, refId,
          title: 'Erlan house',
          actorId: comment ? SeedIds.mason : '',
          commentId: comment ? 'c_x' : '',
          text: comment ? 'Nice roof' : '');
      await pump(t, b, home: const NoticesPage());
      expect(groupLabel(t, group), '1');
      for (final g in NoticeGroup.values.where((g) => g != group)) {
        expect(groupLabel(t, g), '0');
      }
      await t.tap(find.byKey(Key('notice-group-${group.name}')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(Key('notice-${b.notices.keys.single}')));
      await t.pumpAndSettle();
      expect(find.byType(NoticeSheet), findsOneWidget);
      final open = find.byKey(const Key('notice-detail-open'));
      if (page == null) {
        expect(open, findsNothing);
      } else {
        await t.tap(open);
        await t.pumpAndSettle();
        expect(find.byType(page), findsOneWidget);
        if (page == PostPage) {
          final p = t.widget<PostPage>(find.byType(PostPage));
          expect(p.postId, 'post_erlan');
          expect(p.comments, comment);
        }
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('removed content and restriction offer an appeal', (t) async {
    for (final kind in [NoticeKind.contentRemoved, NoticeKind.accountRestricted]) {
      final b = backend();
      b.notice(me, kind, RefType.post, 'post_erlan', title: 'x');
      await pump(t, b,
          home: NoticeDetailPage(noticeId: b.notices.keys.single));
      expect(find.byKey(const Key('notice-detail-appeal')), findsOneWidget);
    }
  });

  testWidgets('unread counts agree: bell, group rows, list; after open, after mark all',
      (t) async {
    final b = backend();
    for (var i = 0; i < 3; i++) {
      b.notice(me, NoticeKind.postCommented, RefType.post, 'post_erlan',
          actorId: SeedIds.mason, commentId: 'c$i', text: 'c$i');
    }
    b.notice(me, NoticeKind.postLiked, RefType.post, 'post_erlan');
    b.notice(me, NoticeKind.appealAnswered, RefType.appeal, 'a1');
    await pump(t, b);
    expect(bellLabel(t), '5');
    await t.tap(find.byKey(const Key('notices-button')));
    await t.pumpAndSettle();
    expect(groupLabel(t, NoticeGroup.comments), '3');
    expect(groupLabel(t, NoticeGroup.interactions), '1');
    expect(groupLabel(t, NoticeGroup.system), '1');

    await t.tap(find.byKey(const Key('notice-group-comments')));
    await t.pumpAndSettle();
    final first = b.notices.values
        .firstWhere((n) => n.kind == NoticeKind.postCommented);
    await t.tap(find.byKey(Key('notice-${first.id}')));
    await t.pumpAndSettle();
    expect(b.notices[first.id]!.read, isTrue);
    Navigator.of(t.element(find.byType(NoticeSheet))).pop();
    await t.pumpAndSettle();
    // The list's row is no longer bold.
    final title = t.widget<Text>(find
        .descendant(
            of: find.byKey(Key('notice-${first.id}')),
            matching: find.byType(Text))
        // After the letter of who commented.
        .at(1));
    expect(title.style!.fontWeight, FontWeight.w400);
    expect(groupLabel(t, NoticeGroup.comments), '2');
    await t.pageBack();
    await t.pumpAndSettle();
    expect(bellLabel(t), '4');

    await t.tap(find.byKey(const Key('notices-button')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notices-read-all')));
    await t.pumpAndSettle();
    for (final g in NoticeGroup.values) {
      expect(groupLabel(t, g), '0');
    }
    await t.pageBack();
    await t.pumpAndSettle();
    expect(bellLabel(t), '0');
  });

  testWidgets('a notice about a deleted post opens without crashing',
      (t) async {
    final b = backend();
    b.notice(me, NoticeKind.postLiked, RefType.post, 'post_gone',
        title: 'Gone house');
    await pump(t, b, home: NoticeDetailPage(noticeId: b.notices.keys.single));
    await t.tap(find.byKey(const Key('notice-detail-open')));
    await t.pumpAndSettle();
    expect(find.byType(PostPage), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a reply notice whose comment was deleted opens the house',
      (t) async {
    final b = MockBackend(
        clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
        latency: Duration.zero,
        autoReviewDelay: Duration.zero)
      ..signInAs(SeedIds.mason);
    final c = await b.comment('post_erlan', 'Steep stairs');
    final owner = b.posts['post_erlan']!.ownerId;
    b.signInAs(owner);
    await b.deleteComment(c.id);
    final n = b.notices.values
        .firstWhere((n) => n.commentId == c.id && n.accountId == owner);
    await pump(t, b, home: NoticeDetailPage(noticeId: n.id));
    expect(find.text('Steep stairs'), findsNothing,
        reason: 'a removed comment is not quoted on');
    await t.tap(find.byKey(const Key('notice-detail-open')));
    await t.pumpAndSettle();
    expect(t.widget<PostPage>(find.byType(PostPage)).comments, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('an empty group says nothing yet', (t) async {
    final b = backend();
    await pump(t, b, home: const NoticesPage());
    expect(find.text('Nothing yet'), findsOneWidget);
    await t.tap(find.byKey(const Key('notice-group-system')));
    await t.pumpAndSettle();
    expect(find.byType(NoticesPage), findsOneWidget);
    expect(find.text('Nothing yet'), findsOneWidget);
    // Probe: the empty text of the system group talks about likes/comments.
    expect(
        find.textContaining('likes or comments'), findsNothing,
        reason: 'system group empty text should not be about likes/comments');
  });

  testWidgets('signed out, the bell asks to sign in', (t) async {
    final b = backend();
    b.notice(me, NoticeKind.postLiked, RefType.post, 'post_erlan');
    b.currentId = null;
    await pump(t, b);
    expect(bellLabel(t), '0');
    await t.tap(find.byKey(const Key('notices-button')));
    await t.pumpAndSettle();
    expect(find.byType(NoticesPage), findsNothing);
    expect(find.byType(Navigator), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('signed out, a tapped push does not claim the notice is gone',
      (t) async {
    final b = backend();
    b.notice(me, NoticeKind.postLiked, RefType.post, 'post_erlan');
    final id = b.notices.keys.single;
    b.currentId = null;
    await pump(t, b);
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    expect(find.text('This notification is gone'), findsNothing,
        reason: 'signed out should ask to sign in, not say it is gone');
  });

  testWidgets('a push opened twice does not stack two detail pages',
      (t) async {
    final b = backend();
    b.notice(me, NoticeKind.postLiked, RefType.post, 'post_erlan');
    final id = b.notices.keys.single;
    await pump(t, b);
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage, skipOffstage: false), findsOneWidget);
  });

  testWidgets('a push for an unknown notice or with no id', (t) async {
    final b = backend();
    await pump(t, b);
    openPush(nav.currentContext!, {'notice_id': 'nope'});
    await t.pumpAndSettle();
    expect(find.text('This notification is gone'), findsOneWidget);
    nav.currentState!.pop();
    await t.pumpAndSettle();
    openPush(nav.currentContext!, {'kind': 'whatever', 'notice_id': 42});
    await t.pumpAndSettle();
    expect(find.byType(NoticesPage), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a push for a kind the list hides opens a page with no way in',
      (t) async {
    final b = backend();
    b.notice(me, NoticeKind.newApplication, RefType.demand, 'd1');
    await pump(t, b);
    openPush(nav.currentContext!, {'notice_id': b.notices.keys.single});
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage), findsOneWidget);
    // Probe: the app shows "New response" for a request it no longer has.
    expect(find.textContaining('New response'), findsNothing,
        reason: 'hidden kinds should not show a detail with stale text');
  });

  testWidgets('yusal:// links open their pages', (t) async {
    expect(linkDestination('yusal://app/notices'), isA<ToNotices>());
    expect(linkDestination('yusal://notices'), isA<ToNotices>());
    expect(linkDestination('yusal://app/appeals'), isA<ToAppeals>());
    expect((linkDestination('yusal://app/house/post_erlan')! as ToPost).postId,
        'post_erlan');
    expect(linkDestination('yusal://app/h/a b'), isNull);
    expect(linkDestination('yusal://app/notices/n1'), isNull);
    expect(linkDestination('https://evil.com/notices'), isA<ToNotices>(),
        reason: 'any host reads the path; documented web behaviour');
    final b = backend();
    b.notice(me, NoticeKind.postLiked, RefType.post, 'post_erlan');
    await pump(t, b, home: pageFor(linkDestination('yusal://app/notices')!));
    expect(groupLabel(t, NoticeGroup.interactions), '1');
  });

  testWidgets('signed out, yusal://app/notices does not crash', (t) async {
    final b = backend();
    b.notice(me, NoticeKind.postLiked, RefType.post, 'post_erlan');
    b.currentId = null;
    await pump(t, b, home: pageFor(linkDestination('yusal://app/notices')!));
    expect(t.takeException(), isNull);
    // Probe: it should ask to sign in, not show "Nothing yet" groups.
    expect(find.text('Nothing yet'), findsNothing);
  });

  testWidgets('250 notices scroll; the bell shows 99+', (t) async {
    final b = backend();
    for (var i = 0; i < 250; i++) {
      b.clock.advance(const Duration(minutes: 1));
      b.notice(me, NoticeKind.postLiked, RefType.post, 'post_erlan',
          title: 'House $i');
    }
    await pump(t, b);
    expect(bellLabel(t), '99+');
    await t.tap(find.byKey(const Key('notices-button')));
    await t.pumpAndSettle();
    expect(groupLabel(t, NoticeGroup.interactions), '99+');
    await t.tap(find.byKey(const Key('notice-group-interactions')));
    await t.pumpAndSettle();
    final oldest = b.notices.values
        .reduce((a, c) => a.createdAt.isBefore(c.createdAt) ? a : c);
    await t.scrollUntilVisible(find.byKey(Key('notice-${oldest.id}')), 2000,
        scrollable: find.byType(Scrollable).last);
    expect(find.byKey(Key('notice-${oldest.id}')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final lang in [AppLang.ru, AppLang.kk, AppLang.en]) {
    testWidgets('320 wide, text x2, $lang: no overflow', (t) async {
      appLang = lang;
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final b = backend();
      b.notice(me, NoticeKind.postCommented, RefType.post, 'post_erlan',
          title: 'A very long house title that goes on and on and on',
          actorId: SeedIds.mason,
          commentId: 'c1',
          text: 'A long long comment ' * 10);
      b.notice(me, NoticeKind.accountRestricted, RefType.account, me,
          title: 'spam');
      b.notice(me, NoticeKind.contentRemoved, RefType.post, 'post_erlan',
          title: 'A very long house title that goes on and on and on');
      await pump(t, b, home: const NoticesPage());
      expect(t.takeException(), isNull);
      for (final g in NoticeGroup.values) {
        await t.scrollUntilVisible(find.text(noticeGroupName(g)), 100,
            scrollable: find.byType(Scrollable).last);
        expect(find.text(noticeGroupName(g)), findsOneWidget);
      }
      for (final g in [NoticeGroup.comments, NoticeGroup.system]) {
        await reveal(t, find.byKey(Key('notice-group-${g.name}')));
        await t.tap(find.byKey(Key('notice-group-${g.name}')));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        for (final n in b.notices.values.where((n) => noticeGroup(n.kind) == g)) {
          await reveal(t, find.byKey(Key('notice-${n.id}')));
          await t.tap(find.byKey(Key('notice-${n.id}')));
          await t.pumpAndSettle();
          // Scroll the detail to its end so every part lays out.
          await t.drag(find.byType(Scrollable).last, const Offset(0, -2000));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '${n.kind} detail');
          Navigator.of(t.element(find.byType(NoticeSheet))).pop();
          await t.pumpAndSettle();
        }
      }
      // Group names and button labels are translated.
      await t.scrollUntilVisible(find.byKey(const Key('notice-group-comments')),
          -100, scrollable: find.byType(Scrollable).last);
      expect(find.text(const {AppLang.ru: 'Комментарии', AppLang.kk: 'Пікірлер',
          AppLang.en: 'Comments'}[lang]!), findsOneWidget);
    });
  }
}
