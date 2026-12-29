import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/perf/engine_perf.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/axis/axis_resolver.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
export 'source_ref.dart';

typedef Point3 = ({double x, double y, double z});

class SceneElement {
  const SceneElement(this.kind, this.floorIndex, this.source, this.materialRole,
      this.vertices, this.faces);
  final String kind;
  final String materialRole;
  final int floorIndex;
  final SourceRef? source;
  final List<Point3> vertices;
  final List<List<int>> faces;
}

class OpeningPlacement {
  const OpeningPlacement(
      this.opening, this.status, this.axis, this.start, this.end, this.host);
  final Opening opening;
  final String status;
  final ResolvedAxis axis;
  final double start;
  final double end;
  final WallSegment? host;
}

class StairGeometry {
  const StairGeometry(this.stairId, this.fits, this.opening, this.steps,
      this.landings, this.requiredA, this.requiredB);
  final String stairId;
  final bool fits;
  final PlanRect opening;
  final List<({PlanRect rect, double height})> steps;
  final List<({PlanRect rect, double height})> landings;
  final double requiredA;
  final double requiredB;
}

class DerivedFloor {
  const DerivedFloor(this.base, this.openings, this.stairs, this.elevation);
  final FloorBase base;
  final List<OpeningPlacement> openings;
  final List<StairGeometry> stairs;
  final double elevation;
}

class DerivedHouse {
  const DerivedHouse(
      this.floors, this.scene3d, this.width, this.depth, this.height);
  final List<DerivedFloor> floors;
  final List<SceneElement> scene3d;
  final double width;
  final double depth;
  final double height;
}

/// Where the openings of one geometry were last found to sit, and what
/// that was worked out from.
typedef _Placed = ({
  List<Opening> openings,
  int height,
  int slab,
  List<OpeningPlacement> placed
});
final _placed = Expando<_Placed>('openings');

/// Where each opening of floor [floorId] sits on [base]. Kept for as long
/// as the geometry, the list of openings and the two heights it reads stay
/// the same, since a command asks for it several times over.
List<OpeningPlacement> deriveOpenings(
    HouseDocument doc, FloorBase base, String floorId) {
  final floor = doc.floors.firstWhere((f) => f.id == floorId);
  final slab = doc.defaults.slabThickness;
  final kept = _placed[base];
  if (kept != null &&
      identical(kept.openings, floor.openings) &&
      kept.height == floor.height &&
      kept.slab == slab) {
    return kept.placed;
  }
  final placed = _deriveOpenings(doc, base, floor);
  _placed[base] = (
    openings: floor.openings,
    height: floor.height,
    slab: slab,
    placed: placed
  );
  return placed;
}

List<OpeningPlacement> _deriveOpenings(
    HouseDocument doc, FloorBase base, Floor floor) {
  return List.unmodifiable(floor.openings.map((o) {
    final chain = resolveAnchor(base.axes, o.anchor).chain!;
    final length = chain.nominalLength.toDouble();
    final w = o.width.toDouble();
    final start = chain.startPos +
        switch (o.position) {
          CenterPosition() => length / 2 - w / 2,
          FromStartPosition(:final d) => d.toDouble(),
          FromEndPosition(:final d) => length - d - w
        };
    final end = start + w;
    final walls = base.wallSegments
        .where((s) =>
            s.axis.id == chain.carrier.id &&
            s.start.pos < end &&
            start < s.end.pos)
        .toList();
    final edges = base.edges
        .where((e) =>
            e.axis.id == chain.carrier.id &&
            e.start.pos < end &&
            start < e.end.pos)
        .toList();
    // The opening must lie within one wall, not only within its anchor:
    // a wall can end part way along the anchor (a low wall, a gap).
    final status = start < chain.startPos ||
            end > chain.endPos ||
            walls.length > 1 ||
            (walls.length == 1 &&
                (start < walls.single.start.pos || end > walls.single.end.pos))
        ? 'tooLong'
        : edges.any((e) => e.kind == 'open')
            ? 'onOpen'
            : edges.any((e) => e.kind == 'none') || walls.isEmpty
                ? 'noWall'
                : o.sill + o.height > floor.height - doc.defaults.slabThickness
                    ? 'exceedsHeight'
                    : 'ok';
    return OpeningPlacement(o, status, chain.carrier, start, end,
        status == 'ok' ? walls.single : null);
  }));
}

