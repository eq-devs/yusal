import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// The slopes of a pitched roof one by one, each laid flat: u runs along
/// its eaves and v up the slope from the edge of the overhang, so what is
/// measured here is what sheets and rafters are cut to. The slopes are
/// those of the 3D house: two for a gable, one per side of the outline for
/// a hip roof, wings and valleys included. Pure Dart; millimetres.

typedef FlatPoint = ({double u, double v});

/// A convex piece of a slope.
typedef FlatPiece = List<FlatPoint>;

class RoofFace {
  const RoofFace(
      {required this.id,
      required this.side,
      required this.pieces,
      required this.width,
      required this.origin,
      this.holes = const []});

  /// Stays the same while the outline does: the side it falls to and where
  /// its eaves are.
  final String id;

  /// Which way it falls.
  final HouseSide side;
  final List<FlatPiece> pieces;

  /// Along the eaves, from 0.
  final double width;

  /// Where u = 0 is on the plan, along the eaves.
  final double origin;

  /// Chimneys through it.
  final List<FlatPiece> holes;

  /// Slope covered, holes included, mm².
  double get area => pieces.fold(0.0, (s, p) => s + flatArea(p));
  double get holeArea => holes.fold(0.0, (s, p) => s + flatArea(p));

  /// Longest way up the slope.
  double get rise =>
      pieces.expand((p) => p).fold(0.0, (double m, p) => math.max(m, p.v));

  /// The stretches of the slope between [u0] and [u1], lowest and highest
  /// point of each, from the eaves up.
  List<(double, double)> between(double u0, double u1) {
    final spans = <(double, double)>[];
    for (final p in pieces) {
      final c = _clip(_clip(p, (q) => q.u - u0), (q) => u1 - q.u);
      if (c.length < 3 || flatArea(c) < 1) continue;
      spans.add((
        c.map((q) => q.v).reduce(math.min),
        c.map((q) => q.v).reduce(math.max)
      ));
    }
    return _join(spans);
  }

  /// The slope along the line [u], as [between].
  List<(double, double)> at(double u) {
    final spans = <(double, double)>[];
    for (final p in pieces) {
      final v = <double>[];
      for (var i = 0; i < p.length; i++) {
        final a = p[i];
        final b = p[(i + 1) % p.length];
        if ((a.u - u) * (b.u - u) > 0) continue;
        if ((a.u - b.u).abs() < 1e-9) {
          v.addAll([a.v, b.v]);
        } else {
          v.add(a.v + (b.v - a.v) * (u - a.u) / (b.u - a.u));
        }
      }
      if (v.isEmpty) continue;
      final lo = v.reduce(math.min);
      final hi = v.reduce(math.max);
      if (hi - lo > 1) spans.add((lo, hi));
    }
    return _join(spans);
  }

  /// The slope across the line [v], left and right end of each stretch.
  List<(double, double)> across(double v) =>
      RoofFace(id: id, side: side, width: rise, origin: 0, pieces: [
        for (final p in pieces) [for (final q in p) (u: q.v, v: q.u)]
      ]).at(v);

  /// Slope between [u0] and [u1] along and [v0] and [v1] up, mm².
  double clipped(double u0, double u1, double v0, double v1) =>
      pieces.fold(0.0, (s, p) {
        var c = _clip(_clip(p, (q) => q.u - u0), (q) => u1 - q.u);
        c = _clip(_clip(c, (q) => q.v - v0), (q) => v1 - q.v);
        return s + (c.length < 3 ? 0 : flatArea(c));
      });

  bool covers(double u, double v) => pieces.any((p) => _inside(p, u, v));
}

/// Where two slopes meet, or a slope ends.
enum RoofLine { eaves, verge, ridge, hip, valley }

/// A pitched roof as slopes and the lines between them, lengths along the
/// roof, mm.
class RoofShape {
  const RoofShape(this.faces, this.lines);
  final List<RoofFace> faces;

  /// Every separate run of each line: trim is cut and joined run by run.
  final Map<RoofLine, List<double>> lines;
  double length(RoofLine l) =>
      (lines[l] ?? const []).fold(0.0, (s, v) => s + v);
  double get area => faces.fold(0.0, (s, f) => s + f.area);
}

