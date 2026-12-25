import 'dart:math' as math;

import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/opening_constraints.dart';

/// Where on [floorId] the design changed from [before] to [after]: the
/// parts that are new or different, and where those stood that are gone.
///
/// A moved wall is the wall, not the rooms and furniture that gave way to
/// it. Empty for what has no place on the plan (a price, the roof), and for
/// a house put in the old one's place, where nothing is left to compare.
List<PlanRect> changedPlaces(
    HouseDocument before, HouseDocument after, String floorId) {
  final was = before.floors.where((f) => f.id == floorId).firstOrNull;
  final now = after.floors.where((f) => f.id == floorId).firstOrNull;
  if (was == null || now == null) return const [];
  final oldRooms = {for (final r in was.rooms) r.id: r};
  if (was.rooms.isNotEmpty && !now.rooms.any((r) => oldRooms[r.id] != null)) {
    return const [];
  }
  final old = deriveFloorBase(before, floorId);
  final base = deriveFloorBase(after, floorId);
  final places = <PlanRect>[];

  // Walls have no identity: what is new is what stands where none stood.
  // One cut in two by a line drawn elsewhere has not changed.
  final oldWalls = _walls(old);
  final walls = _walls(base);
  final built = [
    for (final w in walls)
      if (_covered(w, oldWalls) < 0.75) w
  ];
  places.addAll(built.isNotEmpty
      ? built
      : [
          for (final w in oldWalls)
            if (_covered(w, walls) < 0.75) w
        ]);
  final wallsMoved = places.isNotEmpty;

  for (final r in now.rooms) {
    final o = oldRooms[r.id];
    final told = o == null ||
        o.name != r.name ||
        o.type != r.type ||
        !_same(before.extras.rooms[r.id]?.toJson(),
            after.extras.rooms[r.id]?.toJson());
    if (told ||
        !wallsMoved &&
            !_sameRects(old.roomsById[r.id]?.clearRects ?? const [],
                base.roomsById[r.id]?.clearRects ?? const [])) {
      places.addAll(_whole(base.roomsById[r.id]?.clearRects ?? const []));
    }
  }

  final oldStairs = {for (final s in was.stairs) s.id: s};
  final stairs = {for (final s in now.stairs) s.id: s};
  places
    ..addAll([
      for (final s in now.stairs)
        if (oldStairs[s.id] != s) _cells(base, s.id)
    ].nonNulls)
    ..addAll([
      for (final s in was.stairs)
        if (!stairs.containsKey(s.id)) _cells(old, s.id)
    ].nonNulls);

  final oldOpenings = {for (final o in was.openings) o.id: o};
  final openings = {for (final o in now.openings) o.id: o};
  places
    ..addAll([
      if (!identical(was.openings, now.openings))
        for (final p in documentOpenings(after, floorId: floorId))
          if (oldOpenings[p.opening.id] != p.opening) _opening(p)
    ])
    ..addAll([
      if (oldOpenings.keys.any((id) => !openings.containsKey(id)))
        for (final p in documentOpenings(before, floorId: floorId))
          if (!openings.containsKey(p.opening.id)) _opening(p)
    ]);

  void things<T>(Iterable<T> gone, Iterable<T> here, String Function(T) id,
      Object? Function(T) told, PlanRect Function(T) place) {
    final a = {for (final t in gone) id(t): t};
    final b = {for (final t in here) id(t): t};
    for (final MapEntry(:key, :value) in b.entries) {
      final o = a[key];
      // What only went along with a wall is not what was changed.
      if (o == null || !wallsMoved && !_same(told(o), told(value))) {
        places.add(place(value));
      }
    }
    for (final MapEntry(:key, :value) in a.entries) {
      if (!b.containsKey(key)) places.add(place(value));
    }
  }

  things<FurnitureItem>(
      before.extras.furniture.where((f) => f.floorId == floorId),
      after.extras.furniture.where((f) => f.floorId == floorId),
      (f) => f.id,
      (f) => f.toJson(),
      (f) => PlanRect(f.x.toDouble(), f.y.toDouble(), f.right.toDouble(),
          f.top.toDouble()));
  things<UtilityPoint>(
      before.extras.utilities.where((u) => u.floorId == floorId),
      after.extras.utilities.where((u) => u.floorId == floorId),
      (u) => u.id,
      (u) => u.toJson(),
      (u) => PlanRect(u.x - 200, u.y - 200, u.x + 200, u.y + 200));
  return places;
}

