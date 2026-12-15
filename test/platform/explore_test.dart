import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/shared/brand/brand.dart';
import 'package:yusal/features/shared/motion/touch.dart';
import '../support/test_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/me/page.dart';
import 'package:yusal/service/settings/settings.dart';
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_clock.dart';
import '../support/mock/mock_seed.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/service/storage/project_store.dart';
import '../storage_test.dart' show MemoryFiles;

MockBackend backend() => MockBackend(
    clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
    latency: Duration.zero,
    autoReviewDelay: Duration.zero);

Future<(MockBackend, ProjectStore)> launch(WidgetTester t,
    {String? as,
    String route = '/',
    Size size = const Size(1200, 2400),
    AppLang lang = AppLang.zh}) async {
  SharedPreferences.setMockInitialValues({});
  t.binding.platformDispatcher.defaultRouteNameTestValue = route;
  addTearDown(t.binding.platformDispatcher.clearDefaultRouteNameTestValue);
  appLang = lang;
  addTearDown(() => appLang = AppLang.zh);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repos = backend();
  if (as != null) repos.signInAs(as);
  final store = ProjectStore(fileSystem: MemoryFiles());
  await t.pumpWidget(testApp(repos, store: store));
  await t.pumpAndSettle();
  return (repos, store);
}

bool showing<T>(WidgetTester t) => t.widgetList(find.byType(T)).isNotEmpty;

void main() {
  test(
      'starting from a design counts it, tells the author and returns the plan',
      () async {
    final b = backend()..signInAs(SeedIds.mason);
    final plan = await b.reusePost('post_aigerim');
    expect(plan, isNotNull);
    expect((await b.post('post_aigerim'))!.reuseCount, 1);
    b.signInAs(SeedIds.owner);
    final notes = await b.notifications();
    expect(notes.any((n) => n.kind == NoticeKind.postReused), isTrue);
  });

  test('a signed-out visitor can start from a design too', () async {
    final b = backend();
    expect(await b.reusePost('post_erlan'), isNotNull);
    expect((await b.post('post_erlan'))!.reuseCount, 1);
  });

  testWidgets('a phone has no bar: notices and profile float over home',
      (t) async {
    await launch(t, size: const Size(412, 915));
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byKey(const Key('shell-capsule')), findsOneWidget);
    expect(find.byKey(const Key('notices-button')), findsOneWidget);
    // The profile opens Me, and one pill leads back home.
    await t.tap(find.byKey(const Key('shell-me')));
    await t.pumpAndSettle();
    expect(showing<MePage>(t), isTrue);
    expect(find.byKey(const Key('shell-capsule')), findsNothing);
    await t.tap(find.byKey(const Key('shell-home')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('shell-capsule')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a wide window has the three places in a side rail',
      (t) async {
    await launch(t);
    expect(find.byKey(const Key('shell-capsule')), findsNothing);
    for (final label in ['发现', '我的房子', '我的']) {
      expect(
          find.descendant(
              of: find.byType(NavigationRail), matching: find.text(label)),
          findsOneWidget);
    }
    // Switching places works from the rail, and keeps the page state when
    // the window is narrowed to a phone.
    await t.tap(find.descendant(
        of: find.byType(NavigationRail), matching: find.text('我的')));
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(412, 915);
    await t.pumpAndSettle();
    expect(find.byType(NavigationRail), findsNothing);
    expect(showing<MePage>(t), isTrue);
    expect(find.byKey(const Key('shell-home')), findsOneWidget);
  });

  testWidgets('Discover opens on the shared houses',
      (t) async {
    await launch(t);
    expect(showing<HomePage>(t), isTrue);
    expect(find.byKey(const Key('explore-search')), findsOneWidget);
  });

  testWidgets('search opens from its button and closing it clears it',
      (t) async {
    await launch(t);
    expect(find.byType(SearchField), findsNothing);
    await t.tap(find.byKey(const Key('explore-search')));
    await t.pumpAndSettle();
    expect(find.byType(SearchField), findsOneWidget);
    await t.enterText(find.byType(TextField), '砖房');
    await t.pump(const Duration(milliseconds: 400));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('explore-search')));
    await t.pumpAndSettle();
    expect(find.byType(SearchField), findsNothing);
    expect(find.text('给父母盖的一层砖房'), findsOneWidget);
  });

  testWidgets('a visitor starts a house from a public design', (t) async {
    final (repos, store) = await launch(t, route: '/h/post_aigerim');
    final before = (await store.listProjects()).length;
    await t.tap(find.byKey(const Key('post-main-action')));
    await t.pumpAndSettle();
    expect((await store.listProjects()).length, before + 1);
    expect((await repos.post('post_aigerim'))!.reuseCount, 1);
  });

  testWidgets(
      "on a phone Discover's name and buttons stop at the top under my "
      'house, and "+" is the one way to start a design', (t) async {
    await launch(t, size: const Size(390, 844));
    expect(find.byType(FloatingActionButton), findsNothing);
    // My house (here, the ways to start one) comes first; the bar follows
    // it up the page and stays at the top from there.
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -600));
    await t.pumpAndSettle();
    final pinned = t.getRect(find.byKey(const Key('explore-logo')));
    expect(pinned.top, lessThan(80));
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -300));
    await t.pumpAndSettle();
    expect(t.getRect(find.byKey(const Key('explore-logo'))), pinned);
    final corner = t.getRect(find.byKey(const Key('shell-capsule')));
    for (final key in ['explore-search', 'explore-create']) {
      final rect = t.getRect(find.byKey(Key(key)));
      expect(rect.height, greaterThanOrEqualTo(44));
      expect(rect.top, lessThan(80));
      // Clear of the floating notices and profile.
      expect(rect.overlaps(corner), isFalse);
    }
    // The filters stop under the bar, not over it.
    expect(t.getRect(find.byKey(const Key('feed-sort'))).top,
        greaterThanOrEqualTo(pinned.bottom));
  });

  testWidgets('tapping the logo returns to the top and reloads with a tap',
      (t) async {
    final haptics = <Object?>[];
    t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await launch(t, size: const Size(390, 844));
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -600));
    await t.pumpAndSettle();
    haptics.clear();
    await t.tap(find.byKey(const Key('explore-logo')));
    await t.pump();
    expect(haptics, contains('HapticFeedbackType.lightImpact'));
    // The reload shows under the same mark a pull does.
    expect(
        find.descendant(
            of: find.byType(BrandRefresh), matching: find.byType(YusalMark)),
        findsOneWidget);
    await t.pumpAndSettle();
    final scroll = t.widget<CustomScrollView>(find.byType(CustomScrollView).first);
    expect(scroll.controller!.offset, 0);
  });

  testWidgets('"open from a file" is one of the ways to start a design',
      (t) async {
    await launch(t, size: const Size(390, 844));
    await t.tap(find.byKey(const Key('explore-create')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('start-import')), findsOneWidget);
    expect(find.byKey(const Key('designs-import')), findsNothing);
    // The sheet has no grabber in its head.
    expect(find.bySemanticsLabel('Dismiss'), findsNothing);
  });
}