double flatArea(FlatPiece p) {
  var a = 0.0;
  for (var i = 0; i < p.length; i++) {
    final q = p[(i + 1) % p.length];
    a += p[i].u * q.v - q.u * p[i].v;
  }
  return a.abs() / 2;
}

bool _inside(FlatPiece p, double u, double v) {
  var sign = 0;
  for (var i = 0; i < p.length; i++) {
    final a = p[i];
    final b = p[(i + 1) % p.length];
    final c = (b.u - a.u) * (v - a.v) - (b.v - a.v) * (u - a.u);
    if (c.abs() < 1e-6) continue;
    if (sign == 0) sign = c > 0 ? 1 : -1;
    if ((c > 0 ? 1 : -1) != sign) return false;
  }
  return true;
}

/// The part of convex [p] where [keep] is not negative; [keep] is linear.
FlatPiece _clip(FlatPiece p, double Function(FlatPoint) keep) {
  final out = <FlatPoint>[];
  for (var i = 0; i < p.length; i++) {
    final a = p[i];
    final b = p[(i + 1) % p.length];
    final ka = keep(a);
    final kb = keep(b);
    if (ka >= 0) out.add(a);
    if ((ka > 0 && kb < 0) || (ka < 0 && kb > 0)) {
      final t = ka / (ka - kb);
      out.add((u: a.u + (b.u - a.u) * t, v: a.v + (b.v - a.v) * t));
    }
  }
  return out;
}

List<(double, double)> _join(List<(double, double)> spans) {
  spans.sort((a, b) => a.$1.compareTo(b.$1));
  final out = <(double, double)>[];
  for (final s in spans) {
    if (out.isNotEmpty && s.$1 <= out.last.$2 + 1) {
      out.last = (out.last.$1, math.max(out.last.$2, s.$2));
    } else {
      out.add(s);
    }
  }
  return out;
}

final _shapes = Expando<RoofShape>('roofShape');

/// What the slopes are worked out from, and the slopes. An edit that leaves
/// the roof alone makes a new document with the same ones.
typedef _Kept = ({
  Roof roof,
  int width,
  int depth,
  List<(int, int)> chimneys,
  List<PlanRect> wings,
  RoofShape shape
});
final _lately = <_Kept>[];

/// The slopes of [doc]'s roof, or null when it is flat.
RoofShape? roofShape(HouseDocument doc) {
  if (!doc.roof.pitched) return null;
  return _shapes[doc] ??= _keptShape(doc);
}

RoofShape _keptShape(HouseDocument doc) {
  final wings =
      doc.roof.type == RoofType.hip ? roofWings(doc) : const <PlanRect>[];
  final chimneys = [for (final c in doc.extras.chimneys) (c.x, c.y)];
  bool same(_Kept k) =>
      identical(k.roof, doc.roof) &&
      k.width == doc.footprint.width &&
      k.depth == doc.footprint.depth &&
      _all(k.chimneys, chimneys, (a, b) => a == b) &&
      _all(
          k.wings,
          wings,
          (a, b) =>
              a.left == b.left &&
              a.right == b.right &&
              a.bottom == b.bottom &&
              a.top == b.top);
  for (final k in _lately) {
    if (same(k)) return k.shape;
  }
  final shape = _build(doc);
  if (_lately.length >= 4) _lately.removeAt(0);
  _lately.add((
    roof: doc.roof,
    width: doc.footprint.width,
    depth: doc.footprint.depth,
    chimneys: chimneys,
    wings: wings,
    shape: shape
  ));
  return shape;
}

bool _all<T>(List<T> a, List<T> b, bool Function(T, T) same) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!same(a[i], b[i])) return false;
  }
  return true;
}

/// A side of a rectangle the roof is built over: its height over the eaves
/// at a plan point is the distance in from the side, times the pitch.
typedef _Plane = ({HouseSide side, double edge});

double _in(_Plane p, FlatPoint q) => switch (p.side) {
      HouseSide.left => q.u - p.edge,
      HouseSide.right => p.edge - q.u,
      HouseSide.front => q.v - p.edge,
      HouseSide.back => p.edge - q.v,
    };

List<_Plane> _planes(PlanRect r) => [
      (side: HouseSide.left, edge: r.left),
      (side: HouseSide.right, edge: r.right),
      (side: HouseSide.front, edge: r.bottom),
      (side: HouseSide.back, edge: r.top),
    ];

