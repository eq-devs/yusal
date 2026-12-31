import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/commands/house_layout.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

void main() {
  var sequence = 0;
  String next() => 'rs_${sequence++}';
  final ctx = CommandContext(newId: next, now: () => '2026-12-07T00:00:00Z');
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final r =
        executeCommand(extractDesignState(doc), DesignCommand(kind, args), ctx);
    expect(r, isA<Applied>(), reason: '$kind: $r');
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  /// Two rooms side by side, split at x = 5000, and a window on the front
  /// wall where the split would land if it moved a metre right.
  HouseDocument house() {
    var doc = createHouse(
        name: '尺寸',
        width: 10000,
        depth: 8000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: ctx.now(),
        newId: next);
    final floorId = doc.floors.first.id;
    doc = run(doc, 'AddDrawnWall',
        {'floorId': floorId, 'x0': 5000, 'y0': 0, 'x1': 5000, 'y1': 8000});
    final front = deriveFloorBase(doc, floorId).wallSegments.firstWhere((w) =>
        w.axis.kind == 'boundary' &&
        w.axis.dir == AxisDir.H &&
        w.axis.pos == 0 &&
        w.start.pos >= 4900);
    return run(doc, 'AddOpening', {
      'floorId': floorId,
      'anchor': front.ref.anchor,
      'kind': OpeningKind.window,
      'tapT': 6000 - front.start.pos,
      'centerAtTap': true,
    });
  }

  final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is FloorPlanPainter);
  Offset point(WidgetTester t, double x, double y) =>
      t.getTopLeft(canvas) +
      (t.widget<CustomPaint>(canvas).painter! as FloorPlanPainter)
          .point(x, y, t.getSize(canvas));

  testWidgets('a room is sized from its card; a window in the way slides',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final doc = house();
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    await t.tapAt(point(t, 2500, 4000));
    await t.pumpAndSettle();
    // The card has the tools' place while the room is selected.
    expect(find.byKey(const Key('plan-add-room')), findsNothing);
    await t.tap(find.byKey(const Key('room-size')));
    await t.pumpAndSettle();
    final width = t.widget<TextField>(find.byKey(const Key('room-size-width')));
    final before = double.parse(width.controller!.text.replaceAll(',', '.'));
    await t.enterText(find.byKey(const Key('room-size-width')),
        (before + 1).toStringAsFixed(2));
    await t.tap(find.byKey(const Key('room-size-ok')));
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 1600));
    await t.pumpAndSettle();
    final saved = await store.openProject(id);
    final floor = saved.floors.first;
    final base = deriveFloorBase(saved, floor.id);
    expect(
        base.wallSegments.any((w) =>
            w.axis.kind != 'boundary' &&
            w.axis.dir == AxisDir.V &&
            w.axis.pos == 6000),
        isTrue,
        reason: 'the wall moved a metre right');
    final placed = deriveOpenings(saved, base, floor.id);
    expect(placed, hasLength(1));
    expect(placed.single.status, 'ok');
    expect(placed.single.start > 6000 || placed.single.end < 6000, isTrue,
        reason: 'the window slid clear of the wall');
    expect(t.takeException(), isNull);
  });

  testWidgets('a room that would squeeze its neighbour asks first', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc = housePlans(const HouseBrief(width: 10000, depth: 10000),
        name: 'x',
        timestamp: ctx.now(),
        newId: () => 'hp${n++}').first.document;
    final floor = doc.floors.single;
    final base = deriveFloorBase(doc, floor.id);
    final bedroom = floor.rooms.firstWhere((r) => r.type == RoomType.bedroom);
    final rect = base.roomGeometry
        .firstWhere((g) => g.id == bedroom.id)
        .clearRects
        .first;
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    // A tap on the bed picks the bed: aim at the floor beside it.
    final free = [
      for (var x = rect.left + 300; x < rect.right - 300; x += 200)
        for (var y = rect.bottom + 300; y < rect.top - 300; y += 200) (x, y)
    ].firstWhere((p) => !doc.extras.furniture.any((f) =>
        p.$1 >= f.x - 100 &&
        p.$1 <= f.right + 100 &&
        p.$2 >= f.y - 100 &&
        p.$2 <= f.top + 100));
    await t.tapAt(point(t, free.$1, free.$2));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('room-size')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('room-size-width')), '4');
    await t.enterText(find.byKey(const Key('room-size-depth')), '4');
    await t.tap(find.byKey(const Key('room-size-ok')));
    await t.pumpAndSettle();
    // Asked first; keeping it as is changes nothing.
    expect(find.byKey(const Key('room-size-anyway')), findsOneWidget);
    await t.tap(find.text('不改了'));
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 1600));
    expect(
        (await store.openProject(id)).floors.single.rooms.map((r) => r.regions),
        floor.rooms.map((r) => r.regions));
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'T7: a size that cannot be had says why, and how far it can go instead',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final doc = house();
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    await t.tapAt(point(t, 2500, 4000));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('room-size')));
    await t.pumpAndSettle();
    // Wider than the house allows: the room next door would be gone.
    await t.enterText(find.byKey(const Key('room-size-width')), '9.8');
    await t.tap(find.byKey(const Key('room-size-ok')));
    await t.pumpAndSettle();
    expect(find.textContaining('最多能改到'), findsOneWidget);
    expect(find.textContaining('轴线'), findsNothing);
    await t.tap(find.byKey(const Key('room-size-most')));
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 1600));
    await t.pumpAndSettle();
    final saved = await store.openProject(id);
    expect(saved.floors.first.rooms, hasLength(2));
    final wall = deriveFloorBase(saved, saved.floors.first.id)
        .wallSegments
        .firstWhere((w) => w.axis.kind != 'boundary');
    expect(wall.axis.pos, greaterThan(5000));
    expect(t.takeException(), isNull);
  });

  testWidgets('T10: a house far bigger than a home asks first', (t) async {
    t.view.physicalSize = const Size(1280, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final doc = house();
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    Future<void> ask() async {
      await t.tap(find.byTooltip('房屋长宽').first);
      await t.pumpAndSettle();
      final fields = find.descendant(
          of: find.byType(BottomSheet), matching: find.byType(TextField));
      await t.enterText(fields.at(0), '100');
      await t.enterText(fields.at(1), '100');
      await t.tap(find.text('应用尺寸'));
      await t.pumpAndSettle();
    }

    await ask();
    expect(find.text('房子要这么大吗？'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 1600));
    expect((await store.openProject(id)).footprint.width, doc.footprint.width);
    await ask();
    await t.tap(find.text('就这么大'));
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 1600));
    await t.pumpAndSettle();
    expect((await store.openProject(id)).footprint.width, 100000);
    expect(t.takeException(), isNull);
  });

  test('T10: a large amount reads in 亿, not tens of thousands of 万', () {
    expect(wan(1151950000), '11.5\u00a0亿');
    expect(wan(3560000), '356\u00a0万');
  });

  test('just under 1 亿, an amount that rounds to 10000 万 reads in 亿', () {
    expect(wan(99994999), '9999\u00a0万');
    expect(wan(99995000), '1.0\u00a0亿');
    expect(wan(99999999), '1.0\u00a0亿');
  });

  test('an amount that rounds to a million reads in millions, not "1 000 000"',
      () {
    addTearDown(() => appLang = AppLang.zh);
    expect(fewFigures(999400), '999\u00a0000');
    expect(fewFigures(999600), '100\u00a0万');
    appLang = AppLang.ru;
    expect(fewFigures(999400), '999\u00a0000');
    expect(fewFigures(999600), '1,0\u00a0млн');
    appLang = AppLang.en;
    expect(fewFigures(999600), '1.0M');
    appLang = AppLang.uz;
    expect(fewFigures(999600), '1,0\u00a0mln');
  });

  test('T33: grown on the left, everything keeps its place to the right', () {
    final doc = house();
    final grown =
        run(doc, 'SetFootprintSize', {'width': 12000, 'side': 'left'});
    expect(grown.footprint.width, 12000);
    final wall = deriveFloorBase(grown, grown.floors.first.id)
        .wallSegments
        .firstWhere((w) => w.axis.kind != 'boundary');
    expect(wall.axis.pos, 7000);
    final before = deriveHouse(doc).floors.first.openings.single;
    final after = deriveHouse(grown).floors.first.openings.single;
    expect(after.start, before.start + 2000);
    expect(after.status, 'ok');
    // The bottom side, and back.
    final lower =
        run(grown, 'SetFootprintSize', {'depth': 9000, 'side': 'bottom'});
    expect(deriveHouse(lower).floors.first.openings.single.axis.pos, 0);
    expect(lower.footprint.depth, 9000);
  });

  test('T7: the house is refused in its own words', () {
    final doc = house();
    String refused(Map<String, dynamic> a) => (executeCommand(
            extractDesignState(doc),
            DesignCommand('SetFootprintSize', a),
            ctx) as Rejected)
        .message;
    expect(refused({'width': 2000}), '房子的长宽要在 3 到 100 米之间');
    expect(refused({'width': 4500}), '房子不能比里面的墙更小，请先挪动里面的墙');
  });
}
