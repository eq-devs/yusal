import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/changed_places.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/shared/ui/voice_slot.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../tabs.dart';

/// What the assistant changed shows on the plan for a moment.
void main() {
  var n = 0;
  String next() => 'vc${n++}';
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final r = executeCommand(extractDesignState(doc), DesignCommand(kind, args),
        CommandContext(newId: next, now: () => ''));
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  /// Two rooms with a wall at 5 m.
  HouseDocument house() {
    final doc = createHouse(
        name: 'Voice',
        width: 10000,
        depth: 12000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: '2026-12-23T00:00:00Z',
        newId: next);
    return run(doc, 'AddDrawnWall', {
      'floorId': doc.floors.first.id,
      'x0': 0,
      'y0': 5000,
      'x1': 10000,
      'y1': 5000
    });
  }

  group('changedPlaces', () {
    final doc = house();
    final floor = doc.floors.first;
    final sofa = {
      'id': 'sofa',
      'floorId': floor.id,
      'kind': FurnitureKind.sofa,
      'x': 1000,
      'y': 4000
    };
    List<PlanRect> places(HouseDocument a, HouseDocument b) =>
        changedPlaces(a, b, floor.id);

    test('a piece put in or taken out is where it stands or stood', () {
      final after = run(doc, 'AddFurniture', sofa);
      for (final p in [places(doc, after), places(after, doc)]) {
        expect((p.single.left, p.single.bottom), (1000, 4000));
      }
      expect(places(doc, doc), isEmpty);
    });

    test('a moved wall is the wall, not what gave way to it', () {
      final before = run(doc, 'AddFurniture', sofa);
      final wall = floor.wallOverrides.whereType<SolidWall>().single;
      final after = run(before, 'MoveDrawnWall',
          {'floorId': floor.id, 'wallId': wall.id, 'pos': 6000});
      final p = places(before, after).single;
      expect((p.bottom + p.top) / 2, 6000);
    });

    test('a renamed room is the room; a roof has no place', () {
      final room = floor.rooms.first;
      final p = places(
          doc, run(doc, 'RenameRoom', {'roomId': room.id, 'value': 'Study'}));
      expect(p, hasLength(1));
      expect(p.single.area, greaterThan(3e7));
      expect(places(doc, run(doc, 'SetNorthAngle', {'value': 90})), isEmpty);
      expect(places(house(), doc), isEmpty, reason: 'another house');
    });
  });

  final canvas = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is FloorPlanPainter);
  List<PlanRect> marked(WidgetTester t) =>
      (t.widget<CustomPaint>(canvas).painter! as FloorPlanPainter).highlights;

  Future<DesignHost> open(WidgetTester t, HouseDocument doc,
      {bool still = false}) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: still),
                child: child!),
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
      await t.pumpAndSettle();
    });
    return VoiceScreens.current! as DesignHost;
  }

  for (final still in [false, true]) {
    testWidgets(
        'a spoken change is marked for under three seconds'
        '${still ? ', without a beat when motion is reduced' : ''}', (t) async {
      final doc = house();
      final host = await open(t, doc, still: still);
      Map<String, dynamic> piece(int x) => {
            'floorId': doc.floors.first.id,
            'kind': FurnitureKind.chair,
            'x': x,
            'y': 1000
          };
      // By hand: nothing to point at.
      host.runDesign('AddFurniture', piece(1000));
      await t.pump();
      expect(marked(t), isEmpty);

      host
        ..beginUndoGroup()
        ..runDesign('AddFurniture', piece(3000))
        ..runDesign('AddFurniture', piece(5000))
        ..endUndoGroup();
      await t.pump();
      expect([for (final p in marked(t)) p.left], [3000, 5000]);
      await t.pump(const Duration(milliseconds: 700));
      final painter =
          t.widget<CustomPaint>(canvas).painter! as FloorPlanPainter;
      expect(painter.pulse!.value, still ? 0 : greaterThan(0.3));
      await t.pump(const Duration(milliseconds: 1500));
      expect(marked(t), hasLength(2));
      await t.pump(const Duration(milliseconds: 800));
      await t.pump();
      expect(marked(t), isEmpty);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('T15: in 3D and on the cost page the change is the part shown',
      (t) async {
    final doc = house();
    final host = await open(t, doc);
    for (final view in ['ext', 'cost']) {
      host.showTab(view);
      await t.pumpAndSettle();
      host
        ..beginUndoGroup()
        ..runDesign('AddFurniture', {
          'floorId': doc.floors.first.id,
          'kind': FurnitureKind.chair,
          'x': view == 'ext' ? 1000 : 3000,
          'y': 1000
        })
        ..endUndoGroup();
      await t.pump();
      final added = host.document.extras.furniture.last.id;
      expect(t.widget<SceneView>(find.byType(SceneView)).selected,
          FurnitureSource(added),
          reason: view);
    }
    await t.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('a change on another floor brings that floor up', (t) async {
    final one = house();
    final doc = run(one, 'AddFloor', {'floorId': one.floors.first.id});
    final host = await open(t, doc);
    host
      ..beginUndoGroup()
      ..runDesign('AddFurniture', {
        'floorId': doc.floors.last.id,
        'kind': FurnitureKind.chair,
        'x': 1000,
        'y': 1000
      })
      ..endUndoGroup();
    await t.pump();
    expect(host.currentFloorId, doc.floors.last.id);
    expect(marked(t), hasLength(1));
    await t.pumpAndSettle(const Duration(seconds: 3));
  });

  testWidgets('undo stays beside the assistant over the raised furniture sheet',
      (t) async {
    final wanted = VoiceSlot.wanted;
    VoiceSlot.wanted = () => true;
    addTearDown(() => VoiceSlot.wanted = wanted);
    final doc = house();
    final host = await open(t, doc);
    host.runDesign('AddFurniture', {
      'floorId': doc.floors.first.id,
      'kind': FurnitureKind.chair,
      'x': 1000,
      'y': 1000
    });
    await t.pumpAndSettle();
    await openPanel(t, 'quick-furniture');
    final undo = find.byKey(const Key('phone-undo'));
    final orb = t.getRect(find.byType(VoiceSlot));
    expect(orb.width, 52);
    expect(t.getRect(undo).right, lessThanOrEqualTo(orb.left));
    await t.tap(undo);
    await t.pumpAndSettle();
    expect(host.document.extras.furniture, isEmpty);
    // Still choosing furniture.
    expect(find.byKey(const Key('plan-panel-close')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final size in const [Size(390, 844), Size(320, 568)]) {
    testWidgets('undo is there with the sheet pulled all the way up, $size',
        (t) async {
      final wanted = VoiceSlot.wanted;
      VoiceSlot.wanted = () => true;
      addTearDown(() => VoiceSlot.wanted = wanted);
      final doc = house();
      final host = await open(t, doc);
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      host.runDesign('AddFurniture', {
        'floorId': doc.floors.first.id,
        'kind': FurnitureKind.chair,
        'x': 1000,
        'y': 1000
      });
      await t.pumpAndSettle();
      await openPanel(t, 'quick-furniture');
      final grip = find.byKey(const Key('dock-grip'));
      final half = t.getRect(grip).top;
      await t.fling(grip, const Offset(0, -200), 1500);
      await t.pumpAndSettle();
      expect(t.getRect(grip).top, lessThan(half - 50));
      final undo = find.byKey(const Key('phone-undo'));
      expect(t.getRect(undo).bottom, lessThan(t.getRect(grip).top));
      expect(t.getRect(undo).top,
          greaterThanOrEqualTo(t.getRect(canvas).top),
          reason: 'clear of the bar at the top');
      await t.tap(undo);
      await t.pumpAndSettle();
      expect(host.document.extras.furniture, isEmpty);
      expect(find.byKey(const Key('plan-panel-close')), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
