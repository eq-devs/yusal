import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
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

/// The areas of [part] by floor, the lowest first. Empty for what stands
/// nowhere on a plan, such as delivery, the reserve or the works outside.
Map<String, List<PlanRect>> partPlaces(
    HouseDocument doc, DerivedHouse derived, String part) {
  final out = <String, List<PlanRect>>{};
  void add(int floor, Iterable<PlanRect> areas) {
    if (areas.isNotEmpty) {
      (out[doc.floors[floor].id] ??= []).addAll(areas);
    }
  }

  for (var i = 0; i < doc.floors.length; i++) {
    final g = derived.floors[i];
    final top = i == doc.floors.length - 1;
    Iterable<PlanRect> rooms() =>
        [for (final r in g.base.roomGeometry) ...r.clearRects];
    switch (part) {
      case 'outerWalls' || 'innerWalls':
        add(i, [
          for (final w
              in laidWallsOf(doc, derived, exterior: part == 'outerWalls'))
            if (w.floor == i) w.wall.rect
        ]);
      case 'openings':
        add(i, [
          for (final p in g.openings)
            if (p.status == 'ok')
              p.axis.dir == AxisDir.H
                  ? PlanRect(p.start, p.axis.pos.toDouble(), p.end,
                      p.axis.pos.toDouble())
                  : PlanRect(p.axis.pos.toDouble(), p.start,
                      p.axis.pos.toDouble(), p.end)
        ]);
      case 'finish':
        add(i, rooms());
      case 'foundation' when i == 0:
        add(i, rooms());
      case 'floors' when i > 0:
        add(i, rooms());
      case 'roof' || 'attic' when top:
        add(i, rooms());
      case 'mep':
        add(i, [
          for (final u in doc.extras.utilities)
            if (u.floorId == doc.floors[i].id)
              PlanRect(u.x.toDouble(), u.y.toDouble(), u.x.toDouble(),
                  u.y.toDouble())
        ]);
    }
  }
  return out;
}
