import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/engine/render2d/trace_underlay.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

void main() {
  test('a photo fits over the house, then scales about the first point', () {
    final s = TraceSetup.fit(2000, 1000, 10000, 13000);
    // Covers 10 × 13 m: 13 mm a pixel makes it 26 × 13 m.
    expect(s.mmPerPx, 13);
    expect((s.cx, s.cy), (5000, 6500));
    // Two points 4 m apart that are really 5 m apart.
    final c = s.calibrated((x: 1000, y: 1000), (x: 5000, y: 1000), 5000)!;
    expect(c.mmPerPx, closeTo(13 * 1.25, 1e-9));
    expect(c.cx, closeTo(1000 + 4000 * 1.25, 1e-9));
    expect(c.cy, closeTo(1000 + 5500 * 1.25, 1e-9));
    // The pixel under the first point is still under it.
    ({double x, double y}) pixelOf(TraceSetup t, double x, double y) =>
        (x: (x - t.cx) / t.mmPerPx + 1000, y: -(y - t.cy) / t.mmPerPx + 500);
    final before = pixelOf(s, 1000, 1000);
    final after = c.planPoint(before.x, before.y, 2000, 1000);
    expect(after.x, closeTo(1000, 1e-6));
    expect(after.y, closeTo(1000, 1e-6));
    expect(s.calibrated((x: 1, y: 1), (x: 1, y: 1), 500), isNull);
  });

  test('turning goes clockwise about the centre', () {
    const s = TraceSetup(cx: 0, cy: 0, mmPerPx: 1);
    // The right-hand middle of a 200 × 100 photo, turned once, is below.
    final p = s.turned().planPoint(200, 50, 200, 100);
    expect(p.x, closeTo(0, 1e-9));
    expect(p.y, closeTo(-100, 1e-9));
    expect(s.turned().turned().turned().turned().turns, 0);
    expect(s.moved(10, -5).cx, 10);
  });

  test('the setup survives a save and rejects junk', () {
    const s = TraceSetup(
        cx: 1, cy: 2, mmPerPx: 3, turns: 1, opacity: 0.4, visible: false);
    expect(TraceSetup.fromJson(s.toJson()), s);
    expect(TraceSetup.fromJson({'cx': 1}), isNull);
    expect(TraceSetup.fromJson('x'), isNull);
  });

  test('side files are kept beside the design, not in it', () async {
    final files = MemoryFiles();
    final store = ProjectStore(fileSystem: files);
    var n = 0;
    final id = await store.createProject(
        createKazakhTemplate('2026-12-03T00:00:00Z', () => 'tr${n++}'));
    expect(await store.writeSide(id, 'trace-f.jpg', [1, 2, 3]), true);
    expect(await store.readSide(id, 'trace-f.jpg'), [1, 2, 3]);
    expect(files.documents[id], isNot(contains('trace')));
    await store.writeSide(id, 'trace-f.jpg', null);
    expect(await store.readSide(id, 'trace-f.jpg'), isNull);
  });

  testWidgets('the plan draws the photo under its walls', (t) async {
    var n = 0;
    final doc = createKazakhTemplate('2026-12-03T00:00:00Z', () => 'tp${n++}');
    final g = deriveHouse(doc).floors.first;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xff000000), BlendMode.src);
    final image = await recorder.endRecording().toImage(40, 52);
    final setup = TraceSetup.fit(40, 52, 10000, 13000);
    final painter = FloorPlanPainter(g.base, const {}, const {},
        openings: g.openings, underlay: image, underlaySetup: setup);
    await t.pumpWidget(Center(
        child: SizedBox(
            width: 400,
            height: 400,
            child: CustomPaint(painter: painter, size: const Size(400, 400)))));
    expect(t.takeException(), isNull);
    expect(
        painter.shouldRepaint(FloorPlanPainter(g.base, const {}, const {},
            openings: g.openings,
            underlay: image,
            underlaySetup: setup.turned())),
        true);
  });
}
