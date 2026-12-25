import 'dart:math' as math;

import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// Where furniture may stand and how big it may be: one set of rules for
/// the finger, the assistant and every command that moves a piece.

/// Pieces that stand outside the walls: a terrace, a porch.
bool standsOutdoors(FurnitureKind kind) =>
    kind == FurnitureKind.terrace || kind == FurnitureKind.porch;

/// Floor coverings: other pieces stand on them.
bool liesFlat(FurnitureKind kind) =>
    kind == FurnitureKind.rug || kind == FurnitureKind.alasha;

/// Sizes a piece of [kind] can sensibly have, in millimetres: its longer
/// and shorter side in plan (either way round, as it turns) and its height.
class FurnitureLimits {
  const FurnitureLimits(this.long, this.short, this.height);
  final (int, int) long;
  final (int, int) short;
  final (int, int) height;
}

const _limits = <FurnitureKind, FurnitureLimits>{
  FurnitureKind.bed: FurnitureLimits((1800, 2400), (1200, 2200), (250, 1200)),
  FurnitureKind.singleBed:
      FurnitureLimits((1800, 2200), (700, 1200), (250, 1200)),
  FurnitureKind.wardrobe:
      FurnitureLimits((600, 3600), (350, 900), (1200, 2800)),
  FurnitureKind.table: FurnitureLimits((600, 2400), (500, 1400), (400, 1100)),
  FurnitureKind.diningTable:
      FurnitureLimits((900, 3600), (700, 1400), (600, 1100)),
  FurnitureKind.chair: FurnitureLimits((350, 800), (350, 800), (400, 1200)),
  FurnitureKind.sofa: FurnitureLimits((1200, 4000), (700, 2000), (350, 1100)),
  FurnitureKind.desk: FurnitureLimits((700, 2400), (450, 1000), (600, 1100)),
  FurnitureKind.tvStand: FurnitureLimits((600, 3000), (300, 700), (300, 1000)),
  FurnitureKind.shelf: FurnitureLimits((400, 3000), (200, 600), (400, 2800)),
  FurnitureKind.rug: FurnitureLimits((500, 6000), (400, 5000), (5, 60)),
  FurnitureKind.alasha: FurnitureLimits((500, 6000), (400, 4000), (5, 60)),
  FurnitureKind.wallRug: FurnitureLimits((500, 5000), (20, 100), (500, 3000)),
  FurnitureKind.korpe: FurnitureLimits((1200, 4000), (400, 1200), (30, 300)),
  FurnitureKind.cushion: FurnitureLimits((200, 900), (200, 900), (100, 600)),
  FurnitureKind.dastarkhan:
      FurnitureLimits((700, 4000), (600, 2000), (10, 600)),
  FurnitureKind.sandyq: FurnitureLimits((500, 2000), (400, 900), (300, 1200)),
  FurnitureKind.bench: FurnitureLimits((600, 3000), (250, 600), (350, 600)),
  FurnitureKind.hooks: FurnitureLimits((300, 2000), (30, 200), (100, 600)),
  FurnitureKind.counter: FurnitureLimits((600, 6000), (450, 900), (750, 1000)),
  FurnitureKind.stove: FurnitureLimits((450, 1000), (450, 700), (750, 1000)),
  FurnitureKind.sink: FurnitureLimits((400, 1500), (400, 700), (750, 1000)),
  FurnitureKind.fridge: FurnitureLimits((500, 1000), (500, 800), (800, 2200)),
  FurnitureKind.pantry: FurnitureLimits((400, 2400), (300, 900), (1200, 2800)),
  FurnitureKind.bathtub: FurnitureLimits((1200, 2000), (600, 1000), (400, 700)),
  FurnitureKind.shower: FurnitureLimits((700, 1400), (700, 1400), (1800, 2500)),
  FurnitureKind.toilet: FurnitureLimits((500, 800), (350, 500), (350, 500)),
  FurnitureKind.basin: FurnitureLimits((350, 1200), (300, 600), (600, 1000)),
  FurnitureKind.washer: FurnitureLimits((500, 700), (400, 700), (700, 900)),
  FurnitureKind.boiler: FurnitureLimits((300, 800), (250, 700), (500, 1500)),
  FurnitureKind.shoeCabinet:
      FurnitureLimits((400, 1500), (200, 500), (400, 1500)),
  FurnitureKind.terrace:
      FurnitureLimits((1500, 20000), (1000, 10000), (50, 1000)),
  FurnitureKind.porch: FurnitureLimits((1000, 10000), (800, 5000), (50, 800)),
  FurnitureKind.custom: FurnitureLimits((50, 10000), (50, 10000), (10, 4000)),
};

