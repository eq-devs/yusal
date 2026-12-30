// Frame cost of the editor's interactive paths, measured on real frames.
//
//   PERF_TARGET=integration_test/editor_perf_test.dart scripts/perf.sh <device>
//
// Never `flutter drive` by hand: it uninstalls the real app when it ends.
//
// Reports the median and 90th-percentile UI-thread (build + layout + paint)
// and raster time per frame for each scenario.
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../test/perf/engine_bench.dart' show benchMeta, largePlan;
import '../test/storage_test.dart' show MemoryFiles;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('editor frame cost', (t) async {
    var n = 0;
    final doc = createKazakhTemplate('2026-10-14T00:00:00Z', () => 'p${n++}');
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();

    final frames = <FrameTiming>[];
    void collect(List<FrameTiming> batch) => frames.addAll(batch);
    SchedulerBinding.instance.addTimingsCallback(collect);
    final report = <String, dynamic>{};

    Future<void> flush() async {
      // Timings arrive in batches, up to a second late.
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1500)));
      await t.pump();
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)));
    }

    Future<void> scenario(String name, Future<void> Function(int i) step,
        {int count = 120}) async {
      for (var i = 0; i < 20; i++) {
        await step(i);
      }
      await flush();
      frames.clear();
      for (var i = 0; i < count; i++) {
        await step(i);
      }
      await flush();
      double ms(Duration d) => d.inMicroseconds / 1000;
      List<double> sorted(double Function(FrameTiming) f) =>
          frames.map(f).toList()..sort();
      final ui = sorted((f) => ms(f.buildDuration));
      final raster = sorted((f) => ms(f.rasterDuration));
      double at(List<double> v, double q) =>
          v.isEmpty ? 0 : v[((v.length - 1) * q).round()];
      report[name] = {
        'frames': frames.length,
        'ui_ms_p50': at(ui, 0.5),
        'ui_ms_p90': at(ui, 0.9),
        'ui_ms_max': ui.isEmpty ? 0 : ui.last,
        'raster_ms_p50': at(raster, 0.5),
        'raster_ms_p90': at(raster, 0.9),
        // With the wait for the display in it: near every frame of a test.
        'slow_frames':
            frames.where((f) => ms(f.totalSpan) > 16.7).length,
        // The work alone: a frame a person would see dropped.
        'over_budget': frames
            .where((f) =>
                ms(f.buildDuration) > 16.7 || ms(f.rasterDuration) > 16.7)
            .length,
      };
      frames.clear();
    }

    final editor = t.element(find.byType(HouseEditor));
    final canvas = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is FloorPlanPainter);
    final centre = t.getCenter(canvas);

    await scenario('whole editor rebuild', (i) async {
      editor.markNeedsBuild();
      await t.pump();
    });

    {
      final a =
          await t.startGesture(centre + const Offset(-63, 71), pointer: 11);
      final b =
          await t.startGesture(centre + const Offset(37, 71), pointer: 12);
      await t.pump();
      await b.moveBy(const Offset(30, 0));
      await t.pump();
      await scenario('pinch zoom', (i) async {
        await b.moveBy(Offset(i.isEven ? 4 : -4, 0));
        await t.pump();
      });
      await a.up();
      await b.up();
      await t.pumpAndSettle();
    }

    {
      final g = await t.startGesture(centre + const Offset(-63, 71));
      await t.pump();
      await scenario('pan', (i) async {
        await g.moveBy(Offset(i.isEven ? 3 : -3, i.isEven ? 2 : -2));
        await t.pump();
      });
      await g.up();
      await t.pumpAndSettle();
    }

    {
      // The plan painter alone, recorded off screen: which layer costs what.
      final g = deriveHouse(doc).floors.first;
      final floor = doc.floors.first;
      final size = t.getSize(canvas);
      double paint(
          {bool labels = true, bool dims = true, bool furniture = true}) {
        FloorPlanPainter make() => FloorPlanPainter(
            g.base, {for (final r in floor.rooms) r.id: r.name}, const {},
            openings: g.openings,
            stairs: g.stairs,
            furniture: [
              for (final i in doc.extras.furniture)
                if (i.floorId == floor.id) i
            ],
            showLabels: labels,
            showDimensions: dims,
            showFurniture: furniture);
        void once() {
          final r = PictureRecorder();
          make().paint(Canvas(r), size);
          r.endRecording().dispose();
        }

        for (var i = 0; i < 30; i++) {
          once();
        }
        final sw = Stopwatch()..start();
        for (var i = 0; i < 200; i++) {
          once();
        }
        return sw.elapsedMicroseconds / 200 / 1000;
      }

      report['painter ms'] = {
        'full': paint(),
        'no labels': paint(labels: false),
        'no dimensions': paint(dims: false),
        'no furniture': paint(furniture: false),
        'bare': paint(labels: false, dims: false, furniture: false),
        'canvas size': '${size.width.round()}x${size.height.round()}',
      };
    }

    // The estimate page, opened on its own, scrolled by a steady finger.
    {
      await t.pumpWidget(ProviderScope(
          child: MaterialApp(
              home: HouseEditor(
                  key: UniqueKey(),
                  initialTab: 'cost',
                  entry: ProjectEntry(id, doc),
                  store: store))));
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      final scrollables = find.byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down);
      Finder? page;
      var best = 0.0;
      for (var i = 0; i < scrollables.evaluate().length; i++) {
        final s = t.getSize(scrollables.at(i));
        if (s.width * s.height > best) {
          best = s.width * s.height;
          page = scrollables.at(i);
        }
      }
      if (page == null) {
        report['cost scroll'] = 'no scrollable';
      } else {
        final g = await t.startGesture(t.getCenter(page));
        await t.pump();
        await scenario('cost scroll', (i) async {
          await g.moveBy(Offset(0, (i ~/ 30).isEven ? -6 : 6));
          await t.pump(const Duration(milliseconds: 16));
        });
        await g.up();
        for (var i = 0; i < 30; i++) {
          await t.pump(const Duration(milliseconds: 16));
        }
      }
    }

    // The 3D view, orbited by one finger dragging sideways.
    {
      await t.pumpWidget(ProviderScope(
          child: MaterialApp(
              home: HouseEditor(
                  key: UniqueKey(),
                  initialView3d: true,
                  entry: ProjectEntry(id, doc),
                  store: store))));
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      final scene = find.byType(SceneView);
      if (scene.evaluate().isEmpty) {
        report['3d orbit'] = 'no scene';
      } else {
        final g = await t.startGesture(t.getCenter(scene.first));
        await t.pump();
        await scenario('3d orbit', (i) async {
          await g.moveBy(Offset((i ~/ 40).isEven ? 6 : -6, i.isEven ? 1 : -1));
          await t.pump(const Duration(milliseconds: 16));
        });
        await g.up();
        for (var i = 0; i < 30; i++) {
          await t.pump(const Duration(milliseconds: 16));
        }
      }
    }

    // A house of 72 rooms: a wall in the finger, then the 3D view turned.
    {
      final large = composeDocument(benchMeta, largePlan());
      final largeId = await store.createProject(large);
      await t.pumpWidget(ProviderScope(
          child: MaterialApp(
              home: HouseEditor(
                  key: UniqueKey(),
                  entry: ProjectEntry(largeId, large),
                  store: store))));
      await t.pumpAndSettle();
      final painter =
          t.widget<CustomPaint>(canvas).painter! as FloorPlanPainter;
      final at = t.getTopLeft(canvas) +
          painter.point(15000, 14000, t.getSize(canvas));
      await t.tapAt(at);
      await t.pumpAndSettle();
      final state = t.state<HouseEditorState>(find.byType(HouseEditor));
      final g = await t.startGesture(at);
      await t.pump();
      await scenario('72 rooms: wall drag', (i) async {
        await g.moveBy(Offset((i ~/ 10).isEven ? 1.5 : -1.5, 0));
        await t.pump();
      });
      // Says whether the wall was in the finger or only the view moved.
      report['72 rooms: wall drag held'] = '${state.wallGesture}';
      await g.up();
      await t.pumpAndSettle();
      await t.pumpWidget(ProviderScope(
          child: MaterialApp(
              home: HouseEditor(
                  key: UniqueKey(),
                  initialView3d: true,
                  entry: ProjectEntry(largeId, large),
                  store: store))));
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      final turn = await t.startGesture(t.getCenter(find.byType(SceneView)));
      await t.pump();
      await scenario('72 rooms: 3d orbit', (i) async {
        await turn
            .moveBy(Offset((i ~/ 40).isEven ? 6 : -6, i.isEven ? 1 : -1));
        await t.pump(const Duration(milliseconds: 16));
      });
      await turn.up();
      await t.pump(const Duration(milliseconds: 500));
    }

    SchedulerBinding.instance.removeTimingsCallback(collect);
    binding.reportData = {...?binding.reportData, ...report};
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await t.pump(const Duration(milliseconds: 400));
  });
}
