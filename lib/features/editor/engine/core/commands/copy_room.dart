import 'dart:math' as math;

import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/commands/design_commands.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/validation/document_validator.dart';

/// What a room is fitted out with, laid out again in another: its use, its
/// furniture, sockets, water and heating points and, on asking, its
/// windows. Everything keeps its distance to the wall it stood nearest, so
/// a room of another size takes it too; mirrored, that is the wall across.
/// The other room keeps its walls and its door. It is done whole or not at
/// all, and the room copied from is not touched.
EditResult copyRoom(HouseDocument doc, String fromId, String toId,
    {String? mirror,
    bool replace = false,
    bool windows = false,
    required String Function() newId}) {
  ({int floor, Room room})? find(String id) {
    for (final (i, f) in doc.floors.indexed) {
      final room = f.rooms.where((r) => r.id == id).firstOrNull;
      if (room != null) return (floor: i, room: room);
    }
    return null;
  }

  final from = find(fromId);
  final to = find(toId);
  if (from == null || to == null || fromId == toId) {
    return const EditResult(null, '找不到这个房间', 'NOT_FOUND');
  }
  final derived = deriveHouse(doc);
  List<PlanRect> clear(({int floor, Room room}) r) =>
      derived.floors[r.floor].base.roomGeometry
          .firstWhere((g) => g.id == r.room.id)
          .clearRects;
  PlanRect box(List<PlanRect> rects) => PlanRect(
      rects.map((r) => r.left).reduce(math.min),
      rects.map((r) => r.bottom).reduce(math.min),
      rects.map((r) => r.right).reduce(math.max),
      rects.map((r) => r.top).reduce(math.max));
  final fromRects = clear(from);
  final toRects = clear(to);
  if (fromRects.isEmpty || toRects.isEmpty) {
    return const EditResult(null, '这间房放不下同样的布置', 'NO_SPACE');
  }
  final a = box(fromRects);
  final b = box(toRects);

  // [at] and [size] along one side of the old room, in the new one.
  double along(double at, double size,
      {required double lo0,
      required double hi0,
      required double lo1,
      required double hi1,
      required bool flip}) {
    final low = at - lo0;
    final high = hi0 - (at + size);
    return (low <= high) != flip
        ? lo1 + math.min(low, high)
        : hi1 - math.min(low, high) - size;
  }

  double x(double at, double size) => along(at, size,
      lo0: a.left,
      hi0: a.right,
      lo1: b.left,
      hi1: b.right,
      flip: mirror == 'horizontal');
  double y(double at, double size) => along(at, size,
      lo0: a.bottom,
      hi0: a.top,
      lo1: b.bottom,
      hi1: b.top,
      flip: mirror == 'vertical');

  final fromFloor = doc.floors[from.floor].id;
  final toFloor = doc.floors[to.floor].id;
  final extras = doc.extras;
  bool holds(List<PlanRect> rects, UtilityPoint u, String floor) =>
      u.floorId == floor &&
      rects.any((r) => r.contains(u.x.toDouble(), u.y.toDouble()));
  final pieces = furnitureInRoom(doc, fromFloor, fromId);
  final points = [
    for (final u in extras.utilities)
      if (holds(fromRects, u, fromFloor)) u
  ];
  final gone = {for (final f in furnitureInRoom(doc, toFloor, toId)) f.id};
  final cut = {
    for (final u in extras.utilities)
      if (holds(toRects, u, toFloor)) u.id
  };
  if ((gone.isNotEmpty || cut.isNotEmpty) && !replace) {
    return const EditResult(null, '那间房里已经有东西了', 'OCCUPIED');
  }

  final placed = <FurnitureItem>[
    for (final f in pieces)
      FurnitureItem(
          id: newId(),
          floorId: toFloor,
          kind: f.kind,
          x: x(f.x + 0.0, f.width + 0.0).round(),
          y: y(f.y + 0.0, f.depth + 0.0).round(),
          width: f.width,
          depth: f.depth,
          height: f.height,
          elevation: f.elevation,
          variant: f.variant,
          label: f.label)
  ];
  bool inside(FurnitureItem f) {
    // A corner a hair off the wall is on it.
    const slack = 2.0;
    final covered = toRects.fold(0.0, (s, r) {
      final w = math.min(r.right + slack, f.right + 0.0) -
          math.max(r.left - slack, f.x + 0.0);
      final d = math.min(r.top + slack, f.top + 0.0) -
          math.max(r.bottom - slack, f.y + 0.0);
      return w <= 0 || d <= 0 ? s : s + w * d;
    });
    return covered >= f.width * f.depth - 1;
  }

  bool overlap(FurnitureItem p, FurnitureItem q) =>
      p.x < q.right && q.x < p.right && p.y < q.top && q.y < p.top;
  for (final (i, f) in placed.indexed) {
    if (!inside(f)) {
      return const EditResult(null, '这间房放不下同样的布置', 'NO_SPACE');
    }
    // Pieces apart in the old room are not run together in a smaller one.
    for (var j = 0; j < i; j++) {
      if (overlap(f, placed[j]) && !overlap(pieces[i], pieces[j])) {
        return const EditResult(null, '这间房放不下同样的布置', 'NO_SPACE');
      }
    }
  }

  final type = from.room.type;
  var next = HouseDocument(
      meta: doc.meta,
      mainEntranceOpeningId: doc.mainEntranceOpeningId,
      defaults: doc.defaults,
      footprint: doc.footprint,
      axes: doc.axes,
      floors: doc.floors,
      roof: doc.roof,
      extras: extras.copyWith(furniture: [
        for (final f in extras.furniture)
          if (!gone.contains(f.id)) f,
        ...placed,
      ], utilities: [
        for (final u in extras.utilities)
          if (!cut.contains(u.id)) u,
        for (final u in points)
          UtilityPoint(
              id: newId(),
              floorId: toFloor,
              kind: u.kind,
              x: x(u.x + 0.0, 0).round(),
              y: y(u.y + 0.0, 0).round(),
              label: u.label)
      ]));
  EditResult? refused;
  void run(String kind, Map<String, dynamic> args) {
    if (refused != null) return;
    final r = executeDocumentCommand(next, kind, args, newId);
    if (r.accepted) {
      next = r.document!;
    } else {
      refused = r;
    }
  }

  if (to.room.type != type) {
    run('SetRoomType', {'roomId': toId, 'value': type});
  }
  for (final f in placed) {
    if (refused == null && furniturePlaceProblem(next, f) != null) {
      return const EditResult(null, '这间房放不下同样的布置', 'NO_SPACE');
    }
  }

  if (windows && refused == null) {
    final base = derived.floors[from.floor].base;
    for (final p in derived.floors[from.floor].openings) {
      final o = p.opening;
      if (o is! WindowOpening ||
          p.status != 'ok' ||
          p.host?.kind != 'exterior' ||
          !openingTouches(p, base, fromId)) {
        continue;
      }
      final flat = p.axis.dir == AxisDir.H;
      final low = flat
          ? (p.axis.pos < (a.bottom + a.top) / 2)
          : (p.axis.pos < (a.left + a.right) / 2);
      final side =
          low != (flat ? mirror == 'vertical' : mirror == 'horizontal');
      final start =
          flat ? x(p.start, p.end - p.start) : y(p.start, p.end - p.start);
      final face = flat ? (side ? b.bottom : b.top) : (side ? b.left : b.right);
      final wall = deriveFloorBase(next, toFloor)
          .wallSegments
          .where((w) =>
              w.kind == 'exterior' &&
              w.axis.dir == p.axis.dir &&
              (w.axis.pos - face).abs() <= w.thickness &&
              (side ? w.axis.pos <= face : w.axis.pos >= face) &&
              w.start.pos <= start &&
              w.end.pos >= start + o.width)
          .firstOrNull;
      if (wall == null) {
        return const EditResult(null, '那间房的外墙放不下同样的窗', 'WINDOW');
      }
      final before = {for (final o in next.floors[to.floor].openings) o.id};
      run('AddOpening', {
        'floorId': toFloor,
        'anchor': wall.ref.anchor,
        'kind': OpeningKind.window,
        'centerAtTap': true,
        'tapT': start + o.width / 2 - wall.start.pos,
      });
      if (refused != null) break;
      final id = next.floors[to.floor].openings
          .firstWhere((o) => !before.contains(o.id))
          .id;
      run('ResizeOpening', {
        'openingId': id,
        'width': o.width,
        'height': o.height,
        'sill': o.sill
      });
      run('MoveOpening', {
        'openingId': id,
        'position': {'type': 'fromStart', 'd': (start - wall.start.pos).round()}
      });
    }
  }
  if (refused != null) return refused!;
  final errors = validateHouse(next);
  return errors.isEmpty ? EditResult(next, null) : EditResult.invalid(errors);
}
