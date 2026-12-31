import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/geometry/solids.dart';
import 'package:yusal/features/editor/engine/core/analysis/structure_members.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_faces.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// Construction reading of a derived house: which walls carry load, where
/// the foundation strips run, what each opening faces, and the quantities.
/// Pure Dart; every length is in millimetres.

enum WallRole { exterior, bearing, partition, temporary }

enum Facing { north, east, south, west }

class WallInfo {
  const WallInfo(this.segment, this.rect, this.role);
  final WallSegment segment;
  final PlanRect rect;
  final WallRole role;
  bool get horizontal => segment.axis.dir == AxisDir.H;
  double get length =>
      horizontal ? rect.right - rect.left : rect.top - rect.bottom;
  double get thickness => segment.thickness;
  bool get carriesLoad => role == WallRole.exterior || role == WallRole.bearing;
}

/// Kept with the geometry: the take-offs ask for a floor's walls several
/// times over, and an edit leaves most floors as they were.
List<WallInfo> wallsOf(FloorBase base, FoundationSpec spec) {
  final kept = _walls[base];
  if (kept != null && kept.bearingMin == spec.bearingMin) return kept.walls;
  final walls = List<WallInfo>.unmodifiable([
    for (var i = 0; i < base.wallSegments.length; i++)
      WallInfo(
          base.wallSegments[i],
          base.wallRects[i],
          switch (base.wallSegments[i]) {
            final s when s.kind == 'exterior' => WallRole.exterior,
            final s when s.kind == 'temporary' => WallRole.temporary,
            final s when s.thickness >= spec.bearingMin => WallRole.bearing,
            _ => WallRole.partition
          })
  ]);
  _walls[base] = (bearingMin: spec.bearingMin, walls: walls);
  return walls;
}

final _walls = Expando<({num bearingMin, List<WallInfo> walls})>('wallsOf');

/// Area of the doors and windows that fit, by the wall they are in.
Map<WallRef, double> _openingAreas(DerivedFloor g) =>
    _areas[g.openings] ??= () {
      final out = <WallRef, double>{};
      for (final p in g.openings) {
        final ref = p.host?.ref;
        if (ref == null || p.status != 'ok') continue;
        out[ref] = (out[ref] ?? 0) + p.opening.width * p.opening.height;
      }
      return out;
    }();

final _areas = Expando<Map<WallRef, double>>('openingAreas');

/// A wall as the masonry counts it: its floor, length, the height it is
/// laid to and the area of its doors and windows.
typedef LaidWall = ({
  WallInfo wall,
  int floor,
  double length,
  double height,
  double openings
});

/// Every outside wall ([exterior]) or every bearing wall and partition of
/// the house, floor by floor. Outside walls of an attic floor stop at the
/// knee wall.
Iterable<LaidWall> laidWallsOf(HouseDocument doc, DerivedHouse derived,
    {required bool exterior}) sync* {
  final spec = doc.extras.foundation;
  for (var f = 0; f < doc.floors.length && f < derived.floors.length; f++) {
    final attic = exterior &&
        doc.roof.attic &&
        doc.floors.length > 1 &&
        f == doc.floors.length - 1;
    final h =
        attic ? doc.roof.knee!.toDouble() : doc.floors[f].height.toDouble();
    final g = derived.floors[f];
    final areas = _openingAreas(g);
    for (final wall in wallsOf(g.base, spec)) {
      final counted = exterior
          ? wall.role == WallRole.exterior
          : wall.role == WallRole.bearing || wall.role == WallRole.partition;
      if (!counted) continue;
      final openings = areas[wall.segment.ref] ?? 0.0;
      yield (
        wall: wall,
        floor: f,
        length: wall.segment.end.pos - wall.segment.start.pos.toDouble(),
        height: h,
        openings: openings
      );
    }
  }
}

/// Area covered by [rects], overlaps counted once.
double unionArea(List<PlanRect> rects) {
  if (rects.isEmpty) return 0;
  final xs = {
    for (final r in rects) ...[r.left, r.right]
  }.toList()
    ..sort();
  final ys = {
    for (final r in rects) ...[r.bottom, r.top]
  }.toList()
    ..sort();
  var area = 0.0;
  for (var i = 0; i < xs.length - 1; i++) {
    for (var j = 0; j < ys.length - 1; j++) {
      final x = (xs[i] + xs[i + 1]) / 2;
      final y = (ys[j] + ys[j + 1]) / 2;
      if (rects.any((r) => r.contains(x, y))) {
        area += (xs[i + 1] - xs[i]) * (ys[j + 1] - ys[j]);
      }
    }
  }
  return area;
}

/// Room ids on the two sides of an opening (null outside the house).
(String?, String?) roomsBeside(OpeningPlacement p, FloorBase base) {
  final mid = (p.start + p.end) / 2;
  for (final e in base.edgesOnAxis(p.axis.id)) {
    if (e.start.pos > mid || e.end.pos < mid) {
      continue;
    }
    return (
      e.negative == null ? null : base.owners[e.negative],
      e.positive == null ? null : base.owners[e.positive]
    );
  }
  return (null, null);
}

/// Compass side an exterior opening looks to. North on the plan points
/// along (sin a, cos a) in plan coordinates, a = [northAngleDeg].
Facing? facingOf(OpeningPlacement p, FloorBase base, int northAngleDeg) {
  final (neg, pos) = roomsBeside(p, base);
  if (p.host?.kind != 'exterior' && !(p.axis.kind == 'boundary')) return null;
  // Outward normal in plan coordinates.
  final out = switch (p.axis.id) {
    '@left' => (-1.0, 0.0),
    '@right' => (1.0, 0.0),
    '@bottom' => (0.0, -1.0),
    '@top' => (0.0, 1.0),
    _ => p.axis.dir == AxisDir.V
        ? (neg == null ? -1.0 : 1.0, 0.0)
        : (0.0, neg == null ? -1.0 : 1.0)
  };
  if (neg != null && pos != null) return null;
  final a = northAngleDeg * math.pi / 180;
  final n = (math.sin(a), math.cos(a));
  final e = (math.cos(a), -math.sin(a));
  final dn = out.$1 * n.$1 + out.$2 * n.$2;
  final de = out.$1 * e.$1 + out.$2 * e.$2;
  if (dn.abs() >= de.abs()) return dn >= 0 ? Facing.north : Facing.south;
  return de >= 0 ? Facing.east : Facing.west;
}

class RoomStats {
  const RoomStats(this.room, this.geometry, this.clearWidth, this.clearDepth,
      this.windows, this.windowArea, this.volume);
  final Room room;
  final SpaceGeometry geometry;

  /// Net size of the largest clear rectangle.
  final double clearWidth;
  final double clearDepth;
  final List<OpeningPlacement> windows;
  final double windowArea;
  final double volume;
  double get area => geometry.clearArea;

