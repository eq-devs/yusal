import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// Where a part of the estimate stands on the plans, and which part a wall
/// or an opening goes into: the way from a sum to the drawing and back.
/// Pure Dart.

/// Where one wall stands: its floor and its body; null when the design has
/// no such wall any more.
({String floorId, PlanRect rect})? wallPlace(
    DerivedHouse derived, WallRef ref) {
  for (final f in derived.floors) {
    if (f.base.axes.floorId != ref.floorId) continue;
    final i = f.base.wallSegments.indexWhere((w) => w.ref == ref);
    return i < 0 ? null : (floorId: ref.floorId, rect: f.base.wallRects[i]);
  }
  return null;
}
