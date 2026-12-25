import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/me/pages/intro.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/test_scope.dart';

/// The first launch opens on the welcome, once.
void main() {
  final sensors = IntroPage.source;
  setUp(() {
    PlatformShell.welcome = true;
    IntroPage.source = FakeTiltSource.new;
  });
  tearDown(() => IntroPage.source = sensors);

  Future<void> open(WidgetTester t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(testApp(MockBackend(latency: Duration.zero),
        store: ProjectStore(fileSystem: MemoryFiles())));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('a fresh install opens on the welcome, which leads home',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    await open(t);
    expect(find.byType(IntroPage), findsOneWidget);
    await t.tap(find.byKey(const Key('intro-skip')));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(IntroPage), findsNothing);
    expect(find.byKey(const Key('home-start')), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('welcome-seen'), isTrue);
  });

  testWidgets('its last button starts a design', (t) async {
    SharedPreferences.setMockInitialValues({});
    await open(t);
    for (var i = 0; i < 7; i++) {
      await t.tap(find.byKey(const Key('intro-next')));
      for (var j = 0; j < 6; j++) {
        await t.pump(const Duration(milliseconds: 200));
      }
    }
    expect(find.byType(IntroPage), findsNothing);
    expect(find.byKey(const Key('start-wizard')), findsOneWidget);
  });

  testWidgets('after the first launch the app opens on My home', (t) async {
    SharedPreferences.setMockInitialValues({'welcome-seen': true});
    await open(t);
    expect(find.byType(IntroPage), findsNothing);
    expect(find.byKey(const Key('home-start')), findsOneWidget);
  });
}