  /// Floor area per unit of window area: 7 means 1 : 7.
  double? get floorPerWindow => windowArea <= 0 ? null : area / windowArea;
}

bool openingTouches(OpeningPlacement p, FloorBase base, String roomId) =>
    base.edgesOnAxis(p.axis.id).any((e) =>
        e.start.pos < p.end &&
        p.start < e.end.pos &&
        (base.owners[e.negative] == roomId ||
            base.owners[e.positive] == roomId));

RoomStats roomStats(Room room, DerivedFloor floor, int floorHeight) {
  final base = floor.base;
  final g = base.roomGeometry.firstWhere((x) => x.id == room.id);
  final largest = g.clearRects.isEmpty
      ? null
      : g.clearRects.reduce((a, b) => a.area >= b.area ? a : b);
  final windows = floor.openings
      .where((p) =>
          p.status == 'ok' &&
          p.opening.kind != OpeningKind.door &&
          openingTouches(p, base, room.id))
      .toList();
  return RoomStats(
      room,
      g,
      largest == null ? 0 : largest.right - largest.left,
      largest == null ? 0 : largest.top - largest.bottom,
      windows,
      windows.fold(
          0.0, (s, p) => s + p.opening.width * p.opening.height.toDouble()),
      g.clearArea * floorHeight);
}

class FoundationStrip {
  const FoundationStrip(
      this.wall, this.rect, this.cushion, this.width, this.height, this.exists);
  final WallInfo wall;
  final PlanRect rect;
  final PlanRect cushion;
  final int width;
  final int height;

  /// Partition strips only exist when the spec includes them.
  final bool exists;
  bool get main => wall.carriesLoad;
}

class FoundationTakeoff {
  const FoundationTakeoff({
    required this.strips,
    required this.mainLength,
    required this.partitionLength,
    required this.concrete,
    required this.mainBarLength,
    required this.partitionBarLength,
    required this.stirrups,
    required this.stirrupLength,
    required this.partitionStirrups,
    required this.partitionStirrupLength,
    required this.excavation,
    required this.cushion,
    required this.formwork,
    required this.xps,
    required this.blinding,
    required this.waterproofing,
    this.slabRects = const [],
    this.piles = const [],
    this.pileDia = 0,
    this.pileConcrete = 0,
    this.pileBarLength = 0,
  });
  final List<FoundationStrip> strips;

  /// A slab foundation's plan, empty for the other kinds.
  final List<PlanRect> slabRects;

  /// Centres of the piles of a pile foundation, with their concrete (mm³)
  /// and the length of their bars (mm).
  final List<({double x, double y})> piles;
  final int pileDia;
  final double pileConcrete;
  final double pileBarLength;

  /// Lengths in mm; areas in mm²; volumes in mm³.
  final double mainLength;
  final double partitionLength;
  final double concrete;
  final double mainBarLength;
  final double partitionBarLength;
  final double stirrupLength;
  final double partitionStirrupLength;
  final double excavation;
  final double cushion;
  final double formwork;
  final double xps;
  final double blinding;
  final double waterproofing;
  final int stirrups;
  final int partitionStirrups;
}

/// Weight of reinforcing bar per metre, kg: 0.00617 × d².
double barKgPerM(int diameter) => 0.00617 * diameter * diameter;

final _takeoffs = Expando<FoundationTakeoff>('foundationTakeoff');

/// [computeFoundationTakeoff] for [doc] (with [derived] its geometry),
/// worked out once per document: the plan asks for it on every build.
FoundationTakeoff foundationTakeoff(HouseDocument doc, DerivedHouse derived) =>
    _takeoffs[doc] ??= computeFoundationTakeoff(doc, derived);

