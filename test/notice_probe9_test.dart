// ignore_for_file: cascade_invocations
// Probe 9: the newest shared-code changes and how they meet. SheetAnswers
// (confirmDialog / askText) across widths 320–1024, text scales 1.0–2.0
// and all six languages; the house bottom bar for owner / visitor / reuse
// at many widths and scales; the sign-in page closing itself on top, under
// a newer page and as the first route; push taps interleaved with sheets
// and sign-ins.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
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
final scale = ValueNotifier<double>(1);

class _Host extends StatelessWidget {
  const _Host();
  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(actions: const [NoticesButton()]),
      body: const SizedBox());
}

class _Plain extends StatelessWidget {
  const _Plain(this.label);
  final String label;
  @override
  Widget build(BuildContext context) =>
      Scaffold(appBar: AppBar(title: Text(label)), body: const SizedBox());
}

Probe7 backend([String? who = SeedIds.owner2]) {
  final b = Probe7()..signInAs(who);
  b.notices.clear();
  return b;
}

Widget app(Object repos, Widget home) => TestScope(
    repos: repos,
    store: ProjectStore(fileSystem: MemoryFiles()),
    child: MaterialApp(
        navigatorKey: nav,
        theme: buildTheme(Tokens.light),
        home: home,
        builder: (c, child) => ValueListenableBuilder<double>(
            valueListenable: scale,
            builder: (c, s, _) => MediaQuery(
                data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(s)),
                child: child!))));

void size(WidgetTester t, double w, double h) {
  t.view.physicalSize = Size(w, h);
  t.view.devicePixelRatio = 1;
}