final _houses = DerivedCache<int, DerivedHouse>(4);

/// Forgets everything derived, so the next house is derived afresh; for
/// measuring what derivation costs.
void clearDerived() {
  _houses.clear();
  clearFloorBases();
}

DerivedHouse deriveHouse(HouseDocument doc) =>
    _houses.get(doc, 0, () => timed('derive.house', () => _deriveHouse(doc)));

DerivedHouse _deriveHouse(HouseDocument doc) {
  final floors = <DerivedFloor>[];
  var elevation = 0.0;
  for (final floor in doc.floors) {
    final base = deriveFloorBase(doc, floor.id);
    final openings = deriveOpenings(doc, base, floor.id);
    final height = floor.height.toDouble();
    final stairs = <StairGeometry>[];
    for (final stair in floor.stairs) {
      final resolved = resolveRect(base.axes, stair.region).rect!;
      var left = resolved.left.toDouble();
      var right = resolved.right.toDouble();
      var bottom = resolved.bottom.toDouble();
      var top = resolved.top.toDouble();
      double invasion(AxisDir dir, int pos, int start, int end) {
        var value = 0.0;
        for (final edge in base.edges) {
          if (edge.axis.dir == dir &&
              edge.axis.pos == pos &&
              edge.start.pos < end &&
              start < edge.end.pos &&
              edge.hasWall) {
            value = math.max(value,
                edge.kind == 'exterior' ? edge.thickness : edge.thickness / 2);
          }
        }
        return value;
      }

      left += invasion(AxisDir.V, resolved.left, resolved.bottom, resolved.top);
      right -=
          invasion(AxisDir.V, resolved.right, resolved.bottom, resolved.top);
      bottom +=
          invasion(AxisDir.H, resolved.bottom, resolved.left, resolved.right);
      top -= invasion(AxisDir.H, resolved.top, resolved.left, resolved.right);
      right = math.max(left, right);
      top = math.max(bottom, top);
      final r = PlanRect(left, bottom, right, top);
      final alongY = stair.startEdge == StairEdge.bottom ||
          stair.startEdge == StairEdge.top;
      final a = alongY ? r.top - r.bottom : r.right - r.left;
      final b = alongY ? r.right - r.left : r.top - r.bottom;
      final n = math.max(2, (height / doc.defaults.stairRiserMax).ceil());
      final k = (n / 2).ceil();
      final t = doc.defaults.stairTread.toDouble();
      final riser = height / n;
      final minWidth = doc.defaults.stairWidthMin.toDouble();
      final w = math.max(
          0.0,
          switch (stair.type) {
            StairType.straight => b,
            StairType.L => math.min(a - (k - 1) * t, b - (n - k - 1) * t),
            StairType.U => b / 2
          });
      final requiredA = switch (stair.type) {
        StairType.straight => (n - 1) * t,
        StairType.L => (k - 1) * t + minWidth,
        StairType.U => math.max(k - 1, n - k - 1) * t + minWidth
      };
      final requiredB = stair.type == StairType.L
          ? minWidth + (n - k - 1) * t
          : stair.type == StairType.U
              ? 2 * minWidth
              : minWidth;
      final fits = w >= minWidth && a >= requiredA && b >= requiredB;
      final steps = <({PlanRect rect, double height})>[];
      final landings = <({PlanRect rect, double height})>[];
      // Local coordinates: u runs across the start edge, v goes upstairs.
      PlanRect local(double u0, double v0, double u1, double v1) {
        Point3 p(double u, double v) => switch (stair.startEdge) {
              StairEdge.bottom => (x: left + u, y: bottom + v, z: 0),
              StairEdge.top => (x: right - u, y: top - v, z: 0),
              StairEdge.left => (x: left + v, y: top - u, z: 0),
              StairEdge.right => (x: right - v, y: bottom + u, z: 0)
            };
        final p0 = p(u0, v0);
        final p1 = p(u1, v1);
        return PlanRect(math.min(p0.x, p1.x), math.min(p0.y, p1.y),
            math.max(p0.x, p1.x), math.max(p0.y, p1.y));
      }

      if (w > 0) {
        if (stair.type == StairType.straight) {
          for (var i = 1; i < n; i++) {
            steps.add(
                (rect: local(0, (i - 1) * t, w, i * t), height: i * riser));
          }
        } else {
          final turn = (stair as TurnStair).turn;
          final leftTurn = turn == StairTurn.left;
          final startU = leftTurn ? b - w : 0.0;
          for (var i = 1; i < k; i++) {
            steps.add((
              rect: local(startU, (i - 1) * t, startU + w, i * t),
              height: i * riser
            ));
          }
          final v = (k - 1) * t;
          if (stair.type == StairType.U) {
            // As deep as the flights are wide, or what their run leaves.
            final deep = math.max(minWidth, math.min(w, a - v));
            landings.add((rect: local(0, v, b, v + deep), height: k * riser));
            for (var i = k + 1; i < n; i++) {
              final u = leftTurn ? 0.0 : b - w;
              final start = v - (i - k) * t;
              steps.add(
                  (rect: local(u, start, u + w, start + t), height: i * riser));
            }
          } else {
            landings.add(
                (rect: local(startU, v, startU + w, v + w), height: k * riser));
            for (var i = k + 1; i < n; i++) {
              final u = leftTurn
                  ? startU - (i - k) * t
                  : startU + w + (i - k - 1) * t;
              steps.add((rect: local(u, v, u + t, v + w), height: i * riser));
            }
          }
        }
      }
      stairs.add(StairGeometry(stair.id, fits, r, List.unmodifiable(steps),
          List.unmodifiable(landings), requiredA, requiredB));
    }
    floors.add(
        DerivedFloor(base, openings, List.unmodifiable(stairs), elevation));
    elevation += height;
  }
  return _FloorPlan(doc, List.unmodifiable(floors));
}

