import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/structure_members.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// A wall course by course: whole blocks, cut ones and the courses doors,
/// windows, lintels and the belt break. The layout shows the mason how to
/// start and counts the cuts; an offcut long enough goes back into the same
/// wall. What the house buys is counted from the masonry itself plus the
/// allowance for breakage, never from both. Pure Dart; millimetres.

/// One block as laid: from [u] along the wall, [length] long.
class LaidBlock {
  const LaidBlock(this.u, this.length, {required this.whole});
  final double u;
  final double length;
  final bool whole;
}

class Course {
  const Course(this.z, this.height, this.blocks);

  /// Its bottom over the floor, and its own height: the top course is cut
  /// down to what is left under the belt.
  final double z;
  final double height;
  final List<LaidBlock> blocks;
}

class RunLayout {
  const RunLayout(this.blocks, this.whole, this.remainder, this.endPiece);
  final List<LaidBlock> blocks;

  /// Whole blocks that go in, what they and their joints leave of the run,
  /// and the block cut to close it.
  final int whole;
  final double remainder;
  final double endPiece;

  /// Length whole blocks and the joints between them take.
  double covered(double run) => run - remainder;
}

/// Blocks along one run of [length] with [joint] between them and none at
/// the ends. [offset] is how much of the first block is cut off, to break
/// the joints of the course below.
RunLayout layRun(double length, double block, double joint,
    {double from = 0, double offset = 0, double shortest = 0}) {
  final out = <LaidBlock>[];
  var u = 0.0;
  var whole = 0;
  final head = offset > 0 && block - offset > 0 ? block - offset : 0.0;
  if (head > 0 && head >= shortest && head + joint < length) {
    out.add(LaidBlock(from, head, whole: false));
    u = head + joint;
  }
  while (u + block <= length + 0.01) {
    out.add(LaidBlock(from + u, block, whole: true));
    whole++;
    u += block + joint;
  }
  // [u] is past the joint after the last block.
  final used = out.isEmpty ? 0.0 : u - joint;
  final remainder = math.max(0.0, length - used);
  final end = out.isEmpty ? length : math.max(0.0, remainder - joint);
  if (end > 0.01) out.add(LaidBlock(from + length - end, end, whole: false));
  return RunLayout(List.unmodifiable(out), whole, remainder, end);
}

/// Area of [rects] on a wall's face, each part counted once: a lintel over
/// a window that reaches into it is taken off once.
double facesCovered(List<PlanRect> rects) => unionArea(rects);

/// What blocks to buy for [net] pieces: the allowance on top, then whole
/// pallets when the supplier sells no less.
Purchase buyBlocks(double net, BlockSpec b) =>
    buy(ceilWhole(net * (100 + b.spare) / 100).toDouble(),
        pack: b.wholePallets ? b.pallet.toDouble() : null);

/// Blocks of [b] in a cubic metre of a wall [thickness] thick with its
/// joints, and one block's own volume, m³. An aerated block is as wide as
/// the wall.
double blocksPerM3(BlockSpec b, double thickness) {
  if (b.width == 0) {
    return 1e9 / ((b.length + b.joint) * (b.height + b.joint) * thickness);
  }
  return 1e9 /
      ((b.length + b.joint) * (b.width + b.joint) * (b.height + b.joint));
}

double blockVolume(BlockSpec b, double thickness) =>
    b.length * b.height * (b.width == 0 ? thickness : b.width) / 1e9;

bool _usualGeometry(MasonryUnit unit, BlockSpec b) {
  final usual = BlockSpec.usual(unit);
  return b.length == usual.length &&
      b.width == usual.width &&
      b.height == usual.height &&
      b.joint == usual.joint;
}

/// Pieces and mortar in a cubic metre of wall: the usual figures for the
/// usual brick, worked out from its size for any other.
double piecesPerM3(MasonryUnit unit, BlockSpec b, double thickness) =>
    _usualGeometry(unit, b) && unitsPerM3.containsKey(unit)
        ? unitsPerM3[unit]!
        : blocksPerM3(b, thickness);
double mortarIn(MasonryUnit unit, BlockSpec b, double thickness) =>
    onGlue(unit, b)
        ? 0
        : _usualGeometry(unit, b) && mortarPerM3.containsKey(unit)
            ? mortarPerM3[unit]!
            : math.max(
                0, 1 - blocksPerM3(b, thickness) * blockVolume(b, thickness));

/// Whether [unit] is laid on glue in a thin joint rather than on mortar.
bool onGlue(MasonryUnit unit, BlockSpec b) =>
    unit == MasonryUnit.aerated || b.joint <= thinJoint;

/// Its size as written on the list.
String blockSize(BlockSpec b, double thickness) => b.width == 0
    ? '${b.length}×${b.height}×${thickness.round()}'
    : '${b.length}×${b.width}×${b.height}';

class WallLayout {
  const WallLayout(
      {required this.spec,
      required this.length,
      required this.height,
      required this.courses,
      required this.leaves,
      required this.mothers,
      required this.shortest});
  final BlockSpec spec;
  final double length;
  final double height;
  final List<Course> courses;

