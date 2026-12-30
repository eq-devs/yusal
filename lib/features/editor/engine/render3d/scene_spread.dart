import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';

/// The house taken apart the way it would come apart: the roof goes up
/// first, then the outside walls step back from the rooms with their
/// windows in front of them, and last the floor and the foundation go down.
/// Pure Dart.

double _ease(double from, double to, double x) {
  final t = ((x - from) / (to - from)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Metres each part goes by, at a spread of 1.
const _roofUp = 2.6;
const _floorUp = 2.3;
const _groundDown = 2.2;
const _foundationDown = 4.4;
const _wallOut = 0.8;
const _windowOut = 1.5;

/// Where [part] has gone when the house is [open], 0 to 1. [out] is the way
/// the face looks out of the house, for the outside walls and what is in
/// them; [spread] stretches the ways up and down to fill a tall view.
Vec3 spreadShift(
    String part, int floor, int floors, Vec3? out, double open, double spread) {
  final roof = _ease(0, 0.42, open);
  final walls = _ease(0.3, 0.74, open);
  final ground = _ease(0.52, 1, open);
  final storey = _floorUp * spread * walls;
  final lift = floor.clamp(0, math.max(0, floors - 1)) * storey;
  if (part == 'roof' || part == 'attic' || part == 'chimney' && floor < 0) {
    return Vec3(0, _roofUp * spread * roof + (floors - 1) * storey, 0);
  }
  if (part == 'foundation') {
    return Vec3(0, -_foundationDown * spread * ground, 0);
  }
  if (part == 'floors') {
    return Vec3(0,
        floor <= 0 ? -_groundDown * spread * ground : lift - 0.9 * ground, 0);
  }
  if (out != null && (part == 'outerWalls' || part == 'openings')) {
    return out * ((part == 'openings' ? _windowOut : _wallOut) * walls) +
        Vec3(0, lift, 0);
  }
  return Vec3(0, lift, 0);
}

/// Which way each outside wall, and each door and window in one, looks.
Map<SourceRef, Vec3> outwardOf(HouseDocument doc, DerivedHouse derived) {
  final walls = <WallRef, Vec3>{
    for (final w in houseWalls(doc, derived, inner: false))
      for (final r in w.refs)
        r: w.horizontal
            ? Vec3(0, 0, -w.outward.toDouble())
            : Vec3(w.outward.toDouble(), 0, 0)
  };
  return {
    for (final w in walls.entries) WallSource(w.key): w.value,
    for (final f in derived.floors)
      for (final o in f.openings)
        if (walls[o.host?.ref] case final out?) OpeningSource(o.opening.id): out
  };
}

/// How far apart the parts may stand up and down for the open house to fill
/// a view of [aspect], width over height, seen from [yaw] and [pitch].
double spreadToFill(
    HouseDocument doc, double yaw, double pitch, double aspect) {
  final w = doc.footprint.width / 1000 + 2 * _windowOut;
  final d = doc.footprint.depth / 1000 + 2 * _windowOut;
  final high = doc.floors.fold(0.0, (s, f) => s + f.height / 1000);
  final (sy, cy) = (math.sin(yaw).abs(), math.cos(yaw).abs());
  final wide = w * cy + d * sy;
  final flat = (w * sy + d * cy) * math.sin(pitch) + high * math.cos(pitch);
  final ways =
      (_roofUp + _foundationDown + (doc.floors.length - 1) * _floorUp) *
          math.cos(pitch);
  if (aspect <= 0 || ways <= 0) return 1;
  return ((wide / aspect - flat) / ways).clamp(0.6, 2.8);
}
