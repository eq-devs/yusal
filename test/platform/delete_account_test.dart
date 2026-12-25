// Deleting the account cannot be taken back, so its yes is not a tap:
// the button is held until it has filled. A tap, a second tap of a
// double tap or a finger that slides off is not a yes.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/me/pages/settings.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';

void main() {
  setUp(() => appLang = AppLang.en);
  tearDown(() => appLang = AppLang.zh);

  final ok = find.byKey(const Key('confirm-ok'));

  Future<MockBackend> ask(WidgetTester t) async {
    final repos = MockBackend(latency: Duration.zero)..signInAs(SeedIds.owner);
    await t.pumpWidget(TestScope(
        repos: repos,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: MeSettingsPage())));
    await t.pumpAndSettle();
    final button = find.byKey(const Key('me-delete-account'));
    await t.scrollUntilVisible(button, 300,
        scrollable: find.byType(Scrollable).last);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.text('Delete the account?'), findsOneWidget);
    return repos;
  }

  testWidgets('leaving is in the settings, not under privacy', (t) async {
    final repos = MockBackend(latency: Duration.zero)..signInAs(SeedIds.owner);
    await t.pumpWidget(TestScope(
        repos: repos,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: PrivacyPage())));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('me-delete-account')), findsNothing);
  });

  testWidgets('a tap on the answer is not a yes, nor is a double tap',
      (t) async {
    final repos = await ask(t);
    // The button says how it is pressed.
    expect(find.descendant(of: ok, matching: find.text('Hold to delete')),
        findsOneWidget);
    await t.tap(ok);
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(ok);
    await t.pumpAndSettle();
    expect(repos.currentAccount, isNotNull);
    expect(ok, findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('held until it has filled, it deletes; let go early, it empties',
      (t) async {
    final repos = await ask(t);
    double filled() => t
        .widget<FractionallySizedBox>(find.descendant(
            of: ok, matching: find.byType(FractionallySizedBox)))
        .widthFactor!;
    expect(filled(), 0);
    var hold = await t.startGesture(t.getCenter(ok));
    await t.pump();
    await t.pump(Motion.hold * 0.6);
    expect(filled(), closeTo(0.6, 0.05));
    await hold.up();
    await t.pumpAndSettle();
    expect(filled(), 0);
    expect(repos.currentAccount, isNotNull);

    // A finger that slides off has let go.
    hold = await t.startGesture(t.getCenter(ok));
    await t.pump();
    await t.pump(Motion.hold * 0.5);
    await hold.moveBy(const Offset(0, -120));
    await t.pump(Motion.hold);
    await t.pumpAndSettle();
    expect(repos.currentAccount, isNotNull);
    await hold.up();
    await t.pumpAndSettle();
    expect(filled(), 0);

    hold = await t.startGesture(t.getCenter(ok));
    await t.pump();
    await t.pump(Motion.hold - const Duration(milliseconds: 20));
    expect(repos.currentAccount, isNotNull);
    await t.pump(const Duration(milliseconds: 20));
    await t.pumpAndSettle();
    expect(repos.currentAccount, isNull);
    expect(ok, findsNothing);
    await hold.up();
    await t.pumpAndSettle();
    expect(find.text('Account deleted'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('a screen reader, which cannot hold, activates it as a button',
      (t) async {
    final handle = t.ensureSemantics();
    final repos = await ask(t);
    final node = t.getSemantics(ok);
    expect(node.label, 'Hold to delete');
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    t.semantics.tap(find.semantics.byLabel('Hold to delete'));
    await t.pumpAndSettle();
    expect(repos.currentAccount, isNull);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    handle.dispose();
  });

  testWidgets('Cancel sits under the finger that asked, the answer above it',
      (t) async {
    final repos = await ask(t);
    final cancel = find.text('Cancel');
    expect(t.getCenter(cancel).dy, greaterThan(t.getRect(ok).bottom));
    await t.tap(cancel);
    await t.pumpAndSettle();
    expect(ok, findsNothing);
    expect(repos.currentAccount, isNotNull);
  });
}
