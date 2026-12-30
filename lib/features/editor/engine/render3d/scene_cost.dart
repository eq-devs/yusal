import 'dart:ui' show Color;
import 'package:flutter/foundation.dart' show listEquals, mapEquals, setEquals;
import 'package:meta/meta.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_spread.dart';

/// The house as the cost view shows it: each face in the colour of the
/// part of the house it belongs to, the part looked at in full and the
/// rest faint, and, taken apart, the parts lifted away from each other
/// (the foundation down, the roof up, each floor above the one under it).
/// Furniture and the plot are left out: they are not what the budget is
/// about. The numbers are the page's: the view only stands labels by
/// the parts (see scene_tags.dart).

enum CostRender { solid, hologram, xray, exploded }

/// How the cost view draws the house.
@immutable
class CostLook {
  const CostLook(
      {this.render = CostRender.solid,
      this.source,
      this.focus,
      this.lift = 0,
      this.spread = 0,
      this.built,
      this.marked,
      this.colors,
      this.natural = false,
      this.opaque = false,
      this.ghosts = false,
      this.lit = const {},
      this.only,
      this.gone = const {},
      this.changed = const {},
      this.grown = const []});

  final CostRender render;
  final SourceRef? source;

  /// Taken apart, the parts stay solid instead of turning to glass: on a
  /// phone a part is a thing to tap, and glass over glass is hard to read.
  final bool opaque;

  /// The house keeps its own colours, its furniture and its plot; only
  /// what is not looked at goes faint. How the plain 3D view answers a
  /// tap on a part.
  final bool natural;

  /// What is not [built] yet stands as a hologram, its form in glowing
  /// lines, instead of all but vanishing.
  final bool ghosts;

  /// The parts pointed out among those standing: warmer than the rest,
  /// which keep their colours.
  final Set<String> lit;

  /// The walls and openings looked at, when it is not a whole part; the
  /// rest of the house is a faint shell.
  final Set<SourceRef>? only;

  /// Parts taken away altogether, for what is under them to be seen.
  final Set<String> gone;

  /// What a change made anew or altered: in the colour of what is pointed
  /// out, whatever part it belongs to.
  final Set<SourceRef> changed;

  /// What the house has grown by: boxes over the ground.
  final List<GrownBox> grown;

  /// The colour of each part when it is not its own ([costPartColors]):
  /// by how much of the money it takes (see [costHeat]).
  final Map<String, Color>? colors;

  /// The parts a comparison is about (those a kept plan built another
  /// way); the rest are drawn as a faint shell. Null when nothing is
  /// compared.
  final Set<String>? marked;

  /// The part looked at; the others are drawn as a faint grey shell.
  final String? focus;

  /// How far the house is taken apart, 0 (whole) to 1: above 0 it is
  /// drawn on a dark ground, as a hologram.
  final double lift;

  /// Above 0, the parts come apart one after another and the walls step
  /// outward (see scene_spread.dart), this far up and down; at 0 they are
  /// lifted evenly.
  final double spread;

  /// The parts standing at a stage of the building; the rest are not
  /// there yet and are drawn as a faint shell. Null for the whole house.
  final Set<String>? built;

  bool get explode => lift > 0;

  CostLook withLift(double v) => CostLook(
      render: render,
      spread: spread,
      source: source,
      focus: focus,
      lift: v,
      built: built,
      marked: marked,
      colors: colors,
      natural: natural,
      opaque: opaque,
      ghosts: ghosts,
      lit: lit,
      only: only,
      gone: gone,
      changed: changed,
      grown: grown);

  @override
  bool operator ==(Object other) =>
      other is CostLook &&
      other.source == source &&
      other.render == render &&
      other.focus == focus &&
      other.lift == lift &&
      other.spread == spread &&
      other.natural == natural &&
      other.opaque == opaque &&
      other.ghosts == ghosts &&
      setEquals(other.lit, lit) &&
      setEquals(other.only, only) &&
      setEquals(other.gone, gone) &&
      setEquals(other.changed, changed) &&
      listEquals(other.grown, grown) &&
      setEquals(other.built, built) &&
      setEquals(other.marked, marked) &&
      mapEquals(other.colors, colors);
  @override
  int get hashCode => Object.hash(
      render,
      source,
      focus,
      Object.hash(lift, spread),
      natural,
      opaque,
      ghosts,
      Object.hashAllUnordered(lit),
      only == null ? null : Object.hashAllUnordered(only!),
      Object.hashAllUnordered([...changed, ...gone]),
      Object.hashAll(grown),
      built == null ? null : Object.hashAllUnordered(built!),
      marked == null ? null : Object.hashAllUnordered(marked!),
      colors == null ? null : Object.hashAllUnordered(colors!.values));
}

/// The colour of what is not looked at or not built yet.
const costShell = Color(0xff9AA0A6);

/// The glass of a part not built yet, and what a part pointed out is
/// warmed with: the orange a picked wall is.
const costGhost = Color(0xff57C9E3);
const costLit = Color(0xffE5952F);

