import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/drawn_wall_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// Pulling one side of a room: the room behind the wall gives way, and no
/// room is ever squeezed shut or lost.
void main() {
  var n = 0;
  String next() => 'side${n++}';
  final doc = createKazakhTemplate('2026-12-22T00:00:00Z', next);
  final floor = doc.floors.single;
  final base = deriveFloorBase(doc, floor.id);
  Room room(RoomType type) => floor.rooms.firstWhere((r) => r.type == type);
  double area(HouseDocument d, String id) => deriveFloorBase(d, floor.id)
      .roomGeometry
      .firstWhere((g) => g.id == id)
      .clearArea;

  test('only inner walls can be pulled', () {
    // The living room is in the top right corner of the house.
    final sides = roomSideLines(base, room(RoomType.living).id);
    expect({for (final l in sides) l.side}, {RoomSide.left, RoomSide.bottom});
  });

  test('the room grows by what its neighbours give', () {
    final living = room(RoomType.living);
    final line = roomSideLines(base, living.id)
        .firstWhere((l) => l.side == RoomSide.left);
    final r =
        moveRoomSide(doc, floor.id, living.id, line.side, line.pos - 500, next);
    expect(r.accepted, isTrue, reason: r.error);
    final after = r.document!;
    // 0.50 m of a 4.80 m deep room.
    expect(area(after, living.id) - area(doc, living.id), closeTo(2.4e6, 1e4));
    double all(HouseDocument d) =>
        [for (final x in floor.rooms) area(d, x.id)].reduce((a, b) => a + b);
    expect(all(after), closeTo(all(doc), 0.3e6), reason: 'the house is as big');
    expect({for (final x in after.floors.single.rooms) x.id},
        {for (final x in floor.rooms) x.id});
  });

  test('pulled too far, it stops with the neighbour still wide enough', () {
    final kitchen = room(RoomType.kitchen);
    final line = roomSideLines(base, kitchen.id)
        .firstWhere((l) => l.side == RoomSide.left);
    // The corridor behind it is 1.40 m wide.
    expect(line.pos - line.min, 500);
    final r = moveRoomSide(doc, floor.id, kitchen.id, line.side, 0, next);
    expect(r.accepted, isTrue, reason: r.error);
    final widths = [
      for (final g in deriveFloorBase(r.document!, floor.id).roomGeometry)
        for (final c in g.clearRects)
          if (c.top - c.bottom > 4000) (c.right - c.left).round()
    ];
    expect(widths, contains(900));
  });

  test('every side of every room moves both ways and keeps every room', () {
    final refused = <String>[];
    for (final r in floor.rooms) {
      for (final l in roomSideLines(base, r.id)) {
        expect(l.min, lessThanOrEqualTo(l.pos));
        expect(l.max, greaterThanOrEqualTo(l.pos));
        for (final to in [l.pos - 300, l.pos - 100, l.pos + 100, l.pos + 300]) {
          final m = moveRoomSide(doc, floor.id, r.id, l.side, to, next);
          if (!m.accepted) {
            refused.add('${r.type.name} ${l.side.name} ${l.pos}→$to: '
                '${m.error}');
            continue;
          }
          expect({for (final x in m.document!.floors.single.rooms) x.id},
              {for (final x in floor.rooms) x.id});
          expect(
              m.document!.floors.single.openings.length, floor.openings.length);
        }
      }
    }
    expect(refused, isEmpty);
  });

  test('a load-bearing wall keeps its thickness when it is moved', () {
    final living = room(RoomType.living);
    final line = roomSideLines(base, living.id)
        .firstWhere((l) => l.side == RoomSide.left);
    expect(line.half, 200);
    final r =
        moveRoomSide(doc, floor.id, living.id, line.side, line.pos - 500, next);
    final after =
        roomSideLines(deriveFloorBase(r.document!, floor.id), living.id)
            .firstWhere((l) => l.side == RoomSide.left);
    expect((after.pos, after.half), (line.pos - 500, 200));
  });

  group('what stands in the room', () {
    final living = room(RoomType.living);
    final line = roomSideLines(base, living.id)
        .firstWhere((l) => l.side == RoomSide.left);
    final left = line.pos + line.half;
    final back = line.pos - line.half;
    final bottom = line.from;

    FurnitureItem piece(String id, num x, int width,
            {int height = 800, int up = 500}) =>
        FurnitureItem(
            id: id,
            floorId: floor.id,
            kind: FurnitureKind.values.first,
            x: x.round(),
            y: bottom.round() + up,
            width: width,
            depth: 600,
            height: height);

    HouseExtras moved(List<FurnitureItem> items, int by,
        [List<UtilityPoint> points = const []]) {
      final state = extractDesignState(doc)
          .withExtras(HouseExtras(furniture: items, utilities: points));
      final r = executeCommand(
          state,
          DesignCommand('MoveRoomSide', {
            'floorId': floor.id,
            'roomId': living.id,
            'side': RoomSide.left,
            'pos': line.pos + by,
          }),
          CommandContext(newId: next, now: () => ''));
      expect(r, isA<Applied>(), reason: '$r');
      return (r as Applied).newState.extras;
    }

    test('goes with the wall it stands against, on both sides of it', () {
      final after = moved([
        piece('sofa', left, 900),
        piece('middle', left + 1800, 600),
        piece('behind', back - 400, 400),
      ], -300, [
        UtilityPoint(
            id: 'socket',
            floorId: floor.id,
            kind: UtilityKind.values.first,
            x: line.pos,
            y: bottom.round() + 900)
      ]);
      final x = {for (final f in after.furniture) f.id: f.x};
      expect(x, {
        'sofa': left.round() - 300,
        'middle': left.round() + 1800,
        'behind': back.round() - 700,
      });
      expect(after.utilities.single.x, line.pos - 300);
    });

    test('is pushed on by a wall that comes in, and pushes in turn', () {
      final after = moved([
        piece('wardrobe', left, 600),
        piece('chair', left + 700, 500),
        piece('rug', left + 700, 500, height: 10),
      ], 400);
      final x = {for (final f in after.furniture) f.id: f.x - left};
      expect(x, {'wardrobe': 400, 'chair': 1000, 'rug': 700});
    });
  });
}