FoundationTakeoff computeFoundationTakeoff(
    HouseDocument doc, DerivedHouse derived) {
  final spec = doc.extras.foundation;
  final w = doc.footprint.width.toDouble();
  final d = doc.footprint.depth.toDouble();
  final strips = <FoundationStrip>[];
  for (final wall in wallsOf(derived.floors.first.base, spec)) {
    if (wall.role == WallRole.temporary) continue;
    final main = wall.carriesLoad;
    final b = (main ? spec.width : spec.partitionWidth).toDouble();
    final r = wall.rect;
    final grow = math.max(0.0, (b - wall.thickness) / 2);
    PlanRect strip(double half) {
      if (wall.horizontal) {
        final c = (r.bottom + r.top) / 2;
        final x0 = r.left <= 0 ? r.left - grow : r.left;
        final x1 = r.right >= w ? r.right + grow : r.right;
        return PlanRect(x0, c - half, x1, c + half);
      }
      final c = (r.left + r.right) / 2;
      final y0 = r.bottom <= 0 ? r.bottom - grow : r.bottom;
      final y1 = r.top >= d ? r.top + grow : r.top;
      return PlanRect(c - half, y0, c + half, y1);
    }

    strips.add(FoundationStrip(
        wall,
        strip(b / 2),
        strip(b / 2 + spec.cushionExtra),
        b.round(),
        main ? spec.height : spec.partitionHeight,
        main || spec.partitions));
  }
  final mainStrips = strips.where((s) => s.main).toList();
  final partStrips = strips.where((s) => !s.main && s.exists).toList();
  final lm = unionArea([for (final s in mainStrips) s.rect]) / spec.width;
  final lp = partStrips.isEmpty
      ? 0.0
      : unionArea([for (final s in partStrips) s.rect]) / spec.partitionWidth;
  const lap = 1.08;
  final perimeter = outlineLength(derived.floors.first.base);
  if (spec.type == FoundationType.slab) {
    // One slab under the whole house, 100 mm proud of the walls, with a
    // mesh of bars near each face.
    final rects = [
      for (final r in insideRects(derived.floors.first.base))
        PlanRect(r.left - 100, r.bottom - 100, r.right + 100, r.top + 100)
    ];
    final area = unionArea(rects);
    final edge = perimeter + 800;
    final t = spec.slabThickness.toDouble();
    return FoundationTakeoff(
        strips: const [],
        slabRects: List.unmodifiable(rects),
        mainLength: 0,
        partitionLength: 0,
        concrete: area * t,
        mainBarLength: area * 4 / math.max(50, spec.slabBarStep) * lap,
        partitionBarLength: 0,
        stirrups: 0,
        stirrupLength: 0,
        partitionStirrups: 0,
        partitionStirrupLength: 0,
        excavation: area * math.max(0, t - spec.plinth + spec.cushion),
        cushion: area * spec.cushion,
        formwork: edge * t,
        xps: area,
        blinding: perimeter * 1000 + 4 * 1000 * 1000,
        waterproofing: area);
  }
  final nSt = (lm / spec.stirrupStep).ceil();
  final nSp = (lp / spec.stirrupStep).ceil();
  final stL = 2 *
          ((spec.width - 2 * spec.cover + 20) +
              (spec.height - 2 * spec.cover + 20)) +
      200.0;
  final spL = 2 *
          ((spec.partitionWidth - 2 * spec.cover) +
              (spec.partitionHeight - 2 * spec.cover)) +
      150.0;
  final depth = spec.height - spec.plinth + spec.cushion;
  final concrete = lm * spec.width * spec.height +
      lp * spec.partitionWidth * spec.partitionHeight;
  if (spec.type == FoundationType.pile) {
    // Bored piles under the load-bearing strips, which become the ring of
    // beams: one at each end of a strip and then every [pileStep].
    final piles = <({double x, double y})>[];
    void pile(double x, double y) {
      if (!piles.any((p) => (p.x - x).abs() < 300 && (p.y - y).abs() < 300)) {
        piles.add((x: x, y: y));
      }
    }

    final step = math.max(500, spec.pileStep);
    for (final s in mainStrips) {
      final r = s.rect;
      final horizontal = s.wall.horizontal;
      final a0 = (horizontal ? r.left : r.bottom) + spec.width / 2;
      final a1 = (horizontal ? r.right : r.top) - spec.width / 2;
      final c = horizontal ? (r.bottom + r.top) / 2 : (r.left + r.right) / 2;
      final n = math.max(1, ((a1 - a0) / step).ceil());
      for (var i = 0; i <= n; i++) {
        final a = a0 + (a1 - a0) * i / n;
        horizontal ? pile(a, c) : pile(c, a);
      }
    }
    final radius = spec.pileDia / 2;
    final pileConcrete =
        piles.length * math.pi * radius * radius * spec.pileDepth;
    return FoundationTakeoff(
        strips: List.unmodifiable(strips),
        piles: List.unmodifiable(piles),
        pileDia: spec.pileDia,
        pileConcrete: pileConcrete,
        pileBarLength: piles.length * 4 * (spec.pileDepth + 400.0),
        mainLength: lm,
        partitionLength: lp,
        concrete: concrete + pileConcrete,
        mainBarLength: lm * (spec.topBars + spec.bottomBars) * lap +
            piles.length * 4 * (spec.pileDepth + 400.0),
        partitionBarLength: lp * spec.partitionBars * lap,
        stirrups: nSt,
        stirrupLength: nSt * stL,
        partitionStirrups: nSp,
        partitionStirrupLength: nSp * spL,
        // The beams sit in a shallow trench; the piles are drilled.
        excavation: pileConcrete +
            (lm + lp) *
                (spec.width + 600) *
                math.max(0, spec.height - spec.plinth),
        cushion: 0,
        formwork: 2 * (lm * spec.height + lp * spec.partitionHeight),
        xps: perimeter * math.max(0, spec.height - 100),
        blinding: perimeter * 1000 + 4 * 1000 * 1000,
        waterproofing: (lm * spec.width + lp * spec.partitionWidth) * 2);
  }
  return FoundationTakeoff(
      strips: List.unmodifiable(strips),
      mainLength: lm,
      partitionLength: lp,
      concrete: concrete,
      mainBarLength: lm * (spec.topBars + spec.bottomBars) * lap,
      partitionBarLength: lp * spec.partitionBars * lap,
      stirrups: nSt,
      stirrupLength: nSt * stL,
      partitionStirrups: nSp,
      partitionStirrupLength: nSp * spL,
      excavation: (lm + lp) * (spec.width + 600) * depth,
      cushion: lm * (spec.width + 2 * spec.cushionExtra) * spec.cushion +
          lp * (spec.partitionWidth + 2 * spec.cushionExtra) * spec.cushion,
      formwork: 2 * (lm * spec.height + lp * spec.partitionHeight),
      xps: perimeter * math.max(0, spec.height - 100),
      blinding: perimeter * 1000 + 4 * 1000 * 1000,
      waterproofing: (lm * spec.width + lp * spec.partitionWidth) * 2);
}

/// The share of each wall's length that no other wall has: outside walls
/// run through, bearing walls stop at them, and partitions at both, so
/// masonry where walls meet is laid once.
List<double> ownShare(List<WallInfo> walls) =>
    _shares[walls] ??= List.unmodifiable(_ownShare(walls));

final _shares = Expando<List<double>>('ownShare');

List<double> _ownShare(List<WallInfo> walls) {
  final out = List.filled(walls.length, 1.0);
  for (final (i, w) in walls.indexed) {
    if (w.role == WallRole.exterior || w.role == WallRole.temporary) continue;
    final along = w.segment.end.pos - w.segment.start.pos.toDouble();
    if (along <= 0) continue;
    // The wall as counted, from one axis to the other.
    final r = w.rect;
    final own = w.horizontal
        ? PlanRect(w.segment.start.pos.toDouble(), r.bottom,
            w.segment.end.pos.toDouble(), r.top)
        : PlanRect(r.left, w.segment.start.pos.toDouble(), r.right,
            w.segment.end.pos.toDouble());
    final others = <PlanRect>[];
    for (final (j, o) in walls.indexed) {
      if (j == i || o.role == WallRole.temporary) continue;
      final first = o.role.index < w.role.index ||
          (o.role == w.role &&
              (o.thickness > w.thickness ||
                  (o.thickness == w.thickness && j < i)));
      if (!first || o.horizontal == w.horizontal) continue;
      final c = PlanRect(
          math.max(own.left, o.rect.left),
          math.max(own.bottom, o.rect.bottom),
          math.min(own.right, o.rect.right),
          math.min(own.top, o.rect.top));
      if (c.right > c.left && c.top > c.bottom) others.add(c);
    }
    out[i] = math.max(0, 1 - unionArea(others) / own.area);
  }
  return out;
}

class WallTakeoff {
  const WallTakeoff(
      {required this.exteriorLength,
      required this.bearingLength,
      required this.partitionLength,
      required this.exteriorOpenings,
      required this.bearingOpenings,
      required this.partitionOpenings,
      required this.exteriorVolume,
      required this.bearingVolume,
      required this.partitionVolume,
      required this.exteriorGross,
      required this.height});
  final double exteriorLength;
  final double bearingLength;
  final double partitionLength;
  final double exteriorOpenings;
  final double bearingOpenings;
  final double partitionOpenings;
  final double exteriorVolume;
  final double bearingVolume;
  final double partitionVolume;
  final double exteriorGross;
  final double height;
}

/// Masonry over all floors: centreline lengths, openings and volumes.
WallTakeoff wallTakeoff(HouseDocument doc, DerivedHouse derived) =>
    _wallTakeoffs[doc] ??= _wallTakeoff(doc, derived);

final _wallTakeoffs = Expando<WallTakeoff>('wallTakeoff');