FurnitureLimits furnitureLimits(FurnitureKind kind) => _limits[kind]!;

String _m(int mm) {
  final s = (mm / 1000).toStringAsFixed(2);
  return s.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// Why [f] is not a size a piece of its kind can have, or null. A piece is
/// also no taller, counted from the floor, than [floorHeight].
String? furnitureSizeProblem(FurnitureItem f, {int? floorHeight}) {
  final l = furnitureLimits(f.kind);
  final long = math.max(f.width, f.depth);
  final short = math.min(f.width, f.depth);
  if (long < l.long.$1 ||
      long > l.long.$2 ||
      short < l.short.$1 ||
      short > l.short.$2) {
    return '这件家具的长宽要在 ${_m(l.long.$1)} 到 ${_m(l.long.$2)} 米、'
        '${_m(l.short.$1)} 到 ${_m(l.short.$2)} 米之间';
  }
  if (f.height < l.height.$1 || f.height > l.height.$2) {
    return '这件家具的高度要在 ${_m(l.height.$1)} 到 ${_m(l.height.$2)} 米之间';
  }
  if (f.elevation < 0) return '离地高度不能小于 0';
  if (floorHeight != null &&
      !standsOutdoors(f.kind) &&
      f.elevation + f.height > floorHeight) {
    return '离地高度加上家具的高，不能超过层高 ${_m(floorHeight)} 米';
  }
  return null;
}

/// [f] brought within the sizes of its kind, keeping its middle.
FurnitureItem clampFurnitureSize(FurnitureItem f) {
  final l = furnitureLimits(f.kind);
  final wide = f.width >= f.depth;
  int range(int v, (int, int) r) => v.clamp(r.$1, r.$2);
  final w = range(f.width, wide ? l.long : l.short);
  final d = range(f.depth, wide ? l.short : l.long);
  final h = range(f.height, l.height);
  final cx = f.x + f.width / 2;
  final cy = f.y + f.depth / 2;
  return f.copyWith(
      width: w,
      depth: d,
      height: h,
      x: (cx - w / 2).round(),
      y: (cy - d / 2).round());
}

/// The floor furniture may stand on in [floorId]: the clear rectangles of
/// its rooms, between the faces of the walls. They do not overlap. A floor
/// with no rooms yet is one space inside its outer walls.
List<PlanRect> furnitureFloor(HouseDocument doc, String floorId) {
  final rooms = deriveFloorBase(doc, floorId).roomGeometry;
  if (rooms.isEmpty) {
    final t = doc.defaults.outerWallThickness.toDouble();
    return [PlanRect(t, t, doc.footprint.width - t, doc.footprint.depth - t)];
  }
  return [for (final r in rooms) ...r.clearRects];
}

/// How far a piece may reach into a wall's finish and still count as
/// standing against it (mm).
const _slack = 10.0;

PlanRect _rect(FurnitureItem f) => PlanRect(
    f.x.toDouble(), f.y.toDouble(), f.right.toDouble(), f.top.toDouble());

double _overlap(PlanRect a, PlanRect b) =>
    math.max(0.0, math.min(a.right, b.right) - math.max(a.left, b.left)) *
    math.max(0.0, math.min(a.top, b.top) - math.max(a.bottom, b.bottom));

/// Whether [f] stands wholly on [floor], clear of every wall.
bool standsInside(FurnitureItem f, List<PlanRect> floor) {
  final r =
      PlanRect(f.x + _slack, f.y + _slack, f.right - _slack, f.top - _slack);
  if (r.area <= 0) return true;
  final covered = floor.fold(0.0, (a, c) => a + _overlap(r, c));
  return covered >= r.area - 1;
}

/// Why [f] cannot stand where it is in [doc], or null.
String? furniturePlaceProblem(HouseDocument doc, FurnitureItem f) {
  if (standsOutdoors(f.kind)) return null;
  final floor = furnitureFloor(doc, f.floorId);
  if (standsInside(f, floor)) return null;
  final cx = f.x + f.width / 2;
  final cy = f.y + f.depth / 2;
  return floor.any((r) => r.contains(cx, cy)) ? '家具不能压在墙上，请挪进房间里' : '家具要放在房子里面';
}

/// [f] moved the least way onto [floor]: into the rectangle its middle is
/// in, else the nearest one it fits. Null when no rectangle is big enough.
FurnitureItem? moveOntoFloor(FurnitureItem f, List<PlanRect> floor) {
  if (standsOutdoors(f.kind) || standsInside(f, floor)) return f;
  final cx = f.x + f.width / 2;
  final cy = f.y + f.depth / 2;
  double gap(PlanRect r) {
    final dx = math.max(0.0, math.max(r.left - cx, cx - r.right));
    final dy = math.max(0.0, math.max(r.bottom - cy, cy - r.top));
    return dx * dx + dy * dy;
  }

  final fits = floor
      .where((r) =>
          r.right - r.left >= f.width - 2 * _slack &&
          r.top - r.bottom >= f.depth - 2 * _slack)
      .toList()
    ..sort((a, b) => gap(a).compareTo(gap(b)));
  for (final r in fits) {
    final x = f.x.toDouble().clamp(r.left, math.max(r.left, r.right - f.width));
    final y =
        f.y.toDouble().clamp(r.bottom, math.max(r.bottom, r.top - f.depth));
    final moved = f.copyWith(x: x.ceil(), y: y.ceil());
    if (standsInside(moved, floor)) return moved;
  }
  return null;
}

/// Whether [a] and [b] take the same room: on one floor, overlapping in
/// plan and in height. Floor coverings take none.
bool standInEachOther(FurnitureItem a, FurnitureItem b) {
  if (a.id == b.id || a.floorId != b.floorId) return false;
  if (liesFlat(a.kind) || liesFlat(b.kind)) return false;
  if (standsOutdoors(a.kind) || standsOutdoors(b.kind)) return false;
  if (a.elevation >= b.elevation + b.height ||
      b.elevation >= a.elevation + a.height) {
    return false;
  }
  return _overlap(_rect(a), _rect(b)) > _slack * _slack * 4;
}

/// The pieces of [all] that [f] stands in.
List<FurnitureItem> furnitureInTheWay(
        FurnitureItem f, Iterable<FurnitureItem> all) =>
    [
      for (final o in all)
        if (standInEachOther(f, o)) o
    ];

/// The nearest place to where [f] is, on its floor in [doc], where it is
/// clear of the walls, the stairs and every other piece: tried outward in steps of
/// [step] mm, turned a quarter as well when [turn] is set. Null when
/// nowhere within [reach] mm will do.
FurnitureItem? freeSpot(HouseDocument doc, FurnitureItem f,
    {int step = 100, int reach = 8000, bool turn = false}) {
  final floor = furnitureFloor(doc, f.floorId);
  final stairs = [
    for (final s in deriveFloorBase(doc, f.floorId).stairGeometryBase)
      ...s.clearRects
  ];
  final others = [
    for (final o in doc.extras.furniture)
      if (o.floorId == f.floorId && o.id != f.id) o
  ];
  bool good(FurnitureItem c) =>
      (standsOutdoors(c.kind) || standsInside(c, floor)) &&
      !stairs.any((s) => _overlap(_rect(c), s) > _slack * _slack * 4) &&
      !others.any((o) => standInEachOther(c, o));
  final shapes = [
    f,
    if (turn && f.width != f.depth)
      f.copyWith(
          width: f.depth,
          depth: f.width,
          x: (f.x + f.width / 2 - f.depth / 2).round(),
          y: (f.y + f.depth / 2 - f.width / 2).round()),
  ];
  for (var ring = 0; ring * step <= reach; ring++) {
    // Each ring: the squares at distance [ring] steps, nearest first.
    final offsets = <(int, int)>[];
    for (var i = -ring; i <= ring; i++) {
      for (var j = -ring; j <= ring; j++) {
        if (math.max(i.abs(), j.abs()) == ring) offsets.add((i, j));
      }
    }
    offsets.sort((a, b) =>
        (a.$1 * a.$1 + a.$2 * a.$2).compareTo(b.$1 * b.$1 + b.$2 * b.$2));
    for (final (i, j) in offsets) {
      for (final s in shapes) {
        final c = s.copyWith(x: s.x + i * step, y: s.y + j * step);
        if (good(c)) return c;
      }
    }
  }
  return null;
}

/// The pieces on [floorId] that stand in a wall or outside the house, as
/// the walls of [doc] stand.
List<FurnitureItem> furnitureOffTheFloor(HouseDocument doc, String floorId) {
  final floor = furnitureFloor(doc, floorId);
  return [
    for (final f in doc.extras.furniture)
      if (f.floorId == floorId &&
          !standsOutdoors(f.kind) &&
          !standsInside(f, floor))
        f
  ];
}

/// The pieces that stand in room [roomId] of [floorId]: those whose middle
/// is on its floor.
List<FurnitureItem> furnitureInRoom(
    HouseDocument doc, String floorId, String roomId) {
  final clear =
      deriveFloorBase(doc, floorId).roomsById[roomId]?.clearRects ?? const [];
  return [
    for (final f in doc.extras.furniture)
      if (f.floorId == floorId &&
          !standsOutdoors(f.kind) &&
          clear.any((r) => r.contains(f.x + f.width / 2, f.y + f.depth / 2)))
        f
  ];
}

/// The pieces on [floorId] that a wall, a stair or the outline now runs
/// through: standing in a wall, outside the house, or under a stair.
List<FurnitureItem> furniturePressed(HouseDocument doc, String floorId) {
  final base = deriveFloorBase(doc, floorId);
  final floor = furnitureFloor(doc, floorId);
  final stairs = [for (final s in base.stairGeometryBase) ...s.clearRects];
  return [
    for (final f in doc.extras.furniture)
      if (f.floorId == floorId &&
          !standsOutdoors(f.kind) &&
          (!standsInside(f, floor) ||
              stairs.any((s) => _overlap(_rect(f), s) > _slack * _slack * 4)))
        f
  ];
}

/// [doc]'s furniture with each piece of [ids] (every pressed one on
/// [floorId] when null) moved the least way into a room, clear of the
/// stairs and of the other pieces; those that fit nowhere near stay.
HouseExtras furnitureMovedIn(HouseDocument doc, String floorId,
    {Set<String>? ids}) {
  final pressed = {
    for (final f in furniturePressed(doc, floorId))
      if (ids == null || ids.contains(f.id)) f.id
  };
  var current = doc;
  for (final id in pressed) {
    final f = current.extras.furniture.firstWhere((x) => x.id == id);
    final start = moveOntoFloor(f, furnitureFloor(current, floorId)) ?? f;
    final spot = freeSpot(current, start, turn: true);
    if (spot == null) continue;
    current = withExtras(
        current,
        current.extras.copyWith(furniture: [
          for (final x in current.extras.furniture) x.id == id ? spot : x
        ]));
  }
  return current.extras;
}
