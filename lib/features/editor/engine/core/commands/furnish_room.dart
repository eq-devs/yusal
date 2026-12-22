import 'dart:math' as math;

import 'package:yusal/features/editor/engine/core/commands/extras_commands.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/opening_constraints.dart';

/// The furniture a room of its kind is lived in with, set where it can be
/// used: backs to walls, nothing in front of a door, nothing tall over a
/// window, and a way left from every door to every piece. What already
/// stands in the room stays and is worked around. The layouts are ordered
/// best first; [variant] picks one, starting over after the last.
///
/// Empty where the room is complete or too small for anything more.
List<FurnitureItem> furnishRoom(HouseDocument doc, String floorId,
    String roomId, int variant, String Function() newId) {
  final floor = doc.floors.firstWhere((f) => f.id == floorId);
  final type = floor.rooms.where((r) => r.id == roomId).firstOrNull?.type;
  final base = deriveFloorBase(doc, floorId);
  final clear = base.roomsById[roomId]?.clearRects ?? const <PlanRect>[];
  if (type == null || clear.isEmpty) return const [];
  final space = _Space(clear, documentOpenings(doc, floorId: floorId), [
    for (final f in doc.extras.furniture)
      if (f.floorId == floorId) f
  ]);
  final wanted = _program(type, clear.fold(0.0, (a, r) => a + r.area) / 1e6)
      .where((w) => !space.present.contains(w.kind))
      .toList();
  if (wanted.isEmpty) return const [];

  // One layout for each good place of the first piece that fits; the rest
  // follow it.
  final layouts = <(double, List<_Put>)>[];
  for (var lead = 0; lead < wanted.length && layouts.isEmpty; lead++) {
    for (final first in space.places(wanted[lead], const [], 6)) {
      final put = [first];
      var worth = wanted[lead].worth - first.cost;
      for (final next in wanted.skip(lead + 1)) {
        final at = space.places(next, put, 1).firstOrNull;
        // Worse there than not at all.
        if (at == null || at.cost >= next.worth) continue;
        put.add(at);
        worth += next.worth - at.cost;
      }
      layouts.add((worth, put));
    }
  }
  if (layouts.isEmpty) return const [];
  layouts.sort((a, b) => b.$1.compareTo(a.$1));
  return [
    for (final p in layouts[variant % layouts.length].$2)
      for (final (kind, r) in p.items)
        FurnitureItem(
            id: newId(),
            floorId: floorId,
            kind: kind,
            x: r.left.round(),
            y: r.bottom.round(),
            width: (r.right - r.left).round(),
            depth: (r.top - r.bottom).round(),
            height: furnitureDefaults[kind]!.$3,
            elevation: furnitureDefaults[kind]!.$4)
  ];
}

enum _Side { left, right, bottom, top }

/// Where a piece would rather stand.
enum _Wish { middle, corner, window, facing }

/// One thing to place. Against a wall it is [length] along it and [depth]
/// out from it, with [front] left free to use it; a table stands free.
class _Want {
  const _Want(this.kind, this.worth, this.length, this.depth,
      {this.wish = _Wish.corner,
      this.front = 600,
      this.sides = _Side.values,
      this.row = const [],
      this.chairs = 0});
  final FurnitureKind kind;

  /// How much a layout that has it is better than one without.
  final double worth;
  final int length;
  final int depth;
  final _Wish wish;
  final int front;

  /// The walls its back can be to: beds and sofas are drawn, in 3D too,
  /// with their head or back to certain sides only.
  final List<_Side> sides;

  /// A row of units side by side, [length] in all.
  final List<(FurnitureKind, int)> row;

  /// Chairs along each long side; above none, the table stands free.
  final int chairs;

  bool get tall =>
      row.isEmpty && furnitureDefaults[kind]!.$3 > 1100 ||
      row.any((u) => furnitureDefaults[u.$1]!.$3 > 1100);
}

