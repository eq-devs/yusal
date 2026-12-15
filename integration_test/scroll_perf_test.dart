// Frame cost while a finger scrolls the app's main pages, on real frames.
//
//   flutter drive --profile -d <device> \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/scroll_perf_test.dart
//
// For each page: drags up and down at a steady finger speed, then lets a
// fling coast out, and reports the median and 90th-percentile UI-thread
// and raster time per frame, and how many frames missed 16.7 ms.
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yusal/features/shell/page.dart';
import 'package:yusal/features/voice/actions/nav.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../test/storage_test.dart' show MemoryFiles;
import '../test/support/mock/mock_backend.dart';
import '../test/support/mock/mock_seed.dart';
import '../test/support/test_scope.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('scroll frame cost', (t) async {
    // A phone: 390 × 844 points.
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final backend = MockBackend(latency: Duration.zero)
      ..signInAs(SeedIds.owner);
    await t.pumpWidget(
        testApp(backend, store: ProjectStore(fileSystem: MemoryFiles())));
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

    Future<void> measure(String name) async {
      await t.pumpAndSettle();
      final scrollables = find.byWidgetPredicate((w) =>
          w is Scrollable && w.axisDirection == AxisDirection.down);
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
        'slow_frames': frames
            .where((f) => ms(f.totalSpan) > 16.7)
            .length,
      };
      report[name] = row;
      // ignore: avoid_print
      print('SCROLL $name $row');
      frames.clear();
    }

    Future<void> tab(int i) async {
      (t.state(find.byType(PlatformShell)) as ShellTabs).goTab(i);
      for (var k = 0; k < 20; k++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await measure('discover');
    await tab(1);
    await measure('houses');
    await tab(2);
    await measure('me');
    await tab(0);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notices-button')).first);
    await measure('notices');
    binding.reportData = report;
  });
}
