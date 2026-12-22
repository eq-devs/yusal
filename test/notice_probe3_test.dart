// ignore_for_file: cascade_invocations
// Probe 3 for the notifications message centre: language and account
// switches with pages open, failing or silent backends (mark read, comment
// authors, my appeals), cold-start pushes, removed demands and profiles, a
// long group, and every detail kind at 320 wide with text x2.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/notices/repository/notice_repository.dart';
import 'package:yusal/features/shared/model/admin_models.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'support/notices_button.dart';
import 'support/mock/mock_backend.dart';
import 'support/mock/mock_clock.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';

/// A mock whose calls can be made to fail or never answer.
class Flaky extends MockBackend {
  Flaky()
      : super(
            clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
            latency: Duration.zero,
            autoReviewDelay: Duration.zero);

  bool failMarkRead = false;
  bool failAccount = false;
  bool hangAccount = false;
  bool failAppeals = false;
  final filed = <(String, String)>[];

  @override
  Future<void> markRead(String id) => failMarkRead
      ? Future.error(const ApiFailure(ApiCodes.network))
      : super.markRead(id);

  @override
  Future<void> markAllRead() => failMarkRead
      ? Future.error(const ApiFailure(ApiCodes.network))
      : super.markAllRead();

  @override
  Future<Account?> account(String id) {
    if (hangAccount) return Completer<Account?>().future;
    if (failAccount) return Future.error(const ApiFailure(ApiCodes.network));
    return super.account(id);
  }

  @override
  Future<List<Appeal>> myAppeals() => failAppeals
      ? Future.error(const ApiFailure(ApiCodes.network))
      : super.myAppeals();

  @override
  Future<Appeal> fileAppeal(String target, String targetId, String text) {
    filed.add((target, targetId));
    return super.fileAppeal(target, targetId, text);
  }
}

Flaky backend([String? who = SeedIds.owner2]) {
  final b = Flaky()..signInAs(who);
  b.notices.clear();
  return b;
}

final nav = GlobalKey<NavigatorState>();

class _Host extends StatelessWidget {
  const _Host();
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(actions: const [NoticesButton()]), body: const SizedBox());
}

Future<void> pump(WidgetTester t, MockBackend b,
    {Widget home = const _Host()}) async {
  await t.pumpWidget(TestScope(
      repos: b,
      store: ProjectStore(fileSystem: MemoryFiles()),
      child: MaterialApp(
          navigatorKey: nav,
          theme: buildTheme(Tokens.light),
          home: home)));
  await t.pumpAndSettle();
}

Future<void> app(WidgetTester t, MockBackend b) async {
  await t.pumpWidget(testApp(b, store: ProjectStore(fileSystem: MemoryFiles())));
  await t.pumpAndSettle();
}

double screenH(WidgetTester t) =>
    t.view.physicalSize.height / t.view.devicePixelRatio;

