import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';

/// T1, T11, T31: where furniture may stand and how big it may be, the same
/// for the finger, the assistant and every command.
void main() {
  var n = 0;
  String next() => 'fr_${n++}';
  final context =
      CommandContext(newId: next, now: () => '2026-12-25T00:00:00Z');

  UndoableDesignState house() => extractDesignState(createHouse(
      name: 'F',
      width: 10000,
      depth: 8000,
      columns: 1,
      rows: 1,
      initialRoom: true,
      timestamp: '2026-12-25T00:00:00Z',
      newId: next));
  HouseDocument doc(UndoableDesignState s) => composeDocument(
      const Meta(
          name: 'F',
          createdAt: '2026-12-25T00:00:00Z',
          updatedAt: '2026-12-25T00:00:00Z'),
      s);
  CommandResult run(
          UndoableDesignState s, String kind, Map<String, dynamic> a) =>
      executeCommand(s, DesignCommand(kind, a), context);
  UndoableDesignState ok(
      UndoableDesignState s, String kind, Map<String, dynamic> a) {
    final r = run(s, kind, a);
    expect(r, isA<Applied>(), reason: r is Rejected ? r.message : kind);
    return (r as Applied).newState;
  }

  String refused(UndoableDesignState s, String kind, Map<String, dynamic> a) {
    final r = run(s, kind, a);
    expect(r, isA<Rejected>(), reason: kind);
    return (r as Rejected).message;
  }

  test('a piece outside the house or in a wall is refused, and says why', () {
    final s = house();
    final floor = s.floors.first.id;
    expect(
        refused(s, 'AddFurniture', {
          'floorId': floor,
          'kind': FurnitureKind.sofa,
          'x': 12000,
          'y': 1000
        }),
        '家具要放在房子里面');
    expect(
        refused(s, 'AddFurniture',
            {'floorId': floor, 'kind': FurnitureKind.sofa, 'x': 0, 'y': 1000}),
        '家具不能压在墙上，请挪进房间里');
    // A terrace stands outside, as it should.
    ok(s, 'AddFurniture',
        {'floorId': floor, 'kind': FurnitureKind.terrace, 'x': 0, 'y': -2600});
  });

  test('a piece is not dragged through a wall or out of the house', () {
    var s = house();
    final floor = s.floors.first.id;
    s = ok(s, 'AddFurniture', {
      'id': 'bed',
      'floorId': floor,
      'kind': FurnitureKind.bed,
      'x': 1000,
      'y': 1000
    });
    expect(refused(s, 'UpdateFurniture', {'furnitureId': 'bed', 'x': 9500}),
        isNotEmpty);
    expect(refused(s, 'UpdateFurniture', {'furnitureId': 'bed', 'x': -3000}),
        '家具要放在房子里面');
    // The finger's drag stops at the wall instead.
    final bed = s.extras.furniture.single;
    final stopped =
        moveOntoFloor(bed.copyWith(x: 9500), furnitureFloor(doc(s), floor))!;
    expect(stopped.right, lessThanOrEqualTo(10000 - 200));
    expect(furniturePlaceProblem(doc(s), stopped), isNull);
  });

  test('sizes stay within what a piece of its kind can be', () {
    var s = house();
    final floor = s.floors.first.id;
    s = ok(s, 'AddFurniture', {
      'id': 'sofa',
      'floorId': floor,
      'kind': FurnitureKind.sofa,
      'x': 1000,
      'y': 1000
    });
    expect(
        refused(s, 'UpdateFurniture', {'furnitureId': 'sofa', 'width': 20000}),
        contains('长宽要在'));
    expect(refused(s, 'UpdateFurniture', {'furnitureId': 'sofa', 'depth': 50}),
        contains('长宽要在'));
    expect(
        refused(
            s, 'UpdateFurniture', {'furnitureId': 'sofa', 'elevation': 9000}),
        contains('层高'));
    ok(s, 'UpdateFurniture', {'furnitureId': 'sofa', 'width': 2600});
    // Swapped for a chair, it takes a chair's size.
    s = ok(s, 'UpdateFurniture',
        {'furnitureId': 'sofa', 'kind': FurnitureKind.chair});
    final chair = s.extras.furniture.single;
    expect(furnitureSizeProblem(chair), isNull);
  });

  test('turned against a wall, a piece slides clear of it', () {
    var s = house();
    final floor = s.floors.first.id;
    final t = doc(s).defaults.outerWallThickness;
    s = ok(s, 'AddFurniture', {
      'id': 'w',
      'floorId': floor,
      'kind': FurnitureKind.wardrobe,
      'x': 3000,
      'y': t + 10
    });
    s = ok(s, 'RotateFurniture', {'furnitureId': 'w'});
    final w = s.extras.furniture.single;
    expect((w.width, w.depth), (600, 1200));
    expect(furniturePlaceProblem(doc(s), w), isNull);
  });

  test('a free spot is clear of the walls and of every other piece', () {
    var s = house();
    final floor = s.floors.first.id;
    s = ok(s, 'AddFurniture', {
      'id': 'a',
      'floorId': floor,
      'kind': FurnitureKind.sofa,
      'x': 2000,
      'y': 2000
    });
    final a = s.extras.furniture.single;
    final copy = FurnitureItem(
        id: 'b',
        floorId: floor,
        kind: a.kind,
        x: a.x,
        y: a.y,
        width: a.width,
        depth: a.depth,
        height: a.height);
    expect(furnitureInTheWay(copy, s.extras.furniture), isNotEmpty);
    final spot = freeSpot(doc(s), copy)!;
    expect(furnitureInTheWay(spot, s.extras.furniture), isEmpty);
    expect(furniturePlaceProblem(doc(s), spot), isNull);
    // A rug is under things, not in their way.
    final rug = FurnitureItem(
        id: 'r',
        floorId: floor,
        kind: FurnitureKind.rug,
        x: 2000,
        y: 2000,
        width: 3000,
        depth: 2000,
        height: 15);
    expect(furnitureInTheWay(rug, s.extras.furniture), isEmpty);
  });

  test('T23: several pieces move as one, or not at all', () {
    final h = house();
    var s = ok(h, 'AddFurniture', {
      'id': 'a',
      'floorId': h.floors.first.id,
      'kind': FurnitureKind.chair,
      'x': 1000,
      'y': 1000
    });
    s = ok(s, 'AddFurniture', {
      'id': 'b',
      'floorId': s.floors.first.id,
      'kind': FurnitureKind.chair,
      'x': 3000,
      'y': 1000
    });
    final moved = ok(s, 'MoveFurnitureGroup', {
      'furnitureIds': ['a', 'b'],
      'dx': 500,
      'dy': 0
    });
    expect(moved.extras.furniture.map((f) => f.x), [1500, 3500]);
    // Into the wall for one of them: neither moves.
    expect(
        refused(s, 'MoveFurnitureGroup', {
          'furnitureIds': ['a', 'b'],
          'dx': -1000,
          'dy': 0
        }),
        isNotEmpty);
    expect(
        ok(s, 'DeleteFurnitureGroup', {
          'furnitureIds': ['a', 'b']
        }).extras.furniture,
        isEmpty);
  });
}
