import 'dart:math' as math;

import 'package:yusal/features/editor/engine/core/document/house_extras.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// How near a wall, in mm, a thing is to count as standing against it.
const againstWall = 150;

/// The same for a socket or a tap, drawn on the wall as often as beside it:
/// half of the thickest wall is more.
const onWall = 260;

/// The furniture and the points of [floorId] after its walls moved from
/// [before] to [after]: what stood against a wall still does, and what a
/// wall would now run through is pushed clear of it, pushing on what stands
/// in its way. The rest stays where it was.
HouseExtras furnishingsAfterWalls(
    HouseExtras extras, String floorId, FloorBase before, FloorBase after) {
  final moved = <int, FurnitureItem>{};
  final roomOf = <int, String>{};
  for (final (i, f) in extras.furniture.indexed) {
    if (f.floorId != floorId) continue;
    final x = f.x + f.width / 2;
    final y = f.y + f.depth / 2;
    final room = _roomAt(before, x, y, 0);
    if (room == null) continue;
    roomOf[i] = room.id;
    final to = _follow(
        room, after.roomsById[room.id], x, y, (f.x, f.width, f.y, f.depth));
    moved[i] = f.copyWith(x: to.$1, y: to.$2);
  }
  _makeRoom(extras.furniture, moved, roomOf, after);
  return extras.copyWith(furniture: [
    for (final (i, f) in extras.furniture.indexed) moved[i] ?? f
  ], utilities: [
    for (final u in extras.utilities)
      if (u.floorId == floorId) _pointAfter(u, before, after) else u
  ]);
}

UtilityPoint _pointAfter(UtilityPoint u, FloorBase before, FloorBase after) {
  final (x, y) = (u.x.toDouble(), u.y.toDouble());
  final room = _roomAt(before, x, y, onWall.toDouble());
  if (room == null) return u;
  final to = _follow(room, after.roomsById[room.id], x, y, (u.x, 0, u.y, 0));
  return u.copyWith(x: to.$1, y: to.$2);
}

SpaceGeometry? _roomAt(FloorBase base, double x, double y, double reach) {
  SpaceGeometry? best;
  var nearest = reach + 1.0;
  for (final g in base.roomGeometry) {
    for (final r in g.clearRects) {
      final off = math.max(
          math.max(r.left - x, x - r.right), math.max(r.bottom - y, y - r.top));
      if (off <= 0) return g;
      if (off < nearest) {
        nearest = off;
        best = g;
      }
    }
  }
  return best;
}

(int, int) _follow(SpaceGeometry room, SpaceGeometry? now, double x, double y,
    (int, int, int, int) at) {
  final (left, width, bottom, depth) = at;
  if (now == null) return (left, bottom);
  return (
    _kept(left, width, _span(room.clearRects, x, y, true),
        _span(now.clearRects, x, y, true)),
    _kept(bottom, depth, _span(room.clearRects, x, y, false),
        _span(now.clearRects, x, y, false))
  );
}

/// From wall to wall through ([x], [y]), along x when [h], in a room clear
/// in [rects]; the nearest such stretch when the point is not in the room.
(double, double)? _span(List<PlanRect> rects, double x, double y, bool h) {
  final (along, across) = h ? (x, y) : (y, x);
  List<(double, double)> crossed(double reach) => [
        for (final r in rects)
          if (h
              ? r.bottom <= across + reach && r.top >= across - reach
              : r.left <= across + reach && r.right >= across - reach)
            h ? (r.left, r.right) : (r.bottom, r.top)
      ];
  var runs = crossed(0);
  // A point on the wall itself is just outside its room.
  if (runs.isEmpty) runs = crossed(onWall.toDouble());
  if (runs.isEmpty) return null;
  double off((double, double) s) =>
      math.max(0, math.max(s.$1 - along, along - s.$2));
  var span = runs.reduce((a, b) => off(a) <= off(b) ? a : b);
  // The rectangles of one room touch where the room carries on.
  for (var grown = true; grown;) {
    grown = false;
    for (final r in runs) {
      if (r.$1 <= span.$2 + 1 &&
          r.$2 >= span.$1 - 1 &&
          (r.$1 < span.$1 || r.$2 > span.$2)) {
        span = (math.min(span.$1, r.$1), math.max(span.$2, r.$2));
        grown = true;
      }
    }
  }
  return span;
}

/// One coordinate of a thing [size] long (a point: 0) at [at], in a room that ran
/// [was] and now runs [now].
int _kept(int at, int size, (double, double)? was, (double, double)? now) {
  if (was == null || now == null || was == now) return at;
  final reach = size == 0 ? onWall : againstWall;
  final low = (at - was.$1).abs() <= reach;
  final high = (was.$2 - at - size).abs() <= reach;
  var to = at;
  if (low && !high) to += (now.$1 - was.$1).round();
  if (high && !low) to += (now.$2 - was.$2).round();
  // Only what the wall came upon is brought in: a thing that stood in a
  // wall before is not this move's business.
  if (at + size <= was.$2 && to + size > now.$2) to = now.$2.floor() - size;
  if (at >= was.$1 && to < now.$1) to = now.$1.ceil();
  return to;
}

/// Not a rug, and not something hung on the wall: it needs its own floor.
bool _solid(FurnitureItem f) => f.height > 100 && f.elevation < 300;

bool _overlap(FurnitureItem a, FurnitureItem b) =>
    a.x < b.right && b.x < a.right && a.y < b.top && b.y < a.top;

/// A thing [moved] onto another that it was clear of pushes it on the same
/// way, as far as the room goes.
void _makeRoom(List<FurnitureItem> was, Map<int, FurnitureItem> moved,
    Map<int, String> roomOf, FloorBase after) {
  final queue = [
    for (final MapEntry(key: i, value: f) in moved.entries)
      if (_solid(f) && (f.x != was[i].x || f.y != was[i].y)) i
  ];
  // Each push goes one way only, so this ends; the limit is a stop for two
  // walls pushing against each other, which one command never does.
  for (var step = 0; step < queue.length && step < 200; step++) {
    final i = queue[step];
    final a = moved[i]!;
    final (dx, dy) = (a.x - was[i].x, a.y - was[i].y);
    final h = dx.abs() >= dy.abs();
    for (final j in [...moved.keys]) {
      final b = moved[j]!;
      if (j == i ||
          roomOf[j] != roomOf[i] ||
          !_solid(b) ||
          !_overlap(a, b) ||
          _overlap(was[i], was[j])) {
        continue;
      }
      final room = _span(after.roomsById[roomOf[j]]!.clearRects,
          b.x + b.width / 2, b.y + b.depth / 2, h);
      if (room == null) continue;
      final size = h ? b.width : b.depth;
      final to = (h ? dx : dy) > 0
          ? math.min(h ? a.right : a.top, room.$2.floor() - size)
          : math.max((h ? a.x : a.y) - size, room.$1.ceil());
      if (to == (h ? b.x : b.y)) continue;
      moved[j] = h ? b.copyWith(x: to) : b.copyWith(y: to);
      queue.add(j);
    }
  }
}
