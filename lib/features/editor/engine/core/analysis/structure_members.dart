import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/solids.dart';

/// Columns, tie columns and beams measured from the sections and places the
/// project gives, and the masonry that is left between them. Nothing here
/// chooses a size. Where bodies meet, a column has the shared part first,
/// then a beam, the slab, the belt, the lintel, and masonry last. Pure Dart.

/// One column or beam as it stands: its body in the plan's millimetres, the
/// height counted from its floor.
class Member {
  const Member(
      {required this.group,
      required this.floor,
      required this.id,
      required this.body,
      required this.volume,
      required this.length,
      required this.form});
  final MemberGroup group;
  final int floor;

  /// Its name in the take-off.
  final String id;
  final Solid body;

  /// Concrete that is its own, mm³: what it shares with a column before it
  /// is that column's.
  final double volume;

  /// Along its bars, mm.
  final double length;

  /// Faces that need boards, mm².
  final double form;

  MemberKind get kind => group.kind;

  /// Length of stirrups, mm: round the bars, with the two hooks.
  double get stirrups => group.bars == 0
      ? 0
      : (length / group.stirrupStep).ceil() *
          (2 * (group.width - 2 * group.cover + group.depth - 2 * group.cover) +
              150.0);
}

class MemberTakeoff {
  const MemberTakeoff(this.members, this.lost, this.walls);
  final List<Member> members;

  /// Places of the project that are no longer in the plan: an axis was
  /// taken away, or no such floor.
  final List<String> lost;

  /// Masonry of each wall that stands among the members, mm³. Empty when
  /// there are none, and the walls are measured the plain way.
  final Map<WallRef, double> walls;

  Iterable<Member> of(MemberKind k) => members.where((m) => m.kind == k);
}

const memberLines = {
  MemberKind.column: 'column',
  MemberKind.tie: 'tieColumn',
  MemberKind.beam: 'beam',
};

/// Whether masonry of [doc] is held by a belt: a frame's own beams do that,
/// and the project may say there is none.
bool hasBelt(HouseDocument doc) =>
    doc.extras.structure.system != StructureSystem.frame &&
    !doc.extras.structure.notNeeded.contains('ringBeam');

final _members = Expando<MemberTakeoff>('members');

MemberTakeoff memberTakeoff(HouseDocument doc, DerivedHouse derived) =>
    _members[doc] ??= _takeoff(doc, derived);

/// The band of [w] its masonry is in, across the wall: an outside wall
/// counts from its outer face, where it is drawn along.
(double, double) masonryBand(HouseDocument doc, WallInfo w) {
  final r = w.rect;
  final (lo, hi) = w.horizontal ? (r.bottom, r.top) : (r.left, r.right);
  if (w.role != WallRole.exterior) return (lo, hi);
  final t = math.min(structuralThickness(doc), hi - lo);
  final axis = w.segment.axis.pos.toDouble();
  if ((axis - lo).abs() < 1) return (lo, lo + t);
  if ((axis - hi).abs() < 1) return (hi - t, hi);
  return ((lo + hi - t) / 2, (lo + hi + t) / 2);
}

/// The bodies of the walls of one floor, each with its corner or without.
Map<WallRef, Solid> _wallBodies(
    HouseDocument doc, List<WallInfo> walls, double height) {
  final corners = outsideCorners(walls, structuralThickness(doc));
  // Which end of a wall a corner is at.
  final ends = <WallRef, List<(int, double)>>{};
  final outer = walls.where((w) => w.role == WallRole.exterior).toList();
  for (final v in outer.where((w) => !w.horizontal)) {
    for (final h in outer.where((w) => w.horizontal)) {
      final (x, y) = (v.segment.axis.pos, h.segment.axis.pos);
      if ((y != v.segment.start.pos && y != v.segment.end.pos) ||
          x != h.segment.start.pos && x != h.segment.end.pos) {
        continue;
      }
      final t = structuralThickness(doc);
      final middle = (h.rect.bottom + h.rect.top) / 2;
      final inside = middle > v.segment.start.pos && middle < v.segment.end.pos;
      if (inside) {
        (ends[v.segment.ref] ??= [])
            .add((y == v.segment.start.pos ? 0 : 1, -t));
      } else {
        (ends[h.segment.ref] ??= []).add((x == h.segment.start.pos ? 0 : 1, t));
      }
    }
  }
  final out = <WallRef, Solid>{};
  for (final w in walls) {
    if (w.role == WallRole.temporary) continue;
    var from = w.segment.start.pos.toDouble();
    var to = w.segment.end.pos.toDouble();
    if (corners.containsKey(w.segment.ref)) {
      for (final (end, by) in ends[w.segment.ref] ?? const <(int, double)>[]) {
        end == 0 ? from -= by : to += by;
      }
    }
    final (lo, hi) = masonryBand(doc, w);
    out[w.segment.ref] = w.horizontal
        ? Solid(from, to, lo, hi, 0, height)
        : Solid(lo, hi, from, to, 0, height);
  }
  return out;
}

