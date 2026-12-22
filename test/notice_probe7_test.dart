// ignore_for_file: cascade_invocations
// Probe 7 for the notifications message centre: push_setup cold start with
// buffered taps (page order), a setup disposed before the first sign-in,
// block / hide on a house that is the app's first page while a push opened
// a notice over it, the retry page across language switches, deep stacks
// with repeated pushes for one notice, NoticeDetailPage.open after many
// opens and closes, sign-in cancelled with a push waiting, and the bell
// after a refresh across sign-out and sign-in.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/push/push_setup.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'http_backend_test.dart' show FakeApi;
import 'push_setup_test.dart' show FakeMessaging;
import 'storage_test.dart' show MemoryFiles;
import 'support/notices_button.dart';
import 'support/mock/mock_backend.dart';
import 'support/mock/mock_clock.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';

/// A mock whose block, hide and notice calls can wait or fail.
class Probe7 extends MockBackend {
  Probe7()
      : super(
            clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
            latency: Duration.zero,
            autoReviewDelay: Duration.zero);

  Completer<void>? gate;
  bool failNotice = false;
  int noticeCalls = 0;

  @override
  Future<void> block(String accountId) async {
    if (gate case final g?) await g.future;
    return super.block(accountId);
  }

  @override
  Future<void> hidePost(String id) async {
    if (gate case final g?) await g.future;
    return super.hidePost(id);
  }

  @override
  Future<AppNotification> notification(String id) async {
    noticeCalls++;
    if (failNotice) throw const ApiFailure(ApiCodes.network);
    return super.notification(id);
  }
}

Probe7 backend([String? who = SeedIds.owner2]) {
  final b = Probe7()..signInAs(who);
  b.notices.clear();
  return b;
}