WallTakeoff _wallTakeoff(HouseDocument doc, DerivedHouse derived) {
  final spec = doc.extras.foundation;
  var el = 0.0;
  var bl = 0.0;
  var pl = 0.0;
  var eo = 0.0;
  var bo = 0.0;
  var po = 0.0;
  var ev = 0.0;
  var bv = 0.0;
  var pv = 0.0;
  var height = 0.0;
  var gross = 0.0;
  for (var f = 0; f < doc.floors.length; f++) {
    final h = doc.floors[f].height.toDouble();
    // Under an attic's slopes the outside walls stand knee high (the
    // gables above are counted with the roof) and inside walls follow
    // the roof.
    final attic =
        doc.roof.attic && doc.floors.length > 1 && f == doc.floors.length - 1;
    final outerH = attic ? doc.roof.knee!.toDouble() : h;
    height += outerH;
    final g = derived.floors[f];
    gross += outlineLength(g.base) * outerH;
    final walls = wallsOf(g.base, spec);
    final own = ownShare(walls);
    final areas = _openingAreas(g);
    for (final (index, wall) in walls.indexed) {
      if (wall.role == WallRole.temporary) continue;
      final openings = areas[wall.segment.ref] ?? 0.0;
      // Centreline length: the rect runs to the outer faces of cross walls.
      final along = wall.segment.end.pos - wall.segment.start.pos.toDouble();
      final horizontal = wall.segment.axis.dir == AxisDir.H;
      final face = !attic
          ? along * h
          : wall.role == WallRole.exterior
              ? along * outerH
              : atticWallFace(
                  doc,
                  horizontal,
                  wall.segment.axis.pos.toDouble(),
                  wall.segment.start.pos.toDouble(),
                  wall.segment.end.pos.toDouble(),
                  h);
      final volume =
          math.max(0.0, face * own[index] - openings) * wall.thickness;
      switch (wall.role) {
        case WallRole.exterior:
          el += along;
          eo += openings;
          ev += volume;
        case WallRole.bearing:
          bl += along;
          bo += openings;
          bv += volume;
        default:
          pl += along;
          po += openings;
          pv += volume;
      }
    }
  }
  return WallTakeoff(
      exteriorLength: el / math.max(1, doc.floors.length),
      bearingLength: bl,
      partitionLength: pl,
      exteriorOpenings: eo,
      bearingOpenings: bo,
      partitionOpenings: po,
      exteriorVolume: ev,
      bearingVolume: bv,
      partitionVolume: pv,
      exteriorGross: gross,
      height: height);
}

/// Thickness of the load-bearing layers of the outside wall, mm: the block
/// and concrete layers of the build-up, or the wall as drawn without them.
double structuralThickness(HouseDocument doc) {
  final layers = doc.extras.wallLayers
      .where((l) =>
          l.material == LayerMaterial.block || l.material == LayerMaterial.conc)
      .fold(0, (s, l) => s + l.thickness);
  return (layers > 0 ? layers : doc.defaults.outerWallThickness).toDouble();
}

/// Height of the reinforced belt poured on top of each floor's walls and
/// of a lintel, and how far a lintel rests on the wall each side, mm.
const ringBeamHeight = 200;
const lintelHeight = 200;
const lintelBearing = 250;

/// Reinforced concrete inside the masonry, and the masonry of the gables or
/// the parapet.
class StructureTakeoff {
  const StructureTakeoff(
      {required this.beltExterior,
      required this.beltBearing,
      required this.beltExteriorVolume,
      required this.beltBearingVolume,
      required this.lintels,
      required this.lintelLength,
      required this.lintelVolume,
      this.outerDisplaced = 0,
      this.innerDisplaced = 0,
      this.displaced = const {},
      this.lintelByOpening = const {},
      this.laidOutside,
      this.laidInside,
      this.members = const MemberTakeoff([], [], {}),
      required this.gableArea});

  /// Length of the belt over outside and over inner load-bearing walls on
  /// all floors, mm, and its concrete, mm³.
  final double beltExterior;
  final double beltBearing;
  final double beltExteriorVolume;
  final double beltBearingVolume;
  double get beltLength => beltExterior + beltBearing;
  double get beltVolume => beltExteriorVolume + beltBearingVolume;

  /// Lintels over the openings: their number, total length (mm) and
  /// concrete (mm³).
  final int lintels;
  final double lintelLength;
  final double lintelVolume;

  /// Only masonry actually displaced below the belt, in mm³.
  final double outerDisplaced;
  final double innerDisplaced;

  /// The same by the wall the lintels are in.
  final Map<WallRef, double> displaced;

  /// Length of the lintel over each opening, mm, by the opening's id.
  final Map<String, double> lintelByOpening;

  /// Masonry of the outside and the inner walls among columns and beams,
  /// mm³, the gables apart; null when there are none and the walls are
  /// measured the plain way.
  final double? laidOutside;
  final double? laidInside;

  /// The columns and beams of the project.
  final MemberTakeoff members;

  /// Outside wall above the floors, mm²: under a gable roof, or the parapet
  /// of a flat one as the model draws it, from the roof slab up.
  final double gableArea;
}

final _structures = Expando<StructureTakeoff>('structureTakeoff');

/// [_structureTakeoff] of [doc], worked out once per document.
StructureTakeoff structureTakeoff(HouseDocument doc, DerivedHouse derived) =>
    _structures[doc] ??= _structureTakeoff(doc, derived);

