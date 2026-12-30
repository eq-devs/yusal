import 'dart:math' as math;
import 'dart:ui' show Color;
import 'package:yusal/features/editor/engine/core/analysis/structure_members.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/analysis/linear_cut.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';

/// What is inside a roof or under a floor, which the house itself does not
/// draw: the layers of its build-up at their own thickness, and the bars at
/// the places they are counted for. Pure Dart.

/// A layer that belongs to the estimate line [line], drawn [up] metres from
/// its place when the part is taken apart.
class HouseLayer {
  const HouseLayer(this.line, this.up, this.faces);
  final String line;
  final double up;
  final List<Face3> faces;

  List<Face3> at(double open, {bool faint = false}) => [
        for (final f in faces)
          Face3([for (final p in f.points) Vec3(p.x, p.y + up * open, p.z)],
              f.color,
              alpha: faint ? 0.16 : f.alpha,
              doubleSided: true,
              castsShadow: false,
              normal: f.normal)
      ];

  (Vec3, Vec3) box(double open) {
    var lo = const Vec3(1e9, 1e9, 1e9);
    var hi = const Vec3(-1e9, -1e9, -1e9);
    for (final f in faces) {
      for (final p in f.points) {
        final y = p.y + up * open;
        lo = Vec3(math.min(lo.x, p.x), math.min(lo.y, y), math.min(lo.z, p.z));
        hi = Vec3(math.max(hi.x, p.x), math.max(hi.y, y), math.max(hi.z, p.z));
      }
    }
    return (lo, hi);
  }
}

const _concrete = Color(0xffB9B6AE);
const _insulation = Color(0xffE6D5A2);
const _fill = Color(0xffC9C3B8);
const _sand = Color(0xffC9B48A);
const _timber = Color(0xffB58A5A);

List<Face3> _box(
    double x0, double y0, double z0, double x1, double y1, double z1, Color c) {
  final p = [
    for (final y in [y0, y1])
      for (final (x, z) in [(x0, z0), (x1, z0), (x1, z1), (x0, z1)])
        Vec3(x, y, z)
  ];
  return [
    Face3([p[4], p[7], p[6], p[5]], c, normal: const Vec3(0, 1, 0)),
    Face3([p[0], p[1], p[2], p[3]], c, normal: const Vec3(0, -1, 0)),
    Face3([p[3], p[2], p[6], p[7]], c, normal: const Vec3(0, 0, 1)),
    Face3([p[0], p[4], p[5], p[1]], c, normal: const Vec3(0, 0, -1)),
    Face3([p[1], p[5], p[6], p[2]], c, normal: const Vec3(1, 0, 0)),
    Face3([p[0], p[3], p[7], p[4]], c, normal: const Vec3(-1, 0, 0)),
  ];
}

/// The plan of [base] inside its outside walls; and with them.
List<PlanRect> _inside(FloorBase base, double wall) => base.outside.isEmpty
    ? [
        for (final r in insideRects(base))
          PlanRect(r.left + wall, r.bottom + wall, r.right - wall, r.top - wall)
      ]
    : insideRects(base);

int _thick(List<Layer> layers, Set<LayerMaterial> of) => layers
    .where((l) => of.contains(l.material))
    .fold(0, (s, l) => s + l.thickness);

