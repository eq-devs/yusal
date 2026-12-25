import 'dart:math' as math;

import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// Editing checks need 2D hosts and opening bounds, not a full 3D mesh.
List<OpeningPlacement> documentOpenings(HouseDocument doc, {String? floorId}) =>
    [
      for (final floor
          in doc.floors.where((f) => floorId == null || f.id == floorId))
        ...deriveOpenings(doc, deriveFloorBase(doc, floor.id), floor.id),
    ];

/// The least clear distance from the door or window [p] to the face of a
/// wall that crosses its own, on its start side and on its end side; below
/// zero when it runs into one, null on a side no wall crosses.
({double? before, double? after}) cornerGaps(
    FloorBase base, OpeningPlacement p) {
  final host = p.host;
  if (host == null) return (before: null, after: null);
  final h = p.axis.dir == AxisDir.H;
  final cross = p.axis.pos.toDouble();
  final mid = (p.start + p.end) / 2;
  double? before;
  double? after;
  for (final r in base.wallRects) {
    final (lo, hi) = h ? (r.left, r.right) : (r.bottom, r.top);
    final (clo, chi) = h ? (r.bottom, r.top) : (r.left, r.right);
    // A wall across this one: it reaches the host wall's band, and is
    // thinner along it than across (the host wall's own rectangles are not).
    if (clo > cross + host.thickness + 1 || chi < cross - host.thickness - 1) {
      continue;
    }
    if (hi - lo >= chi - clo) continue;
    if ((lo + hi) / 2 < mid) {
      final g = p.start - hi;
      before = before == null ? g : math.min(before, g);
    } else {
      final g = lo - p.end;
      after = after == null ? g : math.min(after, g);
    }
  }
  return (before: before, after: after);
}

/// The smaller of [cornerGaps]; null when no wall crosses the opening's.
double? cornerGap(FloorBase base, OpeningPlacement p) {
  final (:before, :after) = cornerGaps(base, p);
  if (before == null) return after;
  if (after == null) return before;
  return math.min(before, after);
}