Future<void> pump(WidgetTester t, Object repos,
    {Widget home = const _Host(), Size at = const Size(1200, 2400)}) async {
  size(t, at.width, at.height);
  addTearDown(t.view.reset);
  scale.value = 1;
  await t.pumpWidget(app(repos, home));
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

Map<String, dynamic> data(String id) =>
    {'notice_id': id, 'kind': 'postLiked', 'ref_id': 'post_erlan'};

/// Signs in the way the page does: the account is set, then the page
/// closes itself with closeOwnRoute(context, true).
Future<void> loginCloses(WidgetTester t, Probe7 b) async {
  final ctx = t.element(find.byType(LoginPage, skipOffstage: false).first);
  b.signInAs(SeedIds.owner2);
  await t.pump();
  closeOwnRoute(ctx, true);
  await t.pumpAndSettle();
}

/// Whether [text]'s paragraph broke onto more lines than its words need.
bool wraps(WidgetTester t, Finder text) {
  final rp = t.renderObject<RenderParagraph>(text);
  final tp = TextPainter(
      text: rp.text,
      textDirection: TextDirection.ltr,
      textScaler: rp.textScaler)
    ..layout();
  final w = tp.width;
  tp.dispose();
  return w > rp.size.width + 0.5;
}

/// Whether a one-line label cut its words with an ellipsis.
bool cut(WidgetTester t, Finder text) =>
    t.renderObject<RenderParagraph>(text).didExceedMaxLines;

Finder inAnswers(Type type) => find.descendant(
    of: find.byType(SheetAnswers), matching: find.byType(type));

Finder label(Finder button) =>
    find.descendant(of: button, matching: find.byType(RichText)).first;

const widths = [320.0, 360.0, 390.0, 414.0, 600.0, 768.0, 1024.0];
const scales = [1.0, 1.15, 1.3, 1.5, 1.75, 2.0];

double heightFor(double w) => w >= 1024 ? 768 : (w >= 768 ? 1024 : 700);

/// Checks the open sheet's two answers: on screen, hittable, and side by
/// side only when each label fits on one line.
void checkAnswers(WidgetTester t, String where, List<String> problems) {
  final err = t.takeException();
  if (err != null) problems.add('$where: $err');
  final yes = inAnswers(FilledButton);
  final no = inAnswers(OutlinedButton);
  if (yes.hitTestable().evaluate().length != 1 ||
      no.hitTestable().evaluate().length != 1) {
    problems.add('$where: a button is not hittable');
    return;
  }
  final screen = Offset.zero & t.view.physicalSize;
  for (final b in [yes, no]) {
    final r = t.getRect(b);
    if (!screen.inflate(0.5).contains(r.topLeft) ||
        !screen.inflate(0.5).contains(r.bottomRight)) {
      problems.add('$where: button off screen $r');
    }
  }
  final ry = t.getRect(yes);
  final rn = t.getRect(no);
  final sideBySide = (ry.top - rn.top).abs() < 1;
  if (sideBySide) {
    for (final (n, b) in [('ok', yes), ('cancel', no)]) {
      if (wraps(t, label(b))) {
        problems.add('$where: side by side but the $n label '
            '"${(t.widget<RichText>(label(b)).text as TextSpan).toPlainText()}" '
            'breaks onto two lines (${t.getSize(b).width.toStringAsFixed(0)} wide)');
      }
    }
  } else if (ry.top > rn.top) {
    problems.add('$where: stacked with the answer below cancel');
  }
}

/// A long answer some sheets give (trust, appeals, blocks).
const longOk = {
  AppLang.zh: '永久删除这套房子',
  AppLang.kk: 'Бұл үйді біржола жою',
  AppLang.ru: 'Удалить этот дом навсегда',
  AppLang.en: 'Delete this house forever',
  AppLang.ky: 'Бул үйдү биротоло өчүрүү',
  AppLang.uz: 'Bu uyni butunlay oʻchirish',
};

void main() {
  setUp(() {
    appLang = AppLang.en;
    scale.value = 1;
    Routes.pages = appPage;
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => appLang = AppLang.en);

  group('confirmDialog across sizes, scales and languages', () {
    for (final lang in AppLang.values) {
      testWidgets('$lang: no overflow, both hittable, the tapped one answers',
          (t) async {
        appLang = lang;
        final b = backend();
        await pump(t, b);
        final problems = <String>[];
        for (final w in widths) {
          size(t, w, heightFor(w));
          for (final s in scales) {
            scale.value = s;
            await t.pumpAndSettle();
            for (final ok in [null, longOk[lang]]) {
              for (final answerYes in [true, false]) {
                final where = '$lang ${w.toInt()} x$s ok=${ok ?? 'default'}';
                final f = confirmDialog(nav.currentContext!, 'Delete the house?',
                    body: 'It leaves the feed and its comments go with it.',
                    ok: ok,
                    danger: true);
                await t.pumpAndSettle();
                checkAnswers(t, where, problems);
                await t.tap(answerYes
                    ? inAnswers(FilledButton)
                    : inAnswers(OutlinedButton),
                    warnIfMissed: false);
                await t.pumpAndSettle();
                if (find.byType(SheetAnswers).evaluate().isNotEmpty) {
                  problems.add('$where: sheet still open after tap');
                  Navigator.of(t.element(find.byType(SheetAnswers))).pop();
                  await t.pumpAndSettle();
                }
                final got = await f;
                if (got != answerYes) {
                  problems.add('$where: tapped ${answerYes ? 'yes' : 'cancel'} '
                      'but got $got');
                }
              }
            }
          }
        }
        expect(problems, isEmpty, reason: problems.take(25).join('\n'));
      });
    }
  });

  group('askText across sizes, scales and languages', () {
    for (final lang in AppLang.values) {
      testWidgets('$lang: typed text comes back on ok, null on cancel',
          (t) async {
        appLang = lang;
        final b = backend();
        await pump(t, b);
        final problems = <String>[];
        for (final w in [320.0, 375.0, 768.0, 1024.0]) {
          size(t, w, heightFor(w));
          for (final s in [1.0, 1.3, 2.0]) {
            scale.value = s;
            await t.pumpAndSettle();
            for (final answerYes in [true, false]) {
              final where = '$lang ${w.toInt()} x$s';
              final f = askText(nav.currentContext!, 'Why?',
                  hint: 'Say why', ok: answerYes ? null : longOk[lang]);
              await t.pumpAndSettle();
              await t.enterText(find.byType(TextField).last, '  Roof leaks ');
              await t.pumpAndSettle();
              checkAnswers(t, where, problems);
              await t.tap(
                  answerYes
                      ? inAnswers(FilledButton)
                      : inAnswers(OutlinedButton),
                  warnIfMissed: false);
              await t.pumpAndSettle();
              final got = await f;
              final want = answerYes ? 'Roof leaks' : null;
              if (got != want) problems.add('$where: got $got, want $want');
            }
          }
        }
        expect(problems, isEmpty, reason: problems.take(25).join('\n'));
      });
    }

    testWidgets('empty text: ok does nothing, the sheet stays', (t) async {
      final b = backend();
      await pump(t, b, at: const Size(320, 568));
      scale.value = 2;
      final f = askText(nav.currentContext!, 'Why?');
      await t.pumpAndSettle();
      await t.tap(inAnswers(FilledButton));
      await t.pumpAndSettle();
      expect(find.byType(SheetAnswers), findsOneWidget);
      await t.tap(inAnswers(OutlinedButton));
      await t.pumpAndSettle();
      expect(await f, isNull);
    });

    for (final lang in [AppLang.en, AppLang.ru, AppLang.ky]) {
      testWidgets(
          '$lang small phone (320x568) with the keyboard up at x2: '
          'the sheet fits and both answers can be tapped', (t) async {
        appLang = lang;
        final b = backend();
        await pump(t, b, at: const Size(320, 568));
        scale.value = 2;
        await t.pumpAndSettle();
        t.view.viewInsets = const FakeViewPadding(bottom: 216);
        final f = askText(nav.currentContext!, 'Why are you reporting this?',
            hint: 'Say why');
        await t.pumpAndSettle();
        // Above the keyboard there is room for little: the sheet scrolls
        // to its answers.
        expect(t.takeException(), isNull);
        await t.ensureVisible(find.byType(SheetAnswers));
        await t.pumpAndSettle();
        final problems = <String>[];
        checkAnswers(t, '$lang 320x568 kb x2', problems);
        expect(problems, isEmpty, reason: problems.join('\n'));
        await t.enterText(find.byType(TextField).last, 'Spam');
        await t.tap(inAnswers(FilledButton));
        await t.pumpAndSettle();
        expect(await f, 'Spam');
      });
    }
  });

  group('sheets inside a tablet layout', () {
    for (final at in [const Size(768, 1024), const Size(1024, 768)]) {
      testWidgets('${at.width.toInt()}x${at.height.toInt()}: sheet over a '
          'pushed page, side by side, the yes answers', (t) async {
        final b = backend();
        await pump(t, b, at: at);
        unawaited(nav.currentState!.push(MaterialPageRoute<void>(
            builder: (_) => const _Plain('Pushed'))));
        await t.pumpAndSettle();
        for (final s in scales) {
          scale.value = s;
          await t.pumpAndSettle();
          final f = confirmDialog(nav.currentContext!, 'Leave?');
          await t.pumpAndSettle();
          final problems = <String>[];
          checkAnswers(t, 'tablet x$s', problems);
          expect(problems, isEmpty, reason: problems.join('\n'));
          await t.tap(inAnswers(FilledButton));
          await t.pumpAndSettle();
          expect(await f, isTrue);
          expect(find.text('Pushed'), findsOneWidget);
        }
      });
    }
  });

  group('house bottom bar', () {
    final roles = {
      'owner': SeedIds.electrician,
      'visitor+reuse': SeedIds.owner2,
      'visitor no reuse': SeedIds.mason,
    };
    for (final MapEntry(key: role, value: who) in roles.entries) {
      for (final lang in [AppLang.en, AppLang.ru, AppLang.ky, AppLang.zh]) {
        testWidgets('$role $lang: no overflow, main action hittable',
            (t) async {
          appLang = lang;
          final b = backend(who);
          final p = b.posts['post_erlan']!;
          b.posts['post_erlan'] =
              p.copyWith(likeCount: 1234, commentCount: 567);
          final snap = b.snapshots[p.snapshotId]!;
          if (role == 'visitor no reuse') {
            b.snapshots[p.snapshotId] = DesignSnapshot(
                id: snap.id,
                ownerId: snap.ownerId,
                projectId: snap.projectId,
                projectName: snap.projectName,
                designUpdatedAt: snap.designUpdatedAt,
                extractedAt: snap.extractedAt,
                stages: snap.stages,
                lines: snap.lines,
                summary: snap.summary,
                preview: snap.preview);
          }
          await pump(t, b, home: const PostPage(postId: 'post_erlan'));
          final problems = <String>[];
          final cuts = <String>[];
          for (final w in [320.0, 360.0, 390.0, 430.0, 600.0,
            768.0, 1024.0]) {
            size(t, w, heightFor(w));
            for (final s in [1.0, 1.15, 1.3, 1.5, 2.0]) {
              scale.value = s;
              await t.pumpAndSettle();
              final where = '$role $lang ${w.toInt()} x$s';
              // Overflow reports name no widget and come once per flex;
              // the fact sheet's cost row has its own test. The bar is
              // checked by where its buttons land.
              t.takeException();
              final main = role == 'visitor no reuse'
                  ? find.byKey(const Key('post-comment'))
                  : find.byKey(const Key('post-main-action'));
              if (main.hitTestable().evaluate().isEmpty) {
                problems.add('$where: main action not hittable');
                continue;
              }
              final r = t.getRect(main);
              if (r.right > w + 0.5 || r.left < -0.5) {
                problems.add('$where: main action off screen $r');
              }
              if (role != 'visitor no reuse') {
                final txt = find
                    .descendant(of: main, matching: find.byType(RichText))
                    .last;
                if (cut(t, txt)) cuts.add(where);
              }
            }
          }
          expect(problems, isEmpty, reason: problems.take(25).join('\n'));
          // Words cut with an ellipsis are not an error but are worth seeing.
          if (cuts.isNotEmpty) {
            // ignore: avoid_print
            print('PROBE9 label cut ($role $lang): ${cuts.join(', ')}');
          }
        });
      }
    }

    for (final (w, sc) in [(320.0, 1.5), (320.0, 2.0), (375.0, 2.0)]) {
      testWidgets('visitor+reuse, everyday counts (24 likes, 7 comments) at '
          '${w.toInt()} x$sc: the bar fits, Start from this can be tapped',
          (t) async {
        final b = backend();
        final p = b.posts['post_erlan']!;
        b.posts['post_erlan'] = p.copyWith(likeCount: 24, commentCount: 7);
        await pump(t, b,
            home: const PostPage(postId: 'post_erlan'), at: Size(w, 700));
        scale.value = sc;
        await t.pumpAndSettle();
        // The fact sheet's cost row overflows here: its own test.
        t.takeException();
        final main = find.byKey(const Key('post-main-action'));
        expect(main.hitTestable(), findsOneWidget);
        expect(t.getSize(main).width, greaterThan(88),
            reason: 'the main button is squeezed to '
                '${t.getSize(main).width.toStringAsFixed(0)} wide');
        for (final k in [main, find.byKey(const Key('post-comment'))]) {
          expect(t.getRect(k).right, lessThanOrEqualTo(w - 19));
        }
      });
    }

    testWidgets('owner tight bar: summary above a full-width share button',
        (t) async {
      final b = backend(SeedIds.electrician);
      await pump(t, b,
          home: const PostPage(postId: 'post_erlan'), at: const Size(320, 700));
      scale.value = 1.3;
      await t.pumpAndSettle();
      t.takeException(); // the fact sheet's cost row: its own test below
      final main = find.byKey(const Key('post-main-action'));
      // ActionBar padding 20 each side.
      expect(t.getSize(main).width, closeTo(320 - 40, 1));
    });
  });

  group('house facts', () {
    for (final lang in [AppLang.en, AppLang.ru]) {
      testWidgets('$lang 320 wide x1.3: the cost estimate row fits',
          (t) async {
        appLang = lang;
        final b = backend();
        await pump(t, b,
            home: const PostPage(postId: 'post_erlan'),
            at: const Size(320, 700));
        scale.value = 1.3;
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  });

  group('sign-in closes itself', () {
    testWidgets('pushed over a page: closes with true, the page stays',
        (t) async {
      final b = backend(null);
      await pump(t, b);
      final ok = requireLogin(nav.currentContext!);
      await t.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      await loginCloses(t, b);
      expect(await ok, isTrue);
      expect(find.byType(LoginPage), findsNothing);
      expect(find.byType(_Host), findsOneWidget);
    });

    testWidgets('under a newer page: goes quietly with true, newer page stays',
        (t) async {
      final b = backend(null);
      await pump(t, b);
      final ok = requireLogin(nav.currentContext!);
      await t.pumpAndSettle();
      unawaited(nav.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const _Plain('Newer'))));
      await t.pumpAndSettle();
      await loginCloses(t, b);
      expect(await ok, isTrue);
      expect(find.byType(LoginPage, skipOffstage: false), findsNothing);
      expect(find.text('Newer'), findsOneWidget);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.byType(_Host), findsOneWidget);
    });

    testWidgets('the first route, on top: the shell takes its place',
        (t) async {
      final b = backend(null);
      await pump(t, b, home: const LoginPage());
      await loginCloses(t, b);
      expect(find.byType(LoginPage, skipOffstage: false), findsNothing);
      expect(nav.currentState!.canPop(), isFalse);
      expect(t.takeException(), isNull);
    });

    testWidgets('the first route under a newer page: newer stays on top, '
        'the shell is under it', (t) async {
      final b = backend(null);
      await pump(t, b, home: const LoginPage());
      unawaited(nav.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const _Plain('Newer'))));
      await t.pumpAndSettle();
      await loginCloses(t, b);
      expect(find.text('Newer'), findsOneWidget);
      expect(find.byType(LoginPage, skipOffstage: false), findsNothing);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(nav.currentState!.canPop(), isFalse);
      expect(find.byType(LoginPage), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('closed twice (two sign-ins finishing): one close, '
        'the page under stays', (t) async {
      final b = backend(null);
      await pump(t, b);
      unawaited(nav.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const _Plain('Under'))));
      await t.pumpAndSettle();
      final ok = requireLogin(nav.currentContext!);
      await t.pumpAndSettle();
      final ctx = t.element(find.byType(LoginPage));
      b.signInAs(SeedIds.owner2);
      closeOwnRoute(ctx, true);
      closeOwnRoute(ctx, true);
      await t.pumpAndSettle();
      expect(await ok, isTrue);
      expect(find.text('Under'), findsOneWidget);
    });

  });

  group('push taps interleaved', () {
    testWidgets('signed in, a sheet open: the notice opens above it; back, '
        'the sheet still answers', (t) async {
      final b = backend();
      final a = like(b);
      await pump(t, b, at: const Size(360, 700));
      scale.value = 2;
      await t.pumpAndSettle();
      final f = confirmDialog(nav.currentContext!, 'Leave?');
      await t.pumpAndSettle();
      unawaited(openPush(nav.currentContext!, data(a)));
      await t.pumpAndSettle();
      expect(openIds(t), [a]);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.byType(SheetAnswers), findsOneWidget);
      await t.tap(inAnswers(OutlinedButton));
      await t.pumpAndSettle();
      expect(await f, isFalse);
    });

    testWidgets('signed out, a sheet open: tap, tap again, sign in; both '
        'open once, the sheet is still under them', (t) async {
      final b = backend();
      final a = like(b, title: 'House A');
      final c = like(b, title: 'House C');
      b.signInAs(null);
      await pump(t, b);
      final f = confirmDialog(nav.currentContext!, 'Leave?');
      await t.pumpAndSettle();
      for (final id in [a, c, a]) {
        unawaited(openPush(nav.currentContext!, data(id)));
        await t.pumpAndSettle();
      }
      expect(find.byType(LoginPage), findsOneWidget);
      await loginCloses(t, b);
      expect(openIds(t), [c, a]);
      nav.currentState!
        ..pop()
        ..pop();
      await t.pumpAndSettle();
      expect(find.byType(SheetAnswers), findsOneWidget);
      await t.tap(inAnswers(FilledButton));
      await t.pumpAndSettle();
      expect(await f, isTrue);
    });

    testWidgets('a sign-in opened by another action, then a push tap: one '
        'sign-in page, and both the action and the notice go on', (t) async {
      final b = backend();
      final a = like(b);
      b.signInAs(null);
      await pump(t, b);
      final ok = requireLogin(nav.currentContext!);
      await t.pumpAndSettle();
      unawaited(openPush(nav.currentContext!, data(a)));
      await t.pumpAndSettle();
      final logins =
          find.byType(LoginPage, skipOffstage: false).evaluate().length;
      // Sign in on the top one, as the person would.
      final ctx = t.element(find.byType(LoginPage, skipOffstage: false).last);
      b.signInAs(SeedIds.owner2);
      await t.pump();
      closeOwnRoute(ctx, true);
      await t.pumpAndSettle();
      expect(openIds(t), [a]);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.byType(LoginPage), findsNothing,
          reason: 'signed in, but a sign-in page is still there under the '
              'notice');
      expect(await ok.timeout(const Duration(seconds: 1), onTimeout: () => false),
          isTrue);
      expect(logins, 1,
          reason: 'a push tap during a sign-in started elsewhere stacked a '
              'second sign-in page');
    });

    testWidgets('PushSetup tap while the first-route sign-in is under a '
        'newer page: the notice opens once after sign-in', (t) async {
      final b = backend();
      final a = like(b);
      b.signInAs(null);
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
      m.launchGate.complete(null);
      await started;
      m.taps.add(data(a));
      await t.pumpAndSettle();
      expect(find.byType(LoginPage), findsOneWidget);
      m.taps.add(data(a));
      await t.pumpAndSettle();
      await loginCloses(t, b);
      expect(openIds(t), [a]);
      expect(t.takeException(), isNull);
    });
  });

  // Last: its real token save leaves work a later fake-async test hangs on.
  group('sign-in over HTTP', () {
    testWidgets('real page over HTTP: a dev sign-in held while a newer page '
        'opens; it closes under it and the caller gets true', (t) async {
      final api = FakeApi();
      final gate = Completer<void>();
      Future<http.Response> handle(http.Request r) async {
        if (r.url.path == '/auth/oauth/dev') {
          await gate.future;
          return api.ok({...api.tokens(), 'user': FakeApi.user, 'is_new': false});
        }
        return api.handle(r);
      }

      final repos = TestHttp('https://api.test', client: MockClient(handle));
      await pump(t, repos, home: const _Plain('Host'));
      final ok = requireLogin(nav.currentContext!);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('dev-login-name')), 'Ana');
      await t.ensureVisible(find.byKey(const Key('dev-login')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('dev-login')));
      await t.pump();
      unawaited(nav.currentState!.push(
          MaterialPageRoute<void>(builder: (_) => const _Plain('Newer'))));
      await t.pumpAndSettle();
      gate.complete();
      await t.pumpAndSettle();
      expect(await ok, isTrue);
      expect(find.text('Newer'), findsOneWidget);
      expect(find.byType(LoginPage, skipOffstage: false), findsNothing);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.text('Host'), findsOneWidget);
    });
  });
}
