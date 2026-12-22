// ignore_for_file: cascade_invocations
// Probe 6 for the notifications message centre and the shared code it
// changed: blockAccount / reportOrBlock / closeOwnRoute and the comment
// sheet, from a pushed house and from a house that is the app's first
// page, for owner and visitor; offline and forbidden answers on every
// notices page; and the semantics of the bell, Retry and Helpful.
import 'package:yusal/features/shared/ui/toast.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show SemanticsNode;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/notices/page.dart';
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

/// A mock whose calls can fail with a chosen code, and that records blocks.
class Probe6 extends MockBackend {
  Probe6()
      : super(
            clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
            latency: Duration.zero,
            autoReviewDelay: Duration.zero);

  String? failNotices;
  String? failNotice;
  String? failMarkAll;
  String? failComment;
  String? failPost;
  final failAccounts = <String>{};
  final blockedIds = <(String?, String)>[];
  final reported = <(String?, String)>[];

  @override
  Future<List<AppNotification>> notifications() => failNotices != null
      ? Future.error(ApiFailure(failNotices!))
      : super.notifications();

  @override
  Future<AppNotification> notification(String id) => failNotice != null
      ? Future.error(ApiFailure(failNotice!))
      : super.notification(id);

  @override
  Future<void> markAllRead() => failMarkAll != null
      ? Future.error(ApiFailure(failMarkAll!))
      : super.markAllRead();

  @override
  Future<PostComment> comment(String postId, String text,
          {int? rating, String? topic, String? room, String? parentId}) =>
      failComment != null
          ? Future.error(ApiFailure(failComment!))
          : super.comment(postId, text,
              rating: rating, topic: topic, room: room, parentId: parentId);

  @override
  Future<HousePost?> post(String id) =>
      failPost != null ? Future.error(ApiFailure(failPost!)) : super.post(id);

  @override
  Future<Account?> account(String id) => failAccounts.contains(id)
      ? Future.error(const ApiFailure(ApiCodes.network))
      : super.account(id);

  @override
  Future<void> block(String accountId) {
    blockedIds.add((currentId, accountId));
    return super.block(accountId);
  }

  @override
  Future<void> report(ReportTarget target, String targetId, String reason) {
    reported.add((currentId, targetId));
    return super.report(target, targetId, reason);
  }
}

