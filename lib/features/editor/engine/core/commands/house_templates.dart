import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/axis/axis_resolver.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/design_commands.dart';

const houseTemplates = {
  'blank': '空白设计',
  'three': '一层三间 · 12 × 10 米',
  'five': '一层五间 · 15 × 10 米',
  'two': '两层住宅 · 12 × 10 米',
};

/// [name] is the house's name in the app's language; the Chinese one
/// otherwise.
HouseDocument createTemplate(
    String kind, String timestamp, String Function() newId,
    {String? name}) {
  var doc = createHouse(
      name: name ?? houseTemplates[kind]!.split(' · ').first,
      width: kind == 'five' ? 15000 : 12000,
      depth: 10000,
      columns: 3,
      rows: kind == 'three' ? 1 : 2,
      timestamp: timestamp,
      newId: newId);
  if (kind == 'blank') return doc;
  final floor = doc.floors.first.id;
  void run(String command, Map<String, dynamic> args) =>
      doc = executeDocumentCommand(doc, command, args, newId).document!;

  // The living room runs from the front to the back in the middle, so that
  // every other room opens to it and none is a way through.
  final middle = [
    for (var j = 0; j < (kind == 'three' ? 1 : 2); j++) Cell(1, j)
  ];
  doc = paintCells(doc, floor, middle, RoomType.living, newId);
  for (final MapEntry(key: cell, value: type) in switch (kind) {
    'three' => {
        const Cell(0, 0): RoomType.bedroom,
        const Cell(2, 0): RoomType.bedroom,
      },
    'five' => {
        const Cell(0, 0): RoomType.bedroom,
        const Cell(0, 1): RoomType.bedroom,
        const Cell(2, 0): RoomType.kitchen,
        const Cell(2, 1): RoomType.bathroom,
      },
    _ => {
        const Cell(0, 0): RoomType.bedroom,
        const Cell(0, 1): RoomType.bathroom,
        const Cell(2, 0): RoomType.kitchen,
        const Cell(2, 1): RoomType.hall,
      },
  }
      .entries) {
    doc = paintCells(doc, floor, [cell], type, newId);
  }
  if (kind == 'two') {
    // Upstairs the kitchen's place is a bedroom; the stairs come up in a
    // room of their own.
    run('CopyFloor', {'floorId': floor});
    // A copy is named "一楼 副本"; here it is the house's second floor.
    run('RenameFloor', {'floorId': doc.floors[1].id, 'value': '二楼'});
    for (final (from, to, name) in [
      (RoomType.kitchen, RoomType.bedroom, '卧室'),
      (RoomType.hall, RoomType.hall, '楼梯间'),
    ]) {
      final id = doc.floors[1].rooms.firstWhere((r) => r.type == from).id;
      run('SetRoomType', {'roomId': id, 'value': to});
      run('RenameRoom', {'roomId': id, 'value': name});
    }
    // Up from the living room and back to face it.
    final axes = resolveFloorAxes(doc, floor)!;
    run('AddStair', {
      'floorId': floor,
      'type': StairType.U,
      'region': AxisRectangle(
          x0: axes.v[2].id, x1: '@right', y0: axes.h[1].id, y1: '@top')
    });
    run('UpdateStair', {
      'stairId': doc.floors.first.stairs.single.id,
      'startEdge': 'left',
      'turn': 'right',
    });
  }
  // Two bedrooms are 卧室 1 and 卧室 2, so a walk button or the assistant
  // can tell them apart.
  for (final f in doc.floors) {
    for (final room in f.rooms) {
      final same = f.rooms.where((r) => r.name == room.name).toList();
      if (same.length < 2) continue;
      run('RenameRoom', {
        'roomId': room.id,
        'value': '${room.name} ${same.indexOf(room) + 1}'
      });
    }
  }
  for (final f in doc.floors) {
    _addOpenings(f.id, run, () => doc);
  }
  return doc;
}

/// The doors and windows of floor [floorId]: a door from the living room to
/// every other one, the way in at the front, and glass for an eighth of the
/// floor of each room people stay in.
void _addOpenings(
    String floorId,
    void Function(String command, Map<String, dynamic> args) run,
    HouseDocument Function() house) {
  Floor floor() => house().floors.firstWhere((f) => f.id == floorId);
  final base = deriveFloorBase(house(), floorId);
  final defaults = house().defaults;
  final ground = house().floors.first.id == floorId;
  final living = floor().rooms.firstWhere((r) => r.type == RoomType.living).id;
  Set<String?> owners(UnitEdge e) =>
      {base.owners[e.negative], base.owners[e.positive]};
  BoundaryAnchor anchor(UnitEdge e) => BoundaryAnchor(
      axisId: e.axis.id, startAxisId: e.start.id, endAxisId: e.end.id);
  int length(UnitEdge e) => e.end.pos - e.start.pos;

  /// Adds an opening [from] along [e] and answers with its id.
  String add(UnitEdge e, OpeningKind kind, int from, {int? width}) {
    run('AddOpening', {
      'floorId': floorId,
      'anchor': anchor(e),
      'tapT': from + (width ?? defaults.doorWidth) / 2,
      'centerAtTap': true,
      'kind': kind,
    });
    final id = floor().openings.last.id;
    if (width != null) run('ResizeOpening', {'openingId': id, 'width': width});
    run('MoveOpening', {
      'openingId': id,
      'position': {'type': 'fromStart', 'd': from}
    });
    return id;
  }

  // From a corner to a door, and round a window.
  const corner = 400;
  const pier = 500;
  final stairs = floor().stairs.map((s) => s.id).toSet();
  for (final e in base.edges.where((e) => e.kind == 'interior')) {
    final sides = owners(e);
    if (!sides.contains(living) || sides.length != 2) continue;
    if (sides.any(stairs.contains)) {
      run('SetWallOverride',
          {'floorId': floorId, 'anchor': anchor(e), 'type': 'open'});
      continue;
    }
    // Next to the middle of the house, or in the middle of a long wall.
    final free = length(e) - defaults.doorWidth;
    add(
        e,
        OpeningKind.door,
        e.start.id != '@bottom'
            ? corner
            : e.end.id == '@top'
                ? free ~/ 2
                : free - corner);
  }

  // A side that is open now makes a room a little larger.
  final now = deriveFloorBase(house(), floorId);
  for (final room in floor().rooms) {
    final walls = [
      for (final e in base.edges)
        if (e.kind == 'exterior' && owners(e).contains(room.id)) e
    ]..sort((a, b) => a.axis.dir.index.compareTo(b.axis.dir.index));
    final stays = const {RoomType.living, RoomType.bedroom, RoomType.kitchen}
        .contains(room.type);
    var glass = stays ? now.roomsById[room.id]!.clearArea / 8 : 1.0;
    for (final e in walls) {
      var from = pier;
      if (ground && room.id == living && e.axis.id == '@bottom') {
        final way = add(e, OpeningKind.door, corner);
        run('SetMainEntrance', {'openingId': way});
        from = corner + defaults.doorWidth + pier;
      }
      if (glass <= 0) continue;
      final free = length(e) - pier - from;
      final width = ((glass / defaults.windowHeight / 100).ceil() * 100)
          .clamp(stays ? 1200 : 600, 2400)
          .clamp(0, free);
      add(e, OpeningKind.window, from + (free - width) ~/ 2, width: width);
      glass -= width * defaults.windowHeight;
    }
  }
}
