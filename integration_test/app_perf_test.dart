// Frame cost of the whole app's everyday moves, on real frames, with a
// timeline that names the widgets behind each slow frame.
//
//   PERF_TARGET=integration_test/app_perf_test.dart scripts/perf.sh <device>
//
// Never `flutter drive` by hand: it uninstalls the real app when it ends.
//
// Opens and closes the Me sheet, switches the theme on it, swipes My
// home's houses, scrolls Discover and orbits a house in 3D. Each move is
// reported like scroll_perf_test (frames, ui/raster p50/p90, max, slow
// frames) and traced into `timeline <move>`.
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart' as widgets;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../test/storage_test.dart' show MemoryFiles;
import '../test/support/mock/mock_backend.dart';
import '../test/support/mock/mock_seed.dart';
import '../test/support/test_scope.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app frame cost', (t) async {
    // Name the widgets, layouts and paints in the timeline.
    widgets.debugProfileBuildsEnabled = true;
    debugProfileLayoutsEnabled = true;
    debugProfilePaintsEnabled = true;

    // No first-start story: it reads motion sensors, which desktop lacks.
    PlatformShell.welcome = false;
    final store = ProjectStore(fileSystem: MemoryFiles());
    var n = 0;
    String? firstId;
    for (var i = 0; i < 4; i++) {
      final id = await store.createProject(
          createKazakhTemplate('2026-10-14T00:00:00Z', () => 'p${n++}'));
      firstId ??= id;
    }
    final backend = MockBackend(latency: Duration.zero)
      ..signInAs(SeedIds.owner);
    await t.pumpWidget(testApp(backend, store: store));

    final frames = <FrameTiming>[];
    SchedulerBinding.instance.addTimingsCallback(frames.addAll);
    final report = <String, dynamic>{};

    Future<void> wait([int ms = 1000]) async {
      for (var k = 0; k < ms ~/ 50; k++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> flush() async {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1500)));
      await t.pump();
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)));
    }

    void summarise(String name) {
      double ms(Duration d) => d.inMicroseconds / 1000;
      List<double> sorted(double Function(FrameTiming) f) =>
          frames.map(f).toList()..sort();
      final ui = sorted((f) => ms(f.buildDuration));
      final raster = sorted((f) => ms(f.rasterDuration));
      double at(List<double> v, double q) =>
          v.isEmpty ? 0 : v[((v.length - 1) * q).round()];
      final row = {
        'frames': frames.length,
        'ui_ms_p50': at(ui, 0.5),
        'ui_ms_p90': at(ui, 0.9),
        'ui_ms_max': ui.isEmpty ? 0 : ui.last,
        'raster_ms_p50': at(raster, 0.5),
        'raster_ms_p90': at(raster, 0.9),
        'slow_frames': frames.where((f) => ms(f.totalSpan) > 16.7).length,
      };
      report[name] = row;
      // ignore: avoid_print
      print('APP $name $row');
      frames.clear();
    }

    // One move, measured and traced on its own.
    Future<void> measure(String name, Future<void> Function() move) async {
      await flush();
      frames.clear();
      try {
        await binding.traceAction(move, reportKey: 'timeline $name');
      } catch (e) {
        report[name] = 'failed: $e';
        frames.clear();
        return;
      }
      await flush();
      summarise(name);
      // Kept as it goes, so a later failure loses nothing.
      binding.reportData = {...?binding.reportData, ...report};
    }

    // The shell, past the first-start story.
    bool inShell() =>
        find.byType(ShellBarTab).evaluate().isNotEmpty ||
        find.byType(NavigationRail).evaluate().isNotEmpty;
    for (var k = 0; k < 150 && !inShell(); k++) {
      final skip = find.byKey(const Key('intro-skip'));
      if (skip.evaluate().isNotEmpty) await t.tap(skip.first);
      await t.pump(const Duration(milliseconds: 100));
    }
    if (!inShell()) {
      binding.reportData = {'error': 'shell not reached'};
      return;
    }
    await wait(2000);

    Future<void> tab(int i) async {
      final bar = find.byType(ShellBarTab);
      if (bar.evaluate().isNotEmpty) {
        await t.tap(bar.at(i));
      } else {
        t.widget<NavigationRail>(find.byType(NavigationRail))
            .onDestinationSelected!(i);
      }
      await wait();
    }

    Finder meButton() => find.byKey(const Key('me-button')).hitTestable();

    Future<void> openMe() async {
      await t.tap(meButton().first);
      await wait(1200);
    }

    Future<void> closeMe() async {
      await t.binding.handlePopRoute();
      await wait();
    }

    Future<void> pickTheme(List<String> names) async {
      final seg = find.byKey(const Key('me-theme'));
      for (final name in names) {
        final f = find.descendant(of: seg, matching: find.text(name));
        if (f.evaluate().isNotEmpty) {
          await t.ensureVisible(f.first);
          await t.tap(f.first);
          await wait();
          return;
        }
      }
      throw StateError('no theme segment named $names');
    }

    const day = ['日间', 'Light', 'Светлая', 'Күндіз'];
    const night = ['夜间', 'Dark', 'Тёмная', 'Түн'];

    // 1. The Me sheet, opened and closed five times.
    if (meButton().evaluate().isEmpty) {
      report['me open/close'] = 'no me-button';
    } else {
      await measure('me open/close', () async {
        for (var i = 0; i < 5; i++) {
          await openMe();
          await closeMe();
        }
      });

      // 2. The theme, switched on the open sheet: light, dark, light.
      await openMe();
      if (find.byKey(const Key('me-theme')).evaluate().isEmpty) {
        report['theme switch'] = 'no me-theme on the sheet';
      } else {
        await pickTheme(day);
        await measure('theme switch', () async {
          for (var i = 0; i < 5; i++) {
            await pickTheme(night);
            await pickTheme(day);
          }
        });
      }
      await closeMe();
    }

    // 3. My home's houses, swiped sideways and back.
    await tab(0);
    final pages = find.byKey(const Key('home-pages'));
    if (pages.evaluate().isEmpty) {
      report['my home swipe'] = 'no home-pages';
    } else {
      final centre = t.getCenter(pages);
      final width = t.getSize(pages).width;
      await measure('my home swipe', () async {
        for (final dir in [-1.0, -1.0, -1.0, 1.0, 1.0, 1.0]) {
          final g = await t.startGesture(centre);
          for (var i = 0; i < (width * 0.6 / 8).round(); i++) {
            await g.moveBy(Offset(8 * dir, 0));
            await t.pump(const Duration(milliseconds: 16));
          }
          await g.up();
          await wait(600);
        }
      });
    }

    // 4. Discover, scrolled by a steady finger and two flings.
    await tab(1);
    await wait(1500);
    final feed = find.descendant(
        of: find.byType(HomePage),
        matching: find.byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down));
    if (feed.evaluate().isEmpty) {
      report['discover scroll'] = 'no scrollable';
    } else {
      Finder page = feed.first;
      var best = 0.0;
      for (var i = 0; i < feed.evaluate().length; i++) {
        final s = t.getSize(feed.at(i));
        if (s.width * s.height > best) {
          best = s.width * s.height;
          page = feed.at(i);
        }
      }
      final centre = t.getCenter(page);
      await measure('discover scroll', () async {
        for (final dir in [-1.0, 1.0]) {
          final g = await t.startGesture(centre);
          for (var i = 0; i < 60; i++) {
            await g.moveBy(Offset(0, 5 * dir));
            await t.pump(const Duration(milliseconds: 16));
          }
          await g.up();
          await t.pump(const Duration(milliseconds: 16));
        }
        await t.fling(page, const Offset(0, -500), 2500);
        await wait(1500);
        await t.fling(page, const Offset(0, 500), 2500);
        await wait(1500);
      });
    }

    // 5. A house in 3D, orbited by one finger.
    final doc = createKazakhTemplate('2026-10-14T00:00:00Z', () => 'q${n++}');
    // A scope of its own: the app's scope has other overrides.
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
    await t.pumpWidget(ProviderScope(
        key: UniqueKey(),
        child: MaterialApp(
            home: HouseEditor(
                initialView3d: true,
                entry: ProjectEntry(firstId!, doc),
                store: store))));
    await wait(3000);
    final scene = find.byType(SceneView);
    if (scene.evaluate().isEmpty) {
      report['3d orbit'] = 'no scene';
    } else {
      final g = await t.startGesture(t.getCenter(scene.first));
      await t.pump();
      await measure('3d orbit', () async {
        for (var i = 0; i < 160; i++) {
          await g.moveBy(Offset((i ~/ 40).isEven ? 6 : -6, i.isEven ? 1 : -1));
          await t.pump(const Duration(milliseconds: 16));
        }
      });
      await g.up();
    }

    SchedulerBinding.instance.removeTimingsCallback(frames.addAll);
    // flutter_test checks these are back off before the test ends.
    widgets.debugProfileBuildsEnabled = false;
    debugProfileLayoutsEnabled = false;
    debugProfilePaintsEnabled = false;
    binding.reportData = {...?binding.reportData, ...report};
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump(const Duration(milliseconds: 400));
  });
}
