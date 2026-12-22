// ignore_for_file: cascade_invocations
// Probe 10: requireLogin from several features at once (and cancelled), the
// sign-in route across a navigator swap, drafts and open sheets across an
// account switch, and mark-all-read tapped twice / racing a push.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/auth/page.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/trust/page.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'notice_probe7_test.dart' show Probe7;
import 'storage_test.dart' show MemoryFiles;
import 'support/notices_button.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';

final nav = GlobalKey<NavigatorState>();

class P10 extends Probe7 {
  bool failReport = false;
  Completer<void>? markGate;
  int markAllCalls = 0;
  final reasons = <String>[];

  @override
  Future<void> report(ReportTarget target, String targetId, String reason) {
    reasons.add(reason);
    if (failReport) throw const ApiFailure(ApiCodes.network);
    return super.report(target, targetId, reason);
  }

  @override
  Future<void> markAllRead() async {
    markAllCalls++;
    if (markGate case final g?) await g.future;
    return super.markAllRead();
  }
}

P10 backend([String? who = SeedIds.owner2]) {
  final b = P10()..signInAs(who);
  b.notices.clear();
  return b;
}

class _Host extends StatelessWidget {
  const _Host();
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(actions: const [NoticesButton()]), body: const SizedBox());
}

Future<void> pump(WidgetTester t, P10 b,
    {GlobalKey<NavigatorState>? key}) async {
  t.view.physicalSize = const Size(1200, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(TestScope(
      repos: b,
      store: ProjectStore(fileSystem: MemoryFiles()),
      child: MaterialApp(
          navigatorKey: key ?? nav,
          theme: buildTheme(Tokens.light),
          home: const _Host())));
  await t.pumpAndSettle();
}

Future<void> finishLogin(WidgetTester t, P10 b, String who,
    {GlobalKey<NavigatorState>? key}) async {
  final route = ModalRoute.of(t.element(find.byType(LoginPage)))!;
  b.signInAs(who);
  await t.pump();
  (key ?? nav).currentState!.removeRoute(route, true);
  await t.pumpAndSettle();
}

/// Reports post_erlan with a typed reason, as whoever is signed in.
Future<void> reportOther(WidgetTester t, String text) async {
  unawaited(reportContent(nav.currentContext!, ReportTarget.post, 'post_erlan'));
  await t.pumpAndSettle();
  await t.tap(find.text('Other'));
  await t.pumpAndSettle();
  if (text.isNotEmpty) {
    await t.enterText(find.byType(TextField), text);
    await t.tap(find.text('Send'));
    await t.pumpAndSettle();
  }
}

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
    SharedPreferences.setMockInitialValues({});
  });

  group('requireLogin from several features at once', () {
    testWidgets('five callers, cancelled: one page, all false', (t) async {
      final b = backend(null);
      await pump(t, b);
      final results = <bool>[];
      for (var i = 0; i < 5; i++) {
        unawaited(requireLogin(nav.currentContext!).then(results.add));
        await t.pump();
      }
      await t.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(results, List.filled(5, false));
      expect(find.byType(LoginPage), findsNothing);
    });

    testWidgets('cancelled, then asked again in the pop animation, then '
        'signed in: the late caller gets its own page and true', (t) async {
      final b = backend(null);
      await pump(t, b);
      bool? first;
      bool? late;
      unawaited(requireLogin(nav.currentContext!).then((v) => first = v));
      await t.pumpAndSettle();
      nav.currentState!.pop();
      await t.pump(const Duration(milliseconds: 50));
      unawaited(requireLogin(nav.currentContext!).then((v) => late = v));
      await t.pumpAndSettle();
      expect(first, isFalse);
      expect(find.byType(LoginPage), findsOneWidget);
      await finishLogin(t, b, SeedIds.owner2);
      expect(late, isTrue);
      expect(find.byType(LoginPage, skipOffstage: false), findsNothing);
    });

    testWidgets('bell, report, block and a push all wait on one sign-in',
        (t) async {
      final b = backend(null);
      b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post, 'post_erlan',
          title: 'Erlan house', actorId: SeedIds.mason);
      final id = b.notices.keys.last;
      await pump(t, b);
      await t.tap(find.byKey(const Key('notices-button')));
      await t.pumpAndSettle();
      var blocked = 'pending';
      unawaited(blockAccount(nav.currentContext!, SeedIds.mason, 'Mason')
          .then((v) => blocked = '$v'));
      unawaited(
          reportContent(nav.currentContext!, ReportTarget.post, 'post_erlan'));
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      expect(find.byType(LoginPage, skipOffstage: false), findsOneWidget);
      await finishLogin(t, b, SeedIds.owner2);
      expect(t.takeException(), isNull);
      // Each carried on: a block confirm and a report picker, a notice and
      // the centre are somewhere in the stack, no second login.
      expect(find.byType(LoginPage, skipOffstage: false), findsNothing);
      expect(blocked, 'pending', reason: 'block should be asking to confirm');
    });
  });

  testWidgets('navigator swapped while a sign-in is up: a new call opens '
      'a page on the new navigator and completes', (t) async {
    final b = backend(null);
    final other = GlobalKey<NavigatorState>();
    await pump(t, b);
    bool? first;
    unawaited(requireLogin(nav.currentContext!).then((v) => first = v));
    await t.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    // A rebuilt app (other key): the old navigator and its login go away.
    await t.pumpWidget(const SizedBox());
    await pump(t, b, key: other);
    expect(find.byType(LoginPage), findsNothing);
    bool? second;
    unawaited(requireLogin(other.currentContext!).then((v) => second = v));
    await t.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget,
        reason: 'waited on the dead route instead of opening a page');
    await finishLogin(t, b, SeedIds.owner2, key: other);
    expect(second, isTrue);
    // The first caller is told no: its page went with the old navigator.
    expect(first, isFalse);
  });

  group('drafts across accounts', () {
    testWidgets('a failed report draft is not offered to the next account',
        (t) async {
      final b = backend(SeedIds.owner);
      b.failReport = true;
      await pump(t, b);
      await reportOther(t, 'private words of owner');
      expect(b.reasons, ['private words of owner']);
      // Owner signs out; mason signs in on the same phone.
      b.signInAs(null);
      await t.pumpAndSettle();
      b.signInAs(SeedIds.mason);
      await t.pumpAndSettle();
      b.failReport = false;
      await reportOther(t, '');
      expect(find.text('private words of owner'), findsNothing,
          reason: "another account sees the previous account's report draft");
    });

    testWidgets('the same account gets its failed report draft back',
        (t) async {
      final b = backend(SeedIds.owner);
      b.failReport = true;
      await pump(t, b);
      await reportOther(t, 'mine');
      await reportOther(t, '');
      expect(find.text('mine'), findsOneWidget);
    });

    testWidgets('an appeal sheet open across an account switch closes',
        (t) async {
      final b = backend();
      b.notice(SeedIds.owner2, NoticeKind.contentRemoved, RefType.post,
          'post_erlan',
          title: 'code:fake');
      final id = b.notices.keys.last;
      await pump(t, b);
      unawaited(openPush(nav.currentContext!, {'notice_id': id}));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('notice-detail-appeal')));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'owner2 appeal text');
      b.signInAs(SeedIds.mason);
      await t.pumpAndSettle();
      expect(find.text('owner2 appeal text'), findsNothing,
          reason: "the next account sees the previous one's appeal sheet");
    });
  });

  group('mark all read', () {
    testWidgets('tapped twice while the first is in flight: one request',
        (t) async {
      final b = backend();
      for (var i = 0; i < 3; i++) {
        b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post,
            'post_erlan',
            title: 'H$i', actorId: SeedIds.mason);
      }
      await pump(t, b);
      await t.tap(find.byKey(const Key('notices-button')));
      await t.pumpAndSettle();
      b.markGate = Completer<void>();
      await t.tap(find.byKey(const Key('notices-read-all')));
      await t.pump();
      await t.tap(find.byKey(const Key('notices-read-all')));
      await t.pump();
      b.markGate!.complete();
      await t.pumpAndSettle();
      expect(b.markAllCalls, 1, reason: 'read-all is not disabled in flight');
    });

    testWidgets('a push arriving after read-all shows as unread', (t) async {
      final b = backend();
      b.notice(SeedIds.owner2, NoticeKind.postLiked, RefType.post, 'post_erlan',
          title: 'Old', actorId: SeedIds.mason);
      await pump(t, b);
      await t.tap(find.byKey(const Key('notices-button')));
      await t.pumpAndSettle();
      b.markGate = Completer<void>();
      await t.tap(find.byKey(const Key('notices-read-all')));
      await t.pump();
      b.markGate!.complete();
      await t.pumpAndSettle();
      b.notice(SeedIds.owner2, NoticeKind.postCommented, RefType.post,
          'post_erlan',
          title: 'New', actorId: SeedIds.mason, text: 'hello');
      pushArrived(nav.currentContext!);
      await t.pumpAndSettle();
      final read = t.widget<IconButton>(find.byKey(const Key('notices-read-all')));
      expect(read.onPressed, isNotNull);
      expect(find.text('1'), findsWidgets);
    });
  });
}
