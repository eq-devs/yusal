// ignore_for_file: cascade_invocations
// Probe 5 for the notifications message centre and the flows that now close
// their own route (closeOwnRoute): hide / block from a house (cancelled,
// failed, opened as the app's first page by a link), the comment sheet
// offline and on a double tap, retry then sign-out, a push whose fetch
// fails then succeeds, two notices pushed at once, a direct account switch
// while the detail loads, the helpful label, the like tooltip, a language
// switch on every notices page, and a long mix of pushes, links and back.
import 'package:yusal/features/shared/ui/toast.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;
import 'support/notices_button.dart';
import 'support/mock/mock_backend.dart';
import 'support/mock/mock_clock.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';

/// A mock whose hide, block, comment and notice calls can fail or wait.
class Probe extends MockBackend {
  Probe()
      : super(
            clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
            latency: Duration.zero,
            autoReviewDelay: Duration.zero);

  bool failHide = false;
  bool failBlock = false;
  bool failComment = false;
  bool failNotice = false;
  Completer<void>? noticeGate;
  int commentCalls = 0;

  static const _net = ApiFailure(ApiCodes.network);

  @override
  Future<void> hidePost(String id) =>
      failHide ? Future.error(_net) : super.hidePost(id);

  @override
  Future<void> block(String accountId) =>
      failBlock ? Future.error(_net) : super.block(accountId);

  @override
  Future<PostComment> comment(String postId, String text,
      {int? rating, String? topic, String? room, String? parentId}) {
    commentCalls++;
    if (failComment) return Future.error(_net);
    return super.comment(postId, text,
        rating: rating, topic: topic, room: room, parentId: parentId);
  }

  @override
  Future<AppNotification> notification(String id) async {
    if (noticeGate case final g?) await g.future;
    if (failNotice) throw _net;
    return super.notification(id);
  }
}