Probe6 backend([String? who = SeedIds.owner2]) {
  final b = Probe6()..signInAs(who);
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
  t.view.physicalSize = const Size(1200, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(TestScope(
      repos: b,
      store: ProjectStore(fileSystem: MemoryFiles()),
      child: MaterialApp(
          navigatorKey: nav, theme: buildTheme(Tokens.light), home: home)));
  await t.pumpAndSettle();
}

Future<void> openHouse(WidgetTester t, String postId) async {
  unawaited(nav.currentState!
      .push(MaterialPageRoute<void>(builder: (_) => PostPage(postId: postId))));
  await t.pumpAndSettle();
}

Future<void> menu(WidgetTester t, String item) async {
  await t.tap(find.byTooltip('More'));
  await t.pumpAndSettle();
  await t.tap(find.text(item).last);
  await t.pumpAndSettle();
}

Future<void> openCentre(WidgetTester t) async {
  await t.tap(find.byKey(const Key('notices-button')));
  await t.pumpAndSettle();
}

String like(MockBackend b, {String who = SeedIds.owner2}) {
  b.notice(who, NoticeKind.postLiked, RefType.post, 'post_erlan',
      title: 'Erlan house', actorId: SeedIds.mason);
  return b.notices.keys.last;
}

/// post_erlan belongs to the electrician; cmt6 on it is the mason's.
const _house = 'post_erlan';
const _masonComment = 'cmt6';

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
    SharedPreferences.setMockInitialValues({});
  });

  group('house menu: block', () {
    testWidgets('author lookup offline: no uncaught error, the house stays',
        (t) async {
      final b = backend()..failAccounts.add(SeedIds.electrician);
      await pump(t, b, home: const PostPage(postId: _house));
      expect(t.takeException(), isNull);
      // The menu's block awaits accountProvider(...).future unguarded.
      await menu(t, 'Block the author');
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(PostPage), findsOneWidget);
    });

    testWidgets('visitor, the house as the first page: blocked, no error',
        (t) async {
      final b = backend();
      await pump(t, b, home: const PostPage(postId: _house));
      await menu(t, 'Block the author');
      await t.tap(find.text('Block').last);
      await t.pumpAndSettle();
      expect(b.blockedIds, [(SeedIds.owner2, SeedIds.electrician)]);
      expect(t.takeException(), isNull);
      // The first page gives way to the app: the blocked author's house
      // is not left on screen.
      expect(find.byType(PostPage), findsNothing,
          reason: "the blocked author's house is still shown");
    });

    testWidgets('signed out, then signing in as the author: no self-block',
        (t) async {
      final b = backend(null);
      await pump(t, b);
      await openHouse(t, _house);
      await menu(t, 'Block the author');
      // The login page: the author themself signs in.
      b.signInAs(SeedIds.electrician);
      await t.pumpAndSettle();
      if (find.text('Block').evaluate().isEmpty &&
          nav.currentState!.canPop()) {
        nav.currentState!.pop(true);
        await t.pumpAndSettle();
      }
      if (find.text('Block').evaluate().isNotEmpty) {
        await t.tap(find.text('Block').last);
        await t.pumpAndSettle();
      }
      expect(b.blockedIds.where((e) => e.$1 == e.$2), isEmpty,
          reason: 'the author was offered, and sent, a block of themself');
      expect(t.takeException(), isNull);
    });
  });

  group('house menu: hide (owner)', () {
    testWidgets('pushed house: hidden and closed, back on the host',
        (t) async {
      final b = backend(SeedIds.electrician);
      await pump(t, b);
      await openHouse(t, _house);
      await menu(t, 'Hide');
      await t.tap(find.text('Hide').last);
      await t.pumpAndSettle();
      expect(b.posts[_house]!.status, PostStatus.hidden);
      expect(find.byType(PostPage), findsNothing);
      expect(find.byKey(const Key('notices-button')), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('the house as the first page: hidden, and it says so',
        (t) async {
      final b = backend(SeedIds.electrician);
      await pump(t, b, home: const PostPage(postId: _house));
      await menu(t, 'Hide');
      await t.tap(find.text('Hide').last);
      await t.pumpAndSettle();
      expect(b.posts[_house]!.status, PostStatus.hidden);
      expect(t.takeException(), isNull);
      // The first page gives way to the app.
      expect(find.byType(PostPage), findsNothing,
          reason: 'hiding from the first page gives no sign it worked');
    });

    testWidgets('account switch to a visitor with the house open: no error', (t) async {
      // A visitor cannot hide: the backend says forbidden if asked.
      final b = backend(SeedIds.electrician);
      await pump(t, b);
      await openHouse(t, _house);
      b.signInAs(SeedIds.mason); // the session changed under the menu
      await t.pumpAndSettle();
      expect(find.byType(PostPage), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('comment report or block', () {
    testWidgets('block the commenter from a pushed house: house stays',
        (t) async {
      final b = backend();
      await pump(t, b);
      await openHouse(t, _house);
      final btn = find.byKey(const Key('critique-report-$_masonComment'));
      await t.scrollUntilVisible(btn, 300,
          scrollable: find.byType(Scrollable).first);
      await t.tap(btn);
      await t.pumpAndSettle();
      await t.tap(find.text('Block this person'));
      await t.pumpAndSettle();
      await t.tap(find.text('Block').last);
      await t.pumpAndSettle();
      expect(b.blockedIds, [(SeedIds.owner2, SeedIds.mason)]);
      expect(find.byType(PostPage), findsOneWidget,
          reason: 'blocking a commenter closed the whole house');
      expect(find.byKey(const Key('critique-report-$_masonComment')),
          findsNothing,
          reason: "the blocked commenter's comment is still shown");
      expect(t.takeException(), isNull);
    });

    testWidgets('commenter lookup offline: the block does not say "Deleted user"',
        (t) async {
      final b = backend()..failAccounts.add(SeedIds.mason);
      await pump(t, b, home: const PostPage(postId: _house));
      final btn = find.byKey(const Key('critique-report-$_masonComment'));
      await t.scrollUntilVisible(btn, 300,
          scrollable: find.byType(Scrollable).first);
      // Until the author is known there is nobody to name: the button
      // waits instead of offering to block a "Deleted user".
      expect(t.widget<IconButton>(btn).onPressed, isNull);
      await t.tap(btn, warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.text('Deleted user'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('report the commenter from the first page', (t) async {
      final b = backend();
      await pump(t, b, home: const PostPage(postId: _house));
      final btn = find.byKey(const Key('critique-report-$_masonComment'));
      await t.scrollUntilVisible(btn, 300,
          scrollable: find.byType(Scrollable).first);
      await t.tap(btn);
      await t.pumpAndSettle();
      await t.tap(find.text('Report'));
      await t.pumpAndSettle();
      await t.tap(find.byType(ListTile).first);
      await t.pumpAndSettle();
      expect(b.reported, [(SeedIds.owner2, _masonComment)]);
      expect(find.byType(PostPage), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('comment sheet', () {
    Future<void> send(WidgetTester t, String text) async {
      await t.tap(find.byKey(const Key('post-comment')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('critique-text')), text);
      await t.tap(find.byKey(const Key('critique-send')));
      await t.pumpAndSettle();
    }

    testWidgets('from the first page: sent, the sheet closes, house stays',
        (t) async {
      final b = backend(SeedIds.mason);
      await pump(t, b, home: const PostPage(postId: _house));
      await send(t, 'Nice porch');
      expect(find.byKey(const Key('critique-text')), findsNothing);
      expect(find.byType(PostPage), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('restricted account: says why, the sheet keeps the text',
        (t) async {
      final b = backend(SeedIds.mason)..failComment = ApiCodes.restricted;
      await pump(t, b);
      await openHouse(t, _house);
      await send(t, 'Nice porch');
      expect(find.byKey(const Key('critique-text')), findsOneWidget);
      expect(find.text('Nice porch'), findsOneWidget);
      expect(find.byType(ToastPill), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('forbidden: says why, the house stays', (t) async {
      final b = backend(SeedIds.mason)..failComment = ApiCodes.forbidden;
      await pump(t, b, home: const PostPage(postId: _house));
      await send(t, 'Nice porch');
      expect(find.byType(ToastPill), findsOneWidget);
      expect(find.byType(PostPage), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a push opens a notice while it sends: the sheet closes '
        'under it, the notice stays on top', (t) async {
      final b = backend(SeedIds.mason);
      final id = like(b, who: SeedIds.mason);
      await pump(t, b, home: const PostPage(postId: _house));
      await t.tap(find.byKey(const Key('post-comment')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('critique-text')), 'Nice porch');
      final gate = Completer<void>();
      b.failComment = null;
      // Open the notice in the same frame as the send.
      await t.tap(find.byKey(const Key('critique-send')));
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      gate.complete();
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      expect(ModalRoute.of(t.element(find.byType(NoticeDetailPage)))!.isCurrent,
          isTrue);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.byType(PostPage), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('offline and forbidden on the notices pages', () {
    for (final code in [ApiCodes.network, ApiCodes.forbidden]) {
      testWidgets('$code: the centre says so, Retry loads once it can',
          (t) async {
        final b = backend()..failNotices = code;
        like(b);
        await pump(t, b);
        expect(t.takeException(), isNull);
        await openCentre(t);
        expect(find.byType(NoticesPage), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);
        expect(find.byKey(const Key('notice-group-interactions')), findsNothing);
        b.failNotices = null;
        await t.tap(find.text('Retry'));
        await t.pumpAndSettle();
        expect(find.byKey(const Key('notice-group-interactions')), findsOneWidget);
        expect(t.takeException(), isNull);
      });

      testWidgets('$code: a group page opened offline says so', (t) async {
        final b = backend();
        like(b);
        await pump(t, b);
        await openCentre(t);
        b.failNotices = code;
        await t.tap(find.byKey(const Key('notice-group-interactions')));
        await t.pumpAndSettle();
        expect(find.byType(NoticesPage), findsOneWidget);
        expect(t.takeException(), isNull);
        // Data on screen stays or an error with Retry: never blank.
        expect(
            find.byKey(Key('notice-${b.notices.keys.last}')).evaluate().isNotEmpty ||
                find.text('Retry').evaluate().isNotEmpty,
            isTrue);
      });

      testWidgets('$code: the detail says so; Retry has a button label',
          (t) async {
        final b = backend()..failNotice = code;
        final id = like(b);
        final s = t.ensureSemantics();
        await pump(t, b);
        unawaited(openPush(nav.currentContext!, {'notice_id': id}));
        await t.pumpAndSettle();
        final retry = find.byKey(const Key('notice-detail-retry'));
        expect(retry, findsOneWidget);
        expect(
            t.getSemantics(retry),
            isSemantics(
                label: 'Retry', isButton: true, hasTapAction: true,
                isEnabled: true));
        b.failNotice = null;
        await t.tap(retry);
        await t.pumpAndSettle();
        expect(find.byKey(const Key('notice-detail-text')), findsOneWidget);
        expect(b.notices[id]!.read, isTrue);
        expect(t.takeException(), isNull);
        s.dispose();
      });

      testWidgets('$code: mark all read says so; dots and button stay',
          (t) async {
        final b = backend()..failMarkAll = code;
        like(b);
        await pump(t, b);
        await openCentre(t);
        await t.tap(find.byKey(const Key('notices-read-all')));
        await t.pumpAndSettle();
        expect(find.byType(ToastPill), findsOneWidget);
        expect(
            t
                .widget<IconButton>(find.byKey(const Key('notices-read-all')))
                .onPressed,
            isNotNull);
        expect(b.notices.values.every((n) => !n.read), isTrue);
        expect(t.takeException(), isNull);
      });

      testWidgets('$code: "Open the house" from a notice, house fails',
          (t) async {
        final b = backend();
        final id = like(b);
        await pump(t, b);
        unawaited(openPush(nav.currentContext!, {'notice_id': id}));
        await t.pumpAndSettle();
        b.failPost = code;
        await t.tap(find.byKey(const Key('notice-detail-open')));
        await t.pumpAndSettle();
        expect(find.byType(PostPage), findsOneWidget);
        expect(t.takeException(), isNull);
        // Back returns to the notice, whole.
        nav.currentState!.pop();
        await t.pumpAndSettle();
        expect(find.byKey(const Key('notice-detail-text')), findsOneWidget);
      });
    }

    testWidgets('pull to refresh offline keeps the groups and says why',
        (t) async {
      final b = backend();
      like(b);
      await pump(t, b);
      await openCentre(t);
      b.failNotices = ApiCodes.network;
      await t.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('notice-group-interactions')), findsOneWidget);
      expect(find.byType(ToastPill), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('the bell offline: no badge, still opens, no error',
        (t) async {
      final b = backend()..failNotices = ApiCodes.network;
      like(b);
      final s = t.ensureSemantics();
      await pump(t, b);
      final bell = find.byKey(const Key('notices-button'));
      expect(t.getSemantics(bell),
          isSemantics(isButton: true, hasTapAction: true));
      expect(t.getSemantics(bell), isSemantics(tooltip: 'Notifications'));
      await t.tap(bell);
      await t.pumpAndSettle();
      expect(find.byType(NoticesPage), findsOneWidget);
      expect(t.takeException(), isNull);
      s.dispose();
    });
  });

  group('semantics', () {
    testWidgets('the Helpful mark is read out on the comment', (t) async {
      final b = backend();
      b.commentsById[_masonComment] =
          b.commentsById[_masonComment]!.copyWith(helpful: true);
      final s = t.ensureSemantics();
      await pump(t, b, home: const PostPage(postId: _house));
      final pill = find.byKey(const Key('critique-helpful-$_masonComment'));
      await t.scrollUntilVisible(pill, 300,
          scrollable: find.byType(Scrollable).first);
      expect(find.bySemanticsLabel(RegExp('Helpful')), findsWidgets);
      s.dispose();
    });

    testWidgets('the bell with unread reads the count and its name',
        (t) async {
      final b = backend();
      like(b);
      like(b);
      final s = t.ensureSemantics();
      await pump(t, b);
      final node = t.getSemantics(find.byKey(const Key('notices-button')));
      final all = <String>[];
      void walk(SemanticsNode n) {
        all..add(n.label)..add(n.tooltip);
        n.visitChildren((c) {
          walk(c);
          return true;
        });
      }

      walk(node);
      final text = all.join(' | ');
      expect(text, contains('2 unread'));
      expect(text, contains('Notifications'));
      s.dispose();
    });
  });

  group('the app as a whole', () {
    testWidgets('a pushed notice -> open the comment -> block its author '
        '-> back: the notice, no errors', (t) async {
      final b = backend();
      b.notice(SeedIds.owner2, NoticeKind.commentReplied, RefType.post, _house,
          title: 'Erlan house',
          actorId: SeedIds.mason,
          commentId: _masonComment,
          text: 'Reply');
      final id = b.notices.keys.last;
      t.view.physicalSize = const Size(1200, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
          testApp(b, store: ProjectStore(fileSystem: MemoryFiles())));
      await t.pumpAndSettle();
      unawaited(openPush(appNavigator.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('notice-detail-open')));
      await t.pumpAndSettle();
      final btn = find.byKey(const Key('critique-report-$_masonComment'));
      expect(btn, findsOneWidget);
      await t.tap(btn);
      await t.pumpAndSettle();
      await t.tap(find.text('Block this person'));
      await t.pumpAndSettle();
      await t.tap(find.text('Block').last);
      await t.pumpAndSettle();
      expect(find.byType(PostPage), findsOneWidget);
      appNavigator.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });
}