/// 2D edits, checks and estimates need no mesh. Height depends on actual
/// roof vertices, so it shares the same one-time computation as scene3d.
class _FloorPlan implements DerivedHouse {
  _FloorPlan(this._doc, this.floors);
  final HouseDocument _doc;
  @override
  final List<DerivedFloor> floors;
  @override
  double get width => _doc.footprint.width.toDouble();
  @override
  double get depth => _doc.footprint.depth.toDouble();
  late final _scene = timed('derive.scene3d', () => _buildScene(_doc, floors));
  @override
  List<SceneElement> get scene3d => _scene.elements;
  @override
  double get height => _scene.height;
}

({List<SceneElement> elements, double height}) _buildScene(
    HouseDocument doc, List<DerivedFloor> floors) {
  // Preserve drawing order within each layer, with roof elements last.
  const ranks = {
    'WallPiece': 0,
    'Glass': 1,
    'DoorLeaf': 2,
    'Slab': 3,
    'StairStep': 4,
    'Landing': 4,
  };
  const layers = 6;
  final buckets =
      List.generate((floors.length + 1) * layers, (_) => <SceneElement>[]);
  final width = doc.footprint.width.toDouble();
  final depth = doc.footprint.depth.toDouble();
  final slab = doc.defaults.slabThickness.toDouble();
  // Every box uses the same deeply immutable vertex indices.
  const boxFaces = [
    [0, 3, 2, 1],
    [4, 5, 6, 7],
    [0, 1, 5, 4],
    [1, 2, 6, 5],
    [2, 3, 7, 6],
    [3, 0, 4, 7]
  ];
  void mesh(String kind, int index, SourceRef? source, String material,
      List<Point3> points, List<List<int>> faces) {
    final floor = index < 0 ? floors.length : index;
    buckets[floor * layers + (ranks[kind] ?? 5)].add(SceneElement(
        kind,
        index,
        source,
        material,
        List.unmodifiable(points),
        identical(faces, boxFaces)
            ? boxFaces
            : List.unmodifiable(faces.map(List<int>.unmodifiable))));
  }

  void box(String kind, int index, SourceRef? source, String material,
      PlanRect r, double z0, double z1) {
    if (r.area <= 0 || z1 <= z0) return;
    mesh(
        kind,
        index,
        source,
        material,
        [
          (x: r.left, y: r.bottom, z: z0),
          (x: r.right, y: r.bottom, z: z0),
          (x: r.right, y: r.top, z: z0),
          (x: r.left, y: r.top, z: z0),
          (x: r.left, y: r.bottom, z: z1),
          (x: r.right, y: r.bottom, z: z1),
          (x: r.right, y: r.top, z: z1),
          (x: r.left, y: r.top, z: z1)
        ],
        boxFaces);
  }

  // A lived-in attic: the roof springs from the top of the top floor's
  // knee walls, and walls under the slopes follow them.
  final attic = doc.roof.attic && doc.floors.length > 1;
  var roofBase = 0.0;
  void atticPiece(int f, SourceRef source, String material, PlanRect r,
      bool horizontal, double z0, double z1,
      {required double cap}) {
    final u0 = horizontal ? r.left : r.bottom;
    final u1 = horizontal ? r.right : r.top;
    final c0 = horizontal ? r.bottom : r.left;
    final c1 = horizontal ? r.top : r.right;
    final mid = (c0 + c1) / 2;
    // The lower of the two faces, so no edge of the wall shows through
    // the roof.
    double topAt(double u) {
      double rise(double c) =>
          roofRise(doc, horizontal ? u : c, horizontal ? c : u);
      return math.min(cap, roofBase + math.min(rise(c0), rise(c1)));
    }

    final samples = <double>{
      u0,
      u1,
      for (var k = 1; k < 8; k++) u0 + (u1 - u0) * k / 8,
      for (final b in _roofBreaks(doc, horizontal, mid))
        if (b > u0 && b < u1) b,
    }.toList()
      ..sort();
    final tops = [for (final u in samples) topAt(u).clamp(z0, z1)];
    if (tops.every((t) => t >= z1 - 0.5)) {
      box('WallPiece', f, source, material, r, z0, z1);
      return;
    }
    if (tops.every((t) => t <= z0 + 0.5)) return;
    // A prism: the run along the wall with a sloping top, both faces of
    // the wall, the bottom, the top strips and the two ends, wound as the
    // faces of a box.
    final n = samples.length;
    Point3 at(double u, double c, double z) =>
        horizontal ? (x: u, y: c, z: z) : (x: c, y: u, z: z);
    final points = <Point3>[
      for (final u in samples) at(u, c0, z0), // 0..n-1
      for (var k = 0; k < n; k++) at(samples[k], c0, tops[k]), // n..2n-1
      for (final u in samples) at(u, c1, z0), // 2n..3n-1
      for (var k = 0; k < n; k++) at(samples[k], c1, tops[k]), // 3n..4n-1
    ];
    final faces = <List<int>>[
      [for (var k = 0; k < n; k++) k, for (var k = n - 1; k >= 0; k--) n + k],
      [
        for (var k = n - 1; k >= 0; k--) 2 * n + k,
        for (var k = 0; k < n; k++) 3 * n + k
      ],
      [0, 2 * n, 3 * n - 1, n - 1],
      for (var k = 0; k < n - 1; k++)
        [n + k, n + k + 1, 3 * n + k + 1, 3 * n + k],
      [2 * n, 0, n, 3 * n],
      [n - 1, 3 * n - 1, 4 * n - 1, 2 * n - 1],
    ];
    mesh('WallPiece', f, source, material, points, [
      for (final face in faces) horizontal ? face : face.reversed.toList(),
    ]);
  }

  final groundBase = floors.first.base;
  for (final r in groundBase.outside.isEmpty
      ? [PlanRect(0, 0, width, depth)]
      : insideRects(groundBase)) {
    box('Slab', 0, null, 'slab', r, -slab, 0);
  }
  var elevation = 0.0;
  for (var f = 0; f < doc.floors.length; f++) {
    final floor = doc.floors[f];
    final height = floor.height.toDouble();
    if (attic && f == doc.floors.length - 1) {
      roofBase = elevation + doc.roof.knee!;
    }
    final base = floors[f].base;
    final openings = floors[f].openings;
    final stairs = floors[f].stairs;
    for (var k = 0; k < base.wallSegments.length; k++) {
      final wall = base.wallSegments[k];
      final r = base.wallRects[k];
      final horizontal = wall.axis.dir == AxisDir.H;
      final holes = openings
          .where((p) => p.host?.ref == wall.ref && p.status == 'ok')
          .toList();
      final us = {
        <double>{
          horizontal ? r.left : r.bottom,
          horizontal ? r.right : r.top,
          for (final h in holes) ...[h.start, h.end]
        }
      }.first.toList()
        ..sort();
      final zs = {
        <double>{
          0,
          height,
          for (final h in holes) ...[
            h.opening.sill.toDouble(),
            (h.opening.sill + h.opening.height).toDouble()
          ]
        }
      }.first.toList()
        ..sort();
      for (var j = 0; j < zs.length - 1; j++) {
        for (var i = 0; i < us.length - 1; i++) {
          final u = (us[i] + us[i + 1]) / 2;
          final z = (zs[j] + zs[j + 1]) / 2;
          if (holes.any((h) =>
              u > h.start &&
              u < h.end &&
              z > h.opening.sill &&
              z < h.opening.sill + h.opening.height)) {
            continue;
          }
          final piece = horizontal
              ? PlanRect(us[i], r.bottom, us[i + 1], r.top)
              : PlanRect(r.left, us[i], r.right, us[i + 1]);
          final material = wall.kind == 'temporary' ? 'wallTemporary' : 'wall';
          if (attic && f == doc.floors.length - 1) {
            // Under the slopes: the piece stops at the roof, an inside
            // wall also at the attic's own ceiling height.
            atticPiece(f, WallSource(wall.ref), material, piece, horizontal,
                elevation + zs[j], elevation + zs[j + 1],
                cap: wall.kind == 'exterior'
                    ? double.infinity
                    : elevation + height);
            continue;
          }
          box('WallPiece', f, WallSource(wall.ref), material, piece,
              elevation + zs[j], elevation + zs[j + 1]);
        }
      }
    }
    for (final p in openings.where((p) => p.status == 'ok')) {
      final o = p.opening;
      final horizontal = p.axis.dir == AxisDir.H;
      final pos = p.axis.pos.toDouble();
      var center = pos;
      if (p.axis.id == '@left' || p.axis.id == '@bottom') {
        center = p.host!.thickness / 2;
      }
      if (p.axis.id == '@right') center = width - p.host!.thickness / 2;
      if (p.axis.id == '@top') center = depth - p.host!.thickness / 2;
      if (p.axis.kind != 'boundary' && p.host!.kind == 'exterior') {
        // Outside walls along a cut-out sit to one side of their line.
        final r = base.wallRects[base.wallSegments.indexOf(p.host!)];
        center = horizontal ? (r.bottom + r.top) / 2 : (r.left + r.right) / 2;
      }
      final thickness = o is DoorOpening ? 40.0 : 4.0;
      final r = horizontal
          ? PlanRect(
              p.start, center - thickness / 2, p.end, center + thickness / 2)
          : PlanRect(
              center - thickness / 2, p.start, center + thickness / 2, p.end);
      if (o is! DoorOpening) {
        final z0 = elevation + o.sill;
        final z1 = z0 + o.height;
        Point3 point(double u, double z) =>
            horizontal ? (x: u, y: center, z: z) : (x: center, y: u, z: z);
        mesh('Glass', f, OpeningSource(o.id), 'glass', [
          point(p.start, z0),
          point(p.end, z0),
          point(p.end, z1),
          point(p.start, z1)
        ], const [
          [0, 1, 2, 3]
        ]);
        continue;
      }
      box('DoorLeaf', f, OpeningSource(o.id), 'door', r, elevation + o.sill,
          elevation + o.sill + o.height);
    }
    // A floor-top slab is split around the staircase openings.
    // Cut-out floors split along the grid so no slab hangs outside.
    final cut = base.outside.isNotEmpty;
    final xs = {
      <double>{
        0,
        width,
        for (final s in stairs) ...[
          s.opening.left.clamp(0, width),
          s.opening.right.clamp(0, width)
        ],
        if (cut)
          for (final a in base.axes.v) a.pos.toDouble()
      }
    }.first.toList()
      ..sort();
    final ys = {
      <double>{
        0,
        depth,
        for (final s in stairs) ...[
          s.opening.bottom.clamp(0, depth),
          s.opening.top.clamp(0, depth)
        ],
        if (cut)
          for (final a in base.axes.h) a.pos.toDouble()
      }
    }.first.toList()
      ..sort();
    // An attic's ceiling is the roof.
    final ceiling = !(attic && f == doc.floors.length - 1);
    for (var j = 0; j < ys.length - 1 && ceiling; j++) {
      for (var i = 0; i < xs.length - 1; i++) {
        final x = (xs[i] + xs[i + 1]) / 2;
        final y = (ys[j] + ys[j + 1]) / 2;
        if (stairs.any((s) => s.opening.contains(x, y))) continue;
        if (cut && !base.inside(x, y)) continue;
        box(
            'Slab',
            f,
            null,
            'slab',
            PlanRect(xs[i], ys[j], xs[i + 1], ys[j + 1]),
            elevation + height - slab,
            elevation + height);
      }
    }
    for (final stair in stairs) {
      for (final step in stair.steps) {
        box('StairStep', f, StairSource(stair.stairId), 'stair', step.rect,
            elevation, elevation + step.height);
      }
      for (final platform in stair.landings) {
        box('Landing', f, StairSource(stair.stairId), 'stair', platform.rect,
            elevation, elevation + platform.height);
      }
    }
    elevation += height;
  }
  final roof = doc.roof;
  if (roof.type == RoofType.flat) {
    final t = doc.defaults.outerWallThickness.toDouble();
    final z = elevation + roof.parapetHeight!;
    final topBase = floors.last.base;
    for (final r in topBase.outside.isEmpty
        ? [
            PlanRect(0, 0, width, t),
            PlanRect(0, depth - t, width, depth),
            PlanRect(0, t, t, depth - t),
            PlanRect(width - t, t, width, depth - t)
          ]
        : [
            // Along the outline of the top floor.
            for (var k = 0; k < topBase.wallSegments.length; k++)
              if (topBase.wallSegments[k].kind == 'exterior')
                topBase.wallRects[k]
          ]) {
      box('Parapet', -1, null, 'wall', r, elevation, z);
    }
  } else if (roof.type == RoofType.hip) {
    // Four planes at one pitch over each largest rectangle of the top
    // floor's outline. Where wings overlap the higher plane shows, which
    // is the roof of an L, T or U house: for an outline of right angles
    // the height of a straight-skeleton roof is the pitch times the
    // distance to the outline, the highest of these rectangles' roofs.
    final o = roof.overhang!.toDouble();
    final slope = math.tan(roof.pitchDeg! * math.pi / 180);
    final top = doc.floors.last;
    final cuts = [
      for (final r in top.outside)
        if (resolveRect(floors.last.base.axes, r).rect case final c?)
          PlanRect(c.left.toDouble(), c.bottom.toDouble(), c.right.toDouble(),
              c.top.toDouble())
    ];
    for (final wing in outlineRectangles(width, depth, cuts)) {
      _hipRoof(wing, o, slope, attic ? roofBase : elevation, slab, mesh);
    }
  } else {
    final overhang = roof.overhang!.toDouble();
    final vertical = roof.ridgeDir == AxisDir.V;
    final span = vertical ? width : depth;
    final run = vertical ? depth : width;
    final slope = math.tan(roof.pitchDeg! * math.pi / 180);
    Point3 point(double u, double v, double z) =>
        vertical ? (x: u, y: v, z: z) : (x: v, y: u, z: z);
    final springs = attic ? roofBase : elevation;
    double z(double u) => springs + (span / 2 - (u - span / 2).abs()) * slope;
    for (final (u0, u1) in [
      (-overhang, span / 2),
      (span / 2, span + overhang)
    ]) {
      final points = [
        point(u0, -overhang, z(u0) - slab),
        point(u1, -overhang, z(u1) - slab),
        point(u1, run + overhang, z(u1) - slab),
        point(u0, run + overhang, z(u0) - slab),
        point(u0, -overhang, z(u0)),
        point(u1, -overhang, z(u1)),
        point(u1, run + overhang, z(u1)),
        point(u0, run + overhang, z(u0))
      ];
      mesh('RoofPlane', -1, null, 'roof', points, const [
        [0, 3, 2, 1],
        [4, 5, 6, 7],
        [0, 1, 5, 4],
        [1, 2, 6, 5],
        [2, 3, 7, 6],
        [3, 0, 4, 7]
      ]);
    }
    final thickness = doc.defaults.outerWallThickness.toDouble();
    // Under an attic the end walls of the top floor rise to the roof
    // themselves, with their windows.
    for (final (v0, v1) in attic
        ? const <(double, double)>[]
        : [(0.0, thickness), (run - thickness, run)]) {
      mesh('GableWall', -1, null, 'wall', [
        point(0, v0, elevation),
        point(span, v0, elevation),
        point(span / 2, v0, z(span / 2)),
        point(0, v1, elevation),
        point(span, v1, elevation),
        point(span / 2, v1, z(span / 2))
      ], const [
        [0, 1, 2],
        [3, 5, 4],
        [0, 3, 4, 1],
        [1, 4, 5, 2],
        [2, 5, 3, 0]
      ]);
    }
  }
  final elements = List<SceneElement>.unmodifiable(buckets.expand((b) => b));
  final height = elements
      .expand((e) => e.vertices)
      .fold(elevation, (double top, p) => math.max(top, p.z));
  return (elements: elements, height: height);
}