List<HouseLayer> roofBuildUp(HouseDocument doc, DerivedHouse derived) {
  final deep = derived.depth / 1000;
  final base = derived.floors.last.base;
  final top = doc.floors.fold(0.0, (s, f) => s + f.height / 1000);
  final wall = doc.defaults.outerWallThickness.toDouble();
  List<Face3> plate(List<PlanRect> rects, double y0, double y1, Color c) => [
        for (final r in rects)
          ..._box(r.left / 1000, y0, deep - r.top / 1000, r.right / 1000, y1,
              deep - r.bottom / 1000, c)
      ];
  final whole = insideRects(base);
  final inner = _inside(base, wall);
  final layers = doc.extras.roofLayers;
  final ins = _thick(layers, const {LayerMaterial.ins}) / 1000;
  if (doc.roof.type == RoofType.flat) {
    final slab = doc.defaults.slabThickness / 1000;
    final fall =
        _thick(layers, const {LayerMaterial.sand, LayerMaterial.plaster}) /
            1000;
    final y = top + slab;
    final edge = doc.roof.parapetHeight! / 1000;
    return [
      HouseLayer('roofSlab', 0, plate(whole, top, y, _concrete)),
      if (ins > 0)
        HouseLayer('roofIns', 1.1, plate(inner, y, y + ins, _insulation)),
      HouseLayer('roofMembrane', 2.2, [
        if (fall > 0) ...plate(inner, y + ins, y + ins + fall, _fill),
        ...plate(inner, y + ins + fall, y + ins + fall + 0.02, Mat.membrane),
      ]),
      if (edge > slab && base.outside.isEmpty)
        HouseLayer('parapetWp', 3.3, [
          for (final r in whole)
            for (final e in [
              PlanRect(r.left, r.bottom, r.right, r.bottom + wall),
              PlanRect(r.left, r.top - wall, r.right, r.top),
              PlanRect(r.left, r.bottom + wall, r.left + wall, r.top - wall),
              PlanRect(r.right - wall, r.bottom + wall, r.right, r.top - wall),
            ]) ...[
              ...plate([e], y, top + edge, Mat.wall),
              ...plate([e], top + edge, top + edge + 0.05, Mat.coping),
            ]
        ]),
    ];
  }
  final cover = <Face3>[];
  final frame = <Face3>[];
  final t = doc.extras.cost.details.timber;
  final (w, d) = (t.rafterWidth / 1000, t.rafterDepth / 1000);
  for (final e in derived.scene3d) {
    if (e.floorIndex != -1 || e.kind != 'RoofPlane') continue;
    final pts = [
      for (final v in e.vertices)
        Vec3(v.x / 1000, v.z / 1000, deep - v.y / 1000)
    ];
    for (final f in e.faces) {
      final face = Face3([for (final i in f) pts[i]], Mat.roof);
      if (face.normal.y.abs() < 0.05) continue;
      cover.add(face);
      if (face.normal.y > 0 || e.faces.length == 1) {
        frame.addAll(_rafters(face, t.rafterStep / 1000, w, d));
      }
    }
  }
  return [
    if (!doc.roof.attic) ...[
      HouseLayer(
          'atticFloor', 0, plate(whole, top - ceilingBoardThick, top, _timber)),
      if (ins > 0)
        HouseLayer('atticIns', 1.1, plate(inner, top, top + ins, _insulation)),
    ],
    HouseLayer('roofFrame', 1.7, frame),
    HouseLayer('roofCover', 3, cover),
  ];
}

const ceilingBoardThick = 0.06;

/// Rafters up the slope [plane], no further apart than [step].
List<Face3> _rafters(Face3 plane, double step, double w, double d) {
  var n = plane.normal;
  if (n.y < 0) n = n * -1;
  final up = (const Vec3(0, 1, 0) - n * n.y).unit;
  final along = up.cross(n).unit;
  final o = plane.points.first;
  final us = [for (final p in plane.points) (p - o).dot(along)];
  final vs = [for (final p in plane.points) (p - o).dot(up)];
  final from = us.reduce(math.min);
  final to = us.reduce(math.max);
  final count = membersAlong(to - from, step);
  final out = <Face3>[];
  for (var i = 0; i < count; i++) {
    final u =
        (from + (to - from) * i / (count - 1)).clamp(from + w / 2, to - w / 2);
    final hits = <double>[];
    for (var k = 0; k < us.length; k++) {
      final j = (k + 1) % us.length;
      if ((us[k] > u) == (us[j] > u)) continue;
      hits.add(vs[k] + (vs[j] - vs[k]) * (u - us[k]) / (us[j] - us[k]));
    }
    if (hits.length < 2) continue;
    hits.sort();
    final (a, b) = (hits.first, hits.last);
    if (b - a < 0.2) continue;
    Vec3 at(double v, double side, double down) =>
        o + along * (u + side) + up * v - n * down;
    for (final (side, normal) in [(w / 2, along), (-w / 2, along * -1)]) {
      out.add(Face3([
        at(a, side, 0.03),
        at(b, side, 0.03),
        at(b, side, 0.03 + d),
        at(a, side, 0.03 + d)
      ], _timber, normal: normal, doubleSided: true));
    }
    for (final (down, normal) in [(0.03, n), (0.03 + d, n * -1)]) {
      out.add(Face3([
        at(a, -w / 2, down),
        at(b, -w / 2, down),
        at(b, w / 2, down),
        at(a, w / 2, down)
      ], _timber, normal: normal, doubleSided: true));
    }
  }
  return out;
}