/// Height the masonry of floor [f] is laid to.
double wallHeight(HouseDocument doc, int f, {bool outside = true}) => outside &&
        doc.roof.attic &&
        doc.floors.length > 1 &&
        f == doc.floors.length - 1
    ? doc.roof.knee!.toDouble()
    : doc.floors[f].height.toDouble();

/// Whether a slab is cast over floor [f].
bool slabOver(HouseDocument doc, int f) =>
    f < doc.floors.length - 1 || doc.roof.type == RoofType.flat;

MemberTakeoff _takeoff(HouseDocument doc, DerivedHouse derived) {
  final spec = doc.extras.structure;
  // What the project says it does without takes no place in the walls.
  final members = [
    for (final m in spec.members)
      if (!spec.notNeeded.contains(memberLines[m.kind])) m
  ];
  if (members.isEmpty && hasBelt(doc)) {
    return const MemberTakeoff([], [], {});
  }
  final slab = doc.defaults.slabThickness.toDouble();
  final out = <Member>[];
  final lost = <String>[];
  final masonry = <WallRef, double>{};
  final floorIds = {for (final f in doc.floors) f.id};
  for (final m in members) {
    for (final id in m.floors) {
      if (!floorIds.contains(id)) lost.add('${m.id}: $id');
    }
  }
  for (var f = 0; f < doc.floors.length && f < derived.floors.length; f++) {
    final id = doc.floors[f].id;
    final g = derived.floors[f];
    final walls = wallsOf(g.base, doc.extras.foundation);
    final height = wallHeight(doc, f);
    final bodies = _wallBodies(doc, walls, height);
    final here = <Member>[];
    double form(Solid b, {required bool againstWalls}) {
      // Every side of a column, less where laid walls already close it.
      final tall = b.z1 - b.z0;
      var sides = 2 * ((b.x1 - b.x0) + (b.y1 - b.y0)) * tall;
      if (!againstWalls) return sides;
      for (final s in [
        Solid(b.x0 - 1, b.x0, b.y0, b.y1, b.z0, b.z1),
        Solid(b.x1, b.x1 + 1, b.y0, b.y1, b.z0, b.z1),
        Solid(b.x0, b.x1, b.y0 - 1, b.y0, b.z0, b.z1),
        Solid(b.x0, b.x1, b.y1, b.y1 + 1, b.z0, b.z1),
      ]) {
        sides -= unionVolume([for (final w in bodies.values) s.meet(w)]);
      }
      return math.max(0, sides);
    }

    void put(
        MemberGroup m, String name, Solid body, double length, double boards) {
      final own = volumeLess(body, [for (final o in here) o.body]);
      if (own <= 0) return;
      here.add(Member(
          group: m,
          floor: f,
          id: 'member:${m.id}/$id/$name',
          body: body,
          volume: own,
          length: length,
          form: boards));
    }

    final groups = [
      for (final k in const [
        MemberKind.column,
        MemberKind.tie,
        MemberKind.beam
      ])
        for (final m in members)
          if (m.kind == k && (m.floors.isEmpty || m.floors.contains(id))) m
    ];
    for (final m in groups) {
      if (m.kind != MemberKind.beam) {
        for (final place in m.at) {
          final [xId, yId] = place.split('/');
          final spot = _spot(doc, g.base, walls, xId, yId);
          if (spot == null) {
            lost.add('${m.id}: $place');
            continue;
          }
          final (x, y) = spot;
          final body = Solid(x - m.width / 2, x + m.width / 2, y - m.depth / 2,
              y + m.depth / 2, 0, height);
          put(m, place, body, height,
              form(body, againstWalls: m.kind == MemberKind.tie));
        }
        continue;
      }
      final below =
          math.min(height, m.depth - (m.inSlab && slabOver(doc, f) ? slab : 0));
      if (below <= 0) continue;
      for (final w in walls) {
        if (w.role != WallRole.exterior &&
            !(w.role == WallRole.bearing && m.over == BeamOver.bearing)) {
          continue;
        }
        final b = bodies[w.segment.ref]!;
        final long = w.horizontal ? b.x1 - b.x0 : b.y1 - b.y0;
        final c = w.horizontal ? (b.y0 + b.y1) / 2 : (b.x0 + b.x1) / 2;
        final z0 = height - below;
        final body = w.horizontal
            ? Solid(b.x0, b.x1, c - m.width / 2, c + m.width / 2, z0, height)
            : Solid(c - m.width / 2, c + m.width / 2, b.y0, b.y1, z0, height);
        final s = w.segment;
        // Boards on both sides and under it; the wall comes later.
        put(m, '${s.ref.carrierId}/${s.ref.startAxisId}/${s.ref.endAxisId}',
            body, long, long * (m.width + 2 * below));
      }
    }
    out.addAll(here);
    masonry.addAll(_masonry(doc, g, walls, bodies, here, f));
  }
  return MemberTakeoff(List.unmodifiable(out), List.unmodifiable(lost),
      Map.unmodifiable(masonry));
}

