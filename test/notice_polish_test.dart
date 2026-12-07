import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/app.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/model/admin_models.dart';
import 'package:yusal/features/notices/repository/notice_repository.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/trust/page.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'support/mock/mock_backend.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';

void main() {
  late MockBackend b;
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
    b = MockBackend(latency: Duration.zero)..signInAs(SeedIds.owner);
    b.notices.clear();
  });

  Future<void> pump(WidgetTester t, Widget home) async {
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(home: home)));
    await t.pumpAndSettle();
  }

  AppNotification only() => b.notices.values.single;

  test('a kind this version does not know reads as a plain notice', () {
    final n = noticeFrom({
      'id': 'n1',
      'account_id': 'a',
      'kind': 'somethingNew',
      'ref_type': 'post',
      'ref_id': 'p',
      'created_at': '2026-12-01T10:00:00Z',
    });
    expect(n.kind, NoticeKind.unknown);
    expect(noticeText(n), 'New notification');
  });

  test('rows say what happened first, and who when known', () {
    AppNotification n(NoticeKind k, {String actor = ''}) => AppNotification(
        id: 'n',
        accountId: 'a',
        kind: k,
        refType: RefType.post,
        refId: 'p',
        title: 'A very long house title that would push the verb away',
        actorName: actor,
        createdAt: DateTime(2026));
    expect(noticeEvent(n(NoticeKind.postLiked, actor: 'Aigerim')),
        'Aigerim liked your house');
    expect(noticeEvent(n(NoticeKind.postLiked)), 'Someone liked your house');
    for (final k in shownNotices) {
      expect(noticeEvent(n(k)), isNot(contains('very long house')),
          reason: '$k leads with the event, not the title');
    }
  });

  testWidgets('each empty group says what it will hold', (t) async {
    await pump(t, const NoticeGroupPage(group: NoticeGroup.system));
    expect(find.textContaining('Moderators'), findsOneWidget);
    await pump(t, const NoticeGroupPage(group: NoticeGroup.comments));
    expect(find.textContaining('Comments on your houses'), findsOneWidget);
  });

  testWidgets('read all is off with nothing unread, and reads all', (t) async {
    b.notice(SeedIds.owner, NoticeKind.postLiked, RefType.post, 'post_aigerim');
    await pump(t, const NoticesPage());
    final button = find.byKey(const Key('notices-read-all'));
    expect(t.widget<IconButton>(button).onPressed, isNotNull);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(only().read, isTrue);
    expect(t.widget<IconButton>(button).onPressed, isNull);
  });

  testWidgets('an unread notice has a dot; reading it clears the dot',
      (t) async {
    b.notice(SeedIds.owner, NoticeKind.postLiked, RefType.post, 'post_aigerim',
        actorId: SeedIds.mason);
    await pump(t, const NoticeGroupPage(group: NoticeGroup.interactions));
    final dot = find.byKey(Key('notice-unread-${only().id}'));
    expect(dot, findsOneWidget);
    await t.tap(find.byKey(Key('notice-${only().id}')));
    await t.pumpAndSettle();
    expect(only().read, isTrue);
  });

  testWidgets('a removed house: appeal first, no way into the house',
      (t) async {
    b.notice(
        SeedIds.owner, NoticeKind.contentRemoved, RefType.post, 'post_aigerim',
        title: 'Brick house');
    await pump(t, NoticeDetailPage(noticeId: only().id));
    expect(find.byKey(const Key('notice-detail-open')), findsNothing);
    expect(
        find.descendant(
            of: find.byType(FilledButton), matching: find.text('Appeal')),
        findsOneWidget);
  });

  testWidgets('a removed review: no appeal against the house, its house opens',
      (t) async {
    b.notice(
        SeedIds.owner, NoticeKind.contentRemoved, RefType.post, 'post_aigerim',
        commentId: 'c1', text: 'rude words');
    await pump(t, NoticeDetailPage(noticeId: only().id));
    expect(find.byKey(const Key('notice-detail-appeal')), findsNothing);
    expect(find.byKey(const Key('notice-detail-open')), findsOneWidget);
    expect(find.text('Open the house'), findsOneWidget);
  });

  testWidgets('a removed comment says the comment went, not the house',
      (t) async {
    b.notice(
        SeedIds.owner, NoticeKind.contentRemoved, RefType.post, 'post_aigerim',
        title: 'Brick house', commentId: 'c1');
    await pump(t, NoticeDetailPage(noticeId: only().id));
    expect(find.byKey(const Key('notice-detail-text')), findsOneWidget);
    expect(find.textContaining('Your comment “Brick house” was taken down'), findsOneWidget);
    expect(find.textContaining('you can appeal'), findsNothing);
  });

  testWidgets('a stray link and a real page in one frame: the page stays',
      (t) async {
    await t.pumpWidget(testApp(b, store: ProjectStore(fileSystem: MemoryFiles())));
    await t.pumpAndSettle();
    appNavigator.currentState!
      ..pushNamed('/post_aigerim')
      ..pushNamed('/notices');
    await t.pumpAndSettle();
    expect(find.byType(NoticesPage), findsOneWidget);
    appNavigator.currentState!.pop();
    await t.pumpAndSettle();
    expect(appNavigator.currentState!.canPop(), isFalse);
  });

  testWidgets('a push for a notice whose page is covered opens it on top',
      (t) async {
    b.notice(SeedIds.owner, NoticeKind.postLiked, RefType.post, 'post_aigerim');
    await t.pumpWidget(testApp(b, store: ProjectStore(fileSystem: MemoryFiles())));
    await t.pumpAndSettle();
    final ctx = appNavigator.currentContext!;
    final data = {'notice_id': only().id};
    openPush(ctx, data);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notice-detail-open')));
    await t.pumpAndSettle();
    expect(find.byType(PostPage), findsOneWidget);
    openPush(appNavigator.currentContext!, data);
    await t.pumpAndSettle();
    expect(find.byType(PostPage), findsNothing);
    expect(find.byType(NoticeDetailPage), findsOneWidget);
  });

  testWidgets('the same push twice in one frame opens one page', (t) async {
    b.notice(SeedIds.owner, NoticeKind.postLiked, RefType.post, 'post_aigerim');
    await t.pumpWidget(testApp(b, store: ProjectStore(fileSystem: MemoryFiles())));
    await t.pumpAndSettle();
    final data = {'notice_id': only().id};
    openPush(appNavigator.currentContext!, data);
    openPush(appNavigator.currentContext!, data);
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage, skipOffstage: false), findsOneWidget);
  });

  testWidgets('a notice that failed to load offers to try again', (t) async {
    b
      ..notice(SeedIds.owner, NoticeKind.postLiked, RefType.post, 'post_aigerim')
      ..simulateOffline = true;
    await pump(t, NoticeDetailPage(noticeId: only().id));
    expect(find.text('This notification is gone'), findsNothing);
    expect(find.byKey(const Key('notice-detail-retry')), findsOneWidget);
    // Retrying while still offline fails quietly, more than once.
    for (var i = 0; i < 2; i++) {
      await t.tap(find.byKey(const Key('notice-detail-retry')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('notice-detail-retry')), findsOneWidget);
    }
    b.simulateOffline = false;
    await t.tap(find.byKey(const Key('notice-detail-retry')));
    await t.pumpAndSettle();
    expect(find.text('Someone liked your house'), findsOneWidget);
  });

  test('an appeal or report without a title still reads whole', () {
    AppNotification n(NoticeKind k) => AppNotification(
        id: 'n', accountId: 'a', kind: k, refType: RefType.appeal,
        refId: 'x', createdAt: DateTime(2026));
    expect(noticeText(n(NoticeKind.appealAnswered)), 'Your appeal was decided');
    expect(noticeText(n(NoticeKind.reportResolved)),
        'Your report was handled, thank you');
  });

  testWidgets('signed out, the notices ask to sign in', (t) async {
    b.signInAs(null);
    await pump(t, const NoticesPage());
    expect(find.text('Sign in to see your notifications'), findsOneWidget);
    await pump(t, const NoticeDetailPage(noticeId: 'n1'));
    expect(find.text('Sign in to see your notifications'), findsOneWidget);
  });

  testWidgets('opening the message centre fetches the notices again',
      (t) async {
    await pump(t, const NoticesPage());
    expect(find.text('Nothing yet'), findsNWidgets(3));
    // A notice that arrived while nobody looked (no push reached the app).
    b.notice(SeedIds.owner, NoticeKind.postLiked, RefType.post, 'post_aigerim');
    await pump(t, const SizedBox());
    await pump(t, const NoticesPage());
    expect(find.text('Someone liked your house'), findsOneWidget);
  });

  testWidgets('a link the app has no page for, while it runs, opens nothing',
      (t) async {
    await t.pumpWidget(testApp(b, store: ProjectStore(fileSystem: MemoryFiles())));
    await t.pumpAndSettle();
    appNavigator.currentState!.pushNamed('/post_aigerim');
    await t.pumpAndSettle();
    expect(appNavigator.currentState!.canPop(), isFalse);
    appNavigator.currentState!.pushNamed('/notices');
    await t.pumpAndSettle();
    expect(find.byType(NoticesPage), findsOneWidget);
  });

  testWidgets('the bare app link while it runs opens no second app',
      (t) async {
    await t.pumpWidget(testApp(b, store: ProjectStore(fileSystem: MemoryFiles())));
    await t.pumpAndSettle();
    appNavigator.currentState!.pushNamed('/');
    await t.pumpAndSettle();
    expect(appNavigator.currentState!.canPop(), isFalse);
  });

  testWidgets('an answered appeal says how it was decided', (t) async {
    b.appealsById['ap1'] = Appeal(
        id: 'ap1',
        accountId: SeedIds.owner,
        target: 'post',
        targetId: 'post_aigerim',
        text: 'It was fine',
        createdAt: DateTime(2026),
        status: AppealStatus.rejected,
        resolution: 'Still breaks the rules');
    b.notice(SeedIds.owner, NoticeKind.appealAnswered, RefType.appeal, 'ap1',
        title: 'Brick house');
    await pump(t, NoticeDetailPage(noticeId: only().id));
    expect(find.text('Decision upheld'), findsOneWidget);
    expect(find.text('Still breaks the rules'), findsOneWidget);
  });

  testWidgets('the message centre follows a sign-in made from it',
      (t) async {
    b.signInAs(null);
    await pump(t, const NoticesPage());
    expect(find.text('Sign in to see your notifications'), findsOneWidget);
    b.signInAs(SeedIds.owner);
    await t.pumpAndSettle();
    expect(find.text('Sign in to see your notifications'), findsNothing);
  });

  testWidgets("a helpful mark quotes my comment as mine, not the marker's",
      (t) async {
    b.notice(SeedIds.owner, NoticeKind.commentHelpful, RefType.post,
        'post_erlan',
        actorId: SeedIds.mason, commentId: 'c1', text: 'Nice light');
    await pump(t, const NoticeGroupPage(group: NoticeGroup.interactions));
    final mason = b.accounts[SeedIds.mason]!.displayName;
    expect(find.text('$mason: Nice light'), findsNothing);
    expect(find.text('$mason found your comment helpful'), findsOneWidget);
    await pump(t, NoticeDetailPage(noticeId: only().id));
    expect(find.text('Your comment'), findsOneWidget);
  });

  testWidgets('a comment notice opens the house at that very comment',
      (t) async {
    b.signInAs(SeedIds.mason);
    final c = await b.comment('post_erlan', 'The stairs are too steep');
    final owner = b.posts['post_erlan']!.ownerId;
    b.signInAs(owner);
    final n = b.notices.values.firstWhere((n) => n.commentId == c.id);
    await pump(t, NoticeDetailPage(noticeId: n.id));
    await t.tap(find.byKey(const Key('notice-detail-open')));
    await t.pumpAndSettle();
    final page = t.widget<PostPage>(find.byType(PostPage));
    expect(page.commentId, c.id);
    // Marked, and on screen.
    final marked = find.ancestor(
        of: find.text('The stairs are too steep'),
        matching: find.byType(DecoratedBox));
    expect(marked, findsWidgets);
    final y = t.getTopLeft(find.text('The stairs are too steep')).dy;
    expect(y, inInclusiveRange(0, t.view.physicalSize.height / t.view.devicePixelRatio));
  });
  testWidgets('a preset reason reads in words in the list, not as its code',
      (t) async {
    b.notice(SeedIds.owner, NoticeKind.accountRestored, RefType.account,
        SeedIds.owner, text: 'code:spam');
    await pump(t, const NoticeGroupPage(group: NoticeGroup.system));
    expect(find.textContaining('code:'), findsNothing);
    expect(find.text('Advertising or spam'), findsOneWidget);
  });

  testWidgets('a preset reason as a system notice title reads in words',
      (t) async {
    b.notice(SeedIds.owner, NoticeKind.accountRestored, RefType.account,
        SeedIds.owner, title: 'code:fake');
    await pump(t, const NoticeGroupPage(group: NoticeGroup.system));
    expect(find.textContaining('code:'), findsNothing);
    expect(find.textContaining('False information'), findsOneWidget);
  });

  testWidgets('my appeals: an account appeal says My account, not my name',
      (t) async {
    b.appealsById['ap1'] = Appeal(
        id: 'ap1',
        accountId: SeedIds.owner,
        target: 'account',
        targetId: SeedIds.owner,
        targetTitle: b.accounts[SeedIds.owner]!.displayName,
        text: 'please',
        createdAt: b.now);
    await pump(t, const MyAppealsPage());
    expect(find.text('My account'), findsOneWidget);
    expect(find.text(b.accounts[SeedIds.owner]!.displayName), findsNothing);
  });
}