RoofShape _build(HouseDocument doc) {
  final roof = doc.roof;
  final o = roof.overhang!.toDouble();
  final pitch = roof.pitchDeg! * math.pi / 180;
  final cos = math.cos(pitch);
  final w = doc.footprint.width.toDouble();
  final d = doc.footprint.depth.toDouble();
  FlatPiece box(PlanRect r) => [
        (u: r.left, v: r.bottom),
        (u: r.right, v: r.bottom),
        (u: r.right, v: r.top),
        (u: r.left, v: r.top)
      ];

  // Plan pieces of each slope. On the plan u is x and v is y.
  final plan = <_Plane, List<FlatPiece>>{};
  if (roof.type == RoofType.gable) {
    final r = PlanRect(-o, -o, w + o, d + o);
    final planes = _planes(r);
    final pair = roof.ridgeDir == AxisDir.V
        ? [planes[0], planes[1]]
        : [planes[2], planes[3]];
    plan[pair[0]] = [_clip(box(r), (q) => _in(pair[1], q) - _in(pair[0], q))];
    plan[pair[1]] = [_clip(box(r), (q) => _in(pair[0], q) - _in(pair[1], q))];
  } else {
    final wings = [
      for (final r in roofWings(doc))
        PlanRect(r.left - o, r.bottom - o, r.right + o, r.top + o)
    ];
    for (final (i, r) in wings.indexed) {
      for (final p in _planes(r)) {
        var own = box(r);
        for (final q in _planes(r)) {
          if (q != p) own = _clip(own, (c) => _in(q, c) - _in(p, c));
        }
        // Out of it comes what a higher wing hides, and what a wing before
        // this one already has of the same slope.
        var rest = [own];
        for (final (j, other) in wings.indexed) {
          if (j == i) continue;
          final sides = _planes(other);
          final next = <FlatPiece>[];
          for (final piece in rest) {
            var inside = piece;
            for (final s in sides) {
              final same = s == p;
              if (same) {
                // The same slope: only the first wing keeps it.
                if (j > i) {
                  next.add(inside);
                  inside = const [];
                  break;
                }
                continue;
              }
              final out = _clip(inside, (c) => _in(p, c) - _in(s, c));
              if (out.length >= 3 && flatArea(out) > 1) next.add(out);
              inside = _clip(inside, (c) => _in(s, c) - _in(p, c));
              if (inside.length < 3 || flatArea(inside) <= 1) break;
            }
          }
          rest = next;
        }
        (plan[p] ??= [])
            .addAll(rest.where((c) => c.length >= 3 && flatArea(c) > 1));
      }
    }
  }

  final faces = <RoofFace>[];
  final planOf = <(RoofFace, _Plane, List<FlatPiece>)>[];
  for (final e in plan.entries) {
    final p = e.key;
    for (final group in _apart(e.value)) {
      final along = p.side == HouseSide.left || p.side == HouseSide.right;
      double a(FlatPoint q) => along ? q.v : q.u;
      final start = group.expand((c) => c).map(a).reduce(math.min);
      final end = group.expand((c) => c).map(a).reduce(math.max);
      FlatPoint flat(FlatPoint q) => (u: a(q) - start, v: _in(p, q) / cos);
      final holes = <FlatPiece>[];
      for (final c in doc.extras.chimneys) {
        if (!group.any((g) => _inside(g, c.x.toDouble(), c.y.toDouble()))) {
          continue;
        }
        const half = 300.0;
        holes.add([
          for (final q
              in box(PlanRect(c.x - half, c.y - half, c.x + half, c.y + half)))
            flat(q)
        ]);
      }
      final face = RoofFace(
          id: '${p.side.name}@${p.edge.round()}+${start.round()}',
          side: p.side,
          width: end - start,
          origin: start,
          holes: List.unmodifiable(holes),
          pieces: List.unmodifiable([
            for (final g in group) [for (final q in g) flat(q)]
          ]));
      faces.add(face);
      planOf.add((face, p, group));
    }
  }
  faces.sort((a, b) => a.id.compareTo(b.id));
  return RoofShape(
      List.unmodifiable(faces), _lines(planOf, math.tan(pitch), cos));
}