/// Where a column at the crossing of axes [xId] and [yId] stands: in the
/// middle of the walls that meet there. Null when an axis is gone.
(double, double)? _spot(HouseDocument doc, FloorBase base, List<WallInfo> walls,
    String xId, String yId) {
  double? at(String id, AxisDir dir) {
    for (final e in base.edges) {
      for (final a in [e.axis, e.start, e.end]) {
        if (a.id == id && a.dir == dir) return a.pos.toDouble();
      }
    }
    return null;
  }

  final x = at(xId, AxisDir.V);
  final y = at(yId, AxisDir.H);
  if (x == null || y == null) return null;
  double middle(bool horizontal, double axis, double along) {
    WallInfo? best;
    for (final w in walls) {
      if (w.horizontal != horizontal ||
          w.role == WallRole.temporary ||
          (w.segment.axis.pos - axis).abs() > 0.5 ||
          w.segment.start.pos > along + 0.5 ||
          w.segment.end.pos < along - 0.5) {
        continue;
      }
      if (best == null || w.role.index < best.role.index) best = w;
    }
    if (best == null) return axis;
    final (lo, hi) = masonryBand(doc, best);
    return (lo + hi) / 2;
  }

  return (middle(false, x, y), middle(true, y, x));
}

/// What is laid in each wall of a floor once everything cast in it has its
/// place, mm³.
Map<WallRef, double> _masonry(
    HouseDocument doc,
    DerivedFloor floor,
    List<WallInfo> walls,
    Map<WallRef, Solid> bodies,
    List<Member> members,
    int f) {
  final belt = hasBelt(doc) ? ringBeamHeight.toDouble() : 0.0;
  final cast = !doc.extras.structure.notNeeded.contains('lintel');
  final out = <WallRef, double>{};
  for (final (i, w) in walls.indexed) {
    var body = bodies[w.segment.ref];
    if (body == null) continue;
    // Inside walls of an attic follow the slope above the knee walls.
    final sloped = w.role != WallRole.exterior &&
        wallHeight(doc, f) != wallHeight(doc, f, outside: false);
    if (sloped) {
      body = Solid(body.x0, body.x1, body.y0, body.y1, 0,
          wallHeight(doc, f, outside: false));
    }
    final whole = !sloped
        ? body.volume
        : w.thickness *
            atticWallFace(
                doc,
                w.horizontal,
                w.segment.axis.pos.toDouble(),
                w.segment.start.pos.toDouble(),
                w.segment.end.pos.toDouble(),
                body.z1);
    final band = body;
    final top = body.z1;
    final taken = <Solid>[for (final m in members) m.body];
    // At a junction the stronger wall runs through, as it is laid.
    for (final (j, o) in walls.indexed) {
      if (j == i ||
          w.role == WallRole.exterior ||
          o.role == WallRole.temporary ||
          o.horizontal == w.horizontal) {
        continue;
      }
      final first = o.role.index < w.role.index ||
          (o.role == w.role &&
              (o.thickness > w.thickness ||
                  (o.thickness == w.thickness && j < i)));
      if (first) {
        final r = o.rect;
        taken.add(Solid(r.left, r.right, r.bottom, r.top, 0, top));
      }
    }
    Solid across(double from, double to, double z0, double z1) => w.horizontal
        ? Solid(from, to, band.y0, band.y1, z0, z1)
        : Solid(band.x0, band.x1, from, to, z0, z1);
    final (from, to) = w.horizontal ? (body.x0, body.x1) : (body.y0, body.y1);
    if (w.carriesLoad && belt > 0) taken.add(across(from, to, top - belt, top));
    for (final p in floor.openings) {
      if (p.status != 'ok' || p.host?.ref != w.segment.ref) continue;
      final head = (p.opening.sill + p.opening.height).toDouble();
      taken.add(across(p.start, p.end, p.opening.sill + 0.0, head));
      // Only its clear span: how it rests on the wall is not drawn.
      if (cast) {
        taken.add(across(p.start, p.end, head, head + lintelHeight));
      }
    }
    out[w.segment.ref] =
        math.max(0, whole - body.volume + volumeLess(body, taken));
  }
  return out;
}

