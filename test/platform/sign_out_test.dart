import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/service/settings/settings.dart';
import '../support/mock/mock_seed.dart';

import 'package:yusal/features/me/page.dart';
import 'package:yusal/features/me/pages/settings.dart';
import 'package:yusal/service/storage/project_store.dart';
import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/test_scope.dart';
import 'explore_test.dart' show launch;

void main() {
  testWidgets('signing out asks first', (t) async {
    final (repos, _) = await launch(t, as: SeedIds.owner);
    await t.tap(find.byKey(const Key('me-button')).hitTestable().first);
    await t.pumpAndSettle();
    // Last on the sheet, under everything else.
    final signOut = find.byKey(const Key('me-sign-out'));
    await t.scrollUntilVisible(signOut, 300,
        scrollable: find.byType(Scrollable).last);
    await t.tap(signOut);
    await t.pumpAndSettle();
    expect(find.text('退出登录？'), findsOneWidget);

    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(repos.currentAccount, isNotNull);

    await t.tap(signOut);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, '退出'));
    await t.pumpAndSettle();
    expect(repos.currentAccount, isNull);
  });

  testWidgets(
      'the questions grow out of the pressed button and fit in every '
      'language', (t) async {
    for (final lang in AppLang.values) {
      appLang = lang;
      addTearDown(() => appLang = AppLang.zh);
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repos = MockBackend(latency: Duration.zero)
        ..signInAs(SeedIds.owner);
      for (final (key, home) in <(String, Widget)>[
        ('me-sign-out', const Scaffold(body: MeSheet())),
        ('me-delete-account', const MeSettingsPage()),
      ]) {
        await t.pumpWidget(TestScope(
            key: ValueKey('$lang $key'),
            repos: repos,
            store: ProjectStore(fileSystem: MemoryFiles()),
            child: MaterialApp(home: home)));
        await t.pumpAndSettle();
        final button = find.byKey(Key(key));
        await t.scrollUntilVisible(button, 300,
            scrollable: find.byType(Scrollable).last);
        final from = t.getRect(button);
        await t.tap(button);
        // The first frame: still the button's size, where the button is.
        await t.pump();
        final ok = find.byKey(const Key('confirm-ok'));
        final card = find.ancestor(of: ok, matching: find.byType(Material)).first;
        expect(t.getRect(card).center.dy, closeTo(from.center.dy, 2));
        expect(t.getSize(card).height, closeTo(from.height, 2));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$lang $key');
        expect(t.getRect(card).bottom, closeTo(from.bottom, 1));
        expect(t.getSize(ok).height, greaterThanOrEqualTo(44));
        await t.tapAt(const Offset(10, 60));
        await t.pumpAndSettle();
        expect(ok, findsNothing);
      }
      expect(repos.currentAccount, isNotNull);
      await t.pumpWidget(const SizedBox());
    }
  });
}