  /// Blocks side by side through the wall.
  final int leaves;

  /// Whole blocks the wall takes, those cut included, with offcuts used
  /// again where they fit.
  final int mothers;
  final double shortest;
  int get whole => courses.fold(
      0, (s, c) => s + c.blocks.where((b) => b.whole && _full(c)).length);
  int get cut => courses.fold(
      0, (s, c) => s + c.blocks.where((b) => !b.whole || !_full(c)).length);
  bool _full(Course c) => c.height >= spec.height - 0.01;
}

/// Lays a wall [length] × [height] with [gaps] (openings with what stands
/// in the masonry over them) left out.
WallLayout layWall(double length, double height, List<PlanRect> gaps,
    BlockSpec b, double thickness,
    {bool keepCourses = true}) {
  final block = b.length.toDouble();
  final joint = b.joint.toDouble();
  final shortest = math.min(100.0, block / 4);
  final leaves = b.width == 0
      ? 1
      : math.max(1, ((thickness + joint) / (b.width + joint)).round());
  final courses = <Course>[];
  final offcuts = <double>[];
  var mothers = 0;
  // Most courses are broken by the same gaps as the one below; their runs
  // and, for the list, how those are laid are worked out once.
  var broken = const <PlanRect>[];
  var runs = <(double, double)>[if (length > 0.01) (0.0, length)];
  var even = <RunLayout>[];
  var odd = <RunLayout>[];
  for (var z = 0.0, i = 0; z < height - 1; z += b.height + joint, i++) {
    final h = math.min(b.height.toDouble(), height - z);
    // A partial-height notch still consumes a block. Only a void
    // spanning the course can remove a run of whole blocks.
    final here = [
      for (final g in gaps)
        if (g.bottom <= z + 0.01 && g.top >= z + h - 0.01) g
    ];
    if (!_sameGaps(here, broken)) {
      broken = here;
      runs = _runsBetween(here, length);
      even = [];
      odd = [];
    }
    final laid = <LaidBlock>[];
    final offset = i.isOdd ? block / 2 : 0.0;
    if (keepCourses) {
      for (final (a, e) in runs) {
        laid.addAll(layRun(e - a, block, joint,
                from: a, offset: offset, shortest: shortest)
            .blocks);
      }
    } else {
      final known = i.isOdd ? odd : even;
      if (known.isEmpty) {
        for (final (a, e) in runs) {
          known.add(
              layRun(e - a, block, joint, offset: offset, shortest: shortest));
        }
      }
      for (final run in known) {
        mothers += run.whole;
        if (run.blocks.isEmpty) continue;
        final first = run.blocks.first;
        final last = run.blocks.last;
        if (!first.whole) laid.add(first);
        if (!last.whole && !identical(first, last)) laid.add(last);
      }
    }
    if (keepCourses) courses.add(Course(z, h, List.unmodifiable(laid)));
    for (final p in laid) {
      if (p.whole) {
        mothers++;
        continue;
      }
      // The shortest offcut that does, else a new block.
      var best = -1;
      for (final (j, o) in offcuts.indexed) {
        if (o >= p.length && (best < 0 || o < offcuts[best])) best = j;
      }
      final from = best >= 0 ? offcuts.removeAt(best) : block;
      if (best < 0) mothers++;
      final left = from - p.length;
      if (left >= shortest) offcuts.add(left);
    }
  }
  return WallLayout(
      spec: b,
      length: length,
      height: height,
      courses: List.unmodifiable(courses),
      leaves: leaves,
      mothers: mothers * leaves,
      shortest: shortest);
}

bool _sameGaps(List<PlanRect> a, List<PlanRect> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!identical(a[i], b[i])) return false;
  }
  return true;
}

/// What [gaps] leave of a course [length] long.
List<(double, double)> _runsBetween(List<PlanRect> gaps, double length) {
  double limit(double x) => x.clamp(0.0, length);
  final cuts = [for (final g in gaps) (limit(g.left), limit(g.right))]
    ..sort((a, b) => a.$1.compareTo(b.$1));
  final runs = <(double, double)>[];
  var at = 0.0;
  for (final (l, r) in cuts) {
    if (l > at + 0.01) runs.add((at, math.min(l, length)));
    at = math.max(at, r);
  }
  if (at < length - 0.01) runs.add((at, length));
  return runs;
}

/// The layout of the wall [ref], outside or inner; null when it is not
/// laid from blocks.
WallLayout? wallLayout(HouseDocument doc, DerivedHouse derived, WallRef ref) {
  for (final outside in [true, false]) {
    for (final w in laidWallsOf(doc, derived, exterior: outside)) {
      if (w.wall.segment.ref != ref) continue;
      return layoutForWall(doc, derived, w);
    }
  }
  return null;
}

