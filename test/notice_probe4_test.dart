// ignore_for_file: cascade_invocations
// Probe 4 for the notifications message centre: pushes that land while a
// send or hide is in flight, pushes over dialogs and sheets, back and
// refresh during loading, rapid bell taps, deleted / hidden / blocked
// targets, reply threads, accessibility, very long text in every language
// and an unknown kind arriving through the push service.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/push/push_setup.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'push_setup_test.dart' show FakeMessaging;
import 'storage_test.dart' show MemoryFiles;
import 'support/notices_button.dart';
import 'support/mock/mock_backend.dart';
import 'support/mock/mock_clock.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';

/// A mock whose comment, hide and notice calls can be held open.
class Gated extends MockBackend {
  Gated()
      : super(
            clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
            latency: Duration.zero,
            autoReviewDelay: Duration.zero);

  Completer<void>? gate;
  Completer<void>? noticeGate;

  @override
  Future<PostComment> comment(String postId, String text,
      {int? rating, String? topic, String? room, String? parentId}) async {
    if (gate case final g?) await g.future;
    return super.comment(postId, text,
        rating: rating, topic: topic, room: room, parentId: parentId);
  }

  @override
  Future<void> hidePost(String id) async {
    if (gate case final g?) await g.future;
    return super.hidePost(id);
  }

  @override
  Future<AppNotification> notification(String id) async {
    if (noticeGate case final g?) await g.future;
    return super.notification(id);
  }
}

Gated backend([String? who = SeedIds.owner2]) {
  final b = Gated()..signInAs(who);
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
          navigatorKey: nav, theme: buildTheme(Tokens.light), home: home)));
  await t.pumpAndSettle();
}