/// Crossings where a column can be put on [floor]: every place outside or
/// load-bearing walls meet or end, with where it is on the plan.
List<({String place, double x, double y, bool corner})> columnPlaces(
    HouseDocument doc, DerivedHouse derived, int floor) {
  final base = derived.floors[floor].base;
  final walls = [
    for (final w in wallsOf(base, doc.extras.foundation))
      if (w.carriesLoad) w
  ];
  final seen = <String, ({String place, double x, double y, bool corner})>{};
  for (final w in walls) {
    for (final end in [w.segment.start, w.segment.end]) {
      final (x, y) = w.horizontal
          ? (end.id, w.segment.axis.id)
          : (w.segment.axis.id, end.id);
      final place = MemberGroup.place(x, y);
      if (seen.containsKey(place)) continue;
      final (px, py) = w.horizontal
          ? (end.pos.toDouble(), w.segment.axis.pos.toDouble())
          : (w.segment.axis.pos.toDouble(), end.pos.toDouble());
      // Only where walls of both directions meet; a wall split by a
      // partition has no corner there.
      bool meets(bool horizontal) => walls.any((o) =>
          o.horizontal == horizontal &&
          (o.segment.axis.pos - (horizontal ? py : px)).abs() < 0.5 &&
          o.segment.start.pos <= (horizontal ? px : py) + 0.5 &&
          o.segment.end.pos >= (horizontal ? px : py) - 0.5);
      if (!meets(true) || !meets(false)) continue;
      final spot = _spot(doc, base, walls, x, y);
      if (spot == null) continue;
      bool outside(bool horizontal) => walls.any((o) =>
          o.role == WallRole.exterior &&
          o.horizontal == horizontal &&
          (o.segment.axis.pos - (horizontal ? py : px)).abs() < 0.5 &&
          o.segment.start.pos <= (horizontal ? px : py) + 0.5 &&
          o.segment.end.pos >= (horizontal ? px : py) - 0.5);
      seen[place] = (
        place: place,
        x: spot.$1,
        y: spot.$2,
        corner: outside(true) && outside(false)
      );
    }
  }
  return seen.values.toList();
}