/// The same in daylight, whose shade takes the brightness out of it.
const costLitDay = Color(0xffFF8A3D);

typedef GrownBox = ({double x0, double x1, double z0, double z1, double high});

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

/// The colour of a part by the money it takes: [share] is its budget
/// over that of the dearest part, 0 to 1, pale to deep red.
Color costHeat(double share) {
  const pale = Color(0xffF4E6BE);
  const mid = Color(0xffE4923F);
  const deep = Color(0xffA32E26);
  final v = share.clamp(0.0, 1.0);
  return v < 0.5
      ? Color.lerp(pale, mid, v * 2)!
      : Color.lerp(mid, deep, v * 2 - 1)!;
}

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

/// How far a face of [part] has gone when the house is as open as [look].
Vec3 liftOf(CostLook look, String part, int floor, int floors, Vec3? out) =>
    look.spread > 0
        ? spreadShift(part, floor, floors, out, look.lift, look.spread)
        : Vec3(0, explodeLift(part, floor, floors) * look.lift, 0);

final _outOf = Expando<Map<SourceRef, Vec3>>();

/// The way out of the house from each outside wall and what is in it.
Map<SourceRef, Vec3> houseOut(HouseDocument doc, DerivedHouse derived) =>
    _outOf[derived] ??= outwardOf(doc, derived);

/// The part of each face of a model, kept with the model: taking the
/// house apart redraws it every frame, and which part a face belongs to
/// does not change while the model and the design stay the same.
final _partsOf = Expando<(HouseDocument, List<String?>)>();

List<String?> _faceParts(
    SceneModel model, HouseDocument doc, DerivedHouse derived) {
  final kept = _partsOf[model];
  if (kept != null &&
      identical(kept.$1, doc) &&
      kept.$2.length == model.faces.length) {
    return kept.$2;
  }
  final outer = {for (final s in exteriorWallShares(doc, derived)) s.ref};
  final parts = [for (final f in model.faces) facePart(f, outer)];
  _partsOf[model] = (doc, parts);
  return parts;
}

/// [model] coloured by part for the cost view.
SceneModel costScene(
    SceneModel model, HouseDocument doc, DerivedHouse derived, CostLook look) {
  final parts = _faceParts(model, doc, derived);
  final floors = model.elevations.length;
  final outs = look.explode && look.spread > 0
      ? houseOut(doc, derived)
      : const <SourceRef, Vec3>{};
  final faces = <Face3>[];
  // Nothing faint or lifted: the house keeps its inside and its cuts.
  final whole = look.render == CostRender.solid &&
      look.focus == null &&
      look.only == null &&
      look.gone.isEmpty &&
      !look.explode &&
      look.built == null &&
      look.marked == null;
  // The inside is hidden: the whole house, or one built up to its roof.
  final shut = whole ||
      look.ghosts &&
          look.focus == null &&
          look.only == null &&
          look.gone.isEmpty &&
          (look.built?.containsAll(const {'outerWalls', 'roof'}) ?? true);
  // Built up to its walls, the house is open from above.
  final roofless = look.built != null && look.gone.contains('roof');
  for (var i = 0; i < model.faces.length; i++) {
    final f = model.faces[i];
    final part = parts[i];
    if (part == null) {
      if (look.natural && (look.focus == null || !f.furniture)) faces.add(f);
      continue;
    }
    if (look.gone.contains(part)) continue;
    final unbuilt = look.built != null && !look.built!.contains(part);
    final dim = unbuilt ||
        look.source != null && f.source != look.source ||
        look.only != null && !look.only!.contains(f.source) ||
        look.focus != null && look.focus != part ||
        look.focus == null &&
            look.marked != null &&
            !look.marked!.contains(part);
    final lift = look.explode
        ? liftOf(look, part, f.floorIndex, floors, outs[f.source])
        : null;
    final pts = lift == null ? f.points : [for (final p in f.points) p + lift];
    // A face that stands for no single object picks its whole part, so
    // the roof and the foundation can be tapped.
    final source = f.source ??
        (part == 'roof' || part == 'foundation' || part == 'floors'
            ? PartSource(part)
            : null);
    if (unbuilt && look.ghosts) {
      // Only the outer form: lines inside lines are no form at all.
      if (f.enclosed || f.interior || part == 'innerWalls') continue;
      faces.add(Face3(pts, costGhost,
          alpha: 0.10,
          // By day the ground covers what is under it.
          layer: f.layer == Layer3.buried && look.natural
              ? Layer3.buried
              : Layer3.sorted,
          source: source,
          doubleSided: true,
          roof: f.roof,
          floorIndex: f.floorIndex,
          normal: f.normal,
          castsShadow: false,
          ghost: true));
      continue;
    }
    final warm = look.lit.contains(part) || look.changed.contains(f.source);
    if (look.natural &&
        !dim &&
        source == f.source &&
        !warm &&
        lift == null &&
        (shut || !look.ghosts)) {
      faces.add(roofless && f.interior ? f.uncovered : f);
      continue;
    }
    final shell = look.render == CostRender.xray &&
        (part == 'outerWalls' || part == 'roof');
    final alpha = dim
        ? (unbuilt
            ? 0.05
            : look.natural
                ? 0.16 * f.alpha
                : 0.1)
        : look.render == CostRender.xray
            ? (shell ? 0.12 : 0.72)
            : look.opaque && f.alpha >= 1
                ? 1.0
                : look.explode || look.render == CostRender.hologram
                    ? 0.34
                    : f.alpha < 1
                        ? f.alpha
                        : 1.0;
    final partColor = costPartColors[part]!;
    final tint = look.natural
        ? (warm ? Color.lerp(f.color, costLitDay, 0.8)! : f.color)
        : look.changed.contains(f.source)
            ? costLit
            : look.colors?[part] ??
                (look.render == CostRender.hologram && look.focus == null
                    ? Color.lerp(partColor, const Color(0xff57C9E3), 0.68)!
                    : partColor);
    faces.add(Face3(pts, dim && !look.natural ? costShell : tint,
        alpha: alpha,
        layer:
            f.layer == Layer3.buried && !whole && !(look.ghosts && look.natural)
                ? Layer3.sorted
                : f.layer,
        source: shell && look.focus != part ? null : source,
        doubleSided: f.doubleSided || alpha < 1,
        roof: f.roof,
        floorIndex: f.floorIndex,
        normal: f.normal,
        castsShadow: f.castsShadow && !dim,
        // Everything shows through a faint or see-through shell.
        interior: shut && f.interior,
        covering: f.covering,
        capOnly: f.capOnly)
      ..enclosed = shut && f.enclosed);
  }
  for (final b in look.grown) {
    faces.addAll(_box(b));
  }
  final out = SceneModel(
      faces,
      const [],
      const [],
      model.colliders,
      model.elevations,
      model.width,
      model.depth,
      model.height,
      model.groundLevel,
      model.frontZ);
  if (whole || look.natural) {
    out.portals.addAll(model.portals);
    out.sections.addAll(model.sections);
  }
  return out;
}

