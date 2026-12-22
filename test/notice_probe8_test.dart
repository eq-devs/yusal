// ignore_for_file: cascade_invocations
// Probe 8: the newest notices changes and how they meet. Several taps
// during one sign-in (duplicates, a cancel, a tap after the account is set
// but before the login page closes), PushSetup with a tap between the
// launch lookup and the first frame, a setup disposed before the launch
// push opens, closeOwnRoute on a covered first page with a sheet over it,
// askText labels, and preset reason codes in comment rows.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/auth/page.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/trust/page.dart';
import 'package:yusal/service/push/push_setup.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/app.dart';

import 'http_backend_test.dart' show FakeApi;
import 'notice_probe7_test.dart' show HeldLaunch, Probe7;
import 'storage_test.dart' show MemoryFiles;
import 'support/notices_button.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';

final nav = GlobalKey<NavigatorState>();

class _Host extends StatelessWidget {
  const _Host();
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(actions: const [NoticesButton()]), body: const SizedBox());
}

Probe7 backend([String? who = SeedIds.owner2]) {
  final b = Probe7()..signInAs(who);
  b.notices.clear();
  return b;
}

Future<void> pump(WidgetTester t, Probe7 b,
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

String like(Probe7 b, {String title = 'Erlan house'}) {
  b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post, 'post_erlan',
      title: title, actorId: SeedIds.mason);
  return b.notices.keys.last;
}

List<String> openIds(WidgetTester t) => [
      for (final w in t.widgetList<NoticeDetailPage>(
          find.byType(NoticeDetailPage, skipOffstage: false)))
        w.noticeId
    ];

/// Signs in on the login page that is up, the way it does: the account is
/// set first, the page closes with true after.
Future<void> finishLogin(WidgetTester t, Probe7 b) async {
  final route = ModalRoute.of(t.element(find.byType(LoginPage)))!;
  b.signInAs(SeedIds.owner2);
  await t.pump();
  nav.currentState!.removeRoute(route, true);
  await t.pumpAndSettle();
}

PushSetup setupFor(HeldLaunch m) => PushSetup(
    TestHttp('https://api.test', client: MockClient(FakeApi().handle)).api,
    nav,
    messaging: m,
    opener: openPush);