/// [pieces] by which of them touch: arms of a U with their eaves on one
/// line are two slopes.
List<List<FlatPiece>> _apart(List<FlatPiece> pieces) {
  bool touch(FlatPiece a, FlatPiece b) {
    double lo(FlatPiece p, double Function(FlatPoint) f) =>
        p.map(f).reduce(math.min);
    double hi(FlatPiece p, double Function(FlatPoint) f) =>
        p.map(f).reduce(math.max);
    double over(double Function(FlatPoint) f) =>
        math.min(hi(a, f), hi(b, f)) - math.max(lo(a, f), lo(b, f));
    final u = over((q) => q.u);
    final v = over((q) => q.v);
    return u >= -1 && v >= -1 && math.max(u, v) > 1;
  }

  final groups = <List<FlatPiece>>[];
  for (final p in pieces) {
    final near = groups.where((g) => g.any((q) => touch(p, q))).toList();
    groups
      ..removeWhere(near.contains)
      ..add([for (final g in near) ...g, p]);
  }
  return groups;
}

/// Follows the edge of every slope and says what is on its other side.
Map<RoofLine, List<double>> _lines(
    List<(RoofFace, _Plane, List<FlatPiece>)> all, double tan, double cos) {
  const step = 50.0;
  final found = <(RoofLine, String), double>{};
  _Plane? plane(double x, double y, {int? not}) {
    for (final (i, f) in all.indexed) {
      if (i != not && f.$3.any((g) => _inside(g, x, y))) return f.$2;
    }
    return null;
  }

  for (final (i, (face, p, group)) in all.indexed) {
    for (final g in group) {
      final cu = g.fold(0.0, (s, q) => s + q.u) / g.length;
      final cv = g.fold(0.0, (s, q) => s + q.v) / g.length;
      for (var k = 0; k < g.length; k++) {
        final a = g[k];
        final b = g[(k + 1) % g.length];
        final l = math.sqrt(math.pow(b.u - a.u, 2) + math.pow(b.v - a.v, 2));
        if (l < 1) continue;
        // Out of the piece.
        var nu = (b.v - a.v) / l;
        var nv = -(b.u - a.u) / l;
        if (nu * (cu - a.u) + nv * (cv - a.v) > 0) {
          nu = -nu;
          nv = -nv;
        }
        final n = math.max(1, (l / step).ceil());
        for (var s = 0; s < n; s++) {
          final t = (s + 0.5) / n;
          final x = a.u + (b.u - a.u) * t;
          final y = a.v + (b.v - a.v) * t;
          final ox = x + nu * 2;
          final oy = y + nv * 2;
          if (group.any((q) => _inside(q, ox, oy))) continue;
          final other = plane(ox, oy, not: i);
          final here = _in(p, (u: x, v: y));
          final RoofLine kind;
          double length = l / n;
          String key;
          if (other == null) {
            kind = here < 1 ? RoofLine.eaves : RoofLine.verge;
            if (kind == RoofLine.verge) length /= cos;
            key = '${face.id}/$k';
          } else {
            final level = (_in(p, a) - _in(p, b)).abs() < 1;
            if (level) {
              kind = RoofLine.ridge;
            } else {
              // A step out onto the other slope goes down over a hip and
              // up out of a valley, against going on along this one.
              final on = _in(other, (u: ox, v: oy));
              kind = on < _in(p, (u: ox, v: oy)) + 1e-6
                  ? RoofLine.hip
                  : RoofLine.valley;
              final climb = (_in(p, a) - _in(p, b)).abs() * tan;
              length = math.sqrt(l * l + climb * climb) / n;
            }
            length /= 2; // Seen from both slopes.
            final names = ['$p', '$other']..sort();
            // Two runs between the same slopes lie on different lines.
            final at = level
                ? (nu.abs() > 0.5 ? x : y)
                : (b.u - a.u) * (b.v - a.v) > 0
                    ? y - x
                    : y + x;
            key = '${names.join()}$level${(at / 20).round()}';
          }
          found[(kind, key)] = (found[(kind, key)] ?? 0) + length;
        }
      }
    }
  }
  final out = <RoofLine, List<double>>{};
  for (final e in found.entries) {
    if (e.value > 1) (out[e.key.$1] ??= []).add(e.value);
  }
  return {
    for (final e in out.entries) e.key: List.unmodifiable(e.value..sort())
  };
}