String _bell(WidgetTester t) {
  final badge = t.widget<Badge>(find.descendant(
      of: find.byKey(const Key('notices-button')),
      matching: find.byType(Badge)));
  return badge.isLabelVisible ? (badge.label! as Text).data! : '0';
}

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('language switch with the detail open: headline and buttons follow',
      (t) async {
    final b = backend();
    b.notice(SeedIds.owner2, NoticeKind.contentRemoved, RefType.post,
        'post_erlan',
        title: 'Erlan house');
    final id = b.notices.keys.single;
    await app(t, b);
    unawaited(appNavigator.currentState!
        .push(MaterialPageRoute<void>(builder: (_) => NoticeDetailPage(noticeId: id))));
    await t.pumpAndSettle();
    expect(find.text('Appeal'), findsOneWidget);
    expect(find.text('Notification'), findsWidgets);
    ProviderScope.containerOf(t.element(find.byType(HouseApp)))
        .read(settingsProvider.notifier)
        .setLang(AppLang.ru);
    await t.pumpAndSettle();
    expect(find.text('Обжаловать'), findsOneWidget);
    expect(find.text('Уведомление'), findsWidgets);
    expect(
        t.widget<Text>(find.byKey(const Key('notice-detail-text'))).data,
        contains('«Erlan house»'));
    expect(find.text('Appeal'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a comment notice whose house was deleted entirely', (t) async {
    final b = backend();
    b.notice(SeedIds.owner2, NoticeKind.postCommented, RefType.post,
        'post_vanished',
        title: 'Vanished',
        actorId: SeedIds.mason,
        commentId: 'c_gone',
        text: 'Nice roof');
    await pump(t, b, home: NoticeDetailPage(noticeId: b.notices.keys.single));
    expect(find.text('Nice roof'), findsOneWidget);
    await t.tap(find.byKey(const Key('notice-detail-open')));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
    expect(find.byType(PostPage), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('account switch with the message centre open shows no old notices',
      (t) async {
    final b = backend();
    b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post, 'post_erlan',
        actorId: SeedIds.team, title: 'Old account house');
    b.notice(SeedIds.mason, NoticeKind.postCommented, RefType.post,
        'post_erlan',
        actorId: SeedIds.team, commentId: 'c1', text: 'For mason only');
    await pump(t, b);
    await t.tap(find.byKey(const Key('notices-button')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notice-group-interactions')));
    await t.pumpAndSettle();
    expect(find.textContaining('liked your house'), findsOneWidget);
    await b.signOut();
    await t.pumpAndSettle();
    b.signInAs(SeedIds.mason);
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 200));
    await t.pumpAndSettle();
    expect(find.textContaining('liked your house'), findsNothing,
        reason: "the old account's notice is still listed");
    await t.tap(find.byKey(const Key('notice-group-all')));
    await t.pumpAndSettle();
    expect(find.textContaining('For mason only'), findsOneWidget);
    expect(find.textContaining('liked your house'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(_bell(t), '1');
    expect(t.takeException(), isNull);
  });

  testWidgets('account switch with a detail open: the old notice goes',
      (t) async {
    final b = backend();
    b.notice(SeedIds.owner2, NoticeKind.contentRemoved, RefType.post,
        'post_erlan',
        title: 'Secret house');
    final id = b.notices.keys.single;
    await app(t, b);
    unawaited(appNavigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => NoticeDetailPage(noticeId: id))));
    await t.pumpAndSettle();
    expect(find.textContaining('Secret house'), findsWidgets);
    // The session ends (signed out elsewhere, or the token ran out) and
    // someone else signs in while the page is in front.
    await b.signOut();
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage), findsOneWidget);
    expect(find.textContaining('Secret house'), findsNothing,
        reason: 'signed out, the page still shows the notice');
    expect(find.text('Sign in to see your notifications'), findsOneWidget,
        reason: 'signed out, the page still shows the notice');
    b.signInAs(SeedIds.mason);
    await t.pumpAndSettle();
    expect(find.textContaining('Secret house'), findsNothing);
    expect(find.byKey(const Key('notice-detail-appeal')), findsNothing);
    expect(b.notices[id]!.read, isTrue, reason: 'read by owner2 when opened');
    expect(t.takeException(), isNull);
  });

  testWidgets('account switch under a covering page: the old notice goes',
      (t) async {
    final b = backend();
    b.notice(SeedIds.owner2, NoticeKind.contentRemoved, RefType.post,
        'post_erlan',
        title: 'Secret house');
    final id = b.notices.keys.single;
    await pump(t, b, home: NoticeDetailPage(noticeId: id));
    unawaited(nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('settings')))));
    await t.pumpAndSettle();
    await b.signOut();
    b.signInAs(SeedIds.mason);
    nav.currentState!.pop();
    await t.pumpAndSettle();
    expect(find.textContaining('Secret house'), findsNothing);
    expect(find.text('This notification is gone'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets("a push for another account's notice: gone, and left unread",
      (t) async {
    final b = backend();
    b.notice(SeedIds.mason, NoticeKind.postLiked, RefType.post, 'post_erlan',
        title: 'Mason house');
    final id = b.notices.keys.single;
    await pump(t, b);
    openPush(nav.currentContext!, {'notice_id': id});
    await t.pumpAndSettle();
    expect(find.text('This notification is gone'), findsOneWidget);
    expect(find.textContaining('Mason house'), findsNothing);
    expect(b.notices[id]!.read, isFalse);
    expect(t.takeException(), isNull);
  });

  group('mark read fails', () {
    testWidgets('opening a notice: detail shows, list stays unread',
        (t) async {
      final b = backend()..failMarkRead = true;
      b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post,
          'post_erlan',
          actorId: SeedIds.team);
      final id = b.notices.keys.single;
      await pump(t, b);
      await t.tap(find.byKey(const Key('notices-button')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('notice-group-interactions')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(Key('notice-$id')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('notice-detail-text')), findsOneWidget);
      expect(t.takeException(), isNull);
      Navigator.of(t.element(find.byType(NoticeSheet))).pop();
      await t.pumpAndSettle();
      expect(find.byKey(Key('notice-unread-$id')), findsOneWidget,
          reason: 'the server still has it unread');
      await t.pageBack();
      await t.pumpAndSettle();
      expect(_bell(t), '1');
    });

    testWidgets('mark all: button stays on, dots stay', (t) async {
      final b = backend()..failMarkRead = true;
      for (var i = 0; i < 2; i++) {
        b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post,
            'post_erlan');
      }
      await pump(t, b, home: const NoticesPage());
      await t.tap(find.byKey(const Key('notices-read-all')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(
          t.widget<IconButton>(find.byKey(const Key('notices-read-all')))
              .onPressed,
          isNotNull);
      expect(find.text('All marked read'), findsNothing);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
    });
  });

  testWidgets('cold-start push signed out, then sign-in opens the notice',
      (t) async {
    final b = backend();
    b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post, 'post_erlan',
        actorId: SeedIds.team, title: 'Cold house');
    final id = b.notices.keys.single;
    b.signInAs(null);
    await pump(t, b);
    unawaited(openPush(nav.currentContext!, {'notice_id': id}));
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage), findsNothing);
    // The login page: the person signs in, and it closes with success.
    b.signInAs(SeedIds.owner2);
    await t.pumpAndSettle();
    if (find.byType(NoticeDetailPage).evaluate().isEmpty) {
      nav.currentState!.pop(true);
      await t.pumpAndSettle();
    }
    expect(find.byType(NoticeDetailPage), findsOneWidget);
    expect(find.text('This notification is gone'), findsNothing);
    expect(find.textContaining('Cold house'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('200 notices in one group scroll to the last without errors',
      (t) async {
    final b = backend();
    for (var i = 0; i < 200; i++) {
      b.clock.advance(const Duration(minutes: 1));
      b.notice(SeedIds.owner2, NoticeKind.postCommented, RefType.post,
          'post_erlan',
          actorId: SeedIds.mason, commentId: 'c$i', text: 'comment number $i');
    }
    await pump(t, b, home: const NoticesPage(group: NoticeGroup.comments));
    expect(find.text('comment number 199'), findsOneWidget);
    final list = find.byType(Scrollable).last;
    for (var i = 0; i < 40 && find.text('comment number 0').evaluate().isEmpty; i++) {
      await t.fling(list, const Offset(0, -2000), 5000);
      await t.pumpAndSettle();
    }
    expect(find.text('comment number 0'), findsOneWidget);
    await t.tap(find.text('comment number 0'));
    await t.pumpAndSettle();
    expect(find.byType(NoticeSheet), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  Future<(Flaky, String)> deepComment() async {
    final b = backend(null);
    final owner = b.posts['post_erlan']!.ownerId;
    b.signInAs(SeedIds.mason);
    final c = await b.comment('post_erlan', 'Target comment far down');
    for (final who in [SeedIds.owner2, SeedIds.team, SeedIds.roofTeam]) {
      if (who == owner) continue;
      b.signInAs(who);
      for (var i = 0; i < 3; i++) {
        b.clock.advance(const Duration(minutes: 1));
        await b.comment('post_erlan', 'Filler $who $i\n${'line\n' * 4}');
      }
    }
    b.signInAs(owner);
    final n = b.notices.values.firstWhere(
        (n) => n.accountId == owner && n.commentId == c.id);
    return (b, n.id);
  }

  for (final mode in ['fails', 'never answers']) {
    testWidgets('comment focus when the author lookup $mode', (t) async {
      final (b, id) = await deepComment();
      if (mode == 'fails') {
        b.failAccount = true;
      } else {
        b.hangAccount = true;
      }
      await pump(t, b, home: NoticeDetailPage(noticeId: id));
      await t.tap(find.byKey(const Key('notice-detail-open')));
      // Skeletons shimmer while an author never answers: no settling.
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 500));
      }
      final marked = find.byWidgetPredicate(
          (w) => w is DecoratedBox && w.key is GlobalKey);
      expect(marked, findsOneWidget, reason: 'the comment is marked');
      final box = t.getRect(marked);
      expect(box.top, inInclusiveRange(0, screenH(t)),
          reason: 'the marked comment should be scrolled to');
      expect(find.text('Target comment far down'), findsOneWidget,
          reason: 'the marked comment should be readable');
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('myAppeals failing leaves the appeal button usable', (t) async {
    final b = backend()..failAppeals = true;
    b.notice(SeedIds.owner2, NoticeKind.accountRestricted, RefType.account,
        SeedIds.owner2,
        title: 'contact');
    await pump(t, b, home: NoticeDetailPage(noticeId: b.notices.keys.single));
    final btn = find.byKey(const Key('notice-detail-appeal'));
    expect(t.widget<FilledButton>(btn).onPressed, isNotNull);
    expect(find.text('Appeal'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final rt in [RefType.demand, RefType.profile]) {
    testWidgets('contentRemoved for a ${rt.name}: text, buttons, appeal target',
        (t) async {
      final b = backend();
      b.notice(SeedIds.owner2, NoticeKind.contentRemoved, rt, '${rt.name}_1',
          title: 'Old ${rt.name}');
      await pump(t, b, home: NoticeDetailPage(noticeId: b.notices.keys.single));
      final text =
          t.widget<Text>(find.byKey(const Key('notice-detail-text'))).data!;
      expect(text, contains('Old ${rt.name}'));
      expect(text, contains('appeal'));
      expect(find.byKey(const Key('notice-detail-open')), findsNothing);
      await t.tap(find.byKey(const Key('notice-detail-appeal')));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'It was fine');
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(b.filed, [(rt.name, '${rt.name}_1')]);
      expect(t.takeException(), isNull);
    });

    testWidgets('contentRemoved for a ${rt.name} with no title reads whole',
        (t) async {
      final b = backend();
      b.notice(SeedIds.owner2, NoticeKind.contentRemoved, rt, '${rt.name}_1');
      for (final lang in AppLang.values) {
        appLang = lang;
        await pump(t, b,
            home: NoticeDetailPage(
                key: ValueKey(lang), noticeId: b.notices.keys.single));
        final text =
            t.widget<Text>(find.byKey(const Key('notice-detail-text'))).data!;
        expect(text, isNot(startsWith(' ')),
            reason: '$lang headline has no subject: "$text"');
        expect(text, isNot(contains('  ')), reason: '$lang: "$text"');
      }
    });
  }

  for (final lang in AppLang.values) {
    testWidgets('every detail kind at 320 wide, text x2, $lang', (t) async {
      appLang = lang;
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      final b = backend();
      const long = 'Ақжолтайбековтардыңшатырыныңбаспалдақтарыныңтерезелері '
          'Қазақстан Республикасының Алматы облысындағы үй';
      final cases = <(NoticeKind, RefType, String)>[
        for (final k in shownNotices)
          (
            k,
            switch (k) {
              NoticeKind.accountRestricted ||
              NoticeKind.accountRestored =>
                RefType.account,
              NoticeKind.appealAnswered => RefType.appeal,
              NoticeKind.reportResolved => RefType.report,
              _ => RefType.post,
            },
            ''
          ),
        (NoticeKind.contentRemoved, RefType.post, 'c1'),
        (NoticeKind.contentRemoved, RefType.demand, ''),
        (NoticeKind.contentRemoved, RefType.profile, ''),
        (NoticeKind.unknown, RefType.demand, ''),
      ];
      for (final (k, rt, cid) in cases) {
        final commentId = cid.isNotEmpty ||
                const {
                  NoticeKind.postCommented,
                  NoticeKind.commentReplied,
                  NoticeKind.commentHelpful
                }.contains(k)
            ? 'c1'
            : '';
        b.notice(SeedIds.owner2, k, rt,
            rt == RefType.account ? SeedIds.owner2 : 'post_erlan',
            title: k == NoticeKind.accountRestricted ? 'contact' : long,
            actorId: SeedIds.mason,
            commentId: commentId,
            text: commentId.isEmpty ? '' : '$long $long $long');
      }
      for (final id in b.notices.keys) {
        await pump(t, b,
            home: NoticeDetailPage(key: ValueKey(id), noticeId: id));
        final n = b.notices[id]!;
        expect(t.takeException(), isNull,
            reason: '${n.kind}/${n.refType.name}/${n.commentId}');
        await t.drag(find.byType(Scrollable).first, const Offset(0, -3000));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull,
            reason: '${n.kind}/${n.refType.name} scrolled');
      }
    });
  }
}
