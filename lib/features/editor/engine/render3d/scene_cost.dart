import 'dart:ui' show Color;
import 'package:meta/meta.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';

/// The house as the cost view shows it: each face in the colour of the
/// part of the house it belongs to, the part looked at in full and the
/// rest faint, and, taken apart, the parts lifted away from each other
/// (the foundation down, the roof up, each floor above the one under it).
/// Furniture and the plot are left out: they are not what the budget is
/// about. The numbers stay in the panel, never in the 3D space.

/// How the cost view draws the house.
@immutable
class CostLook {
  const CostLook({this.focus, this.explode = false});

  /// The part looked at; the others are drawn faint.
  final String? focus;

  /// Taken apart, on a dark ground, as a hologram.
  final bool explode;

  @override
  bool operator ==(Object other) =>
      other is CostLook && other.focus == focus && other.explode == explode;
  @override
  int get hashCode => Object.hash(focus, explode);
}

/// The colour of each part, shared by the 3D view and the panel's list.
const costPartColors = {
  'foundation': Color(0xffA38B6D),
  'outerWalls': Color(0xffE0A45A),
  'innerWalls': Color(0xffE9D7A0),
  'floors': Color(0xff86A6BA),
  'roof': Color(0xffC8644B),
  'attic': Color(0xffB48BC0),
  'openings': Color(0xff63B8DA),
  'balcony': Color(0xff8DBA84),
  'chimney': Color(0xff9C6B5A),
  'finish': Color(0xffD7A6B6),
  'mep': Color(0xff7FC4B0),
  'site': Color(0xff9AA58B),
  'general': Color(0xffB5B8BC),
  'other': Color(0xffBDBDB8),
};

/// The part of the house [f] belongs to, or null for what the cost view
/// leaves out. [outer] are the outside walls.
String? facePart(Face3 f, Set<WallRef> outer) {
  if (f.furniture) return null;
  final s = f.source;
  switch (s) {
    case WallSource(:final wall):
      return outer.contains(wall) ? 'outerWalls' : 'innerWalls';
    case OpeningSource():
      return 'openings';
    case PartSource(:final part):
      return part;
    case RoomSource() || StairSource():
      return 'floors';
    case FurnitureSource():
      return null;
    case null:
      break;
  }
  if (f.layer == Layer3.ground) return null;
  if (f.layer == Layer3.buried) return 'foundation';
  if (f.roof || f.floorIndex < 0) return 'roof';
  final c = f.color;
  if (c == Mat.found ||
      c == Mat.cushion ||
      c == Mat.rebar ||
      c == Mat.foundMiss ||
      c == Mat.plinth) {
    return 'foundation';
  }
  if (c == Mat.glass || c == Mat.frame || c == Mat.door) return 'openings';
  if (c == Mat.slab || c == Mat.ceil || c == Mat.stair) return 'floors';
  if (c == Mat.bear || c == Mat.part) return 'innerWalls';
  if (c == Mat.wall) return 'outerWalls';
  if (c == Mat.coping || c == Mat.membrane) return 'roof';
  if (c == Mat.deck) return 'balcony';
  if (c == Mat.garden || c == Mat.paving || c == Mat.fence) return null;
  return 'other';
}

/// How far a part is lifted when the house is taken apart, metres: the
/// foundation down, each floor above the one under it, the roof on top.
double explodeLift(String part, int floor, int floors) {
  const gap = 1.6;
  return switch (part) {
    'foundation' => -gap * 1.4,
    'roof' || 'attic' => gap * (floors + 0.6),
    _ => gap * floor.clamp(0, 99),
  };
}

/// [model] coloured by part for the cost view.
SceneModel costScene(SceneModel model, HouseDocument doc,
    DerivedHouse derived, CostLook look) {
  final outer = {for (final s in exteriorWallShares(doc, derived)) s.ref};
  final floors = model.elevations.length;
  final faces = <Face3>[];
  for (final f in model.faces) {
    final part = facePart(f, outer);
    if (part == null) continue;
    final dim = look.focus != null && look.focus != part;
    final lift = look.explode ? explodeLift(part, f.floorIndex, floors) : 0.0;
    final pts = lift == 0
        ? f.points
        : [for (final p in f.points) Vec3(p.x, p.y + lift, p.z)];
    // A face that stands for no single object picks its whole part, so
    // the roof and the foundation can be tapped.
    final source = f.source ??
        (part == 'roof' || part == 'foundation' || part == 'floors'
            ? PartSource(part)
            : null);
    final alpha = dim
        ? 0.16
        : look.explode
            ? 0.62
            : f.alpha < 1
                ? f.alpha
                : 1.0;
    faces.add(Face3(pts, costPartColors[part]!,
        alpha: alpha,
        layer: f.layer == Layer3.buried && look.explode ? Layer3.sorted : f.layer,
        source: source,
        doubleSided: f.doubleSided || alpha < 1,
        roof: f.roof,
        floorIndex: f.floorIndex,
        normal: f.normal,
        castsShadow: f.castsShadow && !dim,
        // Everything shows through a faint or see-through shell.
        interior: look.focus == null && !look.explode && f.interior,
        covering: f.covering,
        capOnly: f.capOnly)
      ..enclosed = look.focus == null && !look.explode && f.enclosed);
  }
  final out = SceneModel(faces, const [], const [], model.colliders,
      model.elevations, model.width, model.depth, model.height,
      model.groundLevel, model.frontZ);
  if (look.focus == null && !look.explode) {
    out.portals.addAll(model.portals);
    out.sections.addAll(model.sections);
  }
  return out;
}