/// Whole blocks the wall [w] takes, as [layoutForWall] lays it. Kept with
/// the walls of its floor: a wall moved upstairs, or a new price, leaves
/// the blocks downstairs as they were counted.
int blocksOfWall(
    HouseDocument doc, DerivedHouse derived, LaidWall w, List<WallInfo> walls) {
  int count() =>
      layoutForWall(doc, derived, w, keepCourses: false, neighbours: walls)
          .mothers;
  // Columns and beams cross floors, so a house with them is counted anew.
  if (memberTakeoff(doc, derived).members.isNotEmpty) return count();
  final ref = w.wall.segment.ref;
  final outside = w.wall.role == WallRole.exterior;
  final from = (
    openings: derived.floors[w.floor].openings,
    height: w.height,
    block: doc.extras.cost.wallProduct(wallId(ref), outside: outside).block,
    outer: outside ? structuralThickness(doc) : 0.0,
    belt: hasBelt(doc),
    spanned: !doc.extras.structure.notNeeded.contains('lintel')
  );
  final kept = _blocks[walls] ??= {};
  final last = kept[ref];
  if (last != null && last.$1 == from) return last.$2;
  final n = count();
  kept[ref] = (from, n);
  return n;
}

/// What the blocks of a wall depend on besides the walls of its floor.
typedef _LaidFrom = ({
  List<OpeningPlacement> openings,
  double height,
  BlockSpec block,
  double outer,
  bool belt,
  bool spanned
});
final _blocks = Expando<Map<WallRef, (_LaidFrom, int)>>('blocksOfWall');

/// Shared by the drawing and the shopping list. At an outside corner
/// horizontal walls run through. At a junction the stronger wall wins.
WallLayout layoutForWall(HouseDocument doc, DerivedHouse derived, LaidWall w,
    {bool keepCourses = true, List<WallInfo>? neighbours}) {
  final wall = w.wall;
  final outside = wall.role == WallRole.exterior;
  final spec = doc.extras.cost;
  final block =
      spec.wallProduct(wallId(wall.segment.ref), outside: outside).block;
  final belt =
      wall.carriesLoad && hasBelt(doc) ? ringBeamHeight.toDouble() : 0.0;
  final spanned = !doc.extras.structure.notNeeded.contains('lintel');
  final height = math.max(0.0, w.height - belt);
  final start = wall.segment.start.pos.toDouble();
  final thickness = outside ? structuralThickness(doc) : wall.thickness;
  final floor = derived.floors[w.floor];
  final gaps = <PlanRect>[];
  final walls = neighbours ?? wallsOf(floor.base, doc.extras.foundation);
  final index = walls.indexWhere((x) => x.segment.ref == wall.segment.ref);
  for (final (j, other) in walls.indexed) {
    if (other.horizontal == wall.horizontal ||
        other.role == WallRole.temporary) {
      continue;
    }
    final first = outside
        ? !wall.horizontal && other.role == WallRole.exterior
        : other.role.index < wall.role.index ||
            (other.role == wall.role &&
                (other.thickness > wall.thickness ||
                    (other.thickness == wall.thickness && j < index)));
    if (!first) continue;
    final r = other.rect;
    final axis = wall.segment.axis.pos;
    if (wall.horizontal
        ? axis < r.left || axis > r.right
        : axis < r.bottom || axis > r.top) {
      continue;
    }
    var left = (wall.horizontal ? r.left : r.bottom) - start;
    var right = (wall.horizontal ? r.right : r.top) - start;
    if (right <= 0 || left >= w.length) continue;
    if (outside) {
      if (left <= 0) right = thickness;
      if (right >= w.length) left = w.length - thickness;
    }
    gaps.add(PlanRect(left, 0, right, height));
  }
  for (final p in floor.openings) {
    if (p.status != 'ok' || p.host?.ref != wall.segment.ref) continue;
    final o = p.opening;
    final top = (o.sill + o.height).toDouble();
    final cap = spanned ? math.min(height, top + lintelHeight) : top;
    gaps.add(PlanRect(p.start - start, o.sill.toDouble(), p.end - start, cap));
    if (cap > top) {
      gaps.add(PlanRect(math.max(0, p.start - start - lintelBearing), top,
          math.min(w.length, p.end - start + lintelBearing), cap));
    }
  }
  // A column or beam as thick as most of the wall breaks the courses; one
  // that only bites into it is cut round, and takes no whole block away.
  for (final m in memberTakeoff(doc, derived).members) {
    if (m.floor != w.floor) continue;
    final (lo, hi) = masonryBand(doc, wall);
    final b = m.body;
    final (a0, a1) = wall.horizontal ? (b.y0, b.y1) : (b.x0, b.x1);
    if (math.min(a1, hi) - math.max(a0, lo) < (hi - lo) / 2) continue;
    final (l0, l1) = wall.horizontal ? (b.x0, b.x1) : (b.y0, b.y1);
    final left = math.max(0.0, l0 - start);
    final right = math.min(w.length, l1 - start);
    if (right <= left || b.z0 >= height) continue;
    gaps.add(PlanRect(left, b.z0, right, math.min(height, b.z1)));
  }
  return layWall(w.length, height, gaps, block, thickness,
      keepCourses: keepCourses);
}
