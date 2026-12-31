// Frame cost while a finger scrolls the app's main pages, on real frames.
//
//   PERF_TARGET=integration_test/scroll_perf_test.dart scripts/perf.sh <device>
//
// Never `flutter drive` by hand: it uninstalls the real app when it ends.
//
// Discover (tab 1): drags up and down at a steady finger speed, then lets
// a fling coast out. My home (tab 0): swipes sideways between four houses
// and back. Reports the median and 90th-percentile UI-thread and raster
// time per frame, and how many frames missed 16.7 ms. (The notices page
// has no button of its own any more, so it is not measured.)
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/home/page.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../test/storage_test.dart' show MemoryFiles;
import '../test/support/mock/mock_backend.dart';
import '../test/support/mock/mock_seed.dart';
import '../test/support/test_scope.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('scroll frame cost', (t) async {
    // The phone's own screen size: forcing a size here left the engine
    // nothing to raster (raster times of ~0 ms), so the figures were wrong.
    final backend = MockBackend(latency: Duration.zero)
      ..signInAs(SeedIds.owner);
    // Four houses, so My home has pages to swipe between.
    final store = ProjectStore(fileSystem: MemoryFiles());
    var n = 0;
    for (var i = 0; i < 4; i++) {
      await store.createProject(
          createKazakhTemplate('2026-10-14T00:00:00Z', () => 'p${n++}'));
    }
    await t.pumpWidget(testApp(backend, store: store));
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }

    final frames = <FrameTiming>[];
    SchedulerBinding.instance.addTimingsCallback(frames.addAll);
    final report = <String, dynamic>{};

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
        'over_budget': frames
            .where((f) =>
                ms(f.buildDuration) > 16.7 || ms(f.rasterDuration) > 16.7)
            .length,
      };
      report[name] = row;
      // ignore: avoid_print
      print('SCROLL $name $row');
      frames.clear();
    }

    Future<void> settle() async {
      for (var k = 0; k < 30; k++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> measure(String name, Finder within) async {
      await settle();
      final scrollables = find.descendant(
          of: within,
          matching: find.byWidgetPredicate((w) =>
              w is Scrollable && w.axisDirection == AxisDirection.down));
      if (scrollables.evaluate().isEmpty) {
        report[name] = 'no scrollable';
        return;
      }
      // The biggest vertical scrollable on screen is the page.
      Finder page = scrollables.first;
      var best = 0.0;
      for (var i = 0; i < scrollables.evaluate().length; i++) {
        final f = scrollables.at(i);
        final s = t.getSize(f);
        if (s.height * s.width > best) {
          best = s.height * s.width;
          page = f;
        }
      }
      final centre = t.getCenter(page);
      await flush();
      frames.clear();
      // Steady drags: 5 px per frame, 60 frames up, 60 down, twice.
      for (var round = 0; round < 2; round++) {
        for (final dir in [-1.0, 1.0]) {
          final g = await t.startGesture(centre);
          for (var i = 0; i < 60; i++) {
            await g.moveBy(Offset(0, 5 * dir));
            await t.pump(const Duration(milliseconds: 16));
          }
          await g.up();
          await t.pump(const Duration(milliseconds: 16));
        }
      }
      // A fling that coasts.
      await t.fling(page, const Offset(0, -500), 2500);
      for (var i = 0; i < 90; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.fling(page, const Offset(0, 500), 2500);
      for (var i = 0; i < 90; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      await flush();
      summarise(name);
    }

    // Swipes My home's houses sideways: three pages forward, three back,
    // twice, at a steady finger speed, each swipe left to settle.
    Future<void> swipeHouses(String name) async {
      await settle();
      final pages = find.byKey(const Key('home-pages'));
      if (pages.evaluate().isEmpty) {
        report[name] = 'no home-pages';
        return;
      }
      final centre = t.getCenter(pages);
      final width = t.getSize(pages).width;
      await flush();
      frames.clear();
      for (var round = 0; round < 2; round++) {
        for (final dir in [-1.0, 1.0]) {
          for (var k = 0; k < 3; k++) {
            final g = await t.startGesture(centre);
            final steps = (width * 0.6 / 8).round();
            for (var i = 0; i < steps; i++) {
              await g.moveBy(Offset(8 * dir, 0));
              await t.pump(const Duration(milliseconds: 16));
            }
            await g.up();
            for (var i = 0; i < 30; i++) {
              await t.pump(const Duration(milliseconds: 16));
            }
          }
        }
      }
      await flush();
      summarise(name);
    }

    // Phones show a bottom bar, wide windows a rail.
    Future<void> tab(int i) async {
      final bar = find.byType(ShellBarTab);
      if (bar.evaluate().isNotEmpty) {
        await t.tap(bar.at(i));
      } else {
        t.widget<NavigationRail>(find.byType(NavigationRail))
            .onDestinationSelected!(i);
      }
      for (var k = 0; k < 20; k++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    // Wait for the shell; the first start may show other pages first.
    bool inShell() =>
        find.byType(ShellBarTab).evaluate().isNotEmpty ||
        find.byType(NavigationRail).evaluate().isNotEmpty;
    for (var k = 0; k < 150 && !inShell(); k++) {
      // The first-start story: skip it.
      final skip = find.byKey(const Key('intro-skip'));
      if (skip.evaluate().isNotEmpty) await t.tap(skip.first);
      await t.pump(const Duration(milliseconds: 100));
    }
    if (!inShell()) {
      final texts = find
          .byType(Text)
          .evaluate()
          .map((e) => (e.widget as Text).data)
          .whereType<String>()
          .take(20)
          .toList();
      binding.reportData = {'error': 'shell not reached', 'texts': texts};
      return;
    }

    // The shell opens on My home (tab 0); Discover is tab 1.
    await tab(0);
    await swipeHouses('my home swipe');
    await tab(1);
    await measure('discover', find.byType(HomePage));
    binding.reportData = report;
  });
}