StructureTakeoff _structureTakeoff(HouseDocument doc, DerivedHouse derived) {
  final spec = doc.extras.foundation;
  final outer = structuralThickness(doc);
  final belted = hasBelt(doc);
  final spanned = !doc.extras.structure.notNeeded.contains('lintel');
  final members = memberTakeoff(doc, derived);
  double? laidOutside;
  double? laidInside;
  var be = 0.0;
  var bb = 0.0;
  var bbv = 0.0;
  var n = 0;
  var ll = 0.0;
  var lv = 0.0;
  var outside = 0.0;
  var inside = 0.0;
  final displaced = <WallRef, double>{};
  final byOpening = <String, double>{};
  for (final (index, g) in derived.floors.indexed) {
    final roles = <WallRef, WallRole>{};
    final walls = wallsOf(g.base, spec);
    final own = ownShare(walls);
    for (final (i, wall) in walls.indexed) {
      roles[wall.segment.ref] = wall.role;
      if (members.walls[wall.segment.ref] case final laid?) {
        if (wall.role == WallRole.exterior) {
          laidOutside = (laidOutside ?? 0) + laid;
        } else {
          laidInside = (laidInside ?? 0) + laid;
        }
      }
      if (!belted) continue;
      final along = wall.segment.end.pos - wall.segment.start.pos.toDouble();
      if (wall.role == WallRole.exterior) {
        be += along;
      } else if (wall.role == WallRole.bearing) {
        bb += along;
        // Its bars run into the outside belt; its concrete stops there.
        bbv += along * own[i] * wall.thickness * ringBeamHeight;
      }
    }
    final byWall = <WallRef, List<OpeningPlacement>>{};
    for (final p in g.openings) {
      final ref = p.host?.ref;
      if (ref != null && p.status == 'ok') {
        (byWall[ref] ??= []).add(p);
      }
    }
    for (final p in g.openings) {
      final host = p.host;
      if (!spanned ||
          p.status != 'ok' ||
          host == null ||
          host.kind == 'temporary') {
        continue;
      }
      final length = p.opening.width + 2.0 * lintelBearing;
      // The lintel is also bought separately. Only deduct the clear
      // span, not the uncertain masonry overlap at its two bearings.
      final role = roles[host.ref];
      final belt = role == WallRole.partition || !belted ? 0 : ringBeamHeight;
      final floor = doc.floors[index];
      final attic = doc.roof.attic &&
          doc.floors.length > 1 &&
          index == doc.floors.length - 1;
      final height =
          attic && role == WallRole.exterior ? doc.roof.knee! : floor.height;
      final top = p.opening.sill + p.opening.height;
      // A transom can be above another opening. Stop at its sill,
      // conservatively over the full span, to avoid a second deduction.
      var roomAbove = height - belt - top;
      for (final other in byWall[host.ref]!) {
        if (other.opening.sill >= top &&
            other.start < p.end &&
            other.end > p.start) {
          roomAbove = math.min(roomAbove, other.opening.sill - top);
        }
      }
      final depth = roomAbove.clamp(0, lintelHeight).toDouble();
      final span = p.opening.width * depth;
      var gone = 0.0;
      if (role == WallRole.exterior) {
        gone = span * outer;
        outside += gone;
      } else if (!attic &&
          (role == WallRole.bearing || role == WallRole.partition)) {
        gone = span * host.thickness;
        inside += gone;
      }
      displaced[host.ref] = (displaced[host.ref] ?? 0) + gone;
      byOpening[p.opening.id] = length;
      n++;
      ll += length;
      lv += length *
          (host.kind == 'exterior' ? outer : host.thickness) *
          lintelHeight;
    }
  }
  var gable = 0.0;
  final roof = doc.roof;
  if (roof.type == RoofType.gable) {
    final span =
        (roof.ridgeDir == AxisDir.V ? doc.footprint.width : doc.footprint.depth)
            .toDouble();
    gable = span * span / 2 * math.tan(roof.pitchDeg! * math.pi / 180);
  } else if (roof.type == RoofType.flat) {
    // Its corners are on two walls and laid once, as on a floor.
    gable = math.max(0.0, outlineLength(derived.floors.last.base) - 4 * outer) *
        math.max(0, roof.parapetHeight! - doc.defaults.slabThickness);
  }
  // A tie column goes up through the belt and has that part of it.
  final (tiedOutside, tiedInside) =
      belted ? _tiedBelt(doc, derived, members) : (0.0, 0.0);
  return StructureTakeoff(
      beltExterior: be,
      beltBearing: bb,
      beltExteriorVolume: belted
          ? math.max(
              0.0,
              math.max(0.0, be - 4 * outer * derived.floors.length) *
                      outer *
                      ringBeamHeight -
                  tiedOutside)
          : 0,
      beltBearingVolume: math.max(0.0, bbv - tiedInside),
      laidOutside: laidOutside,
      laidInside: laidInside,
      members: members,
      lintels: n,
      lintelLength: ll,
      lintelVolume: lv,
      outerDisplaced: outside,
      innerDisplaced: inside,
      displaced: Map.unmodifiable(displaced),
      lintelByOpening: Map.unmodifiable(byOpening),
      gableArea: gable);
}

/// Belt that is inside columns, over outside walls and over inner ones, mm³.
(double, double) _tiedBelt(
    HouseDocument doc, DerivedHouse derived, MemberTakeoff members) {
  var outside = 0.0;
  var inside = 0.0;
  for (final (f, g) in derived.floors.indexed) {
    final here = [
      for (final m in members.members)
        if (m.floor == f) m.body
    ];
    if (here.isEmpty) continue;
    final top = wallHeight(doc, f);
    Solid belt(WallInfo w) {
      final (lo, hi) = masonryBand(doc, w);
      final (a, b) = (
        w.segment.start.pos.toDouble(),
        w.segment.end.pos.toDouble(),
      );
      return w.horizontal
          ? Solid(a, b, lo, hi, top - ringBeamHeight, top)
          : Solid(lo, hi, a, b, top - ringBeamHeight, top);
    }

    final walls = wallsOf(g.base, doc.extras.foundation);
    double met(WallRole role) => unionVolume([
          for (final w in walls)
            if (w.role == role)
              for (final m in here) belt(w).meet(m)
        ]);
    final outer = met(WallRole.exterior);
    outside += outer;
    inside += unionVolume([
          for (final w in walls)
            if (w.carriesLoad)
              for (final m in here) belt(w).meet(m)
        ]) -
        outer;
  }
  return (outside, inside);
}

/// A pitched roof measured for its timber and trim; lengths in metres,
/// the area in m².
class RoofTakeoff {
  const RoofTakeoff(
      {required this.area,
      required this.eaves,
      required this.ridge,
      required this.hips,
      this.valleys = 0,
      required this.verges,
      required this.slope});

  /// Slope area with the overhangs.
  final double area;

  /// Eaves, where the gutters hang; the ridge; the hips of a hip roof and
  /// the valleys where its wings meet; and the sloping edges at the gables.
  final double eaves;
  final double ridge;
  final double hips;
  final double valleys;
  final double verges;

  /// Length of one rafter from the ridge to the eaves.
  final double slope;
}

/// Null for a flat roof. Measured from the slopes themselves, so a house
/// that is not a rectangle is not counted as one.
RoofTakeoff? roofTakeoff(HouseDocument doc) {
  final shape = roofShape(doc);
  if (shape == null) return null;
  double m(RoofLine l) => shape.length(l) / 1000;
  return RoofTakeoff(
      area: shape.area / 1e6,
      eaves: m(RoofLine.eaves),
      ridge: m(RoofLine.ridge),
      hips: m(RoofLine.hip),
      valleys: m(RoofLine.valley),
      verges: m(RoofLine.verge),
      slope: shape.faces.fold(0.0, (s, f) => math.max(s, f.rise)) / 1000);
}

/// Masonry to lay, m³: the outside walls with the gables, and the inner
/// walls; the reinforced belts take the place of masonry.
({double exterior, double interior}) masonryVolumes(
    HouseDocument doc, WallTakeoff wt, StructureTakeoff st) {
  final net = math.max(0.0, wt.exteriorGross - wt.exteriorOpenings);
  if (st.laidOutside != null || st.laidInside != null) {
    return (
      exterior:
          ((st.laidOutside ?? 0) + st.gableArea * structuralThickness(doc)) /
              1e9,
      interior: (st.laidInside ?? 0) / 1e9
    );
  }
  return (
    exterior: math.max(
        0.0,
        ((net + st.gableArea) * structuralThickness(doc) -
                // The outline runs along the outer faces: each of a floor's
                // corners is on two walls and laid once.
                4 * math.pow(structuralThickness(doc), 2) * wt.height -
                st.beltExteriorVolume -
                st.outerDisplaced) /
            1e9),
    interior: math.max(
        0.0,
        (wt.bearingVolume +
                wt.partitionVolume -
                st.beltBearingVolume -
                st.innerDisplaced) /
            1e9)
  );
}

