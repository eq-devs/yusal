import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/auth/page.dart';
import 'package:yusal/features/backup/page.dart' show PlatformReload;
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render3d/house_still.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/projects/page.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/home/pages/critiques.dart';
import 'package:yusal/features/home/pages/publish_post.dart';
import '../support/mock/mock_seed.dart' show SeedIds;
import 'package:yusal/features/shell/widgets/compare.dart';
import 'package:yusal/features/shell/widgets/my_home.dart';
import 'package:yusal/features/shell/widgets/my_house.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/next_step_later.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/features/voice/actions/actions.dart';
import 'package:yusal/features/voice/state/executor.dart';
import 'package:yusal/features/voice/state/session.dart';
import '../support/mock/backend.dart';
import '../support/mock/mock_backend.dart';
import '../voice/session_test.dart' show ScriptedBackend;

import 'explore_test.dart' show launch, showing;
import 'ux_round_test.dart' show phone;

Future<void> _add(WidgetTester t, ProjectStore store, String name) async {
  var id = 0;
  await store.createProject(createHouse(
      name: name,
      width: 10000,
      depth: 13000,
      columns: 1,
      rows: 1,
      timestamp: '2026-11-04T00:00:00Z',
      newId: () => '${name.hashCode}_${id++}'));
  // A design put in the store behind the shell's back is announced, as a
  // restored backup is.
  t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
  await t.pumpAndSettle();
}

Future<void> _addTemplate(WidgetTester t, ProjectStore store) async {
  var id = 0;
  await store.createProject(
      createKazakhTemplate('2026-11-04T00:00:00Z', () => 'k${id++}'));
  t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
  await t.pumpAndSettle();
}