/// A like on Erlan's house for [who]; its id.
String like(MockBackend b, String who) {
  b.notice(who, NoticeKind.postLiked, RefType.post, 'post_erlan',
      title: 'Erlan house', actorId: SeedIds.mason);
  return b.notices.keys.last;
}

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
    SharedPreferences.setMockInitialValues({});
  });

  group('a push lands while something is in flight', () {
    testWidgets('hiding my house: the pushed notice is not the page popped',
        (t) async {
      final b = backend();
      final owner = b.posts['post_erlan']!.ownerId;
      b.signInAs(owner);
      final id = like(b, owner);
      await pump(t, b);
      unawaited(nav.currentState!.push(MaterialPageRoute<void>(
          builder: (_) => const PostPage(postId: 'post_erlan'))));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('More'));
      await t.pumpAndSettle();
      await t.tap(find.text('Hide').last);
      await t.pumpAndSettle();
      b.gate = Completer<void>();
      await t.tap(find.text('Hide').last); // confirm
      await t.pump();
      // The hide is on its way; a push is tapped.
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      b.gate!.complete();
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget,
          reason: 'the page the push opened was popped instead of the house');
    });

    testWidgets('sending a comment: the pushed notice is not the page popped',
        (t) async {
      final b = backend(SeedIds.mason);
      final id = like(b, SeedIds.mason);
      await pump(t, b, home: const PostPage(postId: 'post_erlan'));
      await t.tap(find.byKey(const Key('post-comment')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('critique-text')), 'Nice roof');
      b.gate = Completer<void>();
      await t.tap(find.byKey(const Key('critique-send')));
      await t.pump();
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      b.gate!.complete();
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget,
          reason: 'onSent popped the notice page, not the composer sheet');
    });
  });

  group('pushes over dialogs and sheets', () {
    testWidgets('over a dialog: the notice shows; back returns to the dialog',
        (t) async {
      final b = backend();
      final id = like(b, SeedIds.owner2);
      await pump(t, b);
      unawaited(showDialog<void>(
          context: nav.currentContext!,
          builder: (_) => const AlertDialog(title: Text('Some dialog'))));
      await t.pumpAndSettle();
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      expect(find.text('Some dialog'), findsNothing);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.text('Some dialog'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('over a bottom sheet: one detail, no exception', (t) async {
      final b = backend();
      final id = like(b, SeedIds.owner2);
      await pump(t, b);
      unawaited(showModalBottomSheet<void>(
          context: nav.currentContext!,
          builder: (_) => const SizedBox(height: 200, child: Text('A sheet'))));
      await t.pumpAndSettle();
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(
          find.byType(NoticeDetailPage, skipOffstage: false), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('the same notice pushed while its appeal sheet is open',
        (t) async {
      final b = backend();
      b.notice(
          SeedIds.owner2, NoticeKind.contentRemoved, RefType.post, 'post_erlan',
          title: 'Erlan house');
      final id = b.notices.keys.single;
      await pump(t, b);
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('notice-detail-appeal')));
      await t.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      // The sheet gives way to its own page; nothing was filed and the
      // button can be used again.
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      final appeal =
          t.widget<FilledButton>(find.byKey(const Key('notice-detail-appeal')));
      expect(appeal.onPressed, isNotNull);
      expect(t.takeException(), isNull);
    });

    testWidgets('a push during the bell route animation', (t) async {
      final b = backend();
      final id = like(b, SeedIds.owner2);
      await pump(t, b);
      await t.tap(find.byKey(const Key('notices-button')));
      await t.pump(const Duration(milliseconds: 60));
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.byType(NoticesPage), findsOneWidget);
      // Opening it read it: the interactions row shows no count.
      expect(
          find.descendant(
              of: find.byKey(const Key('notice-group-interactions')),
              matching: find.byType(Badge)),
          findsNothing);
    });
  });

  group('loading', () {
    testWidgets('back while the notice loads, then it arrives', (t) async {
      final b = backend();
      final id = like(b, SeedIds.owner2);
      b.noticeGate = Completer<void>();
      await pump(t, b);
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      nav.currentState!.pop();
      await t.pump(const Duration(milliseconds: 30));
      b.noticeGate!.complete();
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsNothing);
      expect(NoticeDetailPage.open.containsKey(id), isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('a resume refresh while the detail loads', (t) async {
      final b = backend();
      final id = like(b, SeedIds.owner2);
      b.noticeGate = Completer<void>();
      await pump(t, b);
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      // What the app does on resume.
      pushArrived(nav.currentContext!);
      await t.pump();
      b.noticeGate!.complete();
      await t.pumpAndSettle();
      expect(find.textContaining('liked your house'), findsOneWidget);
      expect(b.notices[id]!.read, isTrue);
      expect(t.takeException(), isNull);
    });

    testWidgets('bell open / back / open quickly: one message centre',
        (t) async {
      final b = backend();
      like(b, SeedIds.owner2);
      await pump(t, b);
      await t.tap(find.byKey(const Key('notices-button')));
      await t.pump(const Duration(milliseconds: 40));
      nav.currentState!.pop();
      await t.pump(const Duration(milliseconds: 40));
      await t.tap(find.byKey(const Key('notices-button')), warnIfMissed: false);
      await t.pump(const Duration(milliseconds: 10));
      await t.tap(find.byKey(const Key('notices-button')), warnIfMissed: false);
      await t.pumpAndSettle();
      expect(find.byType(NoticesPage, skipOffstage: false), findsAtLeast(1));
      // Two taps on the bell before the first page covers it stack two.
      final pages =
          find.byType(NoticesPage, skipOffstage: false).evaluate().length;
      expect(pages, 1, reason: 'a double tap on the bell stacks $pages pages');
    });
  });

  group('targets that changed after the notice', () {
    testWidgets('my comment marked helpful, then deleted by me', (t) async {
      final b = backend(SeedIds.mason);
      final c = await b.comment('post_erlan', 'Too steep stairs');
      final owner = b.posts['post_erlan']!.ownerId;
      b.signInAs(owner);
      await b.markHelpful(c.id, true);
      b.signInAs(SeedIds.mason);
      await b.deleteComment(c.id);
      final n = b.notices.values
          .firstWhere((n) => n.kind == NoticeKind.commentHelpful);
      await pump(t, b, home: NoticeDetailPage(noticeId: n.id));
      // A removed comment is not quoted on.
      expect(find.text('Too steep stairs'), findsNothing);
      await t.tap(find.byKey(const Key('notice-detail-open')));
      await t.pumpAndSettle();
      expect(find.byType(PostPage), findsOneWidget);
      expect(find.text('Too steep stairs'), findsNothing);
      expect(find.byKey(Key('critique-focus-${c.id}')), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('a reply notice whose house is hidden after it', (t) async {
      final b = backend(SeedIds.mason);
      final c = await b.comment('post_erlan', 'Parent');
      final owner = b.posts['post_erlan']!.ownerId;
      b.signInAs(owner);
      await b.comment('post_erlan', 'Owner answer', parentId: c.id);
      await b.hidePost('post_erlan');
      b.signInAs(SeedIds.mason);
      final n = b.notices.values
          .firstWhere((n) => n.kind == NoticeKind.commentReplied);
      await pump(t, b, home: NoticeDetailPage(noticeId: n.id));
      await t.tap(find.byKey(const Key('notice-detail-open')));
      await t.pumpAndSettle();
      expect(find.text('The house is no longer available'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a thread with several replies marks only the one replied',
        (t) async {
      final b = backend(SeedIds.mason);
      final c = await b.comment('post_erlan', 'Parent by mason');
      final owner = b.posts['post_erlan']!.ownerId;
      b.signInAs(owner);
      b.clock.advance(const Duration(minutes: 1));
      await b.comment('post_erlan', 'First reply', parentId: c.id);
      b.signInAs(SeedIds.team);
      b.clock.advance(const Duration(minutes: 1));
      final second =
          await b.comment('post_erlan', 'Second reply', parentId: c.id);
      b.signInAs(owner);
      b.clock.advance(const Duration(minutes: 1));
      await b.comment('post_erlan', 'Third reply', parentId: c.id);
      // A reply to a reply is refused: replies are one level deep.
      expect(b.comment('post_erlan', 'Nested', parentId: second.id),
          throwsA(anything));
      b.signInAs(SeedIds.mason);
      final n = b.notices.values.firstWhere((n) =>
          n.kind == NoticeKind.commentReplied && n.commentId == second.id);
      await pump(t, b, home: NoticeDetailPage(noticeId: n.id));
      await t.tap(find.byKey(const Key('notice-detail-open')));
      await t.pumpAndSettle();
      bool marked(String text) => find
          .ancestor(
              of: find.text(text),
              matching: find.byWidgetPredicate(
                  (w) => w is DecoratedBox && w.key is GlobalKey))
          .evaluate()
          .isNotEmpty;
      expect(marked('Second reply'), isTrue);
      expect(marked('First reply'), isFalse);
      expect(marked('Third reply'), isFalse);
      expect(marked('Parent by mason'), isFalse);
      // A reply offers no reply of its own.
      expect(find.byKey(Key('critique-reply-${second.id}')), findsNothing);
    });

    testWidgets('the actor is blocked, then their notice is opened', (t) async {
      final b = backend(SeedIds.mason);
      final owner = b.posts['post_erlan']!.ownerId;
      b.signInAs(SeedIds.team);
      final c = await b.comment('post_erlan', 'Blocked words');
      b.signInAs(owner);
      await b.block(SeedIds.team);
      final n = b.notices.values.firstWhere((n) => n.commentId == c.id);
      await pump(t, b, home: NoticeDetailPage(noticeId: n.id));
      await t.tap(find.byKey(const Key('notice-detail-open')));
      await t.pumpAndSettle();
      // The house hides the comment; the page does not break.
      expect(find.byType(PostPage), findsOneWidget);
      expect(find.byKey(Key('critique-focus-${c.id}')), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  group('accessibility', () {
    testWidgets('the bell says how many are unread', (t) async {
      final h = t.ensureSemantics();
      final b = backend();
      like(b, SeedIds.owner2);
      like(b, SeedIds.owner2);
      await pump(t, b);
      final s = t.getSemantics(find.byKey(const Key('notices-button')));
      expect(s.tooltip, 'Notifications');
      // Rows say "1 unread"; the bell says a bare "2".
      expect(s.label, contains('2 unread'),
          reason: 'the bell reads out a bare number, not what it counts');
      h.dispose();
    });

    testWidgets('message centre, group and detail: tap targets and labels',
        (t) async {
      final h = t.ensureSemantics();
      final b = backend();
      final id = like(b, SeedIds.owner2);
      b.notice(
          SeedIds.owner2, NoticeKind.contentRemoved, RefType.post, 'post_erlan',
          title: 'Erlan house');
      await pump(t, b, home: const NoticesPage());
      await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      final row =
          t.getSemantics(find.byKey(const Key('notice-group-interactions')));
      expect(row.label, contains('Activity'));
      expect(row.label, contains('1 unread'));
      await t.tap(find.byKey(const Key('notice-group-interactions')));
      await t.pumpAndSettle();
      await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      final n = t.getSemantics(find.byKey(Key('notice-$id')));
      expect(n.label, contains('Unread'));
      expect(n.label, contains('liked your house'));
      expect(n.flagsCollection.isButton, isTrue);
      await t.tap(find.byKey(Key('notice-$id')));
      await t.pumpAndSettle();
      await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      h.dispose();
    });
  });

  group('very long text', () {
    for (final lang in AppLang.values) {
      testWidgets('$lang: long name, quote and title at 320 wide', (t) async {
        appLang = lang;
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final b = backend();
        final long = 'Ж' * 400;
        b.accounts[SeedIds.mason] =
            b.accounts[SeedIds.mason]!.copyWith(displayName: long);
        b.notice(SeedIds.owner2, NoticeKind.postCommented, RefType.post,
            'post_erlan',
            title: 'Т' * 300,
            actorId: SeedIds.mason,
            commentId: 'cmt_x',
            text: '${'word ' * 400}${'x' * 500}');
        final id = b.notices.keys.single;
        await pump(t, b, home: const NoticesPage());
        expect(t.takeException(), isNull);
        await t.tap(find.byKey(const Key('notice-group-comments')));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.ensureVisible(find.byKey(Key('notice-$id')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(Key('notice-$id')));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.scrollUntilVisible(
            find.byKey(const Key('notice-detail-open')), 400,
            scrollable: find
                .descendant(
                    of: find.byType(NoticeSheet),
                    matching: find.byType(Scrollable))
                .first);
        expect(find.byKey(const Key('notice-detail-open')).hitTestable(),
            findsOneWidget);
      });
    }
  });

  group('the unknown kind through the push service', () {
    testWidgets('tapped: its page opens with nothing to break', (t) async {
      final b = backend();
      b.notice(SeedIds.owner2, NoticeKind.unknown, RefType.post, 'post_erlan',
          title: 'Future thing');
      final id = b.notices.keys.single;
      await pump(t, b);
      final m = FakeMessaging(allowed: false);
      addTearDown(m.close);
      final setup = PushSetup(
          TestHttp('https://api.test',
              client: MockClient((_) async => http.Response('', 404))).api,
          nav,
          messaging: m,
          opener: openPush,
          arrived: pushArrived);
      addTearDown(setup.dispose);
      await setup.start();
      m.taps.add({'notice_id': id, 'kind': 'brand_new_kind'});
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      expect(find.text('This notification is gone'), findsNothing);
      expect(t.takeException(), isNull);
      // Received in the foreground: the bell refetches; the hidden kind is
      // not counted in the list.
      m.arrivals.add((
        title: 'Üisal',
        body: 'Something new',
        data: {'notice_id': id, 'kind': 'brand_new_kind'}
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });
}