/// What one wall is laid of: its masonry, m³, from its own length, height,
/// openings, belt and lintels.
typedef WallMasonry = ({LaidWall wall, double masonry});

/// How much longer or shorter each outside wall of a floor is than drawn
/// from axis to axis, mm. Outside walls are drawn along their outer faces,
/// so the square of a corner is on two walls: the horizontal one has it.
/// At a corner turned inwards neither has it, and the horizontal one gets
/// it too.
Map<WallRef, double> outsideCorners(List<WallInfo> walls, double thickness) {
  final outer = [
    for (final w in walls)
      if (w.role == WallRole.exterior) w
  ];
  final out = <WallRef, double>{};
  void add(WallInfo w, double by) =>
      out[w.segment.ref] = (out[w.segment.ref] ?? 0) + by;
  for (final v in outer) {
    if (v.horizontal) continue;
    final (from, to) = (v.segment.start.pos, v.segment.end.pos);
    for (final h in outer) {
      if (!h.horizontal) continue;
      final y = h.segment.axis.pos;
      if (y != from && y != to) continue;
      final x = v.segment.axis.pos;
      if (h.segment.start.pos != x && h.segment.end.pos != x) continue;
      final middle = (h.rect.bottom + h.rect.top) / 2;
      if (middle > from && middle < to) {
        add(v, -thickness);
      } else {
        add(h, thickness);
      }
    }
  }
  return out;
}

/// The masonry of every outside or every inner wall, wall by wall. They add
/// up to [masonryVolumes], the gables apart: those stand over the walls.
List<WallMasonry> wallMasonry(HouseDocument doc, DerivedHouse derived,
    {required bool exterior}) {
  final done = _masonry[doc] ??= {};
  return done[exterior] ??=
      List.unmodifiable(_wallMasonry(doc, derived, exterior: exterior));
}

final _masonry = Expando<Map<bool, List<WallMasonry>>>('wallMasonry');

/// What tells one wall, opening or part of the house from every other in
/// the take-off.
String wallElement(WallRef r) => 'wall:${wallId(r)}';
String wallId(WallRef r) =>
    '${r.floorId}/${r.carrierId}/${r.startAxisId}/${r.endAxisId}';
String openingElement(String id) => 'opening:$id';

List<WallMasonry> _wallMasonry(HouseDocument doc, DerivedHouse derived,
    {required bool exterior}) {
  final st = structureTakeoff(doc, derived);
  final volumes = masonryVolumes(doc, wallTakeoff(doc, derived), st);
  final outer = structuralThickness(doc);
  final whole = exterior
      ? math.max(0.0, volumes.exterior - st.gableArea * outer / 1e9)
      : volumes.interior;
  final spec = doc.extras.foundation;
  final floors = [for (final g in derived.floors) wallsOf(g.base, spec)];
  final corners = [
    for (final f in floors)
      exterior ? outsideCorners(f, outer) : const <WallRef, double>{}
  ];
  final shares = [
    for (final f in floors)
      if (exterior)
        const <WallRef, double>{}
      else
        {
          for (final (i, s) in ownShare(f).indexed) f[i].segment.ref: s,
        }
  ];
  final out = <WallMasonry>[];
  for (final w in laidWallsOf(doc, derived, exterior: exterior)) {
    final ref = w.wall.segment.ref;
    if (st.members.walls[ref] case final laid?) {
      out.add((wall: w, masonry: laid / 1e9));
      continue;
    }
    final attic = doc.roof.attic &&
        doc.floors.length > 1 &&
        w.floor == doc.floors.length - 1;
    final thick = exterior ? outer : w.wall.thickness;
    final length = w.length + (corners[w.floor][ref] ?? 0);
    final face = exterior
        ? length * w.height
        : (!attic
                ? w.length * w.height
                : atticWallFace(
                    doc,
                    w.wall.horizontal,
                    w.wall.segment.axis.pos.toDouble(),
                    w.wall.segment.start.pos.toDouble(),
                    w.wall.segment.end.pos.toDouble(),
                    w.height)) *
            (shares[w.floor][ref] ?? 1);
    final belt = w.wall.carriesLoad
        ? (exterior ? length : w.length * (shares[w.floor][ref] ?? 1)) *
            ringBeamHeight *
            thick
        : 0.0;
    out.add((
      wall: w,
      masonry: math.max(
              0.0,
              math.max(0.0, face - w.openings) * thick -
                  belt -
                  (st.displaced[ref] ?? 0)) /
          1e9
    ));
  }
  // A wall shorter than its own corners cannot be less than nothing: what
  // that leaves over is spread, so that the walls stay the house.
  final sum = out.fold(0.0, (s, w) => s + w.masonry);
  if (sum <= 0 || (sum - whole).abs() <= 1e-9 * math.max(1, whole)) return out;
  return [
    for (final w in out) (wall: w.wall, masonry: w.masonry * whole / sum)
  ];
}

/// Clear height counted in a lived-in attic, mm: floor area under a lower
/// slope is shown apart, as building norms leave it out of the living area.
const atticLowHeight = 1500;

/// Clear height under the roof of a lived-in attic at plan point ([x],
/// [y]), mm: the knee wall, the rise of the slope, less the roof's own
/// depth. Null when the top floor is not an attic.
double? atticClearHeight(HouseDocument doc, double x, double y) {
  if (!doc.roof.attic || doc.floors.length < 2) return null;
  return doc.roof.knee! +
      roofRise(doc, x, y) -
      doc.defaults.slabThickness.toDouble();
}

/// How far in from the eaves the attic's clear height reaches
/// [atticLowHeight], mm; zero when the knee walls are tall enough.
double atticLowDepth(HouseDocument doc) {
  if (!doc.roof.attic) return 0;
  final slope = math.tan(doc.roof.pitchDeg! * math.pi / 180);
  final need =
      atticLowHeight + doc.defaults.slabThickness - doc.roof.knee!.toDouble();
  return need <= 0 || slope <= 0 ? 0 : need / slope;
}