/// How far the top of a pitched roof rises above its base at plan point
/// ([x], [y]) mm: the pitch times the distance in from the eaves (the two
/// long sides of a gable, every side of a hip roof's wings). Zero outside
/// the footprint and for a flat roof.
double roofRise(HouseDocument doc, double x, double y) {
  final roof = doc.roof;
  if (!roof.pitched) return 0;
  final width = doc.footprint.width.toDouble();
  final depth = doc.footprint.depth.toDouble();
  final slope = math.tan(roof.pitchDeg! * math.pi / 180);
  if (roof.type == RoofType.gable) {
    final u = roof.ridgeDir == AxisDir.V ? x : y;
    final span = roof.ridgeDir == AxisDir.V ? width : depth;
    return math.max(0.0, math.min(u, span - u)) * slope;
  }
  var best = 0.0;
  for (final w in roofWings(doc)) {
    if (x < w.left || x > w.right || y < w.bottom || y > w.top) continue;
    final d =
        [x - w.left, w.right - x, y - w.bottom, w.top - y].reduce(math.min);
    best = math.max(best, d * slope);
  }
  return best;
}

final _wings = Expando<List<PlanRect>>();

/// The largest rectangles of the top floor's outline: the wings a hip
/// roof is built over.
List<PlanRect> roofWings(HouseDocument doc) {
  final width = doc.footprint.width.toDouble();
  final depth = doc.footprint.depth.toDouble();
  return _wings[doc] ??= () {
    final top = doc.floors.last;
    final base = deriveFloorBase(doc, top.id);
    return outlineRectangles(width, depth, [
      for (final r in top.outside)
        if (resolveRect(base.axes, r).rect case final c?)
          PlanRect(c.left.toDouble(), c.bottom.toDouble(), c.right.toDouble(),
              c.top.toDouble())
    ]);
  }();
}