const _bedSides = [_Side.right, _Side.top];
const _sofaSides = [_Side.left, _Side.top];

/// What a room of [type] of [area] m² wants, the most needed first.
List<_Want> _program(RoomType type, double area) => switch (type) {
      RoomType.bedroom => [
          if (area >= 9)
            const _Want(FurnitureKind.bed, 10, 1600, 2000,
                wish: _Wish.middle, front: 500, sides: _bedSides)
          else
            const _Want(FurnitureKind.singleBed, 10, 900, 2000,
                front: 500, sides: _bedSides),
          _Want(FurnitureKind.wardrobe, 6, area >= 12 ? 1800 : 1200, 600),
          if (area >= 10)
            const _Want(FurnitureKind.desk, 3, 1200, 600,
                wish: _Wish.window, front: 700),
        ],
      RoomType.living => [
          _Want(FurnitureKind.sofa, 10, area >= 14 ? 2200 : 1800, 900,
              wish: _Wish.middle, front: 900, sides: _sofaSides),
          const _Want(FurnitureKind.tvStand, 6, 1600, 450,
              wish: _Wish.facing, front: 800),
          if (area >= 14) const _Want(FurnitureKind.shelf, 3, 1000, 400),
          if (area >= 24)
            const _Want(FurnitureKind.diningTable, 5, 1600, 900, chairs: 2),
        ],
      RoomType.kitchen => [
          _Want(FurnitureKind.counter, 10, area >= 9 ? 3700 : 2700, 600,
              wish: _Wish.window,
              front: 900,
              row: [
                (FurnitureKind.fridge, 700),
                (FurnitureKind.counter, area >= 9 ? 1600 : 600),
                (FurnitureKind.sink, 800),
                (FurnitureKind.stove, 600),
              ]),
          if (area >= 14)
            const _Want(FurnitureKind.diningTable, 6, 1600, 900, chairs: 2)
          else if (area >= 8)
            const _Want(FurnitureKind.table, 5, 1000, 750, chairs: 1),
        ],
      RoomType.dining => [
          area >= 12
              ? const _Want(FurnitureKind.diningTable, 10, 2000, 900, chairs: 3)
              : const _Want(FurnitureKind.diningTable, 10, 1400, 850,
                  chairs: 2),
          const _Want(FurnitureKind.shelf, 3, 1000, 400),
        ],
      RoomType.bathroom => [
          const _Want(FurnitureKind.toilet, 8, 400, 650),
          const _Want(FurnitureKind.basin, 8, 600, 450, wish: _Wish.middle),
          if (area >= 6)
            const _Want(FurnitureKind.bathtub, 7, 1700, 700, front: 500)
          else
            const _Want(FurnitureKind.shower, 7, 900, 900, front: 500),
          const _Want(FurnitureKind.washer, 4, 600, 600),
        ],
      RoomType.hall || RoomType.corridor => [
          if (area >= 5 && type == RoomType.hall)
            const _Want(FurnitureKind.wardrobe, 6, 1200, 600, front: 700),
          const _Want(FurnitureKind.shoeCabinet, 5, 700, 350, front: 700),
        ],
      RoomType.storage => [
          const _Want(FurnitureKind.shelf, 6, 1000, 400, front: 500),
        ],
      RoomType.boiler => [
          const _Want(FurnitureKind.boiler, 8, 450, 400, front: 700),
          const _Want(FurnitureKind.washer, 4, 600, 600),
        ],
      RoomType.custom => const [],
    };

/// A place found for a [_Want]: the floor it takes and what stands on it.
class _Put {
  const _Put(this.rect, this.items, this.cost, this.side, this.front);
  final PlanRect rect;
  final List<(FurnitureKind, PlanRect)> items;
  final double cost;

  /// The wall it is against; null for what stands free.
  final _Side? side;

  /// The middle of the floor kept free before it.
  final ({double x, double y})? front;
}

