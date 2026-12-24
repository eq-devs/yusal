// A finger's room: nothing that can be tapped is smaller than 44 by 44 pt
// (`yTouch`). What is seen may be smaller than what is pressed: a pill, a
// word or a mark keeps its size and the room around it takes the tap.
// Apple's HIG asks for it under Accessibility › Mobility ("Offer
// sufficiently sized controls") and Buttons › Best practices; Flutter's
// iOSTapTargetGuideline measures it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qazvoice/qazvoice.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/backup/page.dart' show PlatformReload;
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/home/widgets/house_card.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_clock.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';
import '../ui_shots/app_shots_test.dart' show SeededVoice;

/// What is on screen and too small to tap, as the guideline words it; null
/// when everything has the room.
Future<String?> _small(WidgetTester t) async {
  await t.pump(const Duration(milliseconds: 900));
  final found = await iOSTapTargetGuideline.evaluate(t);
  return found.passed ? null : found.reason;
}

void _phone(WidgetTester t) {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(top: 47, bottom: 34);
  t.view.viewPadding = const FakeViewPadding(top: 47, bottom: 34);
  addTearDown(t.view.reset);
}

void main() {
  /// The app signed in, with one house of the reader's own.
  Future<void> app(WidgetTester t) async {
    _phone(t);
    // The phone's speech engines are not there in a test.
    QazVoice.useMock(platform: MockQazPlatform());
    SharedPreferences.setMockInitialValues({'voice-intro-seen': true});
    final b = SeededVoice()..signInAs(SeedIds.owner);
    await b.markAllRead();
    final store = ProjectStore(fileSystem: MemoryFiles());
    await t.pumpWidget(testApp(b, store: store));
    await t.pumpAndSettle();
    var id = 0;
    await store.createProject(createHouse(
        name: 'Village house',
        width: 10000,
        depth: 8000,
        columns: 3,
        rows: 2,
        timestamp: '2026-11-04T00:00:00Z',
        newId: () => 'g${id++}'));
    t.widget<PlatformReload>(find.byType(PlatformReload)).notifier.bump();
    await t.pumpAndSettle();
  }

  testWidgets("the main pages: whatever can be tapped has a finger's room",
      (t) async {
    final semantics = t.ensureSemantics();
    await app(t);
    Future<void> back() async {
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      await t.pumpAndSettle();
    }

    await t.tap(find.byTooltip('我的家'));
    await t.pumpAndSettle();
    expect(await _small(t), isNull, reason: 'My home');
    await openMyHouses(t);
    expect(await _small(t), isNull, reason: 'My houses');
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('发现'));
    await t.pumpAndSettle();
    expect(await _small(t), isNull, reason: 'Discover');
    // A house, where the plan and the model are one choice of two.
    await t.tap(find.byType(HouseCard).first);
    await t.pumpAndSettle();
    expect(await _small(t), isNull, reason: 'a house');
    await back();

    // Me opens from the avatar, over the shell.
    await t.tap(find.byKey(const Key('me-button')).hitTestable().first);
    await t.pumpAndSettle();
    expect(await _small(t), isNull, reason: 'Me');
    await t.tap(find.byKey(const Key('me-settings')));
    await t.pumpAndSettle();
    expect(await _small(t), isNull, reason: 'Settings');
    for (final page in [
      'me-notification-settings',
      'me-voice',
      'me-look',
      'me-privacy',
      'me-about'
    ]) {
      final row = find.byKey(Key(page));
      await t.ensureVisible(row);
      await t.pumpAndSettle();
      await t.tap(row);
      await t.pumpAndSettle();
      expect(await _small(t), isNull, reason: page);
      await back();
    }
    semantics.dispose();
  });

  testWidgets('a comment: Reply, and the mark that deletes or reports it',
      (t) async {
    final semantics = t.ensureSemantics();
    _phone(t);
    Routes.pages = appPage;
    const house = 'post_erlan';
    final b = MockBackend(
        clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
        latency: Duration.zero,
        autoReviewDelay: Duration.zero)
      ..signInAs(SeedIds.owner2);
    // One of the reader's own, to delete; one of another's, to report.
    b.commentsById['mine'] = PostComment(
        id: 'mine',
        postId: house,
        authorId: SeedIds.owner2,
        text: 'Mine',
        createdAt: b.now.subtract(const Duration(minutes: 10)));
    b.commentsById['theirs'] = PostComment(
        id: 'theirs',
        postId: house,
        authorId: SeedIds.mason,
        text: 'Theirs',
        createdAt: b.now.subtract(const Duration(minutes: 20)));
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            theme: buildTheme(Tokens.light),
            home: const PostPage(postId: house, comments: true))));
    await t.pumpAndSettle();
    for (final key in [
      'critique-reply-mine',
      'critique-delete-mine',
      'critique-reply-theirs',
      'critique-report-theirs'
    ]) {
      final control = find.byKey(Key(key));
      await t.ensureVisible(control);
      await t.pumpAndSettle();
      final size = t.getSemantics(control).rect.size;
      expect(size.width, greaterThanOrEqualTo(yTouch), reason: key);
      expect(size.height, greaterThanOrEqualTo(yTouch), reason: key);
    }
    expect(await _small(t), isNull);
    semantics.dispose();
  });

  testWidgets('the design tool: all but the two lines of its bar', (t) async {
    final semantics = t.ensureSemantics();
    await app(t);
    await t.tap(find.byTooltip('我的家'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-edit')));
    await t.pumpAndSettle();
    // The bar writes the house's name over its floor in 43 pt, and each
    // is tapped: two targets that cannot both have 44 until the bar is
    // drawn again. Nothing else on the page is small, and nothing new
    // may be.
    final small = await _small(t) ?? '';
    final found = RegExp('expected tap target size').allMatches(small);
    expect(found, hasLength(2), reason: small);
    expect(small, contains('tooltip: "改名"'));
    expect(small, contains('label: "一楼"'));
    semantics.dispose();
  });
}