Map<String, dynamic> data(String id) =>
    {'notice_id': id, 'kind': 'postLiked', 'ref_id': 'post_erlan'};

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
    SharedPreferences.setMockInitialValues({});
  });

  group('taps during one sign-in', () {
    testWidgets('A, B, A, C: each opens once, where its last tap put it, C on top',
        (t) async {
      final b = backend();
      final a = like(b, title: 'House A');
      final bb = like(b, title: 'House B');
      final c = like(b, title: 'House C');
      b.signInAs(null);
      await pump(t, b);
      for (final id in [a, bb, a, c]) {
        unawaited(openPush(nav.currentContext!, {'notice_id': id}));
        await t.pumpAndSettle();
      }
      expect(find.byType(LoginPage), findsOneWidget);
      await finishLogin(t, b);
      expect(openIds(t), [bb, a, c]);
      expect(find.textContaining('House C'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('A, B, A: the newest tap (A) ends on top', (t) async {
      final b = backend();
      final a = like(b, title: 'House A');
      final bb = like(b, title: 'House B');
      b.signInAs(null);
      await pump(t, b);
      for (final id in [a, bb, a]) {
        unawaited(openPush(nav.currentContext!, {'notice_id': id}));
        await t.pumpAndSettle();
      }
      await finishLogin(t, b);
      expect(openIds(t).last, a,
          reason: 'the last tap during sign-in was A, but B is on top');
    });

    testWidgets(
        'a tap after the account is set, before the login page closes: '
        'the taps queued earlier still open', (t) async {
      final b = backend();
      final a = like(b, title: 'House A');
      final bb = like(b, title: 'House B');
      final c = like(b, title: 'House C');
      b.signInAs(null);
      await pump(t, b);
      unawaited(openPush(nav.currentContext!, {'notice_id': a}));
      await t.pumpAndSettle();
      unawaited(openPush(nav.currentContext!, {'notice_id': bb}));
      await t.pumpAndSettle();
      final login = ModalRoute.of(t.element(find.byType(LoginPage)))!;
      b.signInAs(SeedIds.owner2);
      await t.pump();
      unawaited(openPush(nav.currentContext!, {'notice_id': c}));
      await t.pump();
      nav.currentState!.removeRoute(login, true);
      await t.pumpAndSettle();
      expect(openIds(t).toSet(), {a, bb, c},
          reason: 'the tap during the login close cleared the queued taps');
    });

    testWidgets('cancelled with B and C queued; the next sign-in opens only D',
        (t) async {
      final b = backend();
      final a = like(b);
      final bb = like(b);
      final c = like(b);
      final d = like(b);
      b.signInAs(null);
      await pump(t, b);
      for (final id in [a, bb, c]) {
        unawaited(openPush(nav.currentContext!, {'notice_id': id}));
        await t.pumpAndSettle();
      }
      nav.currentState!.pop(false);
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsNothing);
      expect(nav.currentState!.canPop(), isFalse);
      unawaited(openPush(nav.currentContext!, {'notice_id': d}));
      await t.pumpAndSettle();
      await finishLogin(t, b);
      expect(openIds(t), [d]);
    });

    testWidgets('the host page goes away during the sign-in: nothing opens',
        (t) async {
      final b = backend();
      final a = like(b);
      final bb = like(b);
      b.signInAs(null);
      await pump(t, b);
      unawaited(pushPage<void>(nav.currentContext!, (_) => const _Host()));
      await t.pumpAndSettle();
      final host = t.element(find.byType(_Host).last);
      unawaited(openPush(host, {'notice_id': a}));
      await t.pumpAndSettle();
      unawaited(openPush(nav.currentContext!, {'notice_id': bb}));
      await t.pumpAndSettle();
      nav.currentState!.removeRoute(ModalRoute.of(host)!);
      await t.pumpAndSettle();
      await finishLogin(t, b);
      expect(t.takeException(), isNull);
    });
  });

  group('PushSetup', () {
    testWidgets('a tap between the launch lookup and the first frame opens '
        'above the launch push', (t) async {
      final b = backend();
      final n1 = like(b);
      final n2 = like(b);
      await pump(t, b);
      final m = HeldLaunch();
      addTearDown(m.close);
      final setup = setupFor(m);
      addTearDown(setup.dispose);
      final started = setup.start();
      await t.pump();
      m.launchGate.complete(data(n1));
      m.taps.add(data(n2));
      await started;
      await t.runAsync(() async {});
      expect(find.byType(NoticeDetailPage), findsNothing);
      await t.pumpAndSettle();
      expect(openIds(t), [n1, n2]);
    });

    testWidgets('the launch copy handed over between lookup and first frame '
        'opens once', (t) async {
      final b = backend();
      final n1 = like(b);
      await pump(t, b);
      final m = HeldLaunch();
      addTearDown(m.close);
      final setup = setupFor(m);
      addTearDown(setup.dispose);
      final started = setup.start();
      await t.pump();
      m.launchGate.complete(data(n1));
      m.taps.add(data(n1));
      await started;
      await t.pumpAndSettle();
      expect(openIds(t), [n1]);
    });

    testWidgets('disposed after the launch lookup, before the frame: '
        'nothing opens', (t) async {
      final b = backend();
      final n1 = like(b);
      final n2 = like(b);
      await pump(t, b);
      final m = HeldLaunch();
      addTearDown(m.close);
      final setup = setupFor(m);
      final started = setup.start();
      await t.pump();
      m.taps.add(data(n2));
      await t.pump();
      m.launchGate.complete(data(n1));
      await started;
      setup.dispose();
      await t.pumpAndSettle();
      expect(openIds(t), isEmpty,
          reason: 'a disposed PushSetup opened the launch push and taps');
    });

    testWidgets('disposed while the launch lookup waits: nothing opens',
        (t) async {
      final b = backend();
      final n2 = like(b);
      await pump(t, b);
      final m = HeldLaunch();
      addTearDown(m.close);
      final setup = setupFor(m);
      final started = setup.start();
      await t.pump();
      m.taps.add(data(n2));
      await t.pump();
      setup.dispose();
      m.launchGate.complete(null);
      await started;
      await t.pumpAndSettle();
      expect(openIds(t), isEmpty,
          reason: 'a disposed PushSetup opened a queued tap');
    });

    testWidgets('signed out cold start: launch + 2 taps share one sign-in',
        (t) async {
      final b = backend();
      final n1 = like(b);
      final n2 = like(b);
      final n3 = like(b);
      b.signInAs(null);
      await pump(t, b);
      final m = HeldLaunch();
      addTearDown(m.close);
      final setup = setupFor(m);
      addTearDown(setup.dispose);
      final started = setup.start();
      await t.pump();
      m.taps.add(data(n2));
      m.taps.add(data(n3));
      await t.pump();
      m.launchGate.complete(data(n1));
      await started;
      await t.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      await finishLogin(t, b);
      expect(openIds(t), [n1, n2, n3]);
    });
  });

  group('closeOwnRoute', () {
    testWidgets('covered first page with a sheet over it: the shell takes '
        'its place, the sheet still closes', (t) async {
      final b = backend();
      await pump(t, b, home: const PostPage(postId: 'post_erlan'));
      final house = t.element(find.byType(PostPage));
      unawaited(showModalBottomSheet<void>(
          context: nav.currentContext!,
          builder: (_) => const SizedBox(height: 200, child: Text('sheet'))));
      await t.pumpAndSettle();
      closeOwnRoute(house);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(PostPage, skipOffstage: false), findsNothing);
      expect(find.text('sheet'), findsOneWidget);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(nav.currentState!.canPop(), isFalse);
      expect(find.text('sheet'), findsNothing);
    });

    testWidgets('the sheet itself on a covered-first stack pops only itself',
        (t) async {
      final b = backend();
      await pump(t, b, home: const PostPage(postId: 'post_erlan'));
      late BuildContext sheet;
      unawaited(showModalBottomSheet<void>(
          context: nav.currentContext!,
          builder: (c) {
            sheet = c;
            return const SizedBox(height: 200, child: Text('sheet'));
          }));
      await t.pumpAndSettle();
      closeOwnRoute(t.element(find.byType(PostPage)));
      await t.pumpAndSettle();
      closeOwnRoute(sheet);
      await t.pumpAndSettle();
      expect(find.text('sheet'), findsNothing);
      expect(nav.currentState!.canPop(), isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('called twice on one covered first page: one shell',
        (t) async {
      final b = backend();
      final id = like(b);
      await pump(t, b, home: const PostPage(postId: 'post_erlan'));
      final house = t.element(find.byType(PostPage));
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      closeOwnRoute(house);
      closeOwnRoute(house);
      await t.pumpAndSettle();
      expect(find.byType(NoticeDetailPage), findsOneWidget);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(nav.currentState!.canPop(), isFalse);
      expect(t.takeException(), isNull);
    });
  });

  group('askText labels', () {
    testWidgets('no ok: says Yes; report other and appeal say Send',
        (t) async {
      final b = backend();
      await pump(t, b);
      unawaited(askText(nav.currentContext!, 'Name'));
      await t.pumpAndSettle();
      expect(find.text('Yes'), findsOneWidget);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      unawaited(appealDecision(nav.currentContext!, 'post', 'post_erlan'));
      await t.pumpAndSettle();
      expect(find.text('Send'), findsOneWidget);
      expect(find.text('Yes'), findsNothing);
      // Empty text: Send does nothing.
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(find.text('Send'), findsOneWidget);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      unawaited(
          reportContent(nav.currentContext!, ReportTarget.post, 'post_erlan'));
      await t.pumpAndSettle();
      await t.tap(find.text('Other').last);
      await t.pumpAndSettle();
      expect(find.text('Send'), findsOneWidget);
    });
  });

  group('reasonText in rows', () {
    testWidgets("a person's comment that reads like a code stays as written",
        (t) async {
      final b = backend();
      b.notice(SeedIds.owner2, NoticeKind.postCommented, RefType.post,
          'post_erlan',
          title: 'Erlan house', actorId: SeedIds.mason, text: 'code:ok');
      final n = b.notices.values.last;
      expect(noticeLine(n), endsWith('code:ok'),
          reason: 'a comment typed as "code:ok" shows as a moderator verdict');
    });
  });
  testWidgets('a push while a sign-in page is already up uses that page',
      (t) async {
    final b = backend();
    final a = like(b, title: 'House A');
    b.signInAs(null);
    await pump(t, b);
    var first = false;
    unawaited(requireLogin(nav.currentContext!).then((ok) => first = ok));
    await t.pumpAndSettle();
    unawaited(openPush(nav.currentContext!, {'notice_id': a}));
    await t.pumpAndSettle();
    expect(find.byType(LoginPage, skipOffstage: false), findsOneWidget);
    await finishLogin(t, b);
    expect(first, isTrue);
    expect(openIds(t), [a]);
    expect(find.byType(LoginPage, skipOffstage: false), findsNothing);
  });

  testWidgets('an appeal that fails to send keeps its words', (t) async {
    final b = backend(SeedIds.owner);
    await pump(t, b);
    // Gone from the server: filing fails.
    unawaited(appealDecision(nav.currentContext!, 'post', 'post_nowhere'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'It was fine');
    await t.tap(find.text('Send'));
    await t.pumpAndSettle();
    expect(b.appealsById, isEmpty);
    unawaited(appealDecision(nav.currentContext!, 'post', 'post_nowhere'));
    await t.pumpAndSettle();
    expect(find.text('It was fine'), findsOneWidget);
  });
  testWidgets('a sign-in page covered by a newer page gives way to one on top',
      (t) async {
    final b = backend();
    b.signInAs(null);
    await pump(t, b);
    bool? first;
    bool? second;
    unawaited(requireLogin(nav.currentContext!).then((ok) => first = ok));
    await t.pumpAndSettle();
    // A link opens a page over it.
    unawaited(nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Linked')))));
    await t.pumpAndSettle();
    unawaited(requireLogin(nav.currentContext!).then((ok) => second = ok));
    await t.pumpAndSettle();
    // One sign-in page, in front.
    expect(find.byType(LoginPage, skipOffstage: false), findsOneWidget);
    expect(find.byType(LoginPage), findsOneWidget);
    await finishLogin(t, b);
    expect(first, isTrue);
    expect(second, isTrue);
    expect(find.text('Linked'), findsOneWidget);
    expect(find.byType(LoginPage, skipOffstage: false), findsNothing);
  });
}
