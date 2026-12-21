import 'package:flutter/material.dart';
import 'support/test_scope.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/service/settings/settings.dart';
import 'support/mock/mock_backend.dart';
import 'support/mock/mock_clock.dart';
import 'support/mock/mock_seed.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'storage_test.dart' show MemoryFiles;
import 'package:yusal/features/shared/brand/yicon.dart';

MockBackend mock() => MockBackend(
    clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
    latency: Duration.zero,
    autoReviewDelay: Duration.zero);

Future<MockBackend> launch(WidgetTester t,
    {String? as, String route = '/'}) async {
  SharedPreferences.setMockInitialValues({});
  t.binding.platformDispatcher.defaultRouteNameTestValue = route;
  addTearDown(t.binding.platformDispatcher.clearDefaultRouteNameTestValue);
  appLang = AppLang.zh;
  t.view.physicalSize = const Size(1200, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repos = mock();
  if (as != null) repos.signInAs(as);
  await t.pumpWidget(
      testApp(repos, store: ProjectStore(fileSystem: MemoryFiles())));
  await t.pumpAndSettle();
  await openDiscover(t);
  return repos;
}

void main() {
  testWidgets('opens on the feed of designed houses', (t) async {
    await launch(t);
    expect(find.byKey(const Key('explore-search')), findsOneWidget);
    expect(find.text('给父母盖的一层砖房'), findsOneWidget);
    expect(find.text('两层别墅，带车库和露台'), findsOneWidget);
  });

  testWidgets('a house opens with its facts', (t) async {
    await launch(t, as: SeedIds.roofTeam);
    await t.tap(find.text('给父母盖的一层砖房'));
    await t.pumpAndSettle();
    expect(find.byType(PostPage), findsOneWidget);
    expect(find.text('120 m²'), findsOneWidget);
    expect(find.text('去报名 / 报价'), findsNothing);
  });

  testWidgets('a shared house link opens the house for a signed-out visitor',
      (t) async {
    await launch(t, route: '/h/post_aigerim');
    expect(find.byType(PostPage), findsOneWidget);
    expect(find.text('给父母盖的一层砖房'), findsOneWidget);
    expect(find.text('120 m²'), findsOneWidget);
    expect(
        find.byWidgetPredicate((w) => w is YusalIcon && w.icon == YIcon.share),
        findsOneWidget);
    // Opened from a link in the app, the app is underneath: back leads
    // into it. (On the web, a home button does the same.)
    expect(Navigator.of(t.element(find.byType(PostPage))).canPop(), isTrue);
    Navigator.of(t.element(find.byType(PostPage))).pop();
    await t.pumpAndSettle();
    expect(find.byType(PlatformShell), findsOneWidget);
  });

  testWidgets('an unknown link falls back to the feed', (t) async {
    await launch(t, route: '/h/nope');
    expect(find.text('这栋房子已经不可见'), findsOneWidget);
  });

  testWidgets('the owner of a shared house can share it on', (t) async {
    await launch(t, as: SeedIds.owner2);
    await t.tap(find.text('两层别墅，带车库和露台'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('feedback-ask')), findsOneWidget);
    expect(find.byKey(const Key('post-main-action')), findsOneWidget);
    expect(find.text('这是你的设计'), findsOneWidget);
    // Comments are plain: no "useful" marks.
    expect(find.text('作者觉得有用'), findsNothing);
  });

  testWidgets('the design tab keeps the design home', (t) async {
    await launch(t);
    await t.tap(find.text('我的家').last);
    await t.pumpAndSettle();
    expect(find.text('我的设计'), findsOneWidget);
  });

  testWidgets('the me tab switches language to Russian', (t) async {
    await launch(t, as: SeedIds.owner);
    await t.tap(find.byKey(const Key('me-button')).first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('me-settings')));
    await t.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    // Language is a row that opens a list of the three languages.
    await t.ensureVisible(find.byKey(const Key('me-language')));
    await t.tap(find.byKey(const Key('me-language')));
    await t.pumpAndSettle();
    await t.tap(find.text('Русский'));
    await t.pumpAndSettle();
    expect(find.text('Настройки'), findsOneWidget);
    appLang = AppLang.zh;
  });
}