Probe backend([String? who = SeedIds.owner2]) {
  final b = Probe()..signInAs(who);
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

Future<void> openHouse(WidgetTester t, String postId,
    {bool comments = false}) async {
  unawaited(nav.currentState!.push(MaterialPageRoute<void>(
      builder: (_) => PostPage(postId: postId, comments: comments))));
  await t.pumpAndSettle();
}

Future<void> menu(WidgetTester t, String item) async {
  await t.tap(find.byTooltip('More'));
  await t.pumpAndSettle();
  await t.tap(find.text(item).last);
  await t.pumpAndSettle();
}

/// The whole app, opened at [route] (a link), signed in as [who].
Future<void> launch(WidgetTester t, MockBackend b, String route) async {
  t.binding.platformDispatcher.defaultRouteNameTestValue = route;
  addTearDown(t.binding.platformDispatcher.clearDefaultRouteNameTestValue);
  t.view.physicalSize = const Size(1200, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(testApp(b, store: ProjectStore(fileSystem: MemoryFiles())));
  await t.pumpAndSettle();
}

String like(MockBackend b, String who, {String title = 'Erlan house'}) {
  b.notice(who, NoticeKind.postLiked, RefType.post, 'post_erlan',
      title: title, actorId: SeedIds.mason);
  return b.notices.keys.last;
}

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
    SharedPreferences.setMockInitialValues({});
  });

  group('hide and block from a house', () {
    testWidgets('block cancelled: the house stays open', (t) async {
      final b = backend();
      await pump(t, b);
      await openHouse(t, 'post_erlan');
      await menu(t, 'Block the author');
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.byType(PostPage), findsOneWidget,
          reason: 'cancelling the block closed the house anyway');
    });

    testWidgets('block failed (offline): the house stays open', (t) async {
      final b = backend()..failBlock = true;
      await pump(t, b);
      await openHouse(t, 'post_erlan');
      await menu(t, 'Block the author');
      await t.tap(find.text('Block').last);
      await t.pumpAndSettle();
      expect(find.byType(PostPage), findsOneWidget,
          reason: 'a block that failed closed the house as if it worked');
    });

    testWidgets('hide failed (offline): the house stays open', (t) async {
      final b = backend(SeedIds.electrician)..failHide = true;
      await pump(t, b);
      await openHouse(t, 'post_erlan');
      await menu(t, 'Hide');
      await t.tap(find.text('Hide').last);
      await t.pumpAndSettle();
      expect(b.posts['post_erlan']!.status, isNot(PostStatus.hidden));
      expect(find.byType(PostPage), findsOneWidget,
          reason: 'a hide that failed closed the house as if it worked');
    });

    testWidgets('a house opened by a link at launch: hide returns to the app',
        (t) async {
      final b = backend(SeedIds.electrician);
      await launch(t, b, '/h/post_erlan');
      expect(find.byType(PostPage), findsOneWidget);
      await menu(t, 'Hide');
      await t.tap(find.text('Hide').last);
      await t.pumpAndSettle();
      expect(find.byType(PostPage), findsNothing);
      expect(find.byType(PlatformShell), findsOneWidget);
      expect(appNavigator.currentState!.canPop(), isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('a house opened by a link at launch: block returns to the app',
        (t) async {
      final b = backend();
      await launch(t, b, 'yusal://app/h/post_erlan');
      await menu(t, 'Block the author');
      await t.tap(find.text('Block').last);
      await t.pumpAndSettle();
      expect(find.byType(PostPage), findsNothing);
      expect(find.byType(PlatformShell), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('comment sheet', () {
    testWidgets('send offline: the sheet and the text stay, it says why',
        (t) async {
      final b = backend(SeedIds.mason)..failComment = true;
      final before = b.posts['post_erlan']!.commentCount;
      await pump(t, b, home: const PostPage(postId: 'post_erlan'));
      await t.tap(find.byKey(const Key('post-comment')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('critique-text')), 'Nice roof');
      await t.tap(find.byKey(const Key('critique-send')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('critique-text')), findsOneWidget);
      expect(find.text('Nice roof'), findsOneWidget);
      expect(find.byType(ToastPill), findsOneWidget);
      expect(b.posts['post_erlan']!.commentCount, before);
      // Back online: the same sheet sends and closes; the house stays.
      b.failComment = false;
      await t.tap(find.byKey(const Key('critique-send')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('critique-text')), findsNothing);
      expect(find.byType(PostPage), findsOneWidget);
      expect(b.posts['post_erlan']!.commentCount, before + 1);
    });

    testWidgets('a double tap on send posts one comment', (t) async {
      final b = backend(SeedIds.mason);
      await pump(t, b, home: const PostPage(postId: 'post_erlan'));
      await t.tap(find.byKey(const Key('post-comment')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('critique-text')), 'Nice roof');
      await t.tap(find.byKey(const Key('critique-send')));
      await t.tap(find.byKey(const Key('critique-send')));
      await t.pumpAndSettle();
      expect(b.commentCalls, 1, reason: 'two taps sent the comment twice');
      expect(find.byType(PostPage), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  group('detail fetch', () {
    testWidgets('retry, then signed out mid-retry, then in again', (t) async {
      final b = backend()..failNotice = true;
      final id = like(b, SeedIds.owner2);
      await pump(t, b);
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('notice-detail-retry')), findsOneWidget);
      b
        ..failNotice = false
        ..noticeGate = Completer<void>();
      await t.tap(find.byKey(const Key('notice-detail-retry')));
      await t.pump();
      b.signInAs(null);
      await t.pump();
      b.noticeGate!.complete();
      b.noticeGate = null;
      await t.pumpAndSettle();
      expect(find.text('Sign in to see your notifications'), findsOneWidget);
      expect(find.textContaining('liked your house'), findsNothing);
      b.signInAs(SeedIds.owner2);
      await t.pumpAndSettle();
      expect(find.textContaining('liked your house'), findsOneWidget);
      expect(find.byKey(const Key('notice-detail-retry')), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('a push whose fetch fails, the same push again, then retry',
        (t) async {
      final b = backend()..failNotice = true;
      final id = like(b, SeedIds.owner2);
      await pump(t, b);
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('notice-detail-retry')), findsOneWidget);
      b.failNotice = false;
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage, skipOffstage: false),
          findsOneWidget);
      await t.tap(find.byKey(const Key('notice-detail-retry')));
      await t.pumpAndSettle();
      expect(find.textContaining('liked your house'), findsOneWidget);
      expect(b.notices[id]!.read, isTrue);
    });

    testWidgets('a direct account switch while the detail reloads shows '
        "nothing of the old account's notice", (t) async {
      final b = backend();
      final id = like(b, SeedIds.owner2, title: 'Secret house');
      await pump(t, b);
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(find.textContaining('Secret house'), findsWidgets);
      b.noticeGate = Completer<void>();
      b.signInAs(SeedIds.mason); // no sign-out in between
      await t.pump();
      await t.pump();
      expect(find.textContaining('Secret house'), findsNothing,
          reason: "while mason's fetch loads, owner2's notice is on screen");
      b.noticeGate!.complete();
      b.noticeGate = null;
      await t.pumpAndSettle();
      expect(find.textContaining('Secret house'), findsNothing);
    });
  });

  testWidgets('two different notices pushed in the same instant: both open',
      (t) async {
    final b = backend();
    final a = like(b, SeedIds.owner2, title: 'House A');
    final c = like(b, SeedIds.owner2, title: 'House C');
    await pump(t, b);
    unawaited(openPush(nav.currentContext!, {'notice_id': a}));
    unawaited(openPush(nav.currentContext!, {'notice_id': c}));
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage, skipOffstage: false), findsNWidgets(2),
        reason: 'one of the two pushed notices was dropped');
  });

  testWidgets('a comment the owner marked helpful says so; others do not',
      (t) async {
    final b = backend(SeedIds.mason);
    await pump(t, b);
    await openHouse(t, 'post_dinara', comments: true);
    await t.scrollUntilVisible(find.byKey(const Key('critique-helpful-cmt4')),
        200,
        scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const Key('critique-helpful-cmt4')), findsOneWidget);
    expect(find.byKey(const Key('critique-helpful-cmt4r')), findsNothing);
    expect(find.byKey(const Key('critique-helpful-cmt3')), findsNothing);
  });

  testWidgets("the visitor bar's like tooltip follows the like", (t) async {
    final b = backend();
    await pump(t, b);
    await openHouse(t, 'post_erlan');
    expect(find.byTooltip('Like'), findsOneWidget);
    expect(find.byTooltip('Save'), findsNothing);
    await t.tap(find.byTooltip('Like'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Unlike'), findsOneWidget);
    expect(b.likes['post_erlan'], contains(SeedIds.owner2));
    await t.tap(find.byTooltip('Unlike'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Like'), findsOneWidget);
    expect(b.likes['post_erlan'], isNot(contains(SeedIds.owner2)));
  });

  testWidgets('language switch on the centre, a group and the detail',
      (t) async {
    final b = backend();
    final id = like(b, SeedIds.owner2);
    await launch(t, b, '/');
    void setLang(AppLang l) =>
        ProviderScope.containerOf(t.element(find.byType(HouseApp)))
            .read(settingsProvider.notifier)
            .setLang(l);
    appNavigator.currentState!.pushNamed('/notices');
    await t.pumpAndSettle();
    final g = noticeGroup(NoticeKind.postLiked);
    await t.tap(find.byKey(Key('notice-group-${g.name}')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(Key('notice-$id')));
    await t.pumpAndSettle();
    expect(find.text('Open the house'), findsOneWidget);
    setLang(AppLang.ru);
    await t.pumpAndSettle();
    expect(find.text('Открыть дом'), findsOneWidget);
    expect(find.text('Open the house'), findsNothing);
    appNavigator.currentState!.pop();
    await t.pumpAndSettle();
    expect(find.text(noticeGroupName(g)), findsWidgets);
    expect(find.text(noticeLine(b.notices[id]!)), findsWidgets,
        reason: 'the group list row is still in the old language');
    setLang(AppLang.kk);
    await t.pumpAndSettle();
    expect(find.text(noticeGroupName(g)), findsWidgets);
    expect(find.text('Хабарламалар'), findsOneWidget);
    for (final other in NoticeGroup.values) {
      expect(find.text(noticeGroupName(other)), findsOneWidget,
          reason: '${other.name} row did not follow the language');
    }
    setLang(AppLang.en);
    await t.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a long mix of pushes, links and back keeps one clean stack',
      (t) async {
    final b = backend();
    final a = like(b, SeedIds.owner2, title: 'House A');
    final c = like(b, SeedIds.owner2, title: 'House C');
    await launch(t, b, '/');
    final navs = appNavigator.currentState!;
    BuildContext ctx() => appNavigator.currentContext!;
    unawaited(openPush(ctx(), {'notice_id': a}));
    await t.pumpAndSettle();
    navs.pushNamed('yusal://app/notices');
    await t.pumpAndSettle();
    unawaited(openPush(ctx(), {'notice_id': c}));
    await t.pumpAndSettle();
    navs.pushNamed('/nope');
    await t.pump();
    unawaited(openPush(ctx(), {'notice_id': a})); // a is buried: fresh on top
    await t.pumpAndSettle();
    expect(find.textContaining('House A'), findsWidgets);
    await t.tap(find.byKey(const Key('notice-detail-open')));
    await t.pumpAndSettle();
    expect(find.byType(PostPage), findsOneWidget);
    unawaited(openPush(ctx(), {'notice_id': a}));
    await t.pumpAndSettle();
    expect(find.textContaining('House A'), findsWidgets);
    navs.pushNamed('/h/post_erlan');
    await t.pumpAndSettle();
    expect(NoticeDetailPage.open[a]!.length, 3);
    // Back all the way down.
    var steps = 0;
    while (navs.canPop() && steps++ < 20) {
      navs.pop();
      await t.pumpAndSettle();
    }
    expect(steps, 7, reason: 'post, a, post, a, c, notices, a');
    expect(find.byType(PlatformShell), findsOneWidget);
    expect(NoticeDetailPage.open, isEmpty);
    // And everything still opens afterwards.
    unawaited(openPush(ctx(), {'notice_id': c}));
    await t.pumpAndSettle();
    expect(find.textContaining('House C'), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