typedef _Run = ({_Side side, double face, double from, double to});

bool _meet(PlanRect a, PlanRect b) =>
    a.left < b.right - 1 &&
    b.left < a.right - 1 &&
    a.bottom < b.top - 1 &&
    b.bottom < a.top - 1;

/// The room as furniture sees it.
class _Space {
  _Space(
      this.clear, List<OpeningPlacement> openings, List<FurnitureItem> standing)
      : left = clear.map((r) => r.left).reduce(math.min),
        right = clear.map((r) => r.right).reduce(math.max),
        bottom = clear.map((r) => r.bottom).reduce(math.min),
        top = clear.map((r) => r.top).reduce(math.max) {
    for (final f in standing) {
      if (!holds(f.x + f.width / 2, f.y + f.depth / 2)) continue;
      present.add(f.kind);
      if (f.height > 100 && f.elevation < 1200) {
        taken.add(PlanRect(f.x.toDouble(), f.y.toDouble(), f.right.toDouble(),
            f.top.toDouble()));
      }
    }
    for (final p in openings) {
      if (p.status != 'ok') continue;
      final half = (p.host?.thickness ?? 200) / 2;
      final h = p.axis.dir == AxisDir.H;
      final middle = (p.start + p.end) / 2;
      final reach = p.opening is WindowOpening
          ? 300.0
          : math.max(700.0, (p.end - p.start) * 0.9);
      for (final sign in const [-1, 1]) {
        final face = p.axis.pos + sign * half;
        if (!(h
            ? holds(middle, face + sign * 50)
            : holds(face + sign * 50, middle))) {
          continue;
        }
        final a = math.min(face, face + sign * reach);
        final b = math.max(face, face + sign * reach);
        final zone = h
            ? PlanRect(p.start - 50, a, p.end + 50, b)
            : PlanRect(a, p.start - 50, b, p.end + 50);
        if (p.opening is WindowOpening) {
          windows.add(zone);
        } else {
          doors.add(zone);
          final into = face + sign * 350;
          entries.add(h ? (x: middle, y: into) : (x: into, y: middle));
        }
      }
    }
    runs = _walls();
  }

  final List<PlanRect> clear;
  final double left;
  final double right;
  final double bottom;
  final double top;
  final present = <FurnitureKind>{};
  final taken = <PlanRect>[];
  final doors = <PlanRect>[];
  final windows = <PlanRect>[];
  final entries = <({double x, double y})>[];
  late final List<_Run> runs;

  bool holds(double x, double y) => clear.any((r) => r.contains(x, y));

  /// Whether [r] lies wholly in the room, which is made of rectangles that
  /// touch and do not overlap.
  bool inside(PlanRect r) {
    var covered = 0.0;
    for (final c in clear) {
      final w = math.min(r.right, c.right) - math.max(r.left, c.left);
      final h = math.min(r.top, c.top) - math.max(r.bottom, c.bottom);
      if (w > 0 && h > 0) covered += w * h;
    }
    return covered >= r.area * 0.999;
  }

  /// The stretches of wall around the room.
  List<_Run> _walls() {
    final found = <_Run>[];
    for (final side in _Side.values) {
      final upright = side == _Side.left || side == _Side.right;
      final edges = [
        for (final r in clear)
          if (switch (side) {
            _Side.left => !holds(r.left - 3, (r.bottom + r.top) / 2),
            _Side.right => !holds(r.right + 3, (r.bottom + r.top) / 2),
            _Side.bottom => !holds((r.left + r.right) / 2, r.bottom - 3),
            _Side.top => !holds((r.left + r.right) / 2, r.top + 3),
          })
            (
              side: side,
              face: switch (side) {
                _Side.left => r.left,
                _Side.right => r.right,
                _Side.bottom => r.bottom,
                _Side.top => r.top,
              },
              from: upright ? r.bottom : r.left,
              to: upright ? r.top : r.right
            )
      ]..sort((a, b) => a.face != b.face
          ? a.face.compareTo(b.face)
          : a.from.compareTo(b.from));
      for (final e in edges) {
        final last = found.lastOrNull;
        if (last != null &&
            last.side == side &&
            (last.face - e.face).abs() < 2 &&
            e.from - last.to < 2) {
          found.last = (side: side, face: last.face, from: last.from, to: e.to);
        } else {
          found.add(e);
        }
      }
    }
    return found;
  }