/// The bed of the ground floor under its finish. A slab foundation is that
/// floor already.
List<HouseLayer> groundBuildUp(HouseDocument doc, DerivedHouse derived) {
  if (doc.extras.foundation.type == FoundationType.slab) return const [];
  final deep = derived.depth / 1000;
  final rects = _inside(
      derived.floors.first.base, doc.defaults.outerWallThickness.toDouble());
  final out = <HouseLayer>[];
  var y = -0.02;
  var up = 0.0;
  for (final (of, c) in const [
    (LayerMaterial.conc, _concrete),
    (LayerMaterial.ins, _insulation),
    (LayerMaterial.sand, _sand),
  ]) {
    final t = _thick(doc.extras.floorLayers, {of}) / 1000;
    if (t <= 0) continue;
    up -= 0.8;
    out.add(HouseLayer('groundFloor', up, [
      for (final r in rects)
        ..._box(r.left / 1000, y - t, deep - r.top / 1000, r.right / 1000, y,
            deep - r.bottom / 1000, c)
    ]));
    y -= t;
  }
  return out;
}

/// The columns, tie columns or beams of the project where they stand, by the
/// line of the estimate they are counted in.
HouseLayer? memberLayer(
    HouseDocument doc, DerivedHouse derived, MemberKind kind) {
  final deep = derived.depth / 1000;
  final all = memberTakeoff(doc, derived).of(kind);
  if (all.isEmpty) return null;
  return HouseLayer(memberLines[kind]!, 0, [
    for (final m in all)
      ..._box(
          m.body.x0 / 1000,
          _ground(doc, m.floor) + m.body.z0 / 1000,
          deep - m.body.y1 / 1000,
          m.body.x1 / 1000,
          _ground(doc, m.floor) + m.body.z1 / 1000,
          deep - m.body.y0 / 1000,
          _concrete)
  ]);
}

/// How high floor [f] stands, metres.
double _ground(HouseDocument doc, int f) => [
      for (final x in doc.floors.take(f)) x.height / 1000
    ].fold(0, (a, b) => a + b);

/// The main bars and stirrups of [dia] mm in the members of the project.
List<(Vec3, Vec3)> _memberBars(
    HouseDocument doc, DerivedHouse derived, int dia) {
  final deep = derived.depth / 1000;
  final out = <(Vec3, Vec3)>[];
  for (final m in memberTakeoff(doc, derived).members) {
    final g = m.group;
    if (g.bars == 0 || dia != g.barDia && dia != g.stirrupDia) continue;
    final b = m.body;
    final c = g.cover.toDouble();
    final up = _ground(doc, m.floor);
    final beam = g.kind == MemberKind.beam;
    final alongX = beam && b.x1 - b.x0 > b.y1 - b.y0;
    // Along the member, and the two ways across it.
    final (from, to) = !beam
        ? (b.z0, b.z1)
        : alongX
            ? (b.x0, b.x1)
            : (b.y0, b.y1);
    final (p0, p1) = alongX ? (b.y0 + c, b.y1 - c) : (b.x0 + c, b.x1 - c);
    final (q0, q1) = beam ? (b.z0 + c, b.z1 - c) : (b.y0 + c, b.y1 - c);
    Vec3 at(double a, double p, double q) {
      final (x, y, z) = !beam
          ? (p, q, a)
          : alongX
              ? (a, p, q)
              : (p, a, q);
      return Vec3(x / 1000, up + z / 1000, deep - y / 1000);
    }

    final corners = [(p0, q0), (p1, q0), (p1, q1), (p0, q1)];
    if (dia == g.barDia) {
      // Evenly round the section: a corner each, the rest between them.
      for (var i = 0; i < g.bars; i++) {
        final t = i * 4 / g.bars;
        final (a, b) = (corners[t.floor() % 4], corners[(t.floor() + 1) % 4]);
        final k = t - t.floor();
        final (p, q) = (a.$1 + (b.$1 - a.$1) * k, a.$2 + (b.$2 - a.$2) * k);
        out.add((at(from, p, q), at(to, p, q)));
      }
    }
    if (dia == g.stirrupDia) {
      for (var a = from + c; a < to; a += g.stirrupStep) {
        for (var i = 0; i < 4; i++) {
          final (s, e) = (corners[i], corners[(i + 1) % 4]);
          out.add((at(a, s.$1, s.$2), at(a, e.$1, e.$2)));
        }
      }
    }
  }
  return out;
}