/// Messaging whose launching push is known only when the test says so.
class HeldLaunch extends FakeMessaging {
  HeldLaunch() : super(allowed: false);
  final launchGate = Completer<Map<String, dynamic>?>();
  @override
  Future<Map<String, dynamic>?> launchedFrom() => launchGate.future;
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

Future<void> menu(WidgetTester t, String item) async {
  await t.tap(find.byTooltip('More'));
  await t.pumpAndSettle();
  await t.tap(find.text(item).last);
  await t.pumpAndSettle();
}

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
    SharedPreferences.setMockInitialValues({});
  });

  group('push_setup', () {
    test('disposed before the first sign-in: a later sign-in asks nothing',
        () async {
      final api = FakeApi();
      final http = TestHttp('https://api.test', client: MockClient(api.handle));
      final m = FakeMessaging();
      addTearDown(m.close);
      final setup =
          PushSetup(http.api, GlobalKey<NavigatorState>(), messaging: m);
      await setup.start();
      setup.dispose();
      await http.auth.signInWithProvider('google', 'id-token');
      await pumpEventQueue();
      expect(m.asked, 0,
          reason: 'a disposed PushSetup still asked for permission');
      expect(
          api.requests.where((r) => r.url.path == '/client/devices'), isEmpty,
          reason: 'a disposed PushSetup still registered the device');
    });

    testWidgets(
        'cold start: taps before the launching push is known open after it, '
        'in order, the launching copy once', (t) async {
      final b = backend();
      final n1 = like(b, SeedIds.owner2, title: 'House 1');
      final n2 = like(b, SeedIds.owner2, title: 'House 2');
      final n3 = like(b, SeedIds.owner2, title: 'House 3');
      await pump(t, b);
      final api = FakeApi();
      final m = HeldLaunch();
      addTearDown(m.close);
      final setup = PushSetup(
          TestHttp('https://api.test', client: MockClient(api.handle)).api,
          nav,
          messaging: m,
          opener: openPush);
      addTearDown(setup.dispose);
      final started = setup.start();
      await t.pump();
      Map<String, dynamic> data(String id) =>
          {'notice_id': id, 'kind': 'postLiked', 'ref_id': 'post_erlan'};
      m.taps.add(data(n2));
      m.taps.add(data(n1)); // the launching push handed over again
      m.taps.add(data(n3));
      await t.pump();
      expect(find.byType(NoticeDetailPage), findsNothing,
          reason: 'taps must wait for the launching push');
      m.launchGate.complete(data(n1));
      await started;
      await t.pumpAndSettle();
      final ids = [
        for (final w in t.widgetList<NoticeDetailPage>(
            find.byType(NoticeDetailPage, skipOffstage: false)))
          w.noticeId
      ];
      expect(ids, [n1, n2, n3], reason: 'launch first, then the taps in order');
      expect(find.textContaining('House 3'), findsWidgets);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.textContaining('House 2'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('launch lookup fails: buffered taps still open, in order',
        (t) async {
      final b = backend();
      final n1 = like(b, SeedIds.owner2);
      final n2 = like(b, SeedIds.owner2);
      await pump(t, b);
      final m = HeldLaunch();
      addTearDown(m.close);
      final setup = PushSetup(
          TestHttp('https://api.test', client: MockClient(FakeApi().handle))
              .api,
          nav,
          messaging: m,
          opener: openPush);
      addTearDown(setup.dispose);
      final started = setup.start();
      await t.pump();
      m.taps.add({'notice_id': n1});
      m.taps.add({'notice_id': n2});
      await t.pump();
      m.launchGate.completeError(StateError('plugin'));
      await started;
      await t.pumpAndSettle();
      expect([
        for (final w in t.widgetList<NoticeDetailPage>(
            find.byType(NoticeDetailPage, skipOffstage: false)))
          w.noticeId
      ], [
        n1,
        n2
      ]);
    });
  });

  group('house as the first page, a push opened a notice over it', () {
    testWidgets('block finishes: the pushed notice stays', (t) async {
      final b = backend();
      final id = like(b, SeedIds.owner2);
      await pump(t, b, home: const PostPage(postId: 'post_erlan'));
      await menu(t, 'Block the author');
      b.gate = Completer<void>();
      await t.tap(find.text('Block').last);
      await t.pump();
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      b.gate!.complete();
      await t.pumpAndSettle();
      expect(find.byType(PostPage), findsNothing,
          reason: "the blocked author's house is gone");
      expect(find.byType(NoticeDetailPage), findsOneWidget,
          reason: 'closeOwnRoute on the first page wiped the pushed notice');
    });

    testWidgets('hide finishes: the pushed notice stays', (t) async {
      final b = backend();
      final owner = b.posts['post_erlan']!.ownerId;
      b.signInAs(owner);
      final id = like(b, owner);
      await pump(t, b, home: const PostPage(postId: 'post_erlan'));
      await menu(t, 'Hide');
      b.gate = Completer<void>();
      await t.tap(find.text('Hide').last);
      await t.pump();
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      b.gate!.complete();
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget,
          reason: 'closeOwnRoute on the first page wiped the pushed notice');
    });
  });

  testWidgets('retry page across language switches, then retry loads',
      (t) async {
    final b = backend();
    final id = like(b, SeedIds.owner2, title: 'Retry house');
    await launch(t, b, '/');
    void setLang(AppLang l) =>
        ProviderScope.containerOf(t.element(find.byType(HouseApp)))
            .read(settingsProvider.notifier)
            .setLang(l);
    b.failNotice = true;
    unawaited(openPush(appNavigator.currentContext!, {'notice_id': id}));
    await t.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    final calls = b.noticeCalls;
    for (final (l, label) in [
      (AppLang.ru, 'Повторить'),
      (AppLang.zh, '重试'),
      (AppLang.kk, 'Қайталау'),
    ]) {
      setLang(l);
      await t.pumpAndSettle();
      expect(find.text(label), findsOneWidget, reason: '$l retry label');
    }
    expect(b.noticeCalls, calls, reason: 'a language switch refetched');
    // Fails again in kk, then the network is back.
    await t.tap(find.byKey(const Key('notice-detail-retry')));
    await t.pumpAndSettle();
    expect(find.text('Қайталау'), findsOneWidget);
    b.failNotice = false;
    setLang(AppLang.en);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notice-detail-retry')));
    await t.pumpAndSettle();
    expect(find.textContaining('Retry house'), findsWidgets);
    expect(find.byKey(const Key('notice-detail-retry')), findsNothing);
    expect(b.notices[id]!.read, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'deep stack: the same notice pushed over its house 7 times, and on top',
      (t) async {
    final b = backend();
    final id = like(b, SeedIds.owner2);
    await pump(t, b);
    BuildContext ctx() => nav.currentContext!;
    for (var i = 0; i < 7; i++) {
      unawaited(openPush(ctx(), {'notice_id': id}));
      await t.pumpAndSettle();
      // On top already: a repeat opens nothing.
      unawaited(openPush(ctx(), {'notice_id': id}));
      unawaited(openPush(ctx(), {'notice_id': id}));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('notice-detail-open')));
      await t.pumpAndSettle();
    }
    expect(find.byType(NoticeDetailPage, skipOffstage: false),
        findsNWidgets(7));
    expect(find.byType(PostPage, skipOffstage: false), findsNWidgets(7));
    expect(NoticeDetailPage.open[id], hasLength(7));
    var pops = 0;
    while (nav.currentState!.canPop()) {
      nav.currentState!.pop();
      await t.pumpAndSettle();
      pops++;
    }
    expect(pops, 14);
    expect(NoticeDetailPage.open, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('NoticeDetailPage.open after 40 opens and closes of 4 notices',
      (t) async {
    final b = backend();
    final ids = [for (var i = 0; i < 4; i++) like(b, SeedIds.owner2)];
    await pump(t, b);
    for (var i = 0; i < 40; i++) {
      unawaited(openPush(nav.currentContext!, {'notice_id': ids[i % 4]}));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      // Closed mid-animation half the time.
      if (i.isEven) await t.pumpAndSettle();
      nav.currentState!.pop();
      await t.pumpAndSettle();
    }
    expect(NoticeDetailPage.open, isEmpty);
    expect(find.byType(NoticeDetailPage), findsNothing);
    // Removed under a newer page, not popped.
    unawaited(openPush(nav.currentContext!, {'notice_id': ids[0]}));
    await t.pumpAndSettle();
    final route = NoticeDetailPage.open[ids[0]]!.single;
    unawaited(openPush(nav.currentContext!, {'notice_id': ids[1]}));
    await t.pumpAndSettle();
    nav.currentState!.removeRoute(route);
    await t.pumpAndSettle();
    expect(NoticeDetailPage.open.keys, [ids[1]]);
    nav.currentState!.pop();
    await t.pumpAndSettle();
    expect(NoticeDetailPage.open, isEmpty);
  });

  testWidgets(
      'signed out push, sign-in cancelled, a second push meanwhile: '
      'later pushes open normally', (t) async {
    final b = backend();
    final a = like(b, SeedIds.owner2, title: 'House A');
    final c = like(b, SeedIds.owner2, title: 'House C');
    b.signInAs(null);
    await pump(t, b);
    unawaited(openPush(nav.currentContext!, {'notice_id': a}));
    await t.pumpAndSettle();
    unawaited(openPush(nav.currentContext!, {'notice_id': c}));
    await t.pumpAndSettle();
    // The login page is up once; it is closed without signing in.
    nav.currentState!.pop(false);
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage), findsNothing);
    expect(nav.currentState!.canPop(), isFalse);
    b.signInAs(SeedIds.owner2);
    await t.pumpAndSettle();
    unawaited(openPush(nav.currentContext!, {'notice_id': a}));
    await t.pumpAndSettle();
    expect(find.textContaining('House A'), findsWidgets,
        reason: 'a stale waiting push replaced the new one');
    expect(find.byType(NoticeDetailPage), findsOneWidget);
  });

  testWidgets('a refresh while signed out, then a sign-in as someone else',
      (t) async {
    final b = backend();
    like(b, SeedIds.owner2);
    like(b, SeedIds.owner2);
    like(b, SeedIds.mason);
    await pump(t, b);
    expect(find.text('2'), findsOneWidget);
    b.signInAs(null);
    await t.pumpAndSettle();
    pushArrived(nav.currentContext!);
    await t.pumpAndSettle();
    expect(find.text('2'), findsNothing);
    b.signInAs(SeedIds.mason);
    pushArrived(nav.currentContext!);
    await t.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