  /// The best places for [w] beside what is already [put]; of places much
  /// alike only the best, at most [count].
  List<_Put> places(_Want w, List<_Put> put, int count) {
    final solid = [...taken, for (final p in put) p.rect];
    final all = (w.chairs > 0 ? _free(w, put) : _along(w, put))
      ..sort((a, b) => a.cost.compareTo(b.cost));
    final chosen = <_Put>[];
    var tried = 0;
    for (final p in all) {
      if (chosen.length >= count || tried >= 40) break;
      if (!inside(p.rect) ||
          doors.any((d) => _meet(d, p.rect)) ||
          solid.any((s) => _meet(s, p.rect)) ||
          w.tall && _coversWindow(w, p) ||
          chosen.any((c) =>
              c.side == p.side &&
              (c.rect.left - p.rect.left).abs() < 900 &&
              (c.rect.bottom - p.rect.bottom).abs() < 900)) {
        continue;
      }
      tried++;
      if (_reachable([...solid, p.rect], [...put, p])) chosen.add(p);
    }
    return chosen;
  }

  bool _coversWindow(_Want w, _Put p) => p.items.any((i) =>
      furnitureDefaults[i.$1]!.$3 > 1100 && windows.any((z) => _meet(z, i.$2)));

  List<_Put> _along(_Want w, List<_Put> put) {
    final found = <_Put>[];
    final faced = put.where((p) => p.side != null).firstOrNull;
    for (final run in runs) {
      if (!w.sides.contains(run.side) || run.to - run.from < w.length) continue;
      final upright = run.side == _Side.left || run.side == _Side.right;
      final inward =
          run.side == _Side.left || run.side == _Side.bottom ? 1 : -1;
      final face = inward > 0 ? run.face.ceil() : run.face.floor();
      PlanRect at(double from, double to, num out0, num out1) {
        final a = face + inward * out0;
        final b = face + inward * out1;
        final lo = math.min(a, b).toDouble();
        final hi = math.max(a, b).toDouble();
        return upright
            ? PlanRect(lo, from, hi, to)
            : PlanRect(from, lo, to, hi);
      }

      final first = run.from.ceil();
      final last = run.to.floor() - w.length;
      final spots = {
        for (var s = first; s < last; s += 100) s,
        last,
        (first + last) ~/ 2,
      };
      for (final s in spots) {
        final from = s.toDouble();
        final rect = at(from, from + w.length, 0, w.depth);
        final front = at(from, from + w.length, w.depth, w.depth + w.front);
        // Its front has to be floor of the room, not a wall.
        if (!inside(front)) continue;
        final off = (from + w.length / 2 - (run.from + run.to) / 2).abs();
        final corner = math.min(from - run.from, run.to - from - w.length);
        final lit = windows.any((z) => _meet(z, rect));
        var cost = switch (w.wish) {
          _Wish.middle => off / 1000 + (lit ? 1.2 : 0),
          _Wish.corner => math.min(corner, 1500) / 500 + (lit ? 0.6 : 0),
          _Wish.window => (lit ? 0 : 1.5) + math.min(corner, 1500) / 1500,
          _Wish.facing => _facing(faced, run.side, rect) + (lit ? 0.5 : 0),
        };
        // Clear of the door, where one comes in.
        for (final e in entries) {
          final d = _distance(rect, e.x, e.y);
          if (d < 1200) cost += (1200 - d) / 1500;
        }
        // Two along one wall crowd it when another is free.
        if (w.wish != _Wish.corner && put.any((p) => p.side == run.side)) {
          cost += 0.4;
        }
        final mid = (
          x: (front.left + front.right) / 2,
          y: (front.bottom + front.top) / 2
        );
        found.add(_Put(rect, [(w.kind, rect)], cost, run.side, mid));
        if (w.row.isEmpty) continue;
        found.removeLast();
        for (final units in [w.row, w.row.reversed]) {
          var x = from;
          final items = <(FurnitureKind, PlanRect)>[];
          for (final (kind, length) in units) {
            items.add((kind, at(x, x + length, 0, w.depth)));
            x += length;
          }
          // The sink by the window, the fridge at the end of the wall.
          final sink = items.firstWhere((i) => i.$1 == FurnitureKind.sink).$2;
          final under = windows.any((z) => _meet(z, sink));
          found.add(_Put(rect, items, cost + (under ? 0 : 0.4), run.side, mid));
        }
      }
    }
    return found;
  }

