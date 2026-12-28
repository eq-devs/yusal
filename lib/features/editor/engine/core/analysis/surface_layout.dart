import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/roof_faces.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// Tiles, boards and rolls laid out on the very rooms and slopes, so that
/// what the cutting loses is counted and not guessed at. Pure Dart;
/// millimetres.

/// Left by a cut: the saw takes this much.
const _saw = 3.0;

/// The shortest end of a board worth starting the next row with.
const shortestBoard = 300.0;

typedef TileCount = ({int whole, int cut, int tiles});

/// Tiles of [spec] for [rooms], each room a set of rectangles between its
/// walls. A room is laid from its corner; strips cut for one edge are taken
/// from one tile while they fit in it, in any room.
TileCount layTiles(List<List<PlanRect>> rooms, FloorSpec spec) {
  final w = spec.tileWidth.toDouble();
  final l = spec.tileLength.toDouble();
  var whole = 0;
  var corners = 0;
  final wide = <double>[];
  final long = <double>[];
  for (final room in rooms) {
    final rects = [
      for (final r in room)
        if (r.area > 1) r
    ];
    if (rects.isEmpty) continue;
    final left = rects.map((r) => r.left).reduce(math.min);
    final bottom = rects.map((r) => r.bottom).reduce(math.min);
    final right = rects.map((r) => r.right).reduce(math.max);
    final top = rects.map((r) => r.top).reduce(math.max);
    for (var x = left; x < right - .5; x += w + spec.joint) {
      for (var y = bottom; y < top - .5; y += l + spec.joint) {
        // What of the tile lies in the room, and the piece it is cut from.
        var x0 = double.infinity;
        var y0 = double.infinity;
        var x1 = -double.infinity;
        var y1 = -double.infinity;
        var area = 0.0;
        for (final r in rects) {
          final a = math.max(x, r.left);
          final b = math.max(y, r.bottom);
          final c = math.min(x + w, r.right);
          final d = math.min(y + l, r.top);
          if (c - a <= .5 || d - b <= .5) continue;
          area += (c - a) * (d - b);
          x0 = math.min(x0, a);
          y0 = math.min(y0, b);
          x1 = math.max(x1, c);
          y1 = math.max(y1, d);
        }
        if (area <= 0) continue;
        final pw = x1 - x0;
        final pl = y1 - y0;
        if (pw >= w - .5 && pl >= l - .5) {
          whole++;
        } else if (pl >= l - .5) {
          wide.add(pw);
        } else if (pw >= w - .5) {
          long.add(pl);
        } else {
          corners++;
        }
      }
    }
  }
  return (
    whole: whole,
    cut: wide.length + long.length + corners,
    tiles: whole + _strips(wide, w) + _strips(long, l) + corners
  );
}

/// How many pieces [size] long give every one of [cuts].
int _strips(List<double> cuts, double size) {
  final left = <double>[];
  for (final c in cuts..sort((a, b) => b.compareTo(a))) {
    final i = left.indexWhere((free) => free >= c);
    if (i < 0) {
      left.add(size - c - _saw);
    } else {
      left[i] -= c + _saw;
    }
  }
  return left.length;
}

/// Boards of [spec] for [rooms], laid along each room's longer side; what is
/// cut off the end of one row starts the next, in the next room too.
int layBoards(List<List<PlanRect>> rooms, FloorSpec spec) {
  final long = spec.boardLength.toDouble();
  final wide = spec.boardWidth.toDouble();
  var boards = 0;
  var rest = 0.0;
  for (final room in rooms) {
    final rects = [
      for (final r in room)
        if (r.area > 1) r
    ];
    if (rects.isEmpty) continue;
    final x0 = rects.map((r) => r.left).reduce(math.min);
    final x1 = rects.map((r) => r.right).reduce(math.max);
    final y0 = rects.map((r) => r.bottom).reduce(math.min);
    final y1 = rects.map((r) => r.top).reduce(math.max);
    final along = x1 - x0 >= y1 - y0;
    for (var v = along ? y0 : x0; v < (along ? y1 : x1) - .5; v += wide) {
      for (final (a, b) in _joined([
        for (final r in rects)
          if (math.min(v + wide, along ? r.top : r.right) -
                  math.max(v, along ? r.bottom : r.left) >
              .5)
            (along ? r.left : r.bottom, along ? r.right : r.top)
      ])) {
        var left = b - a;
        if (rest >= shortestBoard || rest >= left) {
          final used = math.min(rest, left);
          left -= used;
          rest = left > .5 ? 0 : math.max(0, rest - used - _saw);
        }
        if (left <= .5) continue;
        final full = (left / long + 1e-9).floor();
        boards += full;
        left -= full * long;
        if (left > .5) {
          boards++;
          rest = math.max(0, long - left - _saw);
        }
      }
    }
  }
  return boards;
}

List<(double, double)> _joined(List<(double, double)> spans) {
  final out = <(double, double)>[];
  for (final (a, b) in spans..sort((x, y) => x.$1.compareTo(y.$1))) {
    if (out.isNotEmpty && a <= out.last.$2 + 1) {
      out[out.length - 1] = (out.last.$1, math.max(out.last.$2, b));
    } else {
      out.add((a, b));
    }
  }
  return out;
}

/// A roll laid along the eaves, its laps with the strip above it and at the
/// end of a roll, mm.
const underlayRoll = (width: 1500.0, length: 50000.0, side: 150.0, end: 150.0);

/// Metres of [underlayRoll] over every slope of [roof]: each strip as long
/// as the slope is wide there, and one roll running on into the next.
double underlayMetres(RoofShape roof) {
  const r = underlayRoll;
  var run = 0.0;
  for (final f in roof.faces) {
    final rise = f.rise;
    for (var v = 0.0; v < rise - r.side; v += r.width - r.side) {
      final top = math.min(v + r.width, rise);
      // A slope is widest or narrowest at the edge of the strip.
      run += [v + 1, (v + top) / 2, top - 1]
          .map((h) => f.across(h).fold(0.0, (s, e) => s + e.$2 - e.$1))
          .reduce(math.max);
    }
  }
  final joins = (run / (r.length - r.end)).ceil();
  return (run + math.max(0, joins - 1) * r.end) / 1000;
}
