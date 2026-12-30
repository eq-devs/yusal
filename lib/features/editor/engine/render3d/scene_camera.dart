/// Where the 3D view is seen from: the camera, and the poses that fit a
/// house to a view.
library;

import 'dart:math' as math;

import 'package:yusal/features/editor/engine/render3d/scene_model.dart';

class Camera {
  /// [upHint] is which way is up on screen; it must not be parallel to
  /// [forward]. Without one, world up is used, and the plan's far side
  /// when looking straight down.
  Camera(this.eye, this.forward, this.fov, {Vec3? upHint}) {
    final up0 = upHint ??
        (forward.y.abs() > 0.999 ? const Vec3(0, 0, -1) : const Vec3(0, 1, 0));
    right = forward.cross(up0).unit;
    up = right.cross(forward).unit;
  }
  final Vec3 eye;
  final Vec3 forward;
  final double fov;
  late final Vec3 right;
  late final Vec3 up;
  Vec3 toCamera(Vec3 p) {
    final d = p - eye;
    return Vec3(d.dot(right), d.dot(up), d.dot(forward));
  }
}

/// Orbit pose of a preset view: iso (default), front, back, side or top.
///
/// The direction is fixed per view; the distance is the closest at which
/// the whole house fits a viewport of [aspect] (width / height) with a
/// margin, so every view fills the screen the same way on a phone or a
/// desktop (as "zoom to fit" does in CAD viewers).
({Vec3 target, double distance, double yaw, double pitch}) viewPose(
    SceneModel model, String view,
    {double aspect = 1.5}) {
  final front = model.frontZ;
  final (x, y, z) = switch (view) {
    'front' => (1.5, 3.2, 25.0 * front),
    'back' => (2.0, 4.0, -21.0 * front),
    'side' => (24.0, 5.0, 2.0),
    'top' => (0.0, 34.0, 0.01),
    // Over the walls, with the roof off.
    'inside' => (9.0, 24.0, 12.0 * front),
    _ => (15.0, 12.0, 19.0 * front),
  };
  final dir = Vec3(x, y, z).unit;
  final yaw = math.atan2(dir.x, dir.z);
  final pitch = math.asin(dir.y.clamp(-1.0, 1.0));
  final (lo, hi) = model.bounds;
  final target = Vec3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2);
  return (
    target: target,
    distance: fitDistance(lo, hi, yaw, pitch, aspect: aspect),
    yaw: yaw,
    pitch: pitch
  );
}

/// The closest a camera looking at the middle of the box [lo]..[hi] from
/// [yaw] and [pitch] may stand and still show all of it.
double fitDistance(Vec3 lo, Vec3 hi, double yaw, double pitch,
    {double aspect = 1.5}) {
  final target = Vec3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2);
  // The camera basis for this direction, as orbitCamera builds it.
  final cam = orbitCamera(target, yaw, pitch, 1);
  const fov = 42 * math.pi / 180;
  final tanV = math.tan(fov / 2) * 0.86;
  final tanH = tanV * aspect.clamp(0.4, 3.0);
  var distance = 2.0;
  for (final cx in [lo.x, hi.x]) {
    for (final cy in [lo.y, hi.y]) {
      for (final cz in [lo.z, hi.z]) {
        final d = Vec3(cx, cy, cz) - target;
        final along = d.dot(cam.forward);
        distance = math.max(
            distance,
            math.max(
                    d.dot(cam.right).abs() / tanH, d.dot(cam.up).abs() / tanV) -
                along);
      }
    }
  }
  return distance;
}

/// Where a camera at [yaw] and [pitch] stands to have [points] fill the
/// view, as far from one edge as from the other.
({Vec3 target, double distance}) snugFit(
    Iterable<Vec3> points, double yaw, double pitch,
    {double aspect = 1.5}) {
  const from = Vec3(0, 0, 0);
  final cam = orbitCamera(from, yaw, pitch, 1);
  final tanV = math.tan(21 * math.pi / 180) * 0.9;
  final tanH = tanV * aspect.clamp(0.4, 3.0);
  // Each edge of the picture is a plane through the eye; the points
  // farthest out to either side say where the two planes meet.
  var (right, left) = (-double.infinity, double.infinity);
  var (top, bottom) = (-double.infinity, double.infinity);
  for (final p in points) {
    final (x, y) = (p.dot(cam.right), p.dot(cam.up));
    final away = p.dot(cam.forward);
    right = math.max(right, x - tanH * away);
    left = math.min(left, x + tanH * away);
    top = math.max(top, y - tanV * away);
    bottom = math.min(bottom, y + tanV * away);
  }
  if (right.isInfinite) return (target: from, distance: 10);
  // The eye's own distance along the view is of the origin; the target is
  // put in the middle of the points, so that a turn is about the house.
  final back =
      math.max((right - left) / (2 * tanH), (top - bottom) / (2 * tanV));
  final deep = points.fold(
      (double.infinity, -double.infinity),
      (m, p) => (
            math.min(m.$1, p.dot(cam.forward)),
            math.max(m.$2, p.dot(cam.forward))
          ));
  final mid = (deep.$1 + deep.$2) / 2;
  return (
    target: cam.right * ((right + left) / 2) +
        cam.up * ((top + bottom) / 2) +
        cam.forward * mid,
    distance: math.max(2, back + mid)
  );
}

/// Camera looking at [target] from [distance] at [yaw] and [pitch].
Camera orbitCamera(Vec3 target, double yaw, double pitch, double distance) {
  final eye = target +
      Vec3(math.cos(pitch) * math.sin(yaw), math.sin(pitch),
              math.cos(pitch) * math.cos(yaw)) *
          distance;
  // The orbit's own up: it turns smoothly from world up to the far side
  // as the camera rises, so looking down never flips the picture.
  final up = Vec3(-math.sin(pitch) * math.sin(yaw), math.cos(pitch),
      -math.sin(pitch) * math.cos(yaw));
  return Camera(eye, (target - eye).unit, 42 * math.pi / 180, upHint: up);
}
