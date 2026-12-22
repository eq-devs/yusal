import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'storage_test.dart' show MemoryFiles;
import 'tabs.dart';

void main() {
  var sequence = 0;
  String next() => 'ux_${sequence++}';
  HouseDocument initial({List<List<int>> walls = const []}) {
    var doc = createHouse(
        name: '体验',
        width: 12000,
        depth: 10000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: '2026-10-08T00:00:00Z',
        newId: next);
    for (final w in walls) {
      final r = executeCommand(
          extractDesignState(doc),
          DesignCommand('AddDrawnWall', {
            'floorId': doc.floors.first.id,
            'x0': w[0],
            'y0': w[1],
            'x1': w[2],
            'y1': w[3]
          }),
          CommandContext(newId: next, now: () => '2026-10-08T00:00:00Z'));
      doc = composeDocument(doc.meta, (r as Applied).newState);
    }
    return doc;
  }

  final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is FloorPlanPainter);
  FloorPlanPainter painter(WidgetTester t) =>
      t.widget<CustomPaint>(canvas).painter! as FloorPlanPainter;
  Offset point(WidgetTester t, double x, double y) =>
      t.getTopLeft(canvas) + painter(t).point(x, y, t.getSize(canvas));

  Future<(ProjectStore, String)> mount(WidgetTester t, HouseDocument doc,
      {Size? size}) async {
    if (size != null) {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
    }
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
    return (store, id);
  }

  Future<HouseDocument> saved(
      WidgetTester t, (ProjectStore, String) session) async {
    await t.pump(const Duration(milliseconds: 1600));
    await t.pumpAndSettle();
    return session.$1.openProject(session.$2);
  }

  testWidgets('panning the plan moves the drawing without rebuilding it',
      (t) async {
    await mount(t, initial());
    final g = await t.startGesture(point(t, 3000, 3000));
    // Past the touch slop: the pan has started.
    for (var i = 1; i <= 3; i++) {
      await g.moveBy(const Offset(12, 8));
      await t.pump();
    }
    final before = painter(t);
    for (var i = 1; i <= 6; i++) {
      await g.moveBy(const Offset(12, 8));
      await t.pump();
    }
    expect(identical(painter(t), before), isTrue,
        reason: 'a pure pan keeps the same painter (no editor rebuild)');
    await g.up();
    await t.pump();
    expect(find.byType(RepaintBoundary), findsWidgets);
  });

  testWidgets('a wall end lined up with another wall shows a dashed guide',
      (t) async {
    await mount(
        t,
        initial(walls: [
          [3000, 7000, 3000, 10000]
        ]));
    await t.tap(find.byTooltip('墙体'));
    await t.pumpAndSettle();
    final g = await t.startGesture(point(t, 0, 5000));
    await g.moveTo(point(t, 1500, 5000));
    await t.pump();
    await g.moveTo(point(t, 3060, 5000));
    await t.pump();
    expect(painter(t).draftEnd, const Offset(3000, 5000));
    expect(painter(t).guides,
        [(const Offset(3000, 0), const Offset(3000, 10000))]);
    await g.moveTo(point(t, 4550, 5000));
    await t.pump();
    expect(painter(t).guides, isEmpty, reason: 'on the grid, not aligned');
    await g.up();
    await t.pumpAndSettle();
    expect(painter(t).guides, isEmpty);
  });

  testWidgets(
      'on a phone the state and the layers are over the plan, the tools under it',
      (t) async {
    await mount(t, initial(), size: const Size(390, 844));
    // Looking: layers in the bar beside "more", the cost in the view
    // switch under it at the right, and still there with a tool in hand.
    final layers = t.getRect(find.byKey(const Key('plan-layers')));
    final more = t.getRect(find.byKey(const Key('editor-more')));
    expect(layers.center.dy, closeTo(more.center.dy, 1));
    expect(layers.right, lessThanOrEqualTo(more.left));
    expect(layers.width, greaterThanOrEqualTo(44));
    final cost = t.getRect(find.byKey(const ValueKey('quick-cost')));
    expect(cost.center.dx, greaterThan(390 / 2));
    expect(cost.top, greaterThanOrEqualTo(more.bottom));
    // Doing: with rooms drawn, another room is a tile among the tools,
    // level with the door, not a bar of its own.
    expect(find.byType(FilledButton), findsNothing);
    final room = t.getRect(find.byKey(const Key('plan-add-room')));
    final door = t.getRect(find.byKey(const Key('quick-door')));
    expect(room.center.dy, closeTo(door.center.dy, 1));
    expect(room.height, greaterThanOrEqualTo(44));
    expect(find.byKey(const Key('phone-undo')), findsOneWidget);
    expect(find.byTooltip('改名'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'on a phone the house stands in 3D by the plan, and a tap opens 3D',
      (t) async {
    var n = 0;
    await mount(
        t, createKazakhTemplate('2026-11-17T00:00:00Z', () => 'id${n++}'),
        size: const Size(390, 844));
    final peek = find.byKey(const Key('plan-3d-peek'));
    expect(peek, findsOneWidget);
    // The three views are named, at the top, each a full target.
    for (final key in ['quick-2d', 'quick-3d', 'quick-cost']) {
      final size = t.getSize(find.byKey(ValueKey(key)));
      expect(size.height, greaterThanOrEqualTo(44), reason: key);
      expect(size.width, greaterThan(100), reason: key);
    }
    // With a tool in hand the corner is the tool's.
    await t.tap(find.byKey(const Key('quick-door')));
    await t.pumpAndSettle();
    expect(peek, findsNothing);
    await t.tap(find.byKey(const Key('tool-done')));
    await t.pumpAndSettle();
    await t.tap(peek);
    await t.pumpAndSettle();
    expect(find.byType(SceneView), findsOneWidget);
    expect(peek, findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('on a phone the common tools are on the bar, the rest behind more',
      (t) async {
    await mount(t, initial(), size: const Size(390, 844));
    for (final key in ['plan-add-room', 'quick-door', 'quick-window', 'quick-furniture']) {
      expect(find.byKey(Key(key)), findsOneWidget, reason: key);
    }
    expect(find.byTooltip('墙体'), findsNothing);
    await t.tap(find.byKey(const Key('plan-add')));
    await t.pumpAndSettle();
    for (final tip in ['墙体', '拖动划房', '拉线分房']) {
      expect(find.byTooltip(tip), findsOneWidget, reason: tip);
    }
    await t.tap(find.byTooltip('拖动划房'));
    await t.pumpAndSettle();
    expect(find.byTooltip('拖动划房'), findsNothing, reason: 'the sheet closed');
    // The tool in hand has its own way back to just looking.
    await t.tap(find.byKey(const Key('tool-done')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('tool-done')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'the phone 3D page gives the stage the screen and folds settings away',
      (t) async {
    await mount(t, initial(), size: const Size(390, 844));
    await openTab(t, 'ext');
    await t.pumpAndSettle();
    final stage = t.getSize(find.byType(SceneView));
    expect(stage.height, greaterThan(844 * 0.45));
    // The cut height only shows with the cut on.
    expect(find.byKey(const ValueKey('cut-height')), findsNothing);
    await t.tap(find.byKey(const ValueKey('quick-cut')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('cut-height')), findsOneWidget);
    await t.tap(find.byKey(const Key('scene-panel-close')));
    await t.pumpAndSettle();
    // The hour has a panel of its own.
    expect(find.byKey(const ValueKey('scene-hour')), findsNothing);
    await t.tap(find.byKey(const ValueKey('quick-sun')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('scene-hour')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'a door added on a wall lands where tapped and deletes from the top of its card',
      (t) async {
    final session = await mount(t, initial(), size: const Size(390, 844));
    await t.tapAt(point(t, 6000, 120));
    await t.pumpAndSettle();
    expect(find.text('在点的位置加'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('wall-sheet-door')));
    await t.pumpAndSettle();
    final house = deriveHouse(await saved(t, session));
    final door = house.floors.first.openings.single;
    expect((door.start + door.end) / 2, closeTo(6000, 60),
        reason: 'centred on the tap, not 200 mm from a corner');
    // Selected at once; on a phone the card is folded and delete is on top.
    expect(find.byKey(const ValueKey('selection-delete')), findsOneWidget);
    expect(find.text('宽 mm'), findsNothing, reason: 'details folded');
    await t.tap(find.byKey(const ValueKey('selection-delete')));
    await t.pumpAndSettle();
    expect((await saved(t, session)).floors.first.openings, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('the roof style changes from the editor menu', (t) async {
    final session = await mount(t, initial(), size: const Size(390, 844));
    expect((await saved(t, session)).roof.type, RoofType.gable);
    await t.tap(find.byTooltip('更多操作'));
    await t.pumpAndSettle();
    await t.tap(find.text('屋顶样式'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('roof-hip')));
    await t.pumpAndSettle();
    expect((await saved(t, session)).roof.type, RoofType.hip);
    expect(t.takeException(), isNull);
  });
}