  /// How badly a screen at [rect] on [side] faces the seat [faced].
  double _facing(_Put? faced, _Side side, PlanRect rect) {
    if (faced == null) return 1;
    const across = {
      _Side.left: _Side.right,
      _Side.right: _Side.left,
      _Side.top: _Side.bottom,
      _Side.bottom: _Side.top
    };
    if (across[faced.side] != side) return 3;
    final upright = side == _Side.left || side == _Side.right;
    double middle(PlanRect r) =>
        upright ? (r.bottom + r.top) / 2 : (r.left + r.right) / 2;
    return (middle(rect) - middle(faced.rect)).abs() / 600;
  }

  /// A table with its chairs, standing free: near the middle of the room,
  /// or as near as the rest leaves it.
  List<_Put> _free(_Want w, List<_Put> put) {
    final view = _view(put);
    const chair = 450.0;
    const out = 350.0; // How far a chair pushed in still stands out.
    final found = <_Put>[];
    final cx = (left + right) / 2;
    final cy = (bottom + top) / 2;
    for (final h in const [true, false]) {
      final wide = h ? w.length.toDouble() : w.depth + 2 * out;
      final deep = h ? w.depth + 2 * out : w.length.toDouble();
      for (var x = left.ceilToDouble(); x + wide <= right; x += 150) {
        for (var y = bottom.ceilToDouble(); y + deep <= top; y += 150) {
          final rect = PlanRect(x, y, x + wide, y + deep);
          final table = h
              ? PlanRect(x, y + out, x + wide, y + out + w.depth)
              : PlanRect(x + out, y, x + out + w.depth, y + deep);
          final step = w.length / w.chairs;
          final items = <(FurnitureKind, PlanRect)>[(w.kind, table)];
          for (var i = 0; i < w.chairs; i++) {
            final s = (step * (i + 0.5) - chair / 2).roundToDouble();
            if (h) {
              items
                ..add((
                  FurnitureKind.chair,
                  PlanRect(x + s, y, x + s + chair, y + chair)
                ))
                ..add((
                  FurnitureKind.chair,
                  PlanRect(x + s, y + deep - chair, x + s + chair, y + deep)
                ));
            } else {
              items
                ..add((
                  FurnitureKind.chair,
                  PlanRect(x, y + s, x + chair, y + s + chair)
                ))
                ..add((
                  FurnitureKind.chair,
                  PlanRect(x + wide - chair, y + s, x + wide, y + s + chair)
                ));
            }
          }
          final dx = x + wide / 2 - cx;
          final dy = y + deep / 2 - cy;
          final middle = math.sqrt(dx * dx + dy * dy) / 1000;
          final blocks = view != null && _meet(view, rect);
          found.add(_Put(rect, items, middle + (blocks ? 10 : 0), null, null));
        }
      }
    }
    return found;
  }

