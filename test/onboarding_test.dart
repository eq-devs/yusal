import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/onboarding.dart';
import 'package:yusal/service/settings/settings.dart';

Widget _host({bool reduced = false}) => MaterialApp(
    theme: buildPlatformTheme(YTokens.light),
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!),
    home: Builder(
        builder: (context) => Scaffold(
            body: TextButton(
                onPressed: () => OnboardingPage.showOnFirstRun(context),
                child: const Text('launch')))));

void main() {
  setUp(() {
    appLang = AppLang.en;
    OnboardingPage.enabled = true;
  });
  tearDown(() => appLang = AppLang.zh);

  testWidgets('the first run tells the story once; Next plays it to the end',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(_host());
    await t.tap(find.text('launch'));
    await t.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsOneWidget);
    expect(find.text('Draw your home'), findsOneWidget);
    await t.tap(find.byKey(const Key('onboarding-next')));
    await t.pumpAndSettle();
    expect(find.text('See the size and the cost'), findsOneWidget);
    await t.tap(find.byKey(const Key('onboarding-next')));
    await t.pumpAndSettle();
    expect(find.text('Stand it up and share it'), findsOneWidget);
    expect(find.text('Start designing'), findsOneWidget);
    await t.tap(find.byKey(const Key('onboarding-next')));
    await t.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsNothing);
    // Not a second time.
    await t.tap(find.text('launch'));
    await t.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('it can be skipped at once, and scrubbed by a drag', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(_host());
    await t.tap(find.text('launch'));
    await t.pumpAndSettle();
    await t.drag(
        find.byKey(const Key('onboarding-chapters')), const Offset(0, -200));
    await t.pumpAndSettle();
    expect(find.text('See the size and the cost'), findsOneWidget);
    await t.tap(find.byKey(const Key('onboarding-skip')));
    await t.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsNothing);
  });

  testWidgets('someone who already uses the app is not shown it', (t) async {
    SharedPreferences.setMockInitialValues({'house-theme': 'night'});
    await t.pumpWidget(_host());
    await t.tap(find.text('launch'));
    await t.pumpAndSettle();
    expect(find.byType(OnboardingPage), findsNothing);
  });

  for (final lang in AppLang.values) {
    testWidgets('fits a small phone at large text, $lang', (t) async {
      appLang = lang;
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(() {
        t.view.reset();
        t.platformDispatcher.clearTextScaleFactorTestValue();
      });
      await t.pumpWidget(MaterialApp(
          theme: buildPlatformTheme(YTokens.night),
          home: const OnboardingPage()));
      await t.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        await t.tap(find.byKey(const Key('onboarding-next')));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
    });
  }
}
