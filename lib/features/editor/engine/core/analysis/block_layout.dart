import 'dart:math' as math;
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

/// Pieces and mortar in a cubic metre of wall: the usual figures for the
/// usual brick, worked out from its size for any other.
double piecesPerM3(MasonryUnit unit, BlockSpec b, double thickness) =>
    b == BlockSpec.usual(unit) && unit != MasonryUnit.aerated
        ? unitsPerM3[unit]!
        : blocksPerM3(b, thickness);
double mortarIn(MasonryUnit unit, BlockSpec b, double thickness) =>
    unit == MasonryUnit.aerated
        ? 0
        : b == BlockSpec.usual(unit)
            ? mortarPerM3[unit]!
            : math.max(
                0, 1 - blocksPerM3(b, thickness) * blockVolume(b, thickness));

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
    BlockSpec b, double thickness) {
  final block = b.length.toDouble();
  final joint = b.joint.toDouble();
  final shortest = math.min(100.0, block / 4);
  final leaves = b.width == 0
      ? 1
      : math.max(1, ((thickness + joint) / (b.width + joint)).round());
  final courses = <Course>[];
  final offcuts = <double>[];
  var mothers = 0;
  for (var z = 0.0, i = 0; z < height - 1; z += b.height + joint, i++) {
    final h = math.min(b.height.toDouble(), height - z);
    // Where the course is broken: any gap it touches.
    final cuts = [
      for (final g in gaps)
        if (g.bottom < z + h - 0.01 && g.top > z + 0.01) (g.left, g.right)
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final runs = <(double, double)>[];
    var at = 0.0;
    for (final (l, r) in cuts) {
      if (l > at + 0.01) runs.add((at, math.min(l, length)));
      at = math.max(at, r);
    }
    if (at < length - 0.01) runs.add((at, length));
    final laid = <LaidBlock>[];
    for (final (a, e) in runs) {
      laid.addAll(layRun(e - a, block, joint,
              from: a, offset: i.isOdd ? block / 2 : 0, shortest: shortest)
          .blocks);
    }
    courses.add(Course(z, h, List.unmodifiable(laid)));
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

/// The layout of the wall [ref], outside or inner; null when it is not
/// laid from blocks.
WallLayout? wallLayout(HouseDocument doc, DerivedHouse derived, WallRef ref) {
  for (final outside in [true, false]) {
    for (final w in laidWallsOf(doc, derived, exterior: outside)) {
      if (w.wall.segment.ref != ref) continue;
      final spec = doc.extras.cost;
      final unit = outside ? spec.outerUnit : spec.innerUnit;
      final belt = outside || w.wall.role == WallRole.bearing
          ? ringBeamHeight.toDouble()
          : 0.0;
      final height = math.max(0.0, w.height - belt);
      final start = w.wall.segment.start.pos.toDouble();
      final gaps = <PlanRect>[];
      for (final p in derived.floors[w.floor].openings) {
        if (p.status != 'ok' || p.host?.ref != ref) continue;
        final o = p.opening;
        final top = (o.sill + o.height).toDouble();
        gaps
          ..add(
              PlanRect(p.start - start, o.sill.toDouble(), p.end - start, top))
          // The lintel rests on the wall on both sides.
          ..add(PlanRect(
              math.max(0, p.start - start - lintelBearing),
              top,
              math.min(w.length, p.end - start + lintelBearing),
              math.min(height, top + lintelHeight)));
      }
      return layWall(w.length, height, gaps, spec.details.block(unit),
          outside ? structuralThickness(doc) : w.wall.thickness);
    }
  }
  return null;
}
