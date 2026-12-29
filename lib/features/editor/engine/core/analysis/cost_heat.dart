import 'dart:math' as math;

import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// What the parts of the house are compared by: the money each takes, or
/// what a square metre of it costs.
enum HeatBy { amount, area }

/// How dear a part is beside the others.
class PartHeat {
  const PartHeat(this.part, this.value, this.level, this.awaiting);
  final String part;

  /// Money, or money per m² of the part. Null when it has no price yet, or
  /// is not measured in m².
  final double? value;

  /// 1 to 3, the dearest third; 0 where [value] is null.
  final int level;

  /// How many of its products have no price: [value] is then a part of it.
  final int awaiting;
}

/// The m² a part is measured in, its own face: walls without their
/// openings, the roof, the floors, doors and windows. The foundation, the
/// services and the site have none, and are not compared by it.
Map<String, double> partAreas(
    HouseDocument doc, DerivedHouse derived, CostBreakdown split) {
  double faces(List<WallShare> walls) => walls.fold(
      0.0, (s, w) => s + math.max(0, w.length * w.height - w.openings) / 1e6);
  final roof = <double>[
    for (final l in split.of('roof')?.lines ?? const <CostLine>[])
      if (l.unit == 'm2') l.quantity
  ].fold(0.0, math.max);
  final floors = derived.floors.fold(
      0.0,
      (s, f) =>
          s + f.base.roomGeometry.fold(0.0, (s, r) => s + r.clearArea) / 1e6);
  return {
    'outerWalls': faces(exteriorWallShares(doc, derived)),
    'innerWalls': faces(innerWallShares(doc, derived)),
    'roof': roof,
    'finish': floors,
    'openings': doc.floors.fold(
        0.0,
        (s, f) =>
            s + f.openings.fold(0.0, (s, o) => s + o.width * o.height / 1e6)),
  };
}

/// Every part of the house by [by], the dearest first and those without a
/// value last. The levels are thirds of the parts in order, not of the
/// largest sum, so one very dear part does not make all others look alike;
/// parts equal in value are at one level.
List<PartHeat> partHeat(CostBreakdown split,
    {HeatBy by = HeatBy.amount, Map<String, double> areas = const {}}) {
  double? value(PartCost p) {
    if (p.budget.abs() < 0.5) return null;
    if (by == HeatBy.amount) return p.budget;
    final area = areas[p.part] ?? 0;
    return area < 0.01 ? null : p.budget / area;
  }

  final values = {for (final p in split.parts) p.part: value(p)};
  final steps = values.values.whereType<double>().toSet().toList()..sort();
  int level(double v) => steps.length == 1
      ? 2
      : 1 + (steps.indexOf(v) * 3 ~/ steps.length).clamp(0, 2);
  return [
    for (final p in split.parts)
      if (values[p.part] != null || split.awaiting(p) > 0 || p.budget > 0)
        PartHeat(
            p.part,
            values[p.part],
            values[p.part] == null ? 0 : level(values[p.part]!),
            split.awaiting(p))
  ]..sort((a, b) => a.value == null || b.value == null
      ? (a.value == null ? 1 : 0) - (b.value == null ? 1 : 0)
      : b.value!.compareTo(a.value!));
}