List<PlanRect> _walls(FloorBase base) => [
      ...base.wallRects.where((r) => r.area > 0),
      for (final w in base.lowWalls) w.rect,
    ];

/// How much of [r] lies under [others], which hardly overlap: 0 to 1.
double _covered(PlanRect r, List<PlanRect> others) {
  var shared = 0.0;
  for (final o in others) {
    final w = math.min(r.right, o.right) - math.max(r.left, o.left);
    final h = math.min(r.top, o.top) - math.max(r.bottom, o.bottom);
    if (w > 0 && h > 0) shared += w * h;
  }
  return shared / r.area;
}

PlanRect _around(Iterable<PlanRect> rects) => rects.reduce((a, b) => PlanRect(
    math.min(a.left, b.left),
    math.min(a.bottom, b.bottom),
    math.max(a.right, b.right),
    math.max(a.top, b.top)));

/// A room made of [rects] as one rectangle where it is one.
List<PlanRect> _whole(List<PlanRect> rects) {
  if (rects.length < 2) return rects;
  final box = _around(rects);
  final area = rects.fold(0.0, (sum, r) => sum + r.area);
  return area > box.area * 0.97 ? [box] : rects;
}

bool _sameRects(List<PlanRect> a, List<PlanRect> b) {
  if (a.isEmpty || b.isEmpty) return a.isEmpty && b.isEmpty;
  final area = a.fold(0.0, (sum, r) => sum + r.area);
  final other = b.fold(0.0, (sum, r) => sum + r.area);
  return (area - other).abs() < 1e4 &&
      b.every((r) => r.area == 0 || _covered(r, a) > 0.99);
}

PlanRect? _cells(FloorBase base, String id) {
  final v = base.axes.v;
  final h = base.axes.h;
  final cells = [
    for (final MapEntry(key: c, value: owner) in base.owners.entries)
      if (owner == id)
        PlanRect(v[c.i].pos.toDouble(), h[c.j].pos.toDouble(),
            v[c.i + 1].pos.toDouble(), h[c.j + 1].pos.toDouble())
  ];
  return cells.isEmpty ? null : _around(cells);
}

PlanRect _opening(OpeningPlacement p) {
  final half = math.max(200.0, (p.host?.thickness ?? 0) / 2);
  final at = p.axis.pos;
  return p.axis.dir == AxisDir.H
      ? PlanRect(p.start, at - half, p.end, at + half)
      : PlanRect(at - half, p.start, at + half, p.end);
}

/// Whether two file forms say the same, whatever objects they are.
bool _same(Object? a, Object? b) => switch ((a, b)) {
      (final Map<Object?, Object?> a, final Map<Object?, Object?> b) =>
        a.length == b.length &&
            a.keys.every((k) => b.containsKey(k) && _same(a[k], b[k])),
      (final List<Object?> a, final List<Object?> b) => a.length == b.length &&
          [for (var i = 0; i < a.length; i++) i]
              .every((i) => _same(a[i], b[i])),
      _ => a == b,
    };

/// The first thing the design gained or changed from [before] to [after],
/// for a view that marks one thing (the 3D, the cost): furniture, then a
/// door or window, then a room, then a stair. Null when nothing that stands
/// in the house is new or different.
SourceRef? changedSource(HouseDocument before, HouseDocument after) {
  bool same<T>(T? a, T b) => a != null && (identical(a, b) || a == b);
  final oldFurniture = {for (final f in before.extras.furniture) f.id: f};
  for (final f in after.extras.furniture) {
    if (!same(oldFurniture[f.id], f)) return FurnitureSource(f.id);
  }
  final oldFloors = {for (final f in before.floors) f.id: f};
  for (final floor in after.floors) {
    final was = oldFloors[floor.id];
    final openings = {
      for (final o in was?.openings ?? const <Opening>[]) o.id: o
    };
    for (final o in floor.openings) {
      if (!same(openings[o.id], o)) return OpeningSource(o.id);
    }
  }
  for (final floor in after.floors) {
    final was = oldFloors[floor.id];
    final rooms = {for (final r in was?.rooms ?? const <Room>[]) r.id: r};
    for (final r in floor.rooms) {
      if (!same(rooms[r.id], r)) return RoomSource(r.id);
    }
    final stairs = {for (final s in was?.stairs ?? const <Stair>[]) s.id: s};
    for (final s in floor.stairs) {
      if (!same(stairs[s.id], s)) return StairSource(s.id);
    }
  }
  return null;
}