/// Where the clear height under the roof of an attic changes its rule
/// over a wall's run: the ridge of a gable, the hip lines of a hip roof.
List<double> _roofBreaks(HouseDocument doc, bool horizontal, double c) {
  final width = doc.footprint.width.toDouble();
  final depth = doc.footprint.depth.toDouble();
  return [
    horizontal ? width / 2 : depth / 2,
    // Hip lines meet a wall where its distance to the two nearest edges
    // is the same.
    c, (horizontal ? width : depth) - c,
    (horizontal ? depth : width) - c,
    (horizontal ? width : depth) - ((horizontal ? depth : width) - c),
  ];
}

/// The largest rectangles inside the outline of a [width] × [depth]
/// footprint with [cuts] taken out: every rectangle of the outline that
/// no larger one contains. Together they cover the outline; they overlap
/// where wings meet. Just the footprint when nothing is cut.
List<PlanRect> outlineRectangles(
    double width, double depth, List<PlanRect> cuts) {
  if (cuts.isEmpty) return [PlanRect(0, 0, width, depth)];
  final xs = <double>{
    0,
    width,
    for (final c in cuts) ...[c.left, c.right]
  }.where((v) => v >= 0 && v <= width).toList()
    ..sort();
  final ys = <double>{
    0,
    depth,
    for (final c in cuts) ...[c.bottom, c.top]
  }.where((v) => v >= 0 && v <= depth).toList()
    ..sort();
  bool inside(int i, int j) {
    final x = (xs[i] + xs[i + 1]) / 2;
    final y = (ys[j] + ys[j + 1]) / 2;
    return !cuts.any((c) => c.contains(x, y));
  }

  final nx = xs.length - 1;
  final ny = ys.length - 1;
  final all = <(int, int, int, int)>[];
  for (var i0 = 0; i0 < nx; i0++) {
    for (var j0 = 0; j0 < ny; j0++) {
      for (var i1 = i0 + 1; i1 <= nx; i1++) {
        if (!inside(i1 - 1, j0)) break;
        for (var j1 = j0 + 1; j1 <= ny; j1++) {
          var full = true;
          for (var i = i0; i < i1 && full; i++) {
            full = inside(i, j1 - 1);
          }
          if (!full) break;
          all.add((i0, j0, i1, j1));
        }
      }
    }
  }
  bool within((int, int, int, int) a, (int, int, int, int) b) =>
      a != b && b.$1 <= a.$1 && b.$2 <= a.$2 && b.$3 >= a.$3 && b.$4 >= a.$4;
  return [
    for (final r in all)
      if (!all.any((other) => within(r, other)))
        PlanRect(xs[r.$1], ys[r.$2], xs[r.$3], ys[r.$4])
  ];
}