/// The strips of the attic's floor where the clear height is under
/// [atticLowHeight]: along both eaves of a gable roof, all round each wing
/// of a hip roof. Empty when the top floor is not an attic.
List<PlanRect> atticLowZones(HouseDocument doc) {
  final u = atticLowDepth(doc);
  if (u <= 0 || doc.floors.length < 2) return const [];
  final w = doc.footprint.width.toDouble();
  final d = doc.footprint.depth.toDouble();
  List<PlanRect> frame(PlanRect r, {bool across = true, bool along = true}) {
    final a = math.min(u, (r.right - r.left) / 2);
    final b = math.min(u, (r.top - r.bottom) / 2);
    return [
      if (along) ...[
        PlanRect(r.left, r.bottom, r.left + a, r.top),
        PlanRect(r.right - a, r.bottom, r.right, r.top),
      ],
      if (across) ...[
        PlanRect(r.left, r.bottom, r.right, r.bottom + b),
        PlanRect(r.left, r.top - b, r.right, r.top),
      ],
    ];
  }

  if (doc.roof.type == RoofType.gable) {
    final v = doc.roof.ridgeDir == AxisDir.V;
    return frame(PlanRect(0, 0, w, d), across: !v, along: v);
  }
  return [for (final wing in roofWings(doc)) ...frame(wing)];
}

/// Floor area of [rects] (a room's clear rectangles) where the attic's
/// clear height is under [atticLowHeight], mm²; zero off an attic.
double atticLowArea(HouseDocument doc, List<PlanRect> rects) {
  if (!doc.roof.attic) return 0;
  const step = 100.0;
  var low = 0.0;
  for (final r in rects) {
    for (var x = r.left + step / 2; x < r.right; x += step) {
      final dx = math.min(step, r.right - (x - step / 2));
      for (var y = r.bottom + step / 2; y < r.top; y += step) {
        final dy = math.min(step, r.top - (y - step / 2));
        if ((atticClearHeight(doc, x, y) ?? double.infinity) < atticLowHeight) {
          low += dx * dy;
        }
      }
    }
  }
  return low;
}

/// Area of a wall's face in a lived-in attic from [z0] up, mm²: the run
/// [u0]–[u1] along the wall at [c] across it, its top following the roof
/// and stopping at [cap] (the attic's height for an inside wall).
double atticWallFace(HouseDocument doc, bool horizontal, double c, double u0,
    double u1, double cap) {
  const n = 32;
  final step = (u1 - u0) / n;
  var area = 0.0;
  for (var k = 0; k < n; k++) {
    final u = u0 + (k + 0.5) * step;
    final h =
        doc.roof.knee! + roofRise(doc, horizontal ? u : c, horizontal ? c : u);
    area += math.min(cap, h) * step;
  }
  return area;
}

/// The basement's outer edge clipped to the footprint, or null when there
/// is none or what is left is too small to be one.
PlanRect? basementRect(HouseDocument doc) {
  final b = doc.extras.basement;
  if (b == null) return null;
  final r = PlanRect(
      math.max(0, b.x0).toDouble(),
      math.max(0, b.y0).toDouble(),
      math.min(doc.footprint.width, b.x1).toDouble(),
      math.min(doc.footprint.depth, b.y1).toDouble());
  if (r.right - r.left < BasementSpec.minSide ||
      r.top - r.bottom < BasementSpec.minSide) {
    return null;
  }
  return r;
}

/// Quantities of a basement: monolithic concrete walls and floor on a
/// gravel bed, waterproofed (and insulated if chosen) outside, in a pit
/// with [working] room around it. Lengths in mm, areas mm², volumes mm³.
class BasementTakeoff {
  const BasementTakeoff({
    required this.rect,
    required this.top,
    required this.floorTop,
    required this.digDepth,
    required this.excavation,
    required this.cushion,
    required this.concrete,
    required this.rebarKg,
    required this.formwork,
    required this.xps,
    required this.waterproofing,
    required this.floorArea,
  });
  static const working = 600;
  static const rebarPerM3 = 80.0;

  final PlanRect rect;

  /// Heights of its ceiling (the ground floor slab's underside) and of its
  /// finished floor, mm from the top of the ground floor slab.
  final double top;
  final double floorTop;

  /// How deep the pit goes below the ground.
  final double digDepth;
  final double excavation;
  final double cushion;
  final double concrete;
  final double rebarKg;
  final double formwork;
  final double xps;
  final double waterproofing;

  /// Clear floor area inside its walls.
  final double floorArea;
}

BasementTakeoff? basementTakeoff(HouseDocument doc) {
  final r = basementRect(doc);
  if (r == null) return null;
  final b = doc.extras.basement!;
  const t = BasementSpec.wall;
  const fl = BasementSpec.floor;
  final h = b.height.toDouble();
  final w = r.right - r.left;
  final d = r.top - r.bottom;
  final outerA = w * d;
  final innerA = (w - 2 * t) * (d - 2 * t);
  final outerP = 2 * (w + d);
  final innerP = 2 * (w + d - 4 * t);
  final top = -doc.defaults.slabThickness.toDouble();
  final floorTop = top - h;
  final dig = math.max(
      0.0,
      h +
          doc.defaults.slabThickness +
          fl +
          BasementSpec.bed -
          doc.extras.foundation.plinth);
  final concrete = (outerA - innerA) * h + outerA * fl;
  final outside = outerP * (h + fl);
  return BasementTakeoff(
      rect: r,
      top: top,
      floorTop: floorTop,
      digDepth: dig,
      excavation: (w + 2 * BasementTakeoff.working) *
          (d + 2 * BasementTakeoff.working) *
          dig,
      cushion: outerA * BasementSpec.bed,
      concrete: concrete,
      rebarKg: concrete / 1e9 * BasementTakeoff.rebarPerM3,
      formwork: (outerP + innerP) * h + outerP * fl,
      xps: b.insulated ? outside : 0,
      waterproofing: outside + outerA,
      floorArea: innerA);
}

/// Length of [side] of the footprint, mm.
int sideLength(HouseDocument doc, HouseSide side) =>
    side == HouseSide.front || side == HouseSide.back
        ? doc.footprint.width
        : doc.footprint.depth;

/// Where [b] lies on the plan, kept to the length of its side; null when
/// nothing of it is left there.
PlanRect? balconyRect(HouseDocument doc, Balcony b) {
  final w = doc.footprint.width.toDouble();
  final d = doc.footprint.depth.toDouble();
  final a0 = math.max(0, b.offset).toDouble();
  final a1 = math.min(sideLength(doc, b.side), b.offset + b.length).toDouble();
  if (a1 - a0 < Balcony.minLength / 2) return null;
  final t = b.depth.toDouble();
  return switch (b.side) {
    HouseSide.front => PlanRect(a0, -t, a1, 0),
    HouseSide.back => PlanRect(a0, d, a1, d + t),
    HouseSide.left => PlanRect(-t, a0, 0, a1),
    HouseSide.right => PlanRect(w, a0, w + t, a1),
  };
}

/// The level of the floor [floorId] over the top of the ground floor slab,
/// mm; null for a floor that is not there.
double? floorLevel(HouseDocument doc, String floorId) {
  var z = 0.0;
  for (final f in doc.floors) {
    if (f.id == floorId) return z;
    z += f.height;
  }
  return null;
}

