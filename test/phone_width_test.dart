import 'package:flutter/material.dart';
import 'support/test_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'support/mock/mock_backend.dart';
import 'support/mock/mock_clock.dart';
import 'support/mock/mock_seed.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'storage_test.dart' show MemoryFiles;

/// Phone-width layouts in all three languages: an overflow fails the test.
void main() {
  for (final lang in AppLang.values) {
    testWidgets('house page at phone width in $lang', (t) async {
      SharedPreferences.setMockInitialValues({});
      appLang = lang;
      t.binding.platformDispatcher.defaultRouteNameTestValue =
          '/h/post_aigerim';
      addTearDown(t.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repos = MockBackend(
          clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
          latency: Duration.zero,
          autoReviewDelay: Duration.zero);
      await t.pumpWidget(
          testApp(repos, store: ProjectStore(fileSystem: MemoryFiles())));
      await t.pumpAndSettle();
      expect(find.byType(PostPage), findsOneWidget);
      await t.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await t.pumpAndSettle();
      await t.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await t.pumpAndSettle();
    });

    testWidgets('feed, design and me tabs at phone width in $lang',
        (t) async {
      SharedPreferences.setMockInitialValues({});
      appLang = lang;
      t.view.physicalSize = const Size(412, 915);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repos = MockBackend(
          clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
          latency: Duration.zero,
          autoReviewDelay: Duration.zero)
        ..signInAs(SeedIds.owner);
      await t.pumpWidget(
          testApp(repos, store: ProjectStore(fileSystem: MemoryFiles())));
      await t.pumpAndSettle();
      await openDiscover(t);
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, -900));
      await t.pumpAndSettle();
      await t.tap(find.byType(ShellBarTab).at(0));
      await t.pumpAndSettle();
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('me-button')).hitTestable().first);
      await t.pumpAndSettle();
    });
  }
}
