import 'package:flutter/material.dart';
import '../test/support/test_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/projects/pages/house_home.dart';
import '../test/support/mock/mock_backend.dart';
import '../test/support/mock/mock_seed.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/service/storage/last_open.dart';
import 'package:yusal/service/storage/project_store.dart';

/// A slow walk through the main screens on a real device or simulator, so
/// they can be looked at (or captured with `xcrun simctl io booted
/// screenshot`): each screen is held for a few seconds and announced with a
/// `SCREEN <name>` line.
///
/// ```
/// flutter test integration_test/screens_tour_test.dart -d <device> \
///     --dart-define=TOUR_LANG=kk --dart-define=TOUR_NIGHT=true
/// ```
const _lang = String.fromEnvironment('TOUR_LANG', defaultValue: 'ru');
const _night = bool.fromEnvironment('TOUR_NIGHT');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('tour of the main screens', (t) async {
    final store = ProjectStore();
    final previous = await LastOpenProject.read();
    await LastOpenProject.write(null);
    appLang = AppLang.values.byName(_lang);
    appTheme = _night ? ThemeChoice.night : ThemeChoice.day;
    var n = 0;
    final id = await store.createProject(createKazakhTemplate(
        DateTime.now().toUtc().toIso8601String(), () => 'tour_${n++}',
        name: 'Tour house', names: kazakhTemplateNames()));

    Future<void> hold(String name) async {
      await t.pumpAndSettle();
      // ignore: avoid_print
      print('SCREEN $name');
      for (var i = 0; i < 30; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    // Phones show a bottom bar, tablets a NavigationRail.
    Future<void> tab(int i) async {
      final bar = find.byType(ShellBarTab);
      if (bar.evaluate().isNotEmpty) {
        await t.tap(bar.at(i));
      } else {
        t.widget<NavigationRail>(find.byType(NavigationRail))
            .onDestinationSelected!(i);
        await t.pump();
      }
    }

    try {
      final backend = MockBackend(latency: Duration.zero)
        ..signInAs(SeedIds.owner);
      await t.pumpWidget(testApp(backend, store: store));
      await hold('discover');
      await tab(1);
      await hold('houses');
      await t.tap(find.text(_lang == 'en' ? 'Continue' : 'Tour house').first);
      // The design opens on its drawing; 3D is one button away.
      for (var i = 0;
          i < 150 && find.byKey(const ValueKey('quick-3d')).evaluate().isEmpty;
          i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const ValueKey('quick-3d')), findsOneWidget);
      await hold('editor');
      await t.tap(find.byKey(const ValueKey('quick-3d')));
      await hold('editor-3d');
      await t.tap(find.byType(BackButton).first);
      await hold('houses-again');
      await tab(2);
      await hold('me');
      await tab(0);
      await t.pumpAndSettle();
      // Messages live behind the bell on Discover.
      await t.tap(find.byKey(const Key('notices-button')).first);
      await hold('notices');
      await t.tap(find.byType(BackButton).first);
      await hold('discover-again');
      expect(t.takeException(), isNull);
    } finally {
      await t.pumpWidget(const SizedBox.shrink());
      await store.deleteProject(id);
      await LastOpenProject.write(previous);
      appLang = AppLang.zh;
      appTheme = ThemeChoice.auto;
    }
  });
}