/// The bars of [dia] mm that [stage] takes, where the design counts them: in
/// the strips of the foundation, and in the belts and over the openings. The
/// bars of a slab are an allowance and stand nowhere, so there are none.
List<(Vec3, Vec3)> barLines(
    HouseDocument doc, DerivedHouse derived, String stage, int dia) {
  final deep = derived.depth / 1000;
  final out = <(Vec3, Vec3)>[];
  if (stage == 'found') {
    final spec = doc.extras.foundation;
    if (spec.type == FoundationType.slab) return const [];
    final cover = spec.cover / 1000 + 0.01;
    for (final s in foundationTakeoff(doc, derived).strips) {
      if (!s.exists) continue;
      final r = s.rect;
      final long = s.wall.horizontal;
      final (from, to) = long
          ? (r.left / 1000, r.right / 1000)
          : (deep - r.top / 1000, deep - r.bottom / 1000);
      final mid =
          long ? deep - (r.bottom + r.top) / 2000 : (r.left + r.right) / 2000;
      final half = s.width / 2000 - cover;
      final high = s.height / 1000;
      Vec3 at(double a, double y, double across) =>
          long ? Vec3(a, y, across) : Vec3(across, y, a);
      if (dia == (s.main ? spec.barDia : spec.partitionBarDia)) {
        final rows = s.main
            ? [(-cover, spec.topBars), (-high + cover, spec.bottomBars)]
            : [
                (-cover, spec.partitionBars ~/ 2),
                (-high + cover, spec.partitionBars - spec.partitionBars ~/ 2)
              ];
        for (final (y, n) in rows) {
          for (var i = 0; i < n; i++) {
            final o = n == 1 ? 0.0 : -half + i * 2 * half / (n - 1);
            out.add((at(from, y, mid + o), at(to, y, mid + o)));
          }
        }
      }
      if (dia == (s.main ? spec.stirrupDia : spec.partitionStirrupDia)) {
        for (var a = from + 0.1; a < to; a += spec.stirrupStep / 1000) {
          final loop = [
            at(a, -cover, mid - half),
            at(a, -cover, mid + half),
            at(a, -high + cover, mid + half),
            at(a, -high + cover, mid - half)
          ];
          for (var k = 0; k < 4; k++) {
            out.add((loop[k], loop[(k + 1) % 4]));
          }
        }
      }
    }
  }
  if (stage == 'walls') out.addAll(_memberBars(doc, derived, dia));
  if (stage == 'walls' && dia == 12) {
    final spec = doc.extras.structure;
    final belt = hasBelt(doc);
    final cast =
        spec.lintels == LintelKind.cast && !spec.notNeeded.contains('lintel');
    final bearing = {
      for (final f in derived.floors)
        for (final w in wallsOf(f.base, doc.extras.foundation))
          if (w.carriesLoad) w.rect
    };
    for (final w in [
      ...houseWalls(doc, derived, inner: false),
      ...houseWalls(doc, derived, inner: true)
    ]) {
      final ground = [for (final f in doc.floors.take(w.floor)) f.height / 1000]
          .fold(0.0, (a, b) => a + b);
      final r = w.rect;
      final (from, mid, half) = w.horizontal
          ? (
              r.left / 1000,
              deep - (r.bottom + r.top) / 2000,
              (r.top - r.bottom) / 2000
            )
          : (
              deep - r.top / 1000,
              (r.left + r.right) / 2000,
              (r.right - r.left) / 2000
            );
      final long = w.length / 1000;
      final in_ = math.max(0.02, half - 0.1);
      // Along a wall that runs up the plan, its start is the far end.
      double u(double v) => w.horizontal ? from + v : from + long - v;
      void run(double a, double b, double y, double high) {
        for (final o in [-in_, in_]) {
          for (final k in [0.0, high]) {
            out.add(w.horizontal
                ? (Vec3(u(a), y + k, mid + o), Vec3(u(b), y + k, mid + o))
                : (Vec3(mid + o, y + k, u(a)), Vec3(mid + o, y + k, u(b))));
          }
        }
      }

      if (belt && (!w.inner || w.rects.any(bearing.contains))) {
        run(0.05, long - 0.05, ground + w.height / 1000 - 0.18, 0.14);
      }
      for (final h in cast ? w.holes : const []) {
        run(math.max(0, h.from - 0.25), math.min(long, h.to + 0.25),
            ground + h.head + 0.05, 0.1);
      }
    }
  }
  return out;
}