/// The three open edges of a balcony, as (x0, y0, x1, y1) in mm.
List<(double, double, double, double)> balconyEdges(Balcony b, PlanRect r) =>
    switch (b.side) {
      HouseSide.front => [
          (r.left, r.bottom, r.right, r.bottom),
          (r.left, r.bottom, r.left, r.top),
          (r.right, r.bottom, r.right, r.top),
        ],
      HouseSide.back => [
          (r.left, r.top, r.right, r.top),
          (r.left, r.bottom, r.left, r.top),
          (r.right, r.bottom, r.right, r.top),
        ],
      HouseSide.left => [
          (r.left, r.bottom, r.left, r.top),
          (r.left, r.bottom, r.right, r.bottom),
          (r.left, r.top, r.right, r.top),
        ],
      HouseSide.right => [
          (r.right, r.bottom, r.right, r.top),
          (r.left, r.bottom, r.right, r.bottom),
          (r.left, r.top, r.right, r.top),
        ],
    };

/// Balconies and canopies of a design: slab area of the balconies (mm²),
/// railing along their open edges (mm), canopy roof area (mm²) and the
/// posts that carry the canopies.
({double slab, double railing, double canopy, int posts}) balconyTakeoff(
    HouseDocument doc) {
  var slab = 0.0;
  var railing = 0.0;
  var canopy = 0.0;
  var posts = 0;
  for (final b in doc.extras.balconies) {
    final r = balconyRect(doc, b);
    if (r == null || floorLevel(doc, b.floorId) == null) continue;
    if (b.kind == BalconyKind.balcony) {
      slab += r.area;
      for (final (x0, y0, x1, y1) in balconyEdges(b, r)) {
        railing += (x1 - x0).abs() + (y1 - y0).abs();
      }
    } else {
      canopy += r.area;
      posts += 2;
    }
  }
  return (slab: slab, railing: railing, canopy: canopy, posts: posts);
}

/// The balconies (or canopies) of the floor [floorId] with where they lie.
List<(Balcony, PlanRect)> balconiesOn(HouseDocument doc, String floorId) => [
      for (final b in doc.extras.balconies)
        if (b.floorId == floorId)
          if (balconyRect(doc, b) case final r?) (b, r)
    ];

/// Whether [p], in the outside wall of floor [g], opens onto balcony [b],
/// which lies at [r]: at least a part of it, or [whole]ly.
bool opensOnto(HouseDocument doc, DerivedFloor g, OpeningPlacement p, Balcony b,
    PlanRect r,
    {bool whole = false}) {
  final front = b.side == HouseSide.front || b.side == HouseSide.back;
  final edge = switch (b.side) {
    HouseSide.front || HouseSide.left => 0.0,
    HouseSide.back => doc.footprint.depth.toDouble(),
    HouseSide.right => doc.footprint.width.toDouble(),
  };
  final k = g.base.wallSegments.indexWhere((s) => s.ref == p.host?.ref);
  if (k < 0) return false;
  final w = g.base.wallRects[k];
  final near = front
      ? (w.bottom - edge).abs() < 1000 || (w.top - edge).abs() < 1000
      : (w.left - edge).abs() < 1000 || (w.right - edge).abs() < 1000;
  final horizontal = g.base.wallSegments[k].axis.dir == AxisDir.H;
  final a0 = front ? r.left : r.bottom;
  final a1 = front ? r.right : r.top;
  return near &&
      horizontal == front &&
      (whole ? p.start >= a0 && p.end <= a1 : p.end > a0 && p.start < a1);
}

/// Where a pitched roof starts, mm over the top of the ground floor slab:
/// the top of the walls, or of the knee walls of a lived-in attic.
double roofSpring(HouseDocument doc) {
  final total = doc.floors.fold(0.0, (s, f) => s + f.height);
  return doc.roof.attic && doc.floors.length > 1
      ? total - doc.floors.last.height + doc.roof.knee!
      : total;
}

/// How high a chimney at plan point ([x], [y]) must reach, mm over the top
/// of the ground floor slab, by the usual rule for pitched roofs: 0.5 m
/// over the ridge within 1.5 m of it, up to the ridge within 3 m, and no
/// lower than a line 10° down from the ridge further out; never less than
/// 0.5 m over the roof it comes through. Over a flat roof, 1 m over the
/// roof and 0.3 m over the parapet.
double chimneyTop(HouseDocument doc, double x, double y) {
  final roof = doc.roof;
  final base = roofSpring(doc);
  if (!roof.pitched) {
    return base + math.max(1000.0, (roof.parapetHeight ?? 0) + 300.0);
  }
  final slope = math.tan(roof.pitchDeg! * math.pi / 180);
  final here = roofRise(doc, x, y);
  double ridge;
  if (roof.type == RoofType.gable) {
    final span = roof.ridgeDir == AxisDir.V
        ? doc.footprint.width.toDouble()
        : doc.footprint.depth.toDouble();
    ridge = span / 2 * slope;
  } else {
    ridge = here;
    for (final w in roofWings(doc)) {
      if (x < w.left || x > w.right || y < w.bottom || y > w.top) continue;
      ridge = math.max(
          ridge, math.min(w.right - w.left, w.top - w.bottom) / 2 * slope);
    }
  }
  final away = slope <= 0 ? 0.0 : (ridge - here) / slope;
  final ridgeTop = base + ridge;
  final rule = away <= 1500
      ? ridgeTop + 500
      : away <= 3000
          ? ridgeTop
          : ridgeTop - away * math.tan(10 * math.pi / 180);
  return math.max(rule, base + here + 500);
}

/// Bricks in a metre of a 510 × 510 brick chimney stack and its mortar,
/// m³; the bricks, fire bricks and the cast iron kit (doors, grate,
/// plate) of a brick stove and of a fireplace.
const chimneyBricksPerM = 67.0;
const chimneyMortarPerM = 0.03;
const stoveBricks = {StoveKind.stove: 650, StoveKind.fireplace: 420};
const stoveFireBricks = {StoveKind.stove: 110, StoveKind.fireplace: 150};

/// Chimney lengths of each kind (mm, from the ground floor up), and the
/// stoves and fireplaces at their feet.
({double brick, double steel, int stoves, int fireplaces, int count})
    chimneyTakeoff(HouseDocument doc) {
  var brick = 0.0;
  var steel = 0.0;
  var stoves = 0;
  var fireplaces = 0;
  for (final c in doc.extras.chimneys) {
    final h = chimneyTop(doc, c.x.toDouble(), c.y.toDouble());
    c.kind == ChimneyKind.brick ? brick += h : steel += h;
    if (c.stove == StoveKind.stove) stoves++;
    if (c.stove == StoveKind.fireplace) fireplaces++;
  }
  return (
    brick: brick,
    steel: steel,
    stoves: stoves,
    fireplaces: fireplaces,
    count: doc.extras.chimneys.length
  );
}