/// A box of see-through orange, open at the foot.
List<Face3> _box(GrownBox b) {
  Vec3 at(int x, int y, int z) =>
      Vec3(x == 0 ? b.x0 : b.x1, y == 0 ? 0 : b.high, z == 0 ? b.z0 : b.z1);
  return [
    for (final side in [
      [at(0, 0, 0), at(0, 0, 1), at(0, 1, 1), at(0, 1, 0)],
      [at(1, 0, 0), at(1, 1, 0), at(1, 1, 1), at(1, 0, 1)],
      [at(0, 0, 0), at(0, 1, 0), at(1, 1, 0), at(1, 0, 0)],
      [at(0, 0, 1), at(1, 0, 1), at(1, 1, 1), at(0, 1, 1)],
      [at(0, 1, 0), at(0, 1, 1), at(1, 1, 1), at(1, 1, 0)],
    ])
      Face3(side, costLitDay, alpha: 0.55, castsShadow: false)
  ];
}

/// A box in the house, in metres, and the floor it is on.
typedef PartBox = ({Vec3 low, Vec3 high, int floor});

/// The box around the body of [part] in [model], or null when it has
/// none: where the camera turns to when the part is looked at. Faces far
/// smaller than the part's biggest are left out, so the roof is its
/// slopes and not also the downpipes that reach the ground.
PartBox? partBounds(
    SceneModel model, HouseDocument doc, DerivedHouse derived, String part,
    {SourceRef? source, CostLook look = const CostLook()}) {
  final parts = _faceParts(model, doc, derived);
  double area(Face3 f) {
    var sum = const Vec3(0, 0, 0);
    for (var i = 1; i + 1 < f.points.length; i++) {
      sum = sum +
          (f.points[i] - f.points[0]).cross(f.points[i + 1] - f.points[0]);
    }
    return sum.length / 2;
  }

  final faces = [
    for (var i = 0; i < model.faces.length; i++)
      if (parts[i] == part &&
          (source == null || model.faces[i].source == source))
        (model.faces[i], area(model.faces[i]))
  ];
  if (faces.isEmpty) return null;
  final least = faces.fold(0.0, (m, e) => e.$2 > m ? e.$2 : m) * 0.05;
  var lo = const Vec3(1e9, 1e9, 1e9);
  var hi = const Vec3(-1e9, -1e9, -1e9);
  final floor = faces.first.$1.floorIndex;
  for (final (f, a) in faces) {
    if (a < least) continue;
    final by = liftOf(
        look,
        part,
        f.floorIndex,
        model.elevations.length,
        look.explode && look.spread > 0
            ? houseOut(doc, derived)[f.source]
            : null);
    for (final q in f.points) {
      final p = q + by;
      lo = Vec3(p.x < lo.x ? p.x : lo.x, p.y < lo.y ? p.y : lo.y,
          p.z < lo.z ? p.z : lo.z);
      hi = Vec3(p.x > hi.x ? p.x : hi.x, p.y > hi.y ? p.y : hi.y,
          p.z > hi.z ? p.z : hi.z);
    }
  }
  return (low: lo, high: hi, floor: floor);
}