/// The first tab, My home: my house, large, and what it costs, what is
/// wrong with it and what others said.
void main() {
  testWidgets('with no house My home offers the ways to start', (t) async {
    await launch(t, size: phone, home: true);
    expect(find.byKey(const Key('home-start')), findsOneWidget);
    expect(find.byKey(const Key('home-new')), findsOneWidget);
    expect(find.byKey(const Key('home-more')), findsOneWidget);
    expect(find.byKey(const Key('home-price')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('on a tiny phone with larger text the house is still there',
      (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final (_, store) = await launch(t,
        size: const Size(320, 568), lang: AppLang.ru, home: true);
    await _addTemplate(t, store);
    expect(t.getSize(find.byKey(const Key('home-pages'))).height,
        greaterThanOrEqualTo(120));
    // What does not fit is a scroll away, not under the bar.
    expect(t.takeException(), isNull);
    final open = find.byKey(const Key('home-edit'));
    await t.ensureVisible(open);
    await t.pumpAndSettle();
    expect(open.hitTestable(), findsOneWidget);
  });

  testWidgets('signed out, saying the house asks to sign in first',
      (t) async {
    final before = VoiceSession.current;
    addTearDown(() => VoiceSession.current = before);
    await launch(t, size: phone, home: true);
    VoiceSession.current = VoiceSession(
        backend: ScriptedBackend([]),
        executor: ActionExecutor(appActions, confirm: (_, __) async => true),
        repos: voiceRepos(MockBackend(latency: Duration.zero, seed: false)),
        loggedIn: () => false,
        sessionId: 's1');
    await t.tap(find.byKey(const Key('home-more')));
    await t.pumpAndSettle();
    final voice = find.byKey(const Key('start-voice'));
    expect(voice, findsOneWidget);
    expect(find.text('登录后就能用'), findsOneWidget);
    await t.tap(voice);
    await t.pumpAndSettle();
    expect(find.byType(LoginPage), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the answers show the house and its cost as they change',
      (t) async {
    await launch(t, size: phone, home: true, as: SeedIds.owner);
    await t.tap(find.byKey(const Key('home-new')));
    await t.pumpAndSettle();
    expect(find.text('你想要什么样的家'), findsOneWidget);
    expect(find.byKey(const Key('wish-preview')), findsOneWidget);
    String cost() => t.widget<Text>(find.byKey(const Key('wish-cost'))).data!;
    final one = cost();
    await t.tap(find.byKey(const Key('wizard-floors-2')));
    await t.pumpAndSettle();
    expect(cost(), isNot(one));
    // A wish that cannot be drawn shows no house.
    await t.enterText(find.byType(TextField).first, '2');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('wish-preview')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('raising a house asks to sign in first, and keeps the answers',
      (t) async {
    final (b, store) = await launch(t, size: phone, home: true);
    await t.tap(find.byKey(const Key('home-new')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('wizard-bedrooms-4')));
    await t.ensureVisible(find.byKey(const Key('wizard-go')));
    await t.pumpAndSettle();
    expect(find.text('立起来'), findsOneWidget);
    await t.tap(find.byKey(const Key('wizard-go')));
    await t.pumpAndSettle();
    expect(showing<LoginPage>(t), isTrue);
    expect(await store.listProjects(), isEmpty);
    // Back without signing in: the answers are still there.
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('wizard-go')), findsOneWidget);
    expect(await store.listProjects(), isEmpty);
    // Signed in, the same button raises it.
    b.signInAs(SeedIds.owner);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('wizard-go')));
    await t.pumpAndSettle();
    if (find.byKey(const Key('plan-0')).evaluate().isNotEmpty) {
      await t.tap(find.byKey(const Key('plan-0')));
      await t.pumpAndSettle();
    }
    expect(showing<LoginPage>(t), isFalse);
    expect(await store.listProjects(), hasLength(1));
    expect(showing<HouseEditor>(t), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('other ways to start are on one sheet', (t) async {
    await launch(t, size: phone, home: true);
    await t.tap(find.byKey(const Key('home-more')));
    await t.pumpAndSettle();
    for (final k in ['wizard', 'blank', 'sketch', 'import']) {
      expect(find.byKey(Key('start-$k')), findsOneWidget, reason: k);
    }
  });

  testWidgets('my house shows its cost and what to look at', (t) async {
    final (_, store) = await launch(t, size: phone, home: true);
    await _add(t, store, '我的测试设计');
    expect(find.text('我的测试设计'), findsOneWidget);
    expect(find.byKey(const Key('home-edit')), findsOneWidget);
    expect(find.text('造价'), findsOneWidget);
    expect(find.text('个问题'), findsOneWidget);
    // Not published yet: the way to ask for reviews.
    expect(find.byKey(const Key('home-ask')), findsOneWidget);
    final figures =
        HouseFigures.of((await store.listProjects()).single.document,
            book: null)!;
    expect(figures.estimate.total, greaterThan(0));
    expect(t.takeException(), isNull);
  });

  testWidgets('the next step says one thing and why, and starts it',
      (t) async {
    final (_, store) = await launch(t, size: phone, home: true);
    await _addTemplate(t, store);
    final card = t.getRect(find.byKey(const Key('home-next')));
    expect(card.top,
        greaterThan(t.getRect(find.byKey(const Key('home-price'))).bottom));
    expect(card.bottom,
        lessThan(t.getRect(find.byKey(const Key('home-edit'))).top));
    expect(find.text('下一步：选建房地区'), findsOneWidget);
    await t.tap(find.byKey(const Key('home-next-start')));
    await t.pumpAndSettle();
    // Where the house is priced.
    expect(find.text('单价和算法'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('left for later the next step goes, and stays gone', (t) async {
    final (_, store) = await launch(t, size: phone, home: true);
    await _addTemplate(t, store);
    await t.tap(find.byKey(const Key('home-next-later')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('home-next')), findsNothing);
    expect(find.byKey(const Key('home-edit')), findsOneWidget);
    final later = await NextStepLater.read();
    expect(later.values.single.step, 'prices');
    expect(later.values.single.until.isAfter(DateTime.now()), isTrue);
    // Another thing to do shows at once.
    final entry = (await store.listProjects()).single;
    final doc = entry.document;
    final done = executeCommand(
        extractDesignState(doc),
        DesignCommand('SetCost', {'region': 'almaty'}),
        CommandContext(newId: () => 'n', now: () => 'unused')) as Applied;
    await store.saveProject(
        entry.id, composeDocument(doc.meta, done.newState));
    t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('home-next')), findsOneWidget);
    expect(find.text('下一步：选建房地区'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('the next step leaves the house its room on a small phone',
      (t) async {
    final (_, store) =
        await launch(t, size: const Size(320, 568), home: true);
    await _addTemplate(t, store);
    expect(find.byKey(const Key('home-next')), findsOneWidget);
    final id = (await store.listProjects()).single.id;
    expect(t.getSize(find.byKey(Key('home-house-$id'))).height,
        greaterThan(100));
    expect(t.takeException(), isNull);
  });

  testWidgets("the house stands on the page's margins, at any width",
      (t) async {
    for (final width in [320.0, 390.0, 800.0]) {
      final (_, store) =
          await launch(t, size: Size(width, 844), home: true);
      await _add(t, store, '我的测试设计');
      final id = (await store.listProjects()).first.id;
      final card = t.getRect(find.byKey(Key('home-house-$id')));
      final button = t.getRect(find.byKey(const Key('home-edit')));
      expect(card.left, closeTo(button.left, 0.5), reason: '$width');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the Discover feed no longer carries my house', (t) async {
    final (_, store) = await launch(t, size: phone);
    await _add(t, store, '我的测试设计');
    expect(
        find.descendant(
            of: find.byType(HomePage),
            matching: find.byKey(const Key('home-edit'))),
        findsNothing);
    expect(find.byKey(const Key('explore-search')), findsOneWidget);
  });

  for (final (key, tab) in [('home-issues', 'iss'), ('home-price', 'cost')]) {
    testWidgets('$key opens the design on $tab', (t) async {
      final (_, store) = await launch(t, size: phone, home: true);
      await _add(t, store, '我的测试设计');
      await t.ensureVisible(find.byKey(Key(key)));
      await t.pumpAndSettle();
      await t.tap(find.byKey(Key(key)));
      await t.pumpAndSettle();
      expect(t.widget<HouseEditor>(find.byType(HouseEditor)).initialTab, tab);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('asking others opens publishing for this house', (t) async {
    final (_, store) = await launch(t, size: phone, home: true);
    await _add(t, store, '我的测试设计');
    await t.ensureVisible(find.byKey(const Key('home-ask')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-ask')));
    await t.pumpAndSettle();
    expect(showing<PublishPostPage>(t), isTrue);
  });

  testWidgets('what others said opens on a page of its own, back to design',
      (t) async {
    final (b, store) =
        await launch(t, size: phone, home: true, as: SeedIds.owner);
    await _add(t, store, '我的测试设计');
    await t.ensureVisible(find.byKey(const Key('home-ask')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-ask')));
    await t.pumpAndSettle();
    await t.tap(find.text('发布'));
    await t.pumpAndSettle();
    final post = (await b.myPosts()).firstWhere((p) => p.title == '我的测试设计');
    b.signInAs(SeedIds.mason);
    await b.comment(post.id, '厨房太大了');
    b.signInAs(SeedIds.owner);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const Key('home-reviews')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-reviews')));
    await t.pumpAndSettle();
    expect(showing<CritiquesPage>(t), isTrue);
    expect(find.text('1 条点评'), findsOneWidget);
    expect(find.text('厨房太大了'), findsOneWidget);
    await t.tap(find.byKey(const Key('critiques-edit')));
    await t.pumpAndSettle();
    expect(showing<CritiquesPage>(t), isFalse);
    expect(showing<HouseEditor>(t), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('sending out opens the design with one sheet of ways',
      (t) async {
    final (_, store) = await launch(t, size: phone, home: true);
    await _add(t, store, '我的测试设计');
    await t.tap(find.byKey(const Key('home-share')));
    await t.pumpAndSettle();
    expect(showing<HouseEditor>(t), isTrue);
    for (final k in ['pdf', 'materials', 'png', 'export', 'post']) {
      expect(find.byKey(ValueKey('more-$k')), findsOneWidget, reason: k);
    }
    // The community is one of them.
    await t.ensureVisible(find.byKey(const ValueKey('more-post')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('more-post')));
    await t.pumpAndSettle();
    expect(showing<PublishPostPage>(t), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('two of my houses stand side by side, and the other opens',
      (t) async {
    final (_, store) = await launch(t, size: phone, home: true);
    await _add(t, store, '第一栋');
    await _add(t, store, '第二栋');
    await t.tap(find.byTooltip('更多').first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('house-compare')));
    await t.pumpAndSettle();
    expect(showing<ComparePage>(t), isTrue);
    expect(showing<HouseEditor>(t), isFalse);
    final page = find.byType(ComparePage);
    for (final name in ['第一栋', '第二栋']) {
      expect(find.descendant(of: page, matching: find.text(name)),
          findsOneWidget);
    }
    for (final row in ['cost', 'area', 'walls', 'front', 'bedrooms', 'back']) {
      expect(find.byKey(Key('compare-$row')), findsOneWidget, reason: row);
    }
    // Two designs only: nothing to change to.
    expect(find.byKey(const Key('compare-swap')), findsNothing);
    final shown = t.widget<ComparePage>(page).first.id;
    await t.tap(find.byKey(const Key('compare-open')));
    await t.pumpAndSettle();
    expect(showing<ComparePage>(t), isFalse);
    expect(t.widget<HouseEditor>(find.byType(HouseEditor)).entry.id,
        isNot(shown));
    expect(t.takeException(), isNull);
  });

  testWidgets('costs in two currencies are not called cheaper', (t) async {
    final (_, store) = await launch(t, size: phone, home: true);
    await _add(t, store, '第一栋');
    // The other house is priced in yuan: its total is a smaller number,
    // not a cheaper house.
    var id = 0;
    final plain = createHouse(
        name: '第二栋',
        width: 10000,
        depth: 13000,
        columns: 1,
        rows: 1,
        timestamp: '2026-11-04T00:00:00Z',
        newId: () => 'cny_${id++}');
    await store.createProject(withExtras(
        plain,
        plain.extras.copyWith(
            cost: plain.extras.cost.copyWith(currency: Currency.cny))));
    t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('更多').first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('house-compare')));
    await t.pumpAndSettle();
    final cells = t
        .widgetList<Text>(find.descendant(
            of: find.byKey(const Key('compare-cost')),
            matching: find.byType(Text)))
        .skip(1) // the label
        .map((w) => w.style?.color)
        .toList();
    expect(cells, hasLength(2));
    expect(cells[0], cells[1], reason: 'neither side is marked cheaper');
    expect(t.takeException(), isNull);
  });

  testWidgets('every house on My home is the same picture, at the side too',
      (t) async {
    final (_, store) =
        await launch(t, size: phone, home: true, as: SeedIds.owner);
    await _add(t, store, 'One');
    await _add(t, store, 'Two');
    final pictures = find.byType(HouseStill, skipOffstage: false);
    expect(pictures, findsAtLeastNWidgets(2));
    final before = t.stateList(pictures).toSet();
    final g = await t.startGesture(t.getCenter(find.byKey(const Key('home-pages'))));
    for (var i = 0; i < 8; i++) {
      await g.moveBy(const Offset(-40, 0));
      await t.pump(const Duration(milliseconds: 16));
      // No plan drawing or live scene takes a card's place on the way.
      expect(find.byType(SceneView), findsNothing);
    }
    await g.up();
    await t.pumpAndSettle();
    expect(t.stateList(pictures).toSet().containsAll(before), isTrue);
  });

  testWidgets('switched to night on the Me sheet, the sheet goes dark with '
      'the page', (t) async {
    await launch(t, size: phone, home: true, as: SeedIds.owner);
    await t.tap(find.byKey(const Key('me-button')).hitTestable().first);
    await t.pumpAndSettle();
    YTokens sheet() => YTokens.of(t.element(find.byKey(const Key('me-sheet'))));
    expect(sheet().dark, isFalse);
    await t.tap(find.descendant(
        of: find.byKey(const Key('me-theme')), matching: find.text('夜间')));
    await t.pumpAndSettle();
    expect(sheet().dark, isTrue);
    expect(YTokens.of(t.element(find.byType(MyHome))).dark, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('my houses pass sideways on a page that stays put', (t) async {
    final (_, store) = await launch(t, size: phone, home: true);
    await _add(t, store, '第一栋');
    await _add(t, store, '第二栋');
    final names = [
      for (final p in await store.listProjects()) p.document.meta.name
    ];
    String shown() => t.widget<Text>(find.byKey(const Key('home-name'))).data!;
    expect(shown(), names[0]);
    // Nothing on the page moves up or down: the title and the house stay.
    final title = t.getTopLeft(find.text('我的房子'));
    await t.drag(find.byKey(const Key('home-edit')), const Offset(0, -400));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('我的房子')), title);
    // A swipe brings the next house, and what is under it is about it.
    await t.fling(find.byKey(const Key('home-pages')), const Offset(-300, 0), 900);
    await t.pumpAndSettle();
    expect(shown(), names[1]);
    final cards = t.getSize(find.byKey(const Key('home-pages')));
    // Past the last house, the next one to build: the cards keep their
    // height, so nothing on them jumps on the way.
    await t.fling(find.byKey(const Key('home-pages')), const Offset(-300, 0), 900);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('home-name')).hitTestable(), findsNothing);
    expect(find.byKey(const Key('home-new')).hitTestable(), findsOneWidget);
    expect(t.getSize(find.byKey(const Key('home-pages'))), cards);
    await t.fling(find.byKey(const Key('home-pages')), const Offset(300, 0), 900);
    await t.pumpAndSettle();
    expect(shown(), names[1]);
    expect(t.takeException(), isNull);
  });

  testWidgets('a house is renamed, copied, arranged and deleted from its menu',
      (t) async {
    final (_, store) = await launch(t, size: phone, home: true);
    await _add(t, store, '第一栋');
    await _add(t, store, '第二栋');
    final first = (await store.listProjects()).first;
    // A long press on the house, or its ⋯.
    await t.longPress(find.byKey(Key('home-house-${first.id}')));
    await t.pumpAndSettle();
    for (final k in ['rename', 'copy', 'compare', 'all', 'delete']) {
      expect(find.byKey(Key('house-$k')), findsOneWidget, reason: k);
    }
    await t.tap(find.byKey(const Key('house-copy')));
    await t.pumpAndSettle();
    expect((await store.listProjects()).length, 3);
    expect(
        (await store.listProjects())
            .where((p) => p.document.meta.name == '${first.document.meta.name} 副本'),
        hasLength(1));
    // Deleting does not ask; it can be taken back.
    final gone = t.widget<Text>(find.byKey(const Key('home-name'))).data!;
    await t.tap(find.byTooltip('更多').first);
    await t.pumpAndSettle();
    final all = [for (final p in await store.listProjects()) p.id];
    await t.tap(find.byKey(const Key('house-delete')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    // Gone at once, with a way back for a few seconds.
    expect((await store.listProjects()).map((p) => p.document.meta.name),
        isNot(contains(gone)));
    await t.tap(find.text('撤销'));
    await t.pumpAndSettle();
    // Back as it was: the same house in the same place.
    expect([for (final p in await store.listProjects()) p.id], all);
    await t.tap(find.byTooltip('更多').first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('house-delete')));
    await t.pumpAndSettle(const Duration(seconds: 8));
    final left = await store.listProjects();
    expect(left, hasLength(2));
    expect(left.map((p) => p.document.meta.name), isNot(contains(gone)));
    expect(find.byKey(const Key('home-name')), findsOneWidget);
    // The page that puts them in order is on the menu too.
    await t.tap(find.byTooltip('更多').first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('house-all')));
    await t.pumpAndSettle();
    expect(showing<ProjectsPage>(t), isTrue);
    expect(t.takeException(), isNull);
  });

  // A narrow phone, every language, large text: nothing overflows.
  for (final lang in AppLang.values) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('My home fits at 360 wide, $lang, text $scale', (t) async {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        final (_, store) = await launch(t,
            size: const Size(360, 780), lang: lang, home: true);
        expect(t.takeException(), isNull, reason: 'no house');
        await _add(t, store, 'A house with quite a long name to wrap');
        await _add(t, store, 'Second');
        expect(t.takeException(), isNull, reason: 'two houses');
      });
    }
  }
}