/// A hip roof over [r]: four planes at [slope] rising from eaves [o]
/// beyond the walls, the ridge along the longer side (a point over a
/// square).
void _hipRoof(
    PlanRect r,
    double o,
    double slope,
    double elevation,
    double slab,
    void Function(
            String, int, SourceRef?, String, List<Point3>, List<List<int>>)
        mesh) {
  final width = r.right - r.left;
  final depth = r.top - r.bottom;
  final half = math.min(width, depth) / 2;
  final eave = elevation - o * slope;
  final ridge = elevation + half * slope;
  final a = (x: r.left + half, y: r.bottom + half);
  final b = width >= depth
      ? (x: r.right - half, y: r.bottom + half)
      : (x: r.left + half, y: r.top - half);
  final c00 = (x: r.left - o, y: r.bottom - o);
  final c10 = (x: r.right + o, y: r.bottom - o);
  final c11 = (x: r.right + o, y: r.top + o);
  final c01 = (x: r.left - o, y: r.top + o);
  final planes = width >= depth
      ? [
          [c00, c10, b, a],
          [c11, c01, a, b],
          [c01, c00, a],
          [c10, c11, b]
        ]
      : [
          [c00, c10, a],
          [c11, c01, b],
          [c01, c00, a, b],
          [c10, c11, b, a]
        ];
  for (final plane in planes) {
    final top = <({double x, double y})>[];
    for (final p in plane) {
      if (top.isEmpty ||
          (top.last.x - p.x).abs() + (top.last.y - p.y).abs() > 1) {
        top.add(p);
      }
    }
    if ((top.first.x - top.last.x).abs() + (top.first.y - top.last.y).abs() <=
        1) {
      top.removeLast();
    }
    if (top.length < 3) continue;
    double z(({double x, double y}) p) => p == a || p == b ? ridge : eave;
    final n = top.length;
    mesh('RoofPlane', -1, null, 'roof', [
      for (final p in top) (x: p.x, y: p.y, z: z(p)),
      for (final p in top) (x: p.x, y: p.y, z: z(p) - slab),
    ], [
      [for (var i = 0; i < n; i++) i],
      [for (var i = n - 1; i >= 0; i--) n + i],
      for (var i = 0; i < n; i++) [i, n + i, n + (i + 1) % n, (i + 1) % n],
    ]);
  }
}