  /// The floor between a sofa and its screen, to be looked across.
  PlanRect? _view(List<_Put> put) {
    PlanRect? of(FurnitureKind kind) =>
        put.where((p) => p.items.first.$1 == kind).firstOrNull?.rect;
    final a = of(FurnitureKind.sofa);
    final b = of(FurnitureKind.tvStand);
    if (a == null || b == null) return null;
    return PlanRect(math.min(a.left, b.left), math.min(a.bottom, b.bottom),
        math.max(a.right, b.right), math.max(a.top, b.top));
  }

  double _distance(PlanRect r, double x, double y) {
    final dx = math.max(0.0, math.max(r.left - x, x - r.right));
    final dy = math.max(0.0, math.max(r.bottom - y, y - r.top));
    return math.sqrt(dx * dx + dy * dy);
  }

  static const _step = 100.0;

  /// Half of the width a person needs to walk through.
  static const _body = 250.0;

  late final int _nx = ((right - left) / _step).ceil();
  late final int _ny = ((top - bottom) / _step).ceil();

  /// The squares a person can stand on in the empty room.
  late final List<bool> _floor = [
    for (var j = 0; j < _ny; j++)
      for (var i = 0; i < _nx; i++)
        inside(PlanRect(
            left + (i + 0.5) * _step - _body,
            bottom + (j + 0.5) * _step - _body,
            left + (i + 0.5) * _step + _body,
            bottom + (j + 0.5) * _step + _body))
  ];

  /// Whether one can walk between all the doors and to the front of every
  /// piece, with [solid] standing in the room.
  bool _reachable(List<PlanRect> solid, List<_Put> put) {
    final open = [..._floor];
    for (final s in solid) {
      final i0 = math.max(0, ((s.left - _body - left) / _step - 0.5).ceil());
      final i1 =
          math.min(_nx - 1, ((s.right + _body - left) / _step - 0.5).floor());
      final j0 =
          math.max(0, ((s.bottom - _body - bottom) / _step - 0.5).ceil());
      final j1 =
          math.min(_ny - 1, ((s.top + _body - bottom) / _step - 0.5).floor());
      for (var j = j0; j <= j1; j++) {
        open.fillRange(
            j * _nx + i0, math.max(j * _nx + i0, j * _nx + i1 + 1), false);
      }
    }
    // The square to stand on nearest a point, within arm's reach of it.
    int? near(({double x, double y}) p) {
      int? best;
      var least = 450.0;
      final ci = ((p.x - left) / _step).floor();
      final cj = ((p.y - bottom) / _step).floor();
      for (var j = math.max(0, cj - 5); j <= math.min(_ny - 1, cj + 5); j++) {
        for (var i = math.max(0, ci - 5); i <= math.min(_nx - 1, ci + 5); i++) {
          if (!open[j * _nx + i]) continue;
          final dx = left + (i + 0.5) * _step - p.x;
          final dy = bottom + (j + 0.5) * _step - p.y;
          final d = math.sqrt(dx * dx + dy * dy);
          if (d < least) {
            least = d;
            best = j * _nx + i;
          }
        }
      }
      return best;
    }

    final goals = <int>[];
    for (final p in [...entries, for (final q in put) q.front].nonNulls) {
      final at = near(p);
      if (at == null) return false;
      goals.add(at);
    }
    if (goals.length < 2) return true;
    final queue = [goals.first];
    open[goals.first] = false;
    final seen = {goals.first};
    for (var n = 0; n < queue.length; n++) {
      final at = queue[n];
      final i = at % _nx;
      for (final next in [
        if (i > 0) at - 1,
        if (i < _nx - 1) at + 1,
        at - _nx,
        at + _nx
      ]) {
        if (next < 0 || next >= open.length || !open[next]) continue;
        open[next] = false;
        seen.add(next);
        queue.add(next);
      }
    }
    return goals.every(seen.contains);
  }
}
