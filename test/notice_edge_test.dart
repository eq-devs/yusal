// Break-it tests for the notifications message centre: replies, deleted
// comments, pushes against open pages, unknown links, appeals, mark-all-read
// under a group page, and sizes in every language and dark theme.
import 'package:flutter/material.dart';
// ignore_for_file: cascade_invocations
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'support/mock/mock_backend.dart';
import 'support/mock/mock_clock.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';

MockBackend backend() => MockBackend(
    clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
    latency: Duration.zero,
    autoReviewDelay: Duration.zero);

final nav = GlobalKey<NavigatorState>();

class _Host extends StatelessWidget {
  const _Host();
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(actions: const [NoticesButton()]), body: const SizedBox());
}

Future<void> pump(WidgetTester t, MockBackend b,
    {Widget home = const _Host(), bool dark = false}) async {
  await t.pumpWidget(TestScope(
      repos: b,
      store: ProjectStore(fileSystem: MemoryFiles()),
      child: MaterialApp(
          navigatorKey: nav,
          theme: buildTheme(Tokens.light),
          darkTheme: buildTheme(Tokens.night),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          home: home)));
  await t.pumpAndSettle();
}

double screenH(WidgetTester t) =>
    t.view.physicalSize.height / t.view.devicePixelRatio;

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
  });

  /// Mason comments on Erlan's house under a pile of newer comments; the
  /// owner replies to Mason. Returns (mason's comment, the reply).
  Future<(PostComment, PostComment)> thread(MockBackend b) async {
    final owner = b.posts['post_erlan']!.ownerId;
    b.signInAs(SeedIds.mason);
    final c = await b.comment('post_erlan', 'Mason parent comment');
    b.signInAs(owner);
    final r = await b.comment('post_erlan', 'Owner reply to mason',
        parentId: c.id);
    for (final who in [
      SeedIds.owner2,
      SeedIds.team,
      SeedIds.electrician,
      SeedIds.roofTeam,
    ]) {
      if (who == owner) continue;
      b.signInAs(who);
      for (var i = 0; i < 3; i++) {
        b.clock.advance(const Duration(minutes: 1));
        await b.comment('post_erlan', 'Filler $who $i\n${'line\n' * 4}');
      }
    }
    return (c, r);
  }

  testWidgets('a reply notice opens at the reply, inside its thread, marked',
      (t) async {
    final b = backend();
    final (c, r) = await thread(b);
    b.signInAs(SeedIds.mason);
    final n = b.notices.values.firstWhere(
        (n) => n.kind == NoticeKind.commentReplied && n.accountId == SeedIds.mason);
    expect(n.commentId, r.id);
    await pump(t, b, home: NoticeDetailPage(noticeId: n.id));
    expect(find.text('Open the comment'), findsOneWidget);
    await t.tap(find.byKey(const Key('notice-detail-open')));
    await t.pumpAndSettle();
    expect(t.widget<PostPage>(find.byType(PostPage)).commentId, r.id);
    final reply = find.text('Owner reply to mason');
    expect(reply, findsOneWidget);
    // The marked box holds the reply, not its parent.
    final marked = find.ancestor(of: reply, matching: find.byType(DecoratedBox));
    expect(marked, findsWidgets);
    expect(
        find.ancestor(
            of: find.text('Mason parent comment'),
            matching: find.byWidgetPredicate((w) =>
                w is DecoratedBox && w.key is GlobalKey)),
        findsNothing,
        reason: 'only the reply is marked');
    // On screen, and under its parent (the thread is kept).
    final y = t.getTopLeft(reply).dy;
    expect(y, inInclusiveRange(0, screenH(t)),
        reason: 'scrolled while comment tiles were skeletons; they grew after');
    expect(t.getTopLeft(find.text('Mason parent comment')).dy, lessThan(y));
    expect(t.getTopLeft(reply).dx,
        greaterThan(t.getTopLeft(find.text('Mason parent comment')).dx));
    expect(c.id, isNot(r.id));
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'a reply notice whose thread was deleted falls back to the section',
      (t) async {
    final b = backend();
    final (c, _) = await thread(b);
    // Mason deletes his comment: the reply goes with it.
    b.signInAs(SeedIds.mason);
    await b.deleteComment(c.id);
    final n = b.notices.values.firstWhere(
        (n) => n.kind == NoticeKind.commentReplied && n.accountId == SeedIds.mason);
    await pump(t, b, home: NoticeDetailPage(noticeId: n.id));
    expect(find.text('Owner reply to mason'), findsNothing,
        reason: 'a removed comment is not quoted on');
    await t.tap(find.byKey(const Key('notice-detail-open')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Owner reply to mason'), findsNothing);
    // The comments section is scrolled to.
    final title = find.textContaining('Comments ·');
    expect(title, findsOneWidget);
    expect(t.getTopLeft(title).dy, inInclusiveRange(0, screenH(t)));
  });

  testWidgets('a push for the open notice, then again after closing it',
      (t) async {
    final b = backend()..signInAs(SeedIds.owner2);
    b.notices.clear();
    b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post, 'post_erlan');
    final id = b.notices.keys.single;
    await pump(t, b);
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage, skipOffstage: false), findsOneWidget);
    nav.currentState!.pop();
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage), findsNothing);
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage), findsOneWidget,
        reason: 'closed, the same push opens it again');
  });

  testWidgets('a push for a notice tapped while its page is closing opens it',
      (t) async {
    final b = backend()..signInAs(SeedIds.owner2);
    b.notices.clear();
    b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post, 'post_erlan');
    final id = b.notices.keys.single;
    await pump(t, b);
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    nav.currentState!.pop();
    await t.pump(const Duration(milliseconds: 50)); // mid back-transition
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage), findsOneWidget,
        reason: 'the page was on its way out; the tap should open it');
  });

  testWidgets('a push for a notice whose page is buried under its house',
      (t) async {
    final b = backend()..signInAs(SeedIds.owner2);
    b.notices.clear();
    b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post, 'post_erlan');
    final id = b.notices.keys.single;
    await pump(t, b);
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notice-detail-open')));
    await t.pumpAndSettle();
    expect(find.byType(PostPage), findsOneWidget);
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage), findsOneWidget,
        reason: 'the tapped push should show its notice, not do nothing');
  });

  group('unknown links while running', () {
    late MockBackend b;
    setUp(() {
      b = backend()..signInAs(SeedIds.owner);
    });
    Future<void> app(WidgetTester t) async {
      await t.pumpWidget(
          testApp(b, store: ProjectStore(fileSystem: MemoryFiles())));
      await t.pumpAndSettle();
    }

    testWidgets('two in a row open nothing', (t) async {
      await app(t);
      appNavigator.currentState!
        ..pushNamed('/nope-1')
        ..pushNamed('/nope-2');
      await t.pumpAndSettle();
      expect(appNavigator.currentState!.canPop(), isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('one, then a known one in the same frame: the known one stays',
        (t) async {
      await app(t);
      appNavigator.currentState!
        ..pushNamed('/nope')
        ..pushNamed('/notices');
      await t.pumpAndSettle();
      expect(find.byType(NoticesPage), findsOneWidget,
          reason: 'the unknown link closed the page above it');
    });

    testWidgets('one during a page transition pops no wrong page', (t) async {
      await app(t);
      appNavigator.currentState!.pushNamed('/notices');
      await t.pump(const Duration(milliseconds: 60));
      appNavigator.currentState!.pushNamed('/nope');
      await t.pumpAndSettle();
      expect(find.byType(NoticesPage), findsOneWidget);
      appNavigator.currentState!.pop();
      await t.pumpAndSettle();
      expect(appNavigator.currentState!.canPop(), isFalse);
    });

    testWidgets('one during a back transition pops no wrong page', (t) async {
      await app(t);
      appNavigator.currentState!.pushNamed('/notices');
      await t.pumpAndSettle();
      appNavigator.currentState!.pushNamed('/appeals');
      await t.pumpAndSettle();
      appNavigator.currentState!.pop();
      await t.pump(const Duration(milliseconds: 60));
      appNavigator.currentState!.pushNamed('/nope');
      await t.pumpAndSettle();
      expect(find.byType(NoticesPage), findsOneWidget);
    });
  });

  testWidgets('a refresh with nobody signed in keeps the bell at 0',
      (t) async {
    final b = backend();
    b.notice(SeedIds.owner, NoticeKind.postLiked, RefType.post, 'post_erlan');
    b.signInAs(null);
    await pump(t, b);
    pushArrived(nav.currentContext!);
    await t.pumpAndSettle();
    final badge = t.widget<Badge>(find.descendant(
        of: find.byKey(const Key('notices-button')),
        matching: find.byType(Badge)));
    expect(badge.isLabelVisible, isFalse);
    expect(t.takeException(), isNull);
  });

  group('appeal button', () {
    Future<MockBackend> removed(WidgetTester t, String postId) async {
      final b = backend();
      final owner = b.posts['post_erlan']!.ownerId;
      b.signInAs(owner);
      b.notices.clear();
      b.notice(owner, NoticeKind.contentRemoved, RefType.post, postId,
          title: 'Erlan house');
      await pump(t, b, home: NoticeDetailPage(noticeId: b.notices.keys.single));
      return b;
    }

    Finder appeal() => find.byKey(const Key('notice-detail-appeal'));
    bool on(WidgetTester t) =>
        t.widget<FilledButton>(appeal()).onPressed != null;

    testWidgets('cancelled: stays available', (t) async {
      final b = await removed(t, 'post_erlan');
      await t.tap(appeal());
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(on(t), isTrue);
      expect(find.text('Appeal'), findsOneWidget);
      expect(b.appealsById, isEmpty);
    });

    testWidgets('failed: stays available', (t) async {
      // The house is gone from the server: filing fails (forbidden).
      final b = await removed(t, 'post_nowhere');
      await t.tap(appeal());
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'It was fine');
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(b.appealsById, isEmpty);
      expect(on(t), isTrue);
      expect(find.text('Appeal sent'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('sent: off; and still off when the notice is opened again',
        (t) async {
      final b = await removed(t, 'post_erlan');
      await t.tap(appeal());
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'It was fine');
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(b.appealsById, hasLength(1));
      expect(on(t), isFalse);
      await pump(t, b, home: const SizedBox());
      await pump(t, b, home: NoticeDetailPage(noticeId: b.notices.keys.single));
      expect(on(t), isFalse,
          reason: 'an open appeal exists; the page offers "Appeal" again');
    });
  });

  testWidgets('mark all read on a list opened over a group page', (t) async {
    final b = backend()..signInAs(SeedIds.owner2);
    b.notices.clear();
    for (var i = 0; i < 3; i++) {
      b.notice(SeedIds.owner2, NoticeKind.postCommented, RefType.post,
          'post_erlan',
          actorId: SeedIds.mason, commentId: 'c$i', text: 'c$i');
    }
    await pump(t, b, home: const NoticesPage());
    await t.tap(find.byKey(const Key('notice-group-comments')));
    await t.pumpAndSettle();
    expect(find.byKey(Key('notice-unread-${b.notices.keys.first}')),
        findsOneWidget);
    // An old push with no notice id opens the list over the group page.
    openPush(nav.currentContext!, {});
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notices-read-all')).last);
    await t.pumpAndSettle();
    nav.currentState!.pop();
    await t.pumpAndSettle();
    expect(find.byType(NoticeGroupPage), findsOneWidget);
    for (final id in b.notices.keys) {
      expect(find.byKey(Key('notice-unread-$id')), findsNothing);
    }
    nav.currentState!.pop();
    await t.pumpAndSettle();
    final badges = find.descendant(
        of: find.byKey(const Key('notice-group-comments')),
        matching: find.byType(Badge));
    expect(badges, findsNothing);
  });

  /// Scrolls the front list until [f] is built and visible.
  Future<void> reveal(WidgetTester t, Finder f) async {
    final list = find.byType(Scrollable).last;
    await t.drag(list, const Offset(0, 5000));
    await t.pumpAndSettle();
    for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
      await t.drag(list, const Offset(0, -120));
      await t.pumpAndSettle();
    }
    await t.ensureVisible(f);
    await t.pumpAndSettle();
  }

  for (final dark in [false, true]) {
    for (final lang in AppLang.values) {
      testWidgets(
          '320 wide, text x2, long names, $lang${dark ? ', dark' : ''}: no overflow',
          (t) async {
        appLang = lang;
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(t.view.reset);
        addTearDown(t.platformDispatcher.clearAllTestValues);
        final b = backend()..signInAs(SeedIds.owner2);
        b.notices.clear();
        b.accounts[SeedIds.mason] = b.accounts[SeedIds.mason]!.copyWith(
            displayName:
                'Нұрсұлтан-Әбілқайырұлы-Сейітжаппарұлы-Мұхамедқалиұлы Ақжолтайбеков');
        const kk =
            'Қазақстан Республикасының Алматы облысындағы үйдің шатырына '
            'қатысты өте ұзақ пікір, баспалдақтары тым тік және терезелері '
            'кішкентай болып көрінеді. ';
        const unbroken =
            'Ақжолтайбековтардыңшатырыныңбаспалдақтарыныңтерезелерініңесіктерінің';
        for (final k in [
          NoticeKind.postCommented,
          NoticeKind.commentReplied,
          NoticeKind.postLiked,
          NoticeKind.commentHelpful,
          NoticeKind.postReused,
        ]) {
          b.clock.advance(const Duration(minutes: 1));
          b.notice(SeedIds.owner2, k, RefType.post, 'post_erlan',
              title: '$unbroken $kk',
              actorId: SeedIds.mason,
              commentId: k == NoticeKind.postLiked ? '' : 'c1',
              text: k == NoticeKind.postLiked ? '' : '$unbroken ${kk * 3}');
        }
        b.notice(SeedIds.owner2, NoticeKind.accountRestricted, RefType.account,
            SeedIds.owner2,
            title: unbroken);
        b.notice(SeedIds.owner2, NoticeKind.contentRemoved, RefType.post,
            'post_erlan',
            title: kk);
        b.notice(SeedIds.owner2, NoticeKind.appealAnswered, RefType.appeal,
            'ap1',
            title: kk);
        await pump(t, b, home: const NoticesPage(), dark: dark);
        expect(t.takeException(), isNull, reason: 'centre');
        for (final g in NoticeGroup.values) {
          await reveal(t, find.byKey(Key('notice-group-${g.name}')));
          expect(t.takeException(), isNull, reason: 'centre ${g.name}');
          await t.tap(find.byKey(Key('notice-group-${g.name}')));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '${g.name} list');
          for (final n
              in b.notices.values.where((n) => noticeGroup(n.kind) == g)) {
            await reveal(t, find.byKey(Key('notice-${n.id}')));
            expect(t.takeException(), isNull, reason: '${n.kind} row');
            await t.tap(find.byKey(Key('notice-${n.id}')));
            await t.pumpAndSettle();
            await t.drag(find.byType(Scrollable).last, const Offset(0, -3000));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull, reason: '${n.kind} detail');
            await t.pageBack();
            await t.pumpAndSettle();
          }
          await t.pageBack();
          await t.pumpAndSettle();
        }
      });
    }
  }
}
