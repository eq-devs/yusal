import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/core/analysis/sun_day.dart';
import 'package:yusal/features/editor/engine/core/perf/engine_perf.dart';
import 'package:yusal/features/editor/engine/core/axis/axis_resolver.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render3d/scene_edges.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu_frame.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_marks.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';

/// What the 3D page shows; kept by the editor so it survives page changes.
/// How the 3D view draws the model, as the visual styles of a CAD
/// viewport: the same geometry, shown for a different purpose.
enum SceneStyle {
  /// Colours, materials, light and shadow, with the form's edges drawn.
  shaded,

  /// The same without the edges: what is drawn while the view turns on a
  /// device that paints on the canvas.
  plain,

  /// Everything one white material, lit, with edges: the form alone, as
  /// a card model shows it.
  white,

  /// Edges on paper, nothing lit: a line drawing with hidden lines
  /// removed.
  lines;

  bool get edges => this != plain;
}

@immutable
class SceneSettings {
  const SceneSettings(
      {this.roof = true,
      this.style = SceneStyle.shaded,
      this.furniture = true,
      this.foundation = false,
      this.cut = false,
      this.cutHeight = 1.4,
      double? hour,
      this.day = SunDay.plain,
      this.maxFloor = 999,
      this.dark = false,
      this.site = true,
      this.hologram = false,
      this.backdrop})
      : _hour = hour;
  final bool roof;
  final SceneStyle style;
  final bool furniture;
  final bool foundation;
  final bool cut;
  final bool dark;

  /// Outbuildings, fence and garden from the plot.
  final bool site;

  /// The cost view's house taken apart: glowing see-through parts on a
  /// dark ground, with no ground, sun or shadows.
  final bool hologram;

  /// The page the house stands on, in place of sky and ground.
  final Color? backdrop;
  final double cutHeight;
  final double? _hour;

  /// When the sun is up, and how high it goes.
  final SunDay day;
  final int maxFloor;

  /// The time shown: the one chosen; before that a morning, or in a dark
  /// app the evening, with the windows lit.
  double get hour => _hour ?? (dark ? day.set + 1 : 11);
  SceneSettings copyWith(
          {bool? roof,
          SceneStyle? style,
          bool? furniture,
          bool? foundation,
          bool? cut,
          double? cutHeight,
          double? hour,
          SunDay? day,
          int? maxFloor,
          bool? dark,
          bool? site,
          bool? hologram,
          Color? backdrop}) =>
      SceneSettings(
          roof: roof ?? this.roof,
          style: style ?? this.style,
          furniture: furniture ?? this.furniture,
          foundation: foundation ?? this.foundation,
          cut: cut ?? this.cut,
          cutHeight: cutHeight ?? this.cutHeight,
          hour: hour ?? _hour,
          day: day ?? this.day,
          maxFloor: maxFloor ?? this.maxFloor,
          dark: dark ?? this.dark,
          site: site ?? this.site,
          hologram: hologram ?? this.hologram,
          backdrop: backdrop ?? this.backdrop);

  /// The clock decides, not the app's theme. A line drawing is paper: it
  /// has no time of day.
  bool get night => hologram || style != SceneStyle.lines && day.isNight(hour);

  @override
  bool operator ==(Object other) =>
      other is SceneSettings &&
      roof == other.roof &&
      style == other.style &&
      furniture == other.furniture &&
      foundation == other.foundation &&
      cut == other.cut &&
      dark == other.dark &&
      site == other.site &&
      hologram == other.hologram &&
      backdrop == other.backdrop &&
      cutHeight == other.cutHeight &&
      _hour == other._hour &&
      day == other.day &&
      maxFloor == other.maxFloor;

  @override
  int get hashCode => Object.hash(roof, style, furniture, foundation, cut, dark,
      site, cutHeight, _hour, day, maxFloor, hologram, backdrop);
}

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

class _Item {
  _Item(Path? path, this.color, this.depth, this.layer, this.source,
      {this.stroke = 0, this.points})
      : _path = path;
  Path? _path;

  /// Screen outline of a plain face; its path is made only when needed
  /// (drawing at rest, picking), not for the batched frames of an orbit.
  final List<Offset>? points;
  Path get path => _path ??= Path()..addPolygon(points!, true);
  final Color color;
  final double depth;

  /// Position in the BSP back-to-front walk; −1 for items outside it.
  int order = -1;
  final int layer;
  final SourceRef? source;
  final double stroke;
}

class ScenePainter extends CustomPainter {
  ScenePainter(
      {required this.model,
      required this.camera,
      required this.settings,
      required this.northAngleDeg,
      required this.walk,
      required this.labels,
      this.selected,
      this.fast = false,
      this.gpu,
      this.pixelRatio = 1,
      super.repaint});
  ScenePainter withCamera(Camera c) => ScenePainter(
      model: model,
      camera: c,
      settings: settings,
      northAngleDeg: northAngleDeg,
      walk: walk,
      labels: labels,
      selected: selected,
      fast: fast,
      gpu: gpu,
      pixelRatio: pixelRatio);

  /// This view as a still picture, [longSide] pixels along its longer
  /// side, for a view shown [shown] large: every face drawn in full, with
  /// sun shadows, and on the GPU at twice the size and brought down, which
  /// smooths edges and the grain of the darkened corners.
  ///
  /// [sharpen] is how many times finer than [longSide] the GPU draws before
  /// bringing it down: 2 for a picture to keep, 1 for one only shown on
  /// screen at its own pixels, where the multisampling is enough.
  Future<ui.Image> still(Size shown,
      {int longSide = 2400, double sharpen = 2}) async {
    final scale = longSide / math.max(shown.width, shown.height);
    final width = math.max(1, (shown.width * scale).round());
    final height = math.max(1, (shown.height * scale).round());
    final painter = ScenePainter(
        model: model,
        camera: camera,
        settings: settings,
        northAngleDeg: northAngleDeg,
        walk: walk,
        labels: labels,
        gpu: SceneGpu.instance == null ? null : gpu,
        pixelRatio: scale * sharpen);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    painter.paint(canvas, shown);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    picture.dispose();
    return image;
  }

  final SceneModel model;
  final Camera camera;
  final SceneSettings settings;
  final int northAngleDeg;
  final bool walk;
  final bool labels;
  final SourceRef? selected;

  /// While a finger turns or zooms the view: skip sun shadows and batch
  /// the plain faces into one draw, then draw everything when it rests
  /// (the "interactive quality" switch of CAD and map viewers).
  final bool fast;

  /// Draws the faces when the device has one and the view is one it draws
  /// ([gpuDraws]); with none, everything is painted on the canvas.
  final SceneGpu? gpu;

  /// Device pixels to a logical one, for the size of the GPU's picture.
  final double pixelRatio;

  /// Whether the last paint drew its faces on the GPU.
  bool get drewOnGpu => _gpuFrame != null;

  /// What the GPU was last given to draw; null when the canvas drew.
  GpuFrame? get gpuFrame => _gpuFrame;
  GpuFrame? _gpuFrame;
  Size _gpuSize = Size.zero;
  List<_Item> _items = [];

  /// How many items the last paint drew (faces, edges, labels).
  int get itemCount => _items.length;

  /// Faces left out of the last frame as off screen or hidden inside the
  /// closed shell; for tests and diagnostics.
  int culled = 0;

  /// Layer and source of each drawn face (and each line of the foundation
  /// view), for tests; the form's edges are not counted.
  List<(int, SourceRef?)> get debugItems => [
        for (final i in _items)
          if (i.stroke == 0 || i.layer == 0) (i.layer, i.source)
      ];
  Path? groundPath;
  Paint? groundPaint;

  /// The sheet a line drawing is drawn on, and the card of a white model.
  static const paper = Color(0xffFAF9F6);
  static const card = Color(0xffF4F3F0);
  static const ink = Color(0xff26241F);

  /// The background behind the house.
  Color get sky => settings.hologram
      ? skyHologram
      : switch (settings.style) {
          _ when settings.backdrop != null => settings.backdrop!,
          SceneStyle.lines => paper,
          _ when settings.night => skyNight,
          SceneStyle.white => const Color(0xffECEDED),
          _ => skyDay,
        };

  /// Colour and width (in logical pixels) of the form's edges.
  Color get edgeColor => settings.hologram
      ? const Color(0xff8FE6FF).withValues(alpha: 0.55)
      : switch (settings.style) {
          SceneStyle.lines => ink,
          _ when settings.night =>
            const Color(0xff05070B).withValues(alpha: 0.6),
          SceneStyle.white => ink.withValues(alpha: 0.72),
          _ => ink.withValues(alpha: 0.5),
        };
  double get edgeWidth => settings.style == SceneStyle.lines ? 1.25 : 1.0;

  /// The edges of what is not built yet: light by night, deep enough to
  /// stand out from the sky by day.
  Color get ghostColor => settings.night
      ? const Color(0xff8FE6FF).withValues(alpha: 0.8)
      : const Color(0xff0A86A8).withValues(alpha: 0.85);

  /// Whether this frame draws them. They are all there is to see of those
  /// parts, so they stay while a finger turns the view.
  bool get drawsGhosts => !walk && model.hasGhosts;

  /// Whether this frame draws the form's edges. On the canvas they are
  /// left out while a finger turns the view.
  bool get drawsEdges =>
      settings.style.edges &&
      !walk &&
      (!settings.foundation || settings.hologram);

  static final _edgeCache = Expando<(String, List<SceneEdge>, EdgeIndex?)>();
  static final _ghostCache = Expando<(List<SceneEdge>, EdgeIndex)>();

  /// The edges of the parts not built yet, worked out once for a model.
  List<SceneEdge> get ghostEdges => _ghosts.$1;
  (List<SceneEdge>, EdgeIndex) get _ghosts => _ghostCache[model] ??= () {
        final found = featureEdges([
          for (final f in model.faces)
            if (f.ghost && f.layer != Layer3.buried)
              EdgeFace(f.points, f.normal, 0, f.doubleSided)
        ]);
        return (found, EdgeIndex(found));
      }();

  /// The edges of what this view shows, with the cut faces of walls at
  /// [sectionY] when the house is cut. Worked out once for a model and a
  /// set of switches, not per frame.
  List<SceneEdge> edges(double sectionY) => _edgesFor(sectionY).$2;

  /// [edges] at [sectionY] with the switches they were worked out for, to
  /// work them out on another isolate and hand them to [keepEdges] here.
  (String, List<SceneEdge>) workEdges(double sectionY) {
    final e = _edgesFor(sectionY);
    return (e.$1, e.$2);
  }

  /// Keeps edges of this view's model worked out elsewhere ([workEdges]),
  /// unless some are already kept.
  void keepEdges((String, List<SceneEdge>) edges) {
    _edgeCache[model] ??= (edges.$1, edges.$2, null);
  }

  /// The same, to ask whether a stretch of an outline lies on one.
  EdgeIndex edgeIndex(double sectionY) {
    final e = _edgesFor(sectionY);
    if (e.$3 != null) return e.$3!;
    final index = EdgeIndex(e.$2);
    _edgeCache[model] = (e.$1, e.$2, index);
    return index;
  }

  /// Whether [edges] for [sectionY] are already worked out. While a
  /// slider moves the cut, a fast frame draws without edges rather than
  /// work them out for every height it passes.
  bool hasEdges(double sectionY) => _edgeCache[model]?.$1 == _edgeKey(sectionY);

  String _edgeKey(double sectionY) =>
      '$roofOn ${settings.furniture} ${settings.maxFloor} '
      '${settings.cut ? settings.cutHeight : double.infinity} $sectionY';

  (String, List<SceneEdge>, EdgeIndex?) _edgesFor(double sectionY) {
    final cutY = settings.cut ? settings.cutHeight : double.infinity;
    final key = _edgeKey(sectionY);
    final kept = _edgeCache[model];
    if (kept != null && kept.$1 == key) return kept;
    final shell = roofOn && !cutY.isFinite;
    final faces = <EdgeFace>[];
    for (final f in model.faces) {
      // What is faint is background: no lines through what is looked at.
      if (!visible(f) || f.alpha < 0.2) continue;
      if (f.layer == Layer3.buried || f.layer == Layer3.ceiling) continue;
      var pts = f.points;
      if (cutY.isFinite) {
        if (f.floorIndex < 0) continue;
        if (pts.every((q) => q.y > cutY)) continue;
        if (pts.any((q) => q.y > cutY)) {
          pts = clip(pts, (q) => cutY - q.y);
          if (pts.length < 3) continue;
        }
      }
      faces.add(EdgeFace(pts, f.normal, liftRank(f, shell), f.doubleSided));
    }
    if (cutY.isFinite) {
      for (final b in model.sections) {
        if (b.floor > settings.maxFloor ||
            b.lo.y >= cutY - 1e-3 ||
            b.hi.y <= cutY + 1e-3) {
          continue;
        }
        faces.add(EdgeFace([
          Vec3(b.lo.x, sectionY, b.lo.z),
          Vec3(b.lo.x, sectionY, b.hi.z),
          Vec3(b.hi.x, sectionY, b.hi.z),
          Vec3(b.hi.x, sectionY, b.lo.z),
        ], const Vec3(0, 1, 0)));
      }
    }
    final found = timed('scene3d.edges', () => featureEdges(faces));
    final entry = (key, found, null);
    _edgeCache[model] = entry;
    return entry;
  }

  /// How far toward the eye a face is drawn so that it stays in front of
  /// what it lies on: 0 not at all, 1 a floor finish, 2 a covering on it,
  /// 3 a roof slope over the wall tops (with the [shell] closed).
  static int liftRank(Face3 f, bool shell) => switch (f.layer) {
        Layer3.floorSurface => 1,
        Layer3.covering => 2,
        Layer3.sorted => f.covering && shell ? 3 : 0,
        _ => 0,
      };

  static const skyDay = Color(0xffDCE5E8);
  static const skyNight = Color(0xff0C1420);
  static const skyHologram = Color(0xff060A12);
  static const sectionFill = Color(0xff4E4A45);
  static const sectionSelected = Color(0xffB8742A);
  static const near = 0.05;

  Vec3 get sun {
    final a = northAngleDeg * math.pi / 180;
    final n = Vec3(math.sin(a), 0, -math.cos(a));
    final e = Vec3(math.cos(a), 0, math.sin(a));
    final day = settings.day;
    final tp = (settings.hour - day.noon) * math.pi / 12;
    final h = n * -math.cos(tp) + e * -math.sin(tp);
    final way = (settings.hour - day.noon) / (day.set - day.noon);
    final el = math.max(
        0.06, day.height * math.pi / 180 * math.cos(way * math.pi / 2));
    return (h * math.cos(el) + Vec3(0, math.sin(el), 0)).unit;
  }

  /// Whether the walker stands inside the house outline.
  bool get walkerInside =>
      camera.eye.x > 0 &&
      camera.eye.x < model.width &&
      camera.eye.z > 0 &&
      camera.eye.z < model.depth;

  SourceRef? pick(Offset p) {
    final frame = _gpuFrame;
    if (frame != null) return _pickRay(frame, p);
    // Front to back: the first opaque face under the finger decides, even
    // one that belongs to nothing (a roof hides the rooms under it).
    for (final i in _items.reversed) {
      if (i.stroke != 0 || !i.path.contains(p)) continue;
      if (i.source != null) return i.source;
      if (i.color.a >= 1) return null;
    }
    return null;
  }

  /// What the GPU drew under [p]: what the nearest face along the line of
  /// sight belongs to, if anything, as the canvas painter answers from its
  /// paths.
  SourceRef? _pickRay(GpuFrame frame, Offset p) {
    final size = _gpuSize;
    final focal = size.height / 2 / math.tan(camera.fov / 2);
    final d = camera.forward +
        camera.right * ((p.dx - size.width / 2) / focal) +
        camera.up * (-(p.dy - size.height / 2) / focal);
    final o = camera.eye;
    SourceRef? hit;
    var nearest = double.infinity;
    for (final (pts, source) in frame.picks) {
      for (var k = 1; k < pts.length - 1; k++) {
        // Möller–Trumbore, for the triangle pts[0], pts[k], pts[k + 1].
        final e1 = pts[k] - pts[0];
        final e2 = pts[k + 1] - pts[0];
        final h = d.cross(e2);
        final a = e1.dot(h);
        if (a.abs() < 1e-12) continue;
        final s = o - pts[0];
        final u = s.dot(h) / a;
        if (u < 0 || u > 1) continue;
        final q = s.cross(e1);
        final v = d.dot(q) / a;
        if (v < 0 || u + v > 1) continue;
        final t = e2.dot(q) / a;
        if (t > near && t < nearest) {
          nearest = t;
          hit = source;
        }
      }
    }
    return hit;
  }

  Offset? project(Vec3 c, Size size, double focal) {
    // Points clipped onto the near plane are still drawable.
    if (c.z < near * 0.5) return null;
    return Offset(size.width / 2 + c.x / c.z * focal,
        size.height / 2 - c.y / c.z * focal);
  }

  /// Keep the part of a polygon in front of the camera (camera space).
  List<Vec3> clipNear(List<Vec3> poly) => clip(poly, (p) => p.z - near);

  static List<Vec3> clip(List<Vec3> poly, double Function(Vec3) inside) {
    final out = <Vec3>[];
    for (var i = 0; i < poly.length; i++) {
      final a = poly[i];
      final b = poly[(i + 1) % poly.length];
      final da = inside(a);
      final db = inside(b);
      if (da >= 0) out.add(a);
      if ((da >= 0) != (db >= 0)) out.add(Vec3.lerp(a, b, da / (da - db)));
    }
    return out;
  }

  /// How solid [f] is drawn: lit windows glow through at night, and glass
  /// all but disappears from a line drawing.
  double faceAlpha(Face3 f) => f.glow && settings.night
      ? 0.62
      : settings.style == SceneStyle.lines && f.alpha < 1
          ? 0.08
          : f.alpha;

  /// The colour of [f] seen [distance] metres off on the side of [n]:
  /// [lit], and with haze where it [hazes].
  Color shade(Face3 f, Vec3 n, double distance, Vec3 light) {
    final c = lit(f, n, light);
    if (!hazes(f)) return c;
    final t = ((distance - 45) / 65).clamp(0.0, 1.0);
    final sky = this.sky;
    return Color.from(
        alpha: 1,
        red: c.r + (sky.r - c.r) * t,
        green: c.g + (sky.g - c.g) * t,
        blue: c.b + (sky.b - c.b) * t);
  }

  /// Whether [f] fades into the sky far off; the GPU does the same in
  /// shaders/gpu/scene.vert.
  bool hazes(Face3 f) =>
      !walk &&
      settings.style != SceneStyle.lines &&
      !settings.hologram &&
      !(f.glow && settings.night);

  /// The colour of [f] on the side of [n], in this light.
  Color lit(Face3 f, Vec3 n, Vec3 light) {
    final night = settings.night;
    final style = settings.style;
    final picked = f.source != null && f.source == selected;
    if (style == SceneStyle.lines) {
      // Paper: nothing is lit, the edges carry the drawing.
      return picked ? Color.lerp(paper, const Color(0xffE5952F), 0.45)! : paper;
    }
    if (settings.hologram) {
      // Glowing glass: the part's colour, brighter on faces turned up,
      // the picked part toward white.
      final up = n.y.abs() * 0.25;
      final k = picked ? 0.55 : 0.18 + up;
      return Color.lerp(f.color, const Color(0xffFFFFFF), k)!;
    }
    if (f.glow && night) return const Color(0xffFFC46B);
    // A white model keeps only glass apart from the card.
    final base = style == SceneStyle.white && f.alpha >= 1 ? card : f.color;
    double r = base.r;
    double g = base.g;
    double b = base.b;
    final up = n.y * 0.5 + 0.5;
    double lr;
    double lg;
    double lb;
    if (night) {
      // Moonlight outside; warm lamps inside when walking through (seen
      // only through the windows while standing outside).
      final lamp = walk && (walkerInside || f.interior) ? 0.5 : 0.0;
      final moon = math.max(0.0, n.dot(const Vec3(-0.45, 0.82, 0.35).unit));
      lr = 0.16 + 0.08 * up + 0.08 * moon + lamp;
      lg = 0.19 + 0.10 * up + 0.09 * moon + lamp * 0.82;
      lb = 0.26 + 0.14 * up + 0.12 * moon + lamp * 0.6;
    } else {
      // Soft sky light everywhere, warmer sunlight on faces toward the sun.
      final el = math.asin(light.y.clamp(-1.0, 1.0));
      final warm = math.min(1.0, el / 0.6);
      final s = math.max(0.0, n.dot(light)) * (0.55 + 0.45 * warm);
      final base = walk ? 0.66 : 0.60;
      lr = base + 0.18 * up + 0.24 * s;
      lg = base + 0.18 * up + 0.24 * s * (0.86 + 0.12 * warm);
      lb = base + 0.19 * up + 0.24 * s * (0.70 + 0.25 * warm);
    }
    r = (r * lr).clamp(0, 1);
    g = (g * lg).clamp(0, 1);
    b = (b * lb).clamp(0, 1);
    if (picked) {
      r = r * 0.55 + 0.45 * (0xE5 / 255);
      g = g * 0.55 + 0.45 * (0x95 / 255);
      b = b * 0.55 + 0.45 * (0x2F / 255);
    }
    return Color.from(alpha: 1, red: r, green: g, blue: b);
  }

  /// The share of its light a face lit as [shade] lights it loses where
  /// the sun does not reach: what the GPU darkens it by in shadow. Below
  /// zero for a face turned from the sun, which is in shadow everywhere;
  /// zero when nothing is lit by the sun.
  double shadowShare(Face3 f, Vec3 n, Vec3 light) {
    if (settings.night || settings.style == SceneStyle.lines || f.glow) {
      return 0;
    }
    final up = n.y * 0.5 + 0.5;
    final el = math.asin(light.y.clamp(-1.0, 1.0));
    final warm = math.min(1.0, el / 0.6);
    final toward = n.dot(light);
    final s = math.max(0.0, toward) * (0.55 + 0.45 * warm);
    final base = 0.60 + 0.18 * up;
    final lit = base + 0.24 * s * (0.86 + 0.12 * warm);
    final share = 1 - (base - shadowDepth) / lit;
    return toward > 0.02 ? share : -share;
  }

  /// How much of the sky's light a shadow takes besides the sun's, so that
  /// it reads as a shadow on a face the sun only grazes.
  static const shadowDepth = 0.09;

  /// The roof shows when switched on and every floor is shown.
  bool get roofOn =>
      settings.roof && settings.maxFloor >= model.elevations.length - 1;

  bool visible(Face3 f) {
    if (f.capOnly && (walk || settings.maxFloor != f.floorIndex)) return false;
    if (f.roof && (!roofOn || settings.cut) && !walk) return false;
    if (f.roof && walk && walkerInside) return false;
    if (f.furniture && !settings.furniture && !walk) return false;
    if (f.floorIndex > settings.maxFloor) return false;
    return true;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // The ground runs 70 m past the house: without an edge it covered
    // whatever is beside the view, the whole page under one sliding away.
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    timed('paint.scene3d', () => _paint(canvas, size));
    canvas.restore();
    sized('scene3d.drawn', () => _items.length);
    sized('scene3d.culled', () => culled);
  }

  void _paint(Canvas canvas, Size size) {
    final night = settings.night;
    final lineDrawing = settings.style == SceneStyle.lines;
    canvas.drawRect(Offset.zero & size, Paint()..color = sky);
    final focal = size.height / 2 / math.tan(camera.fov / 2);
    final light = sun;
    final cutY = settings.cut && !walk ? settings.cutHeight : double.infinity;
    final foundation = settings.foundation && !walk;
    _items = [];
    groundPath = null;
    culled = 0;
    // The view frustum, a few pixels wider for the seam hairlines.
    final tanH = (size.width / 2 + 3) / focal;
    final tanV = (size.height / 2 + 3) / focal;
    bool inView(Vec3 lo, Vec3 hi) {
      var behind = true;
      var left = true;
      var right = true;
      var below = true;
      var above = true;
      for (var i = 0; i < 8; i++) {
        final c = camera.toCamera(Vec3(i & 1 == 0 ? lo.x : hi.x,
            i & 2 == 0 ? lo.y : hi.y, i & 4 == 0 ? lo.z : hi.z));
        if (c.z >= near) behind = false;
        if (c.x <= c.z * tanH) right = false;
        if (c.x >= -c.z * tanH) left = false;
        if (c.y <= c.z * tanV) above = false;
        if (c.y >= -c.z * tanV) below = false;
      }
      return !(behind || left || right || below || above);
    }

    final screen = (Offset.zero & size).inflate(3);
    final shell = !walk && roofOn && !cutY.isFinite;
    // With the shell closed, enclosed faces can only be seen through the
    // window and door holes: their screen boxes are all that need drawing
    // inside it (portal culling, as in game engines' indoor scenes).
    List<Rect>? portals;
    final e = camera.eye;
    if (shell &&
        !(e.x > -0.5 &&
            e.x < model.width + 0.5 &&
            e.z > -0.5 &&
            e.z < model.depth + 0.5 &&
            e.y < model.height + 8)) {
      portals = [];
      for (final p in model.portals) {
        var lo = Offset.infinite;
        var hi = const Offset(-double.infinity, -double.infinity);
        for (var i = 0; i < 8 && portals != null; i++) {
          final c = camera.toCamera(Vec3(i & 1 == 0 ? p.lo.x : p.hi.x,
              i & 2 == 0 ? p.lo.y : p.hi.y, i & 4 == 0 ? p.lo.z : p.hi.z));
          final s = c.z < near ? null : project(c, size, focal);
          if (s == null) {
            portals = null;
            break;
          }
          lo = Offset(math.min(lo.dx, s.dx), math.min(lo.dy, s.dy));
          hi = Offset(math.max(hi.dx, s.dx), math.max(hi.dy, s.dy));
        }
        if (portals == null) break;
        final r = Rect.fromPoints(lo, hi).inflate(3);
        if (r.overlaps(screen)) portals.add(r);
      }
    }

    /// Whether a face drawn over [pts] (screen) would show at all.
    bool shows(List<Offset> pts, bool enclosed) {
      var l = double.infinity;
      var t = double.infinity;
      var r = -double.infinity;
      var b = -double.infinity;
      for (final p in pts) {
        if (p.dx < l) l = p.dx;
        if (p.dx > r) r = p.dx;
        if (p.dy < t) t = p.dy;
        if (p.dy > b) b = p.dy;
      }
      final box = Rect.fromLTRB(l, t, r, b);
      if (!box.overlaps(screen) ||
          (enclosed && portals != null && !portals.any(box.overlaps))) {
        culled++;
        return false;
      }
      return true;
    }

    void addPoly(List<Vec3> world, Color color, double alpha, int layer,
        SourceRef? source,
        {bool enclosed = false}) {
      final cam = clipNear([for (final p in world) camera.toCamera(p)]);
      if (cam.length < 3) return;
      final pts = [for (final c in cam) project(c, size, focal)!];
      if (!shows(pts, enclosed)) return;
      var depth = 0.0;
      for (final c in cam) {
        depth += c.z;
      }
      _items.add(_Item(null, color.withValues(alpha: alpha), depth / cam.length,
          layer, source,
          points: pts));
    }

    // The form's edges, stroked with each face as it is painted so that
    // whatever is painted after covers them like the face itself.
    final solid =
        drawsEdges && !fast ? edgeIndex(cutY.isFinite ? cutY : 0) : null;
    final edgeInk = edgeColor;
    final edgeStroke = edgeWidth;
    final ghosts = drawsGhosts ? _ghosts.$2 : null;
    final ghostInk = ghostColor;
    void addEdges(List<Vec3> world, int layer, {bool ghost = false}) {
      final index = ghost ? ghosts : solid;
      if (index == null || index.isEmpty) return;
      for (var k = 0; k < world.length; k++) {
        final p = world[k];
        final q = world[(k + 1) % world.length];
        for (final (f0, f1) in index.along(p, q)) {
          var a = camera.toCamera(Vec3.lerp(p, q, f0));
          var b = camera.toCamera(Vec3.lerp(p, q, f1));
          if (a.z <= near && b.z <= near) continue;
          if (a.z <= near) {
            a = Vec3.lerp(a, b, (near - a.z) / (b.z - a.z) + 1e-6);
          }
          if (b.z <= near) {
            b = Vec3.lerp(b, a, (near - b.z) / (a.z - b.z) + 1e-6);
          }
          final p0 = project(a, size, focal);
          final p1 = project(b, size, focal);
          if (p0 == null || p1 == null) continue;
          _items.add(_Item(
              Path()
                ..moveTo(p0.dx, p0.dy)
                ..lineTo(p1.dx, p1.dy),
              ghost ? ghostInk : edgeInk,
              (a.z + b.z) / 2,
              layer,
              null,
              stroke: edgeStroke));
        }
      }
    }

    // Ground: one large square, fading into the sky toward the horizon
    // (a screen-space gradient stands in for fog).
    final c = model.center;
    final g = model.groundLevel;
    if (settings.hologram) {
      // A two-metre drafting grid lies in model space, so it follows
      // orbit and zoom without relayout or extra scene faces.
      final extent = (math.max(model.width, model.depth) / 2).ceil() + 6;
      final grid = Path();
      void line(double x1, double z1, double x2, double z2) {
        final a = camera.toCamera(Vec3(c.x + x1, g - 0.1, c.z + z1));
        final b = camera.toCamera(Vec3(c.x + x2, g - 0.1, c.z + z2));
        if (a.z < near && b.z < near) return;
        final start = project(
            a.z < near ? Vec3.lerp(a, b, (near + .001 - a.z) / (b.z - a.z)) : a,
            size,
            focal);
        final end = project(
            b.z < near ? Vec3.lerp(b, a, (near + .001 - b.z) / (a.z - b.z)) : b,
            size,
            focal);
        if (start == null || end == null) return;
        grid
          ..moveTo(start.dx, start.dy)
          ..lineTo(end.dx, end.dy);
      }

      final bound = extent.clamp(4, 50).toDouble();
      for (double i = 0; i <= bound; i += 2) {
        line(-bound, i, bound, i);
        line(i, -bound, i, bound);
        if (i > 0) {
          line(-bound, -i, bound, -i);
          line(-i, -bound, -i, bound);
        }
      }
      canvas.drawPath(
          grid,
          Paint()
            ..color = const Color(0x3163B8DA)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.7);
    }
    const span = 70.0;
    final ground = lineDrawing
        ? paper
        : settings.style == SceneStyle.white
            ? (night
                ? _lit(const Color(0xffE4E3DF), true)
                : const Color(0xffE4E3DF))
            : _lit(Mat.ground, night);
    final groundPoly = clipNear([
      for (final p in [
        Vec3(c.x - span, g, c.z - span),
        Vec3(c.x - span, g, c.z + span),
        Vec3(c.x + span, g, c.z + span),
        Vec3(c.x + span, g, c.z - span),
      ])
        camera.toCamera(p)
    ]);
    if (groundPoly.length >= 3 &&
        !settings.hologram &&
        settings.backdrop == null) {
      final path = Path();
      for (var i = 0; i < groundPoly.length; i++) {
        final p = project(groundPoly[i], size, focal)!;
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      path.close();
      var dir = Vec3(camera.forward.x, 0, camera.forward.z);
      dir = dir.length < 1e-3 ? const Vec3(0, 0, -1) : dir.unit;
      double screenY(double distance) {
        final q = camera.toCamera(Vec3(camera.eye.x + dir.x * distance, g,
            camera.eye.z + dir.z * distance));
        return project(q, size, focal)?.dy ?? 0;
      }

      final nearY = screenY(40);
      final farY = screenY(110);
      final paint = Paint();
      if (!walk && (nearY - farY).abs() > 1) {
        paint.shader = ui.Gradient.linear(Offset(0, farY), Offset(0, nearY), [
          sky.withValues(alpha: foundation ? 0.28 : 1),
          ground.withValues(alpha: foundation ? 0.28 : 1)
        ]);
      } else {
        paint.color = ground.withValues(alpha: foundation ? 0.28 : 1);
      }
      groundPaint = paint;
      groundPath = path;
    }

    // Sun shadows of the house on the ground.
    if (!night && light.y > 0.05 && !walk && !fast && !lineDrawing) {
      final shadow = Path()..fillType = PathFillType.nonZero;
      for (final f in model.faces) {
        if (!f.castsShadow || f.layer != Layer3.sorted || !visible(f)) continue;
        if (f.normal.dot(light) <= 0) continue;
        final pts = <Offset>[];
        var ok = true;
        for (final p in f.points) {
          if (p.y > cutY) {
            ok = false;
            break;
          }
          final t = (p.y - g) / light.y;
          final q = camera
              .toCamera(Vec3(p.x - light.x * t, g + 0.001, p.z - light.z * t));
          final s = project(q, size, focal);
          if (s == null) {
            ok = false;
            break;
          }
          pts.add(s);
        }
        if (ok && pts.length >= 3) shadow.addPolygon(pts, true);
      }
      _items
          .add(_Item(shadow, Colors.black.withValues(alpha: 0.22), 0, 2, null));
    }

    // Where the device can, the faces go to the GPU, which keeps what is
    // in front in front for every pixel; nothing is sorted or split.
    ui.Image? gpuImage;
    _gpuFrame = null;
    final renderer = gpu;
    if (renderer != null && gpuDraws(this) && !size.isEmpty) {
      try {
        final frame = buildGpuFrame(this, size);
        // While a finger turns the view a sharp screen gets fewer pixels
        // than it has, though never less than two to a logical one.
        final ratio = fast
            ? math.min(pixelRatio, math.max(2.0, pixelRatio * 2 / 3))
            : pixelRatio;
        final scale = math.min(ratio, 4096 / math.max(size.width, size.height));
        gpuImage = renderer.draw(
            frame,
            math.max(1, (size.width * scale).round()),
            math.max(1, (size.height * scale).round()));
        _gpuFrame = frame;
        _gpuSize = size;
        sized('scene3d.gpuFaces', () => frame.mesh?.faces ?? 0);
      } catch (e) {
        // From here on the canvas paints, this frame included.
        SceneGpu.fail(e);
      }
    }
    // Otherwise they come out of the BSP tree farthest first, so
    // overlapping faces keep their true order from every angle (no flicker
    // while orbiting).
    var order = 0;
    if (gpuImage == null) {
      model.bsp.backToFront(inView: inView, camera.eye, (frag) {
        final f = frag.face;
        if (!visible(f)) return;
        if (f.layer == Layer3.buried && !foundation) return;
        if (f.layer == Layer3.ceiling && !walk) return;
        var pts = frag.points;
        if (cutY.isFinite && f.floorIndex >= 0) {
          if (pts.every((p) => p.y > cutY)) return;
          if (pts.any((p) => p.y > cutY)) {
            pts = clip(pts, (p) => cutY - p.y);
          }
          if (pts.length < 3) return;
        } else if (cutY.isFinite && f.floorIndex < 0) {
          return;
        }
        final toEye = camera.eye - pts.first;
        var n = f.normal;
        final facing = n.dot(toEye);
        // A face seen edge-on covers no area, but its seam-closing hairline
        // would still draw a light line across the wall in front of it.
        if (facing.abs() < 0.012 * toEye.length) return;
        if (facing <= 0) {
          if (!f.doubleSided && f.alpha >= 1 && !cutY.isFinite) return;
          n = n * -1;
        }
        // Shade by the whole face, not the fragment, so the pieces a BSP
        // split leaves share one colour and no seams show between them.
        var centre = const Vec3(0, 0, 0);
        for (final p in f.points) {
          centre = centre + p;
        }
        centre = centre * (1 / f.points.length);
        // With the roof on, the inside is only seen through glass: draw it
        // before the shell so walls and roof always cover it.
        final layer = switch (f.layer) {
          Layer3.buried => 0,
          Layer3.ground => 1,
          Layer3.floorSurface => 3,
          Layer3.covering => f.interior && shell ? 6 : 4,
          Layer3.ceiling => 5,
          // A roof seen from above caps the walls under it: wall tops that
          // meet the slope along its edges must not show through.
          Layer3.sorted => f.interior && shell
              ? 6
              : f.covering && shell && facing > 0
                  ? 8
                  : 7,
        };
        final alpha = faceAlpha(f);
        final before = _items.length;
        final enclosed = f.enclosed && shell;
        addPoly(pts, shade(f, n, (centre - camera.eye).length, light), alpha,
            layer, f.source,
            enclosed: enclosed);
        if (_items.length > before) addEdges(pts, layer, ghost: f.ghost);
        for (var i = before; i < _items.length; i++) {
          _items[i].order = order++;
        }
      });
      // Section fill: where the cut plane passes through a wall, its cut face
      // is filled solid (the poché of a CAD section) instead of leaving the
      // wall open as a hollow box. Seen from above the cut nothing else can
      // be in front of it, so it is drawn last.
      if (cutY.isFinite && camera.eye.y > cutY + 0.01) {
        for (final b in model.sections) {
          if (b.floor > settings.maxFloor ||
              b.lo.y >= cutY - 1e-3 ||
              b.hi.y <= cutY + 1e-3) {
            continue;
          }
          final before = _items.length;
          addPoly(
              [
                Vec3(b.lo.x, cutY, b.lo.z),
                Vec3(b.lo.x, cutY, b.hi.z),
                Vec3(b.hi.x, cutY, b.hi.z),
                Vec3(b.hi.x, cutY, b.lo.z),
              ],
              b.source != null && b.source == selected
                  ? sectionSelected
                  : sectionFill,
              1,
              9,
              b.source);
          if (_items.length > before) {
            addEdges([
              Vec3(b.lo.x, cutY, b.lo.z),
              Vec3(b.lo.x, cutY, b.hi.z),
              Vec3(b.hi.x, cutY, b.hi.z),
              Vec3(b.hi.x, cutY, b.lo.z),
            ], 9);
          }
          for (var i = before; i < _items.length; i++) {
            _items[i].order = order++;
          }
        }
      }
    }
    if (foundation) {
      for (final l in model.lines) {
        var a = camera.toCamera(l.a);
        var b = camera.toCamera(l.b);
        if (a.z <= near && b.z <= near) continue;
        if (a.z <= near) a = Vec3.lerp(a, b, (near - a.z) / (b.z - a.z) + 1e-6);
        if (b.z <= near) b = Vec3.lerp(b, a, (near - b.z) / (a.z - b.z) + 1e-6);
        final p0 = project(a, size, focal);
        final p1 = project(b, size, focal);
        if (p0 == null || p1 == null) continue;
        final path = Path()
          ..moveTo(p0.dx, p0.dy)
          ..lineTo(p1.dx, p1.dy);
        _items.add(_Item(path, l.color, (a.z + b.z) / 2, 0, null,
            stroke: (l.width * 6 / math.max(1.0, (a.z + b.z) / 2))
                .clamp(0.6, 3.0)));
      }
    }
    _items.sort((a, b) {
      final l = a.layer.compareTo(b.layer);
      if (l != 0) return l;
      // The foundation layer mixes faces with rebar lines: by depth.
      if (a.layer == 0 || a.order < 0 || b.order < 0) {
        return b.depth.compareTo(a.depth);
      }
      return a.order.compareTo(b.order);
    });
    final fill = Paint()..isAntiAlias = true;
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    var groundDrawn = false;
    void drawGround() {
      if (groundDrawn) return;
      groundDrawn = true;
      if (groundPath != null) canvas.drawPath(groundPath!, groundPaint!);
    }

    // While a finger turns the view, runs of plain faces go to the GPU as
    // one triangle batch each, in the same back-to-front order, instead of
    // one anti-aliased path (and seam hairline) per face: hundreds of draw
    // calls become a handful. At rest every face is drawn smooth again.
    var batchPos = Float32List(8192);
    var batchCol = Int32List(4096);
    var batched = 0;
    void flush() {
      if (batched == 0) return;
      final vertices = ui.Vertices.raw(ui.VertexMode.triangles,
          Float32List.sublistView(batchPos, 0, batched * 2),
          colors: Int32List.sublistView(batchCol, 0, batched));
      canvas.drawVertices(vertices, BlendMode.dst, Paint());
      vertices.dispose();
      batched = 0;
    }

    for (final i in _items) {
      if (fast && i.points != null && i.stroke == 0) {
        if (i.layer >= 1 && !groundDrawn) {
          flush();
          drawGround();
        }
        final p = i.points!;
        final color = i.color.toARGB32();
        while (batched + (p.length - 2) * 3 > batchCol.length) {
          batchPos = Float32List(batchPos.length * 2)..setAll(0, batchPos);
          batchCol = Int32List(batchCol.length * 2)..setAll(0, batchCol);
        }
        void corner(Offset at) {
          batchPos[batched * 2] = at.dx;
          batchPos[batched * 2 + 1] = at.dy;
          batchCol[batched++] = color;
        }

        for (var k = 1; k < p.length - 1; k++) {
          corner(p[0]);
          corner(p[k]);
          corner(p[k + 1]);
        }
        continue;
      }
      flush();
      if (i.layer >= 1) drawGround();
      if (i.stroke > 0) {
        canvas.drawPath(
            i.path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = i.stroke
              ..color = i.color);
        continue;
      }
      fill.color = i.color;
      canvas.drawPath(i.path, fill);
      // A hairline of the same colour closes anti-aliasing seams.
      if (i.color.a > 0.95) {
        edge.color = i.color;
        canvas.drawPath(i.path, edge);
      }
    }
    flush();
    drawGround();
    if (gpuImage != null) {
      canvas.drawImageRect(
          gpuImage,
          Rect.fromLTWH(
              0, 0, gpuImage.width.toDouble(), gpuImage.height.toDouble()),
          Offset.zero & size,
          Paint()..filterQuality = FilterQuality.low);
      gpuImage.dispose();
    }
    if (labels && !walk && (settings.cut || !roofOn)) {
      // Nearest rooms first; a tag that would cover one already placed
      // tries just above or below, and is left out if neither is free
      // (map labels thin out the same way).
      var tagFloor = math.min(settings.maxFloor, model.elevations.length - 1);
      while (tagFloor > 0 && model.elevations[tagFloor] >= cutY - 0.05) {
        tagFloor--;
      }
      final tags = <(Offset, double, Label3)>[];
      for (final l in model.labels) {
        // Only the rooms of the highest floor shown are open to view: the
        // floors under it (or a floor wholly above the cut) are covered,
        // and their tags would float on the walls above them.
        if (l.floorIndex != tagFloor) continue;
        final at = Vec3(l.at.x, math.min(l.at.y, cutY - 0.2), l.at.z);
        final c = camera.toCamera(at);
        final s = project(c, size, focal);
        if (s == null) continue;
        tags.add((s, c.z, l));
      }
      tags.sort((a, b) => a.$2.compareTo(b.$2));
      final placed = <Rect>[];
      for (final (s, _, l) in tags) {
        final t = tagPainter(l.title, l.subtitle);
        final w = t.width + 16;
        final h = t.height + 8;
        for (final dy in [0.0, -h * 0.6, h * 0.6]) {
          final box =
              Rect.fromCenter(center: s.translate(0, dy), width: w, height: h);
          if (placed.any((p) => p.inflate(2).overlaps(box))) continue;
          if (!(Offset.zero & size).inflate(-2).contains(box.center)) break;
          placed.add(box);
          drawTag(canvas, box, t);
          break;
        }
      }
    }
  }

  static Color _lit(Color c, bool night) => night
      ? Color.from(
          alpha: 1, red: c.r * 0.22, green: c.g * 0.25, blue: c.b * 0.32)
      : Color.from(
          alpha: 1, red: c.r * 0.95, green: c.g * 0.95, blue: c.b * 0.92);

  /// Laid-out room tags, kept between frames: laying out text for every
  /// room on every frame of an orbit cost more than drawing the house.
  static final _tags = <(String, String), TextPainter>{};

  TextPainter tagPainter(String title, String sub) {
    if (_tags.length > 300) _tags.clear();
    return _tags[(title, sub)] ??= _layoutTag(title, sub);
  }

  static TextPainter _layoutTag(String title, String sub) => TextPainter(
      text: TextSpan(children: [
        TextSpan(
            text: title,
            style: const TextStyle(
                fontFamily: 'Inter',
                fontFamilyFallback: ['PingFang SC', 'Noto Sans SC'],
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700)),
        TextSpan(
            text: '\n$sub',
            style: const TextStyle(
                fontFamily: 'JetBrainsMono',
                color: Color(0xffF2B867),
                fontSize: 11)),
      ]),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr)
    ..layout();

  void drawTag(Canvas canvas, Rect box, TextPainter t) {
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(8)),
        Paint()..color = const Color(0xd11C2326));
    t.paint(canvas, box.topLeft + const Offset(8, 4));
  }

  /// Repaints only when what it shows changed: a rebuild of the editor
  /// around the view (a button's ripple, the perf meter) costs nothing.
  @override
  bool shouldRepaint(covariant ScenePainter old) {
    final changed = !identical(model, old.model) ||
        !_sameCamera(camera, old.camera) ||
        settings != old.settings ||
        northAngleDeg != old.northAngleDeg ||
        walk != old.walk ||
        labels != old.labels ||
        selected != old.selected ||
        fast != old.fast ||
        !identical(gpu, old.gpu) ||
        pixelRatio != old.pixelRatio;
    // The old picture stays on screen, so what a finger is on is asked of
    // what the old painter drew: this one never draws.
    if (!changed) {
      _items = old._items;
      _gpuFrame = old._gpuFrame;
      _gpuSize = old._gpuSize;
    }
    return changed;
  }

  static bool _same(Vec3 a, Vec3 b) => a.x == b.x && a.y == b.y && a.z == b.z;
  static bool _sameCamera(Camera a, Camera b) =>
      identical(a, b) ||
      _same(a.eye, b.eye) &&
          _same(a.forward, b.forward) &&
          _same(a.up, b.up) &&
          a.fov == b.fov;
}

/// Orbit and walk-through views of the house.
/// A handle on a [SceneView] for taking a still picture of what it shows.
class SceneStill {
  Future<Uint8List?> Function(int longSide)? _take;

  /// The view as a PNG, [longSide] pixels along its longer side; null
  /// when no view is showing.
  Future<Uint8List?> png({int longSide = 2400}) async =>
      await _take?.call(longSide);
}

class SceneView extends StatefulWidget {
  const SceneView(
      {super.key,
      required this.doc,
      required this.derived,
      required this.roomName,
      required this.settings,
      required this.walk,
      this.view = 'iso',
      this.viewToken = 0,
      this.walkStart,
      this.walkFloor = 0,
      this.onPick,
      this.selected,
      this.outsideLabel = 'outside',
      this.inWallLabel = 'wall',
      this.areaUnit = 'm²',
      this.adjusting = false,
      this.still,
      this.cost,
      this.tags = const [],
      this.tagStyle,
      this.tagObstacles = const [],
      this.tagCorner = Size.zero,
      this.tagLeast = 0,
      this.marks = const [],
      this.study,
      this.snug = false,
      this.sidePad = 0,
      this.overlay,
      this.homeButton});

  /// Sizes standing on the house, in the colours of [tagStyle].
  final List<SceneMark> marks;

  /// A place looked at closely; the camera goes there and comes back.
  final SceneStudy? study;

  /// The house fills the view, for a small one with nothing else in it.
  final bool snug;

  /// So much of either side of the view the house keeps clear of: what
  /// stands there is the page's, and the house can still be turned into it.
  final double sidePad;

  /// What the page draws over the house, told where things are in it.
  final Widget Function(BuildContext context, SceneShot shot)? overlay;

  /// The button that puts the view back, shown once a finger has turned it.
  final Widget Function(VoidCallback home)? homeButton;

  /// So many labels stand however small the house is in the view; the rest
  /// come as it is brought nearer.
  final int tagLeast;

  /// Labels to stand by parts of the house, dearest first, in the
  /// colours of [tagStyle]; the view's top right corner of [tagCorner]
  /// is kept free of them, for a button the page puts there.
  final List<SceneTag> tags;
  final SceneTagStyle? tagStyle;
  final Size tagCorner;
  final List<Rect> tagObstacles;

  /// The cost view's look: the house coloured by part, or taken apart.
  final CostLook? cost;

  /// Whether the page is moving a setting continuously, such as the
  /// section height; frames are drawn as while orbiting.
  final bool adjusting;

  /// Takes pictures of this view for whoever holds it.
  final SceneStill? still;
  final HouseDocument doc;
  final DerivedHouse derived;
  final String Function(Room) roomName;
  final SceneSettings settings;
  final bool walk;

  /// Camera preset (iso, front, back, side, top); a new token re-applies it.
  final String view;
  final int viewToken;

  /// Plan point (mm) and floor to stand at; a new token moves there.
  final ({
    int floorIndex,
    double x,
    double y,
    double yaw,
    int token
  })? walkStart;
  final int walkFloor;
  final ValueChanged<SourceRef?>? onPick;
  final SourceRef? selected;
  final String outsideLabel;
  final String inWallLabel;
  final String areaUnit;
  @override
  State<SceneView> createState() => SceneViewState();
}

/// Where the things of the house are in the frame just drawn.
class SceneShot {
  const SceneShot(
      this.size, this.pointOf, this.partBox, this.eye, this.studyOpen);
  final Size size;

  /// Where a place in the house, in metres, is in the view; null when it is
  /// behind the eye.
  final Offset? Function(Vec3 p) pointOf;

  /// The box a part of the house stands in now, taken apart or not; or the
  /// one [source] of it alone, with the way it looks out of the house.
  final ({Vec3 low, Vec3 high, Vec3? out})? Function(String part,
      {SourceRef? source}) partBox;
  final Vec3 eye;

  /// How far what a close-up adds has come out of the house, 0 to 1.
  final double studyOpen;
}

class SceneViewState extends State<SceneView> with TickerProviderStateMixin {
  late SceneModel model;

  /// The house as built, before the cost view colours it.
  late SceneModel baseModel;
  CostLook? costKey;
  Object? modelKey;
  double yaw = 0;
  double pitch = 0;
  double distance = 20;
  Vec3 target = const Vec3(0, 0, 0);
  double startDistance = 20;

  /// Size of the view at the last layout, for finger-exact pan and zoom.
  Size viewSize = const Size(400, 400);
  double startRotation = 0;

  /// Orbit speed (radians per second) left by a flick, decaying to rest.
  double spinYaw = 0;
  double spinPitch = 0;
  late final Ticker spin = createTicker(coast);

  /// Fingers or buttons down on the view.
  int touching = 0;

  /// A finger is on the view, it is still spinning, or the page around it
  /// is changing what it shows (the section slider): frames are drawn fast.
  bool get interacting =>
      touching > 0 || spin.isActive || motion.isActive || widget.adjusting;
  Duration spinLast = Duration.zero;

  // Walk state: world position, look angles.
  double wx = 0;
  double wz = 0;
  double wYaw = 0;
  double wPitch = 0;
  int floor = 0;
  Offset joy = Offset.zero;
  int? joyPointer;
  final keys = <LogicalKeyboardKey>{};
  late final Ticker ticker;
  Duration last = Duration.zero;
  ScenePainter? painter;
  final focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    ticker = createTicker(tick);
    // The canvas paints until the GPU renderer is ready, and for good on
    // a device that has none.
    if (SceneGpu.instance == null) {
      SceneGpu.prepare().then((_) {
        if (mounted && SceneGpu.instance != null) setState(() {});
      });
    }
    rebuild();
    applyView(widget.view);
    placeWalker();
    // A page that begins at a close-up opens it as it comes.
    if (widget.study != null) startMotion();
    if (widget.walk) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    ticker.dispose();
    spin.dispose();
    motion.dispose();
    focusNode.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SceneView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget;
    final study = widget.study;
    if (study?.id != old.study?.id) {
      // Nothing carries over to another place; what is left closes at once,
      // for the camera is on its way from it.
      studyOpen = 0;
      if (old.study == null) {
        beforeStudy = turned
            ? (
                pose: (
                  target: target,
                  distance: distance,
                  yaw: yaw,
                  pitch: pitch
                ),
                lift: old.cost?.lift
              )
            : null;
      }
      rebuild();
      recolour();
      final hand = study == null ? beforeStudy : null;
      if (study != null) {
        goHome();
      } else if (hand != null && hand.lift == widget.cost?.lift) {
        flyToPose(hand.pose);
        turned = true;
        framed = false;
        focusFramed = false;
      } else if (costKey?.focus != null) {
        lookAtFocus(costKey?.focus);
      } else {
        goHome();
      }
    } else {
      rebuild();
      if (!identical(study, old.study)) recolour();
    }
    if (widget.snug && old.viewToken == widget.viewToken) {
      // Seen from elsewhere, the house is gone round to, not jumped to.
      if (old.view != widget.view && framed) flyToPose(homePose());
    } else if (old.viewToken != widget.viewToken || old.view != widget.view) {
      applyView(widget.view);
    }
    if (old.walkStart?.token != widget.walkStart?.token ||
        old.walkFloor != widget.walkFloor) {
      placeWalker();
    }
    if (!widget.walk && ticker.isActive) ticker.stop();
  }

  void rebuild() {
    final key = (
      widget.doc,
      widget.settings.furniture,
      widget.settings.foundation,
      widget.settings.roof,
      widget.settings.site,
      widget.walk,
      widget.areaUnit,
      widget.outsideLabel
    );
    final cost = widget.walk ? null : widget.cost;
    if (key == modelKey && cost == costKey) return;
    final lookOnly = key == modelKey;
    final old = costKey;
    costKey = cost;
    if (!lookOnly) {
      modelKey = key;
      baseModel = buildScene(
          widget.doc,
          widget.derived,
          SceneOptions(
              roof: widget.settings.roof,
              furniture: widget.settings.furniture,
              foundation: widget.settings.foundation,
              site: widget.settings.site,
              walk: widget.walk),
          widget.roomName,
          areaUnit: widget.areaUnit);
    }
    // The house opens and closes over a moment; a view that starts taken
    // apart starts that way.
    if (cost == null || old == null || !mounted || widget.adjusting) {
      shownLift = cost?.lift ?? 0;
    }
    recolour();
    if (!mounted) return;
    final moves = cost != null && cost.lift != shownLift;
    // Taken apart and put together again, the house is seen from where it
    // was seen before. One that stands taken apart to begin with goes by
    // whether a finger has turned it, below.
    if (!widget.snug && moves && cost.lift > 0 && old?.focus == null) {
      beforeLift ??= (
        pose: (target: target, distance: distance, yaw: yaw, pitch: pitch),
        framed: framed
      );
    }
    settled =
        moves ? costScene(baseModel, widget.doc, widget.derived, cost) : model;
    if (moves) startMotion();
    // At a close-up the camera answers to that alone.
    if (widget.study != null) return;
    // Under the finger the house opens and is framed at once.
    if (widget.snug && widget.adjusting) {
      if (framed) applyView(widget.view);
      return;
    }
    if ((cost?.natural != true || cost!.ghosts) &&
        (cost?.focus != old?.focus || cost?.source != old?.source)) {
      lookAtFocus(cost?.focus);
      if (cost?.focus == null && cost?.lift == 0) beforeLift = null;
    } else if (moves && cost.lift == 0 && beforeLift != null) {
      flyToPose(beforeLift!.framed ? framePose() : beforeLift!.pose);
      framed = beforeLift!.framed;
      beforeLift = null;
    } else if (moves && framed) {
      // The house grows as it opens: an untouched view keeps all of it.
      flyToPose(framePose());
    } else if (!lookOnly && framed && !widget.walk) {
      // A house that grew or shrank (a floor added, walls moved) is framed
      // again while the view is still the untouched preset.
      widget.snug ? flyToPose(framePose()) : applyView(widget.view);
    } else if (widget.snug && old != null && old != cost && framed) {
      flyToPose(framePose());
    }
    // Turned by hand, it is still seen from that side: from where it was
    // before when it goes back, from farther off when it has outgrown the
    // view.
    if (widget.snug && moves && !framed && !focusFramed) {
      final now = (target: target, distance: distance, yaw: yaw, pitch: pitch);
      if (old != null) handPoses[old.lift] = now;
      final whole = frameFrom(yaw, pitch);
      final pose =
          handPoses[cost.lift] ?? (whole.distance > distance ? whole : null);
      if (pose != null) flyToPose(pose);
    }
  }

  /// Where a view turned by hand stood, by how far the house was apart.
  final handPoses =
      <double, ({Vec3 target, double distance, double yaw, double pitch})>{};

  /// Where a finger had turned the house to before a close-up, and how far
  /// apart it stood: the way back leads there.
  ({
    ({Vec3 target, double distance, double yaw, double pitch}) pose,
    double? lift
  })? beforeStudy;

  /// Where the house was looked at from before it was taken apart.
  ({
    ({Vec3 target, double distance, double yaw, double pitch}) pose,
    bool framed
  })? beforeLift;

  /// The house as it will stand once it has opened or closed: what the
  /// camera goes to, so it arrives with the house and not a step after.
  late SceneModel settled;

  double get aspect => viewSize.isEmpty
      ? 1.5
      : math.max(40, viewSize.width - 2 * widget.sidePad) / viewSize.height;

  /// The corners of what is looked at: what is only a faint shell round it
  /// does not count.
  SceneModel? _cornersOf;
  List<Vec3> _corners = const [];
  List<Vec3> get corners {
    if (identical(_cornersOf, settled)) return _corners;
    final seen = <(double, double, double), Vec3>{};
    void add(Iterable<Face3> faces) {
      for (final f in faces) {
        for (final p in f.points) {
          seen[(p.x, p.y, p.z)] = p;
        }
      }
    }

    add(settled.faces.where((f) => f.ghost || f.alpha >= 0.3));
    if (seen.isEmpty) add(settled.faces);
    _cornersOf = settled;
    return _corners = seen.values.toList();
  }

  /// Where the untouched view stands to have the whole house in it.
  ({Vec3 target, double distance, double yaw, double pitch}) framePose() {
    final p = viewPose(settled, widget.view, aspect: aspect);
    return widget.snug ? frameFrom(p.yaw, p.pitch) : p;
  }

  /// The whole house, filling the view, from the side of [yaw] and [pitch].
  ({Vec3 target, double distance, double yaw, double pitch}) frameFrom(
      double yaw, double pitch) {
    final fit = snugFit(corners, yaw, pitch, aspect: aspect);
    return (target: fit.target, distance: fit.distance, yaw: yaw, pitch: pitch);
  }

  /// How far the house is taken apart right now, on its way to the look
  /// asked for.
  double shownLift = 0;

  void recolour() {
    final cost = costKey;
    model = cost == null
        ? baseModel
        : costScene(
            baseModel, widget.doc, widget.derived, cost.withLift(shownLift));
    final extra = widget.study?.faces?.call(studyShown) ?? const <Face3>[];
    if (extra.isEmpty) return;
    final m = model;
    model = SceneModel([...m.faces, ...extra], m.lines, m.labels, m.colliders,
        m.elevations, m.width, m.depth, m.height, m.groundLevel, m.frontZ)
      ..portals.addAll(m.portals)
      ..sections.addAll(m.sections);
  }

  /// How far what a close-up adds has come out of the house, 0 to 1.
  double studyOpen = 0;
  double get studyShown => Curves.easeInOutCubic.transform(studyOpen);

  /// A finger has turned the view away from where the page put it.
  bool turned = false;

  /// Where the page wants the camera: at the close-up, or at the house.
  ({Vec3 target, double distance, double yaw, double pitch}) homePose() {
    final s = widget.study;
    if (s == null) return framePose();
    final fit = snugFit([
      for (final x in [s.low.x, s.high.x])
        for (final y in [s.low.y, s.high.y])
          for (final z in [s.low.z, s.high.z]) Vec3(x, y, z)
    ], s.yaw, s.pitch, aspect: aspect);
    return (
      target: fit.target,
      distance: fit.distance,
      yaw: s.yaw,
      pitch: s.pitch
    );
  }

  void goHome() {
    handPoses.clear();
    turned = false;
    framed = true;
    focusFramed = false;
    flyToPose(homePose());
  }

  /// The view is the finger's from here on.
  void takeOver() {
    handPoses.clear();
    framed = false;
    focusFramed = false;
    flyAt = 1;
    turned = true;
  }

  /// The camera's way from one pose to another, and how far along it is.
  ({Vec3 target, double distance, double yaw, double pitch})? flyFrom;
  ({Vec3 target, double distance, double yaw, double pitch})? flyTo;
  double flyAt = 1;

  /// How long the way takes: a long one, round the house or from the whole
  /// of it to one wall, is given longer, so that nothing rushes past.
  double flyTime = 0.42;

  /// The camera was turned to a part by [lookAtFocus], not by hand.
  bool focusFramed = false;
  late final Ticker motion = createTicker(animate);
  Duration motionLast = Duration.zero;

  void startMotion() {
    if (motion.isActive) return;
    motionLast = Duration.zero;
    motion.start();
  }

  void flyToPose(
      ({Vec3 target, double distance, double yaw, double pitch}) pose) {
    if (spin.isActive) stopSpin();
    flyFrom = (target: target, distance: distance, yaw: yaw, pitch: pitch);
    // The short way round.
    var dy = (pose.yaw - yaw) % (2 * math.pi);
    if (dy > math.pi) dy -= 2 * math.pi;
    flyTo = (
      target: pose.target,
      distance: pose.distance,
      yaw: yaw + dy,
      pitch: pose.pitch
    );
    flyAt = 0;
    flyTime = (0.42 +
            0.1 * dy.abs() +
            0.2 * math.log(pose.distance / math.max(distance, 0.1)).abs())
        .clamp(0.42, 0.8);
    startMotion();
  }

  /// Turns the camera to [part], or back to the whole house.
  void lookAtFocus(String? part) {
    final house = framePose();
    final box = part == null
        ? null
        : partBounds(baseModel, widget.doc, widget.derived, part,
            source: costKey?.source, look: costKey ?? const CostLook());
    if (box == null) {
      if (part == null && (focusFramed || framed)) {
        focusFramed = false;
        framed = true;
        flyToPose(house);
      }
      return;
    }
    final (:low, :high, floor: _) = box;
    final (lo, hi) = (low, high);
    final (hlo, hhi) = settled.bounds;
    // A part as big as the house (the outside walls) is shown by showing
    // the house.
    if ((hi - lo).length > 0.8 * (hhi - hlo).length) {
      if (focusFramed) {
        focusFramed = false;
        framed = true;
        flyToPose(house);
      }
      return;
    }
    // From where the camera is, a little from above for what lies flat.
    final flat = (hi.y - lo.y) < 0.35 * math.max(hi.x - lo.x, hi.z - lo.z);
    final p = flat ? math.max(pitch, 0.6) : pitch.clamp(0.2, 1.1);
    final fit = fitDistance(lo, hi, yaw, p, aspect: aspect) * 1.35;
    framed = false;
    focusFramed = true;
    flyToPose((
      target: Vec3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2),
      distance: math.min(fit, house.distance),
      yaw: yaw,
      pitch: p
    ));
  }

  void animate(Duration now) {
    // Where motion is not wanted everything is where it goes at once.
    final dt = MediaQuery.maybeDisableAnimationsOf(context) ?? false
        ? 10.0
        : motionLast == Duration.zero
            ? 1 / 60
            : math.min(0.05, (now - motionLast).inMicroseconds / 1e6);
    motionLast = now;
    final want = costKey?.lift ?? 0;
    var busy = false;
    setState(() {
      if (shownLift != want) {
        final step = dt / 0.45;
        shownLift = shownLift < want
            ? math.min(want, shownLift + step)
            : math.max(want, shownLift - step);
        recolour();
        busy = shownLift != want;
      }
      if (widget.study != null && studyOpen < 1) {
        studyOpen = math.min(1, studyOpen + dt / 0.6);
        if (widget.study?.faces != null) recolour();
        busy = busy || studyOpen < 1;
      }
      final from = flyFrom;
      final to = flyTo;
      if (flyAt < 1 && from != null && to != null) {
        flyAt = math.min(1, flyAt + dt / flyTime);
        final t = Curves.easeInOutSine.transform(flyAt);
        target = from.target + (to.target - from.target) * t;
        // By the same part each step: things grow at an even pace.
        distance =
            from.distance * math.pow(to.distance / from.distance, t).toDouble();
        yaw = from.yaw + (to.yaw - from.yaw) * t;
        pitch = from.pitch + (to.pitch - from.pitch) * t;
        busy = busy || flyAt < 1;
      }
    });
    if (!busy) motion.stop();
  }

  /// Closest the orbit camera may come to its target along the current
  /// direction: the eye stays outside the house (above the cut when the
  /// house is cut open), so zooming or panning never puts it inside a
  /// wall, where the exterior view shows only wall faces from up close.
  double get minDistance {
    if (widget.study != null ||
        // On its way back out from a close-up.
        flyAt < 1 && flyFrom != null && turned == false && framed ||
        costKey?.source != null ||
        costKey?.render == CostRender.xray) {
      return 0.8;
    }
    var (lo, hi) = model.bounds;
    final s = widget.settings;
    if (s.cut) hi = Vec3(hi.x, math.min(hi.y, s.cutHeight), hi.z);
    const margin = 1.5;
    lo = lo - const Vec3(margin, margin, margin);
    hi = hi + const Vec3(margin, margin, margin);
    final d = Vec3(math.cos(pitch) * math.sin(yaw), math.sin(pitch),
        math.cos(pitch) * math.cos(yaw));
    // Where the ray from the target toward the eye leaves the box.
    var tNear = -double.infinity;
    var tFar = double.infinity;
    for (final (o, v, a, b) in [
      (target.x, d.x, lo.x, hi.x),
      (target.y, d.y, lo.y, hi.y),
      (target.z, d.z, lo.z, hi.z),
    ]) {
      if (v.abs() < 1e-9) {
        if (o < a || o > b) return 3;
        continue;
      }
      var t0 = (a - o) / v;
      var t1 = (b - o) / v;
      if (t0 > t1) (t0, t1) = (t1, t0);
      tNear = math.max(tNear, t0);
      tFar = math.min(tFar, t1);
    }
    if (tFar < math.max(tNear, 0)) return 3;
    return math.max(3, tFar);
  }

  /// The camera still shows a preset view as framed, untouched: when the
  /// view changes size (rotating the phone, opening a panel) it is framed
  /// again for the new shape.
  bool framed = false;

  void applyView(String view) {
    framed = true;
    turned = false;
    if (spin.isActive) stopSpin();
    final pose =
        widget.snug ? framePose() : viewPose(model, view, aspect: aspect);
    target = pose.target;
    distance = pose.distance;
    yaw = pose.yaw;
    pitch = pose.pitch;
  }

  void placeWalker() {
    final start = widget.walkStart;
    if (start != null) {
      floor = start.floorIndex.clamp(0, model.elevations.length - 1);
      wx = start.x / 1000;
      wz = model.depth - start.y / 1000;
      wYaw = start.yaw;
      wPitch = 0;
      return;
    }
    floor = widget.walkFloor.clamp(0, model.elevations.length - 1);
    // Outside the front, far enough back to see the whole front (at 4 m
    // the wall filled the view and gave no sense of where one stood).
    final back = math.max(8.0, model.width * 0.75);
    wx = model.width / 2;
    wz = model.frontZ > 0 ? model.depth + back : -back;
    wYaw = model.frontZ > 0 ? 0 : math.pi;
    wPitch = 0;
  }

  /// Stand at a plan point (mm) facing [yaw].
  @visibleForTesting
  void standAt(double x, double y, double yawValue, int floorIndex) =>
      setState(() {
        floor = floorIndex;
        wx = x / 1000;
        wz = model.depth - y / 1000;
        wYaw = yawValue;
        wPitch = 0;
      });

  bool blocked(double x, double z) {
    const r = 0.22;
    for (final c in model.colliders) {
      if (c.floorIndex != floor) continue;
      final cx = x.clamp(c.x0, c.x1);
      final cz = z.clamp(c.z0, c.z1);
      if ((x - cx) * (x - cx) + (z - cz) * (z - cz) < r * r) return true;
    }
    return false;
  }

  /// Run the movement loop while a key or the joystick is held.
  void move() {
    if (!widget.walk || ticker.isActive) return;
    last = Duration.zero;
    ticker.start();
  }

  void tick(Duration now) {
    final dt = math.min(0.05, (now - last).inMicroseconds / 1e6);
    last = now;
    var forward = -joy.dy;
    var strafe = joy.dx;
    bool k(LogicalKeyboardKey key) => keys.contains(key);
    if (k(LogicalKeyboardKey.keyW) || k(LogicalKeyboardKey.arrowUp)) {
      forward += 1;
    }
    if (k(LogicalKeyboardKey.keyS) || k(LogicalKeyboardKey.arrowDown)) {
      forward -= 1;
    }
    if (k(LogicalKeyboardKey.keyA)) strafe -= 1;
    if (k(LogicalKeyboardKey.keyD)) strafe += 1;
    var turn = 0.0;
    if (k(LogicalKeyboardKey.arrowLeft)) turn += 1.8 * dt;
    if (k(LogicalKeyboardKey.arrowRight)) turn -= 1.8 * dt;
    if (forward == 0 && strafe == 0 && turn == 0) {
      // Idle: stop asking for frames until the next input.
      if (joyPointer == null && keys.isEmpty) ticker.stop();
      return;
    }
    final sp = 1.7 * dt;
    final sy = math.sin(wYaw);
    final cy = math.cos(wYaw);
    final dx = (-sy * forward + cy * strafe) * sp;
    final dz = (-cy * forward - sy * strafe) * sp;
    setState(() {
      wYaw += turn;
      if (!blocked(wx + dx, wz)) wx += dx;
      if (!blocked(wx, wz + dz)) wz += dz;
    });
  }

  /// Pixels to world metres at the orbit target's depth.
  double get metresPerPixel {
    final focal = viewSize.height / 2 / math.tan(42 * math.pi / 180 / 2);
    return distance / focal;
  }

  /// Move the target so the content under the fingers follows them
  /// exactly, as in map and CAD viewers.
  void panBy(Offset delta) {
    final cam = orbitCamera(target, yaw, pitch, distance);
    final k = metresPerPixel;
    target = target - cam.right * (delta.dx * k) + cam.up * (delta.dy * k);
  }

  /// Zoom to [next] keeping the point under [focal] (view-local) still.
  void zoomAt(Offset focal, double wanted) {
    final double next = wanted.clamp(math.min(minDistance, 90.0), 90.0);
    final cam = orbitCamera(target, yaw, pitch, distance);
    final f = viewSize.height / 2 / math.tan(cam.fov / 2);
    final dx = focal.dx - viewSize.width / 2;
    final dy = focal.dy - viewSize.height / 2;
    target = target + (cam.right * dx - cam.up * dy) * ((distance - next) / f);
    distance = next;
  }

  void stopSpin() {
    spinYaw = 0;
    spinPitch = 0;
    if (spin.isActive) {
      spin.stop();
      // Back to full quality once the coasting ends.
      if (mounted && touching == 0) setState(() {});
    }
  }

  void release() {
    touching = math.max(0, touching - 1);
    // Redraw in full now; a flick that starts coasting right after redraws
    // plainly again from its own frames.
    if (mounted && !interacting) setState(() {});
  }

  /// Let a flick keep turning the house for a moment (inertia).
  void coast(Duration now) {
    final dt = spinLast == Duration.zero
        ? 1 / 60
        : math.min(0.05, (now - spinLast).inMicroseconds / 1e6);
    spinLast = now;
    final decay = math.exp(-5 * dt);
    spinYaw *= decay;
    spinPitch *= decay;
    if (spinYaw.abs() < 0.02 && spinPitch.abs() < 0.02) {
      stopSpin();
      return;
    }
    setState(() {
      yaw += spinYaw * dt;
      pitch = (pitch + spinPitch * dt)
          .clamp(5 * math.pi / 180, 89.5 * math.pi / 180);
    });
  }

  Camera get camera {
    if (widget.walk) {
      final eyeY =
          (floor < model.elevations.length ? model.elevations[floor] : 0) + 1.6;
      final f = Vec3(-math.sin(wYaw) * math.cos(wPitch), math.sin(wPitch),
          -math.cos(wYaw) * math.cos(wPitch));
      return Camera(Vec3(wx, eyeY, wz), f, 72 * math.pi / 180);
    }
    return orbitCamera(target, yaw, pitch, distance);
  }

  bool get walkerOutside =>
      wx <= 0 || wx >= model.width || wz <= 0 || wz >= model.depth;

  /// Room name (or outside / in a wall) under the walker.
  String get whereAmI {
    final px = wx * 1000;
    final py = (model.depth - wz) * 1000;
    if (px < 0 || py < 0 || wx > model.width || wz > model.depth || wz < 0) {
      return widget.outsideLabel;
    }
    final g = widget.derived.floors[floor].base;
    final i = g.axes.v.indexWhere((a) => a.pos > px) - 1;
    final j = g.axes.h.indexWhere((a) => a.pos > py) - 1;
    final id = g.owners[Cell(i, j)];
    final room =
        widget.doc.floors[floor].rooms.where((r) => r.id == id).firstOrNull;
    return room == null ? widget.inWallLabel : widget.roomName(room);
  }

  void turnStart(ScaleStartDetails _) {
    stopSpin();
    startDistance = distance;
    startRotation = 0;
  }

  void turn(ScaleUpdateDetails d) => setState(() {
        if (widget.walk) {
          wYaw -= d.focalPointDelta.dx * 0.006;
          wPitch = (wPitch - d.focalPointDelta.dy * 0.005).clamp(-1.2, 1.2);
          return;
        }
        takeOver();
        if (d.pointerCount == 1) {
          yaw -= d.focalPointDelta.dx * 0.008;
          pitch = (pitch + d.focalPointDelta.dy * 0.006)
              .clamp(5 * math.pi / 180, 89.5 * math.pi / 180);
        } else {
          // Two fingers: pan with the fingers, pinch about the
          // point between them, twist to turn the house.
          panBy(d.focalPointDelta);
          zoomAt(d.localFocalPoint, startDistance / d.scale);
          yaw += d.rotation - startRotation;
          startRotation = d.rotation;
        }
      });

  void turnEnd(ScaleEndDetails d) {
    if (widget.walk || d.pointerCount > 0) return;
    final v = d.velocity.pixelsPerSecond;
    if (v.distance < 250) return;
    spinYaw = -v.dx * 0.008;
    spinPitch = v.dy * 0.006;
    spinLast = Duration.zero;
    if (!spin.isActive) spin.start();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.walk) distance = distance.clamp(minDistance, 90.0);
    painter = ScenePainter(
        model: model,
        camera: camera,
        settings: widget.settings.copyWith(
            // Walking through the house and looking under it are shown
            // in colour, whatever the style of the outside view.
            style: widget.walk ||
                    (widget.settings.foundation && widget.cost == null)
                ? SceneStyle.plain
                : null,
            // Inside, the floors above are hidden (the ceiling closes
            // the view); from outside the whole house shows.
            maxFloor: widget.walk
                ? (walkerOutside ? 999 : floor)
                : widget.settings.maxFloor),
        northAngleDeg: widget.doc.footprint.northAngleDeg,
        walk: widget.walk,
        labels: true,
        selected: widget.selected,
        fast:
            !widget.walk && (interacting || shownLift != (costKey?.lift ?? 0)),
        gpu: SceneGpu.instance,
        pixelRatio: MediaQuery.devicePixelRatioOf(context));
    widget.still?._take = (longSide) async {
      final size = context.size;
      if (!mounted || size == null || size.isEmpty) return null;
      final shown = painter;
      if (shown == null) return null;
      final image = await shown.still(size, longSide: longSide);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data?.buffer.asUint8List();
    };
    final view = Listener(
        // Keys (W A S D, arrows) go to the view the user last touched.
        onPointerDown: (_) {
          touching++;
          stopSpin();
          if (widget.walk && !focusNode.hasFocus) focusNode.requestFocus();
        },
        onPointerUp: (_) => release(),
        onPointerCancel: (_) => release(),
        onPointerSignal: (e) {
          if (e is PointerScrollEvent && !widget.walk) {
            takeOver();
            stopSpin();
            setState(() => zoomAt(e.localPosition,
                distance * (e.scrollDelta.dy > 0 ? 1.12 : 1 / 1.12)));
          }
        },
        child: GestureDetector(
            onTapUp: (d) => widget.onPick?.call(painter?.pick(d.localPosition)),
            onScaleStart: turnStart,
            onScaleUpdate: turn,
            onScaleEnd: turnEnd,
            // What the page draws over the house is under the same finger: a
            // drag that sets down on a price turns the house.
            child: Stack(fit: StackFit.expand, children: [
              LayoutBuilder(builder: (context, c) {
                if (c.biggest != viewSize) {
                  viewSize = c.biggest;
                  if (framed && !widget.walk && widget.study != null) {
                    final p = homePose();
                    if (flyAt < 1) {
                      flyTo = p;
                    } else {
                      target = p.target;
                      distance = p.distance;
                    }
                    painter = painter!.withCamera(camera);
                  } else if (framed && !widget.walk) {
                    // On its way there already: it goes to where the house
                    // fits now, from where it is.
                    if (flyAt < 1) {
                      flyTo = framePose();
                    } else {
                      applyView(widget.view);
                    }
                    painter = painter!.withCamera(camera);
                  }
                }
                return RepaintBoundary(
                    child: CustomPaint(painter: painter, size: Size.infinite));
              }),
              if (widget.overlay case final overlay? when !widget.walk)
                LayoutBuilder(
                    builder: (context, c) =>
                        overlay(context, shotOf(c.biggest))),
            ])));
    return KeyboardListener(
        focusNode: focusNode,
        autofocus: widget.walk,
        onKeyEvent: (e) {
          if (e is KeyDownEvent) {
            keys.add(e.logicalKey);
            move();
          }
          if (e is KeyUpEvent) keys.remove(e.logicalKey);
        },
        child: Stack(children: [
          Positioned.fill(child: view),
          // Laid out after the view, so the labels stand by the house as
          // this frame draws it, in the room it has now.
          if (!widget.walk && widget.tags.isNotEmpty)
            Positioned.fill(
                child: LayoutBuilder(
                    builder: (context, c) =>
                        Stack(children: tagWidgets(context, c.biggest)))),
          if (!widget.walk &&
              (widget.marks.isNotEmpty || widget.study?.strokes != null))
            Positioned.fill(
                child: LayoutBuilder(
                    builder: (context, c) =>
                        Stack(children: markWidgets(context, c.biggest)))),
          if (!widget.walk && turned && widget.homeButton != null)
            PositionedDirectional(
                start: 12 + widget.sidePad,
                bottom: 10,
                child: widget.homeButton!(() => setState(goHome))),
          if (widget.walk) ...[
            // Where the walker stands, in the top left.
            Positioned(
                left: 10,
                top: 10,
                child: IgnorePointer(
                    child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xffC8D0D2))),
                        child: Text(whereAmI,
                            style: const TextStyle(
                                fontFamily: 'JetBrainsMono',
                                fontSize: 12,
                                color: Color(0xff1C2326)))))),
            Positioned(left: 18, bottom: 18, child: joystick()),
          ],
        ]));
  }

  /// Whether the labels are there: they come when the house is near
  /// enough and go when it is small again.
  bool tagsShown = false;
  SceneModel? tagModel;
  final tagBounds = <String, PartBox?>{};
  final tagSizes = <String, Size>{};

  /// How many labels stand in a view at once: more hide the house, and
  /// a low view has room for fewer.
  /// None in a view so low that they would stand on the house itself:
  /// then the sheet under it is what is being read.
  static int tagLimit(Size view) => view.height < 190
      ? 0
      : view.height < 260
          ? 2
          : view.height < 360
              ? 3
              : 4;

  PartBox? tagBoundsOf(String part, [SourceRef? source]) {
    if (!identical(tagModel, baseModel)) {
      tagModel = baseModel;
      tagBounds.clear();
    }
    return tagBounds.putIfAbsent(
        source == null ? part : '$part ${source.hashCode}',
        () => partBounds(baseModel, widget.doc, widget.derived, part,
            source: source));
  }

  SceneShot shotOf(Size size) {
    final cam = camera;
    final focal = size.height / 2 / math.tan(cam.fov / 2);
    final shown = painter!;
    final look = (costKey ?? const CostLook()).withLift(shownLift);
    return SceneShot(size, (p) => shown.project(cam.toCamera(p), size, focal),
        (part, {source}) {
      final box = tagBoundsOf(part, source);
      if (box == null) return null;
      final out =
          source == null ? null : houseOut(widget.doc, widget.derived)[source];
      final by =
          liftOf(look, part, box.floor, baseModel.elevations.length, out);
      return (low: box.low + by, high: box.high + by, out: out);
    }, cam.eye, studyShown);
  }

  /// The point of a part its label is tied to: the top of what is on
  /// top, and for the rest the middle of the side nearest the eye.
  Vec3 tagAnchor(String part, Vec3 lo, Vec3 hi, Vec3 eye) {
    final cx = (lo.x + hi.x) / 2;
    final cz = (lo.z + hi.z) / 2;
    final lift = liftOf((costKey ?? const CostLook()).withLift(shownLift), part,
        0, baseModel.elevations.length, null);
    if (part == 'roof' || part == 'attic' || part == 'chimney') {
      return Vec3(cx, hi.y, cz) + lift;
    }
    final y = part == 'foundation' ? hi.y : (lo.y + hi.y) / 2;
    var best = Vec3(cx, y, lo.z);
    for (final p in [Vec3(cx, y, hi.z), Vec3(lo.x, y, cz), Vec3(hi.x, y, cz)]) {
      if ((p - eye).length < (best - eye).length) best = p;
    }
    return best + lift;
  }

  List<Widget> tagWidgets(BuildContext context, Size size) {
    final style = widget.tagStyle;
    final shown = painter;
    if (style == null ||
        shown == null ||
        widget.tags.isEmpty ||
        size.isEmpty ||
        tagLimit(size) == 0) {
      return const [];
    }
    final cam = camera;
    final focal = size.height / 2 / math.tan(cam.fov / 2);
    final (lo, hi) = baseModel.bounds;
    final radius =
        math.max(hi.x - lo.x, math.max(hi.y - lo.y, hi.z - lo.z)) / 2;
    final coverage = radius * focal / distance / size.shortestSide;
    tagsShown = widget.tagLeast > 0 || tagsFit(coverage, tagsShown);
    final limit = widget.tagLeast > 0
        ? (coverage < 0.9 ? widget.tagLeast : widget.tags.length)
        : coverage < 0.38
            ? 1
            : coverage < 0.55
                ? math.min(2, tagLimit(size))
                : tagLimit(size);
    if (!tagsShown) return const [];
    final detailed = coverage >= 0.7;
    final base = DefaultTextStyle.of(context).style;
    final titleStyle = base.copyWith(
        fontSize: 11, height: 1.2, color: style.muted, letterSpacing: 0);
    final amountStyle = base.copyWith(
        fontSize: 13,
        height: 1.2,
        color: style.ink,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
        fontFeatures: const [FontFeature.tabularFigures()]);
    final scaler = MediaQuery.textScalerOf(context);
    Size measure(SceneTag t) =>
        tagSizes.putIfAbsent('${t.label(detailed)}\n${t.amount}\n$scaler', () {
          Size of(String text, TextStyle s) {
            final p = TextPainter(
                text: TextSpan(text: text, style: s),
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                maxLines: 1)
              ..layout();
            final size = p.size;
            p.dispose();
            return size;
          }

          final a = of(t.label(detailed), titleStyle);
          final b = of(t.amount, amountStyle);
          return Size(math.max(a.width, b.width).ceilToDouble() + 32,
              (a.height + b.height).ceilToDouble() + 10);
        });
    if (tagSizes.length > 64) tagSizes.clear();
    final tags = <SceneTag>[];
    final anchors = <Offset>[];
    for (final t in widget.tags) {
      if (tags.length == limit) break;
      final b = tagBoundsOf(t.part);
      if (b == null) continue;
      final at = shown.project(
          cam.toCamera(tagAnchor(t.part, b.low, b.high, cam.eye)), size, focal);
      if (at == null || !(Offset.zero & size).contains(at)) continue;
      tags.add(t);
      anchors.add(at);
    }
    final corner = widget.tagCorner;
    final boxes = placeTags(anchors, [for (final t in tags) measure(t)], size,
        avoid: [
          ...widget.tagObstacles,
          if (!corner.isEmpty)
            Rect.fromLTWH(
                size.width - corner.width, 0, corner.width, corner.height)
        ]);
    final leaders = <(Offset, Offset, Color)>[];
    final out = <Widget>[];
    for (var i = 0; i < tags.length; i++) {
      final box = boxes[i];
      if (box == null) continue;
      final t = tags[i];
      final a = anchors[i];
      leaders.add((
        a,
        Offset(
            a.dx.clamp(box.left, box.right), a.dy.clamp(box.top, box.bottom)),
        t.color
      ));
      out.add(Positioned.fromRect(
          rect: box,
          child: Semantics(
              button: true,
              label: '${t.label(detailed)} ${t.amount}',
              excludeSemantics: true,
              child: GestureDetector(
                  key: ValueKey('scene-tag-${t.part}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => widget.onPick?.call(PartSource(t.part)),
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: style.panel.withValues(alpha: 0.94),
                          border: Border.all(color: style.line),
                          borderRadius: BorderRadius.circular(9)),
                      child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
                          child: Row(children: [
                            // Only a colour the part has on the house.
                            if (t.color != style.muted)
                              Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                      color: t.color,
                                      borderRadius: BorderRadius.circular(2))),
                            if (t.color != style.muted)
                              const SizedBox(width: 6),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                  Text(t.label(detailed),
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.clip,
                                      style: titleStyle),
                                  Text(t.amount,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.clip,
                                      style: amountStyle),
                                ])),
                          ])))))));
    }
    return [
      Positioned.fill(
          child: IgnorePointer(
              child:
                  CustomPaint(painter: _LeaderPainter(leaders, style.panel)))),
      ...out,
    ];
  }

  /// The sizes and the lines of a close-up, where this frame has them. They
  /// are only read, and let the finger through to the house.
  List<Widget> markWidgets(BuildContext context, Size size) {
    final style = widget.tagStyle;
    final shown = painter;
    if (style == null || shown == null || size.isEmpty) return const [];
    final cam = camera;
    final focal = size.height / 2 / math.tan(cam.fov / 2);
    Offset? project(Vec3 p) => shown.project(cam.toCamera(p), size, focal);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    final words = DefaultTextStyle.of(context).style.copyWith(
        fontSize: 13,
        height: 1.2,
        letterSpacing: 0,
        color: style.ink,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()]);
    final marks = <SceneMark>[];
    final anchors = <Offset>[];
    final sizes = <Size>[];
    for (final m in widget.marks) {
      final p = project(m.at);
      if (p == null || !(Offset.zero & size).contains(p)) continue;
      final text = tagSizes.putIfAbsent('mark ${m.text} $scaler', () {
        final p = TextPainter(
            text: TextSpan(text: m.text, style: words),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1)
          ..layout();
        final s = p.size;
        p.dispose();
        return s;
      });
      marks.add(m);
      anchors.add(p);
      sizes.add(Size(
          (text.width + 16).ceilToDouble(), math.max(26.0, text.height + 8)));
    }
    final boxes = placeMarks(anchors, sizes, size);
    return [
      if (widget.study?.strokes?.call(studyShown) case final strokes?)
        Positioned.fill(
            child: IgnorePointer(
                child: CustomPaint(
                    painter: _StrokePainter([
          for (final s in strokes)
            if ((project(s.a), project(s.b)) case (final a?, final b?))
              (s.kind, a, b)
        ], style.ink)))),
      for (final (i, m) in marks.indexed)
        if (boxes[i] case final box?)
          Positioned.fromRect(
              key: ValueKey('scene-mark-${m.id}'),
              rect: box,
              child: IgnorePointer(
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          color: style.panel.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(6)),
                      child: Center(
                          child: Text(m.text,
                              maxLines: 1,
                              softWrap: false,
                              textScaler: scaler,
                              style: words))))),
    ];
  }

  Widget joystick() {
    const size = 116.0;
    const reach = 44.0;
    void set(Offset local) {
      var d = local - const Offset(size / 2, size / 2);
      if (d.distance > reach) d = d / d.distance * reach;
      setState(() => joy = d / reach);
    }

    return Listener(
        onPointerDown: (e) {
          joyPointer = e.pointer;
          set(e.localPosition);
          move();
        },
        onPointerMove: (e) {
          if (e.pointer == joyPointer) set(e.localPosition);
        },
        onPointerUp: (e) {
          if (e.pointer != joyPointer) return;
          joyPointer = null;
          setState(() => joy = Offset.zero);
        },
        onPointerCancel: (e) {
          joyPointer = null;
          setState(() => joy = Offset.zero);
        },
        child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.5),
                border: Border.all(color: const Color(0xffC8D0D2))),
            child: Center(
                child: Transform.translate(
                    offset: joy * reach,
                    child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xffC2771A)
                                .withValues(alpha: 0.9)))))));
  }
}

/// The lines from the labels to the parts they are about.
class _LeaderPainter extends CustomPainter {
  _LeaderPainter(this.lines, this.halo);
  final List<(Offset, Offset, Color)> lines;
  final Color halo;

  @override
  void paint(Canvas canvas, Size size) {
    final under = Paint()
      ..color = halo.withValues(alpha: 0.8)
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    final over = Paint()
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final (from, to, color) in lines) {
      over.color = color;
      canvas
        ..drawLine(from, to, under)
        ..drawCircle(from, 4.5, under)
        ..drawLine(from, to, over)
        ..drawCircle(from, 3, over);
    }
  }

  @override
  bool shouldRepaint(_LeaderPainter old) {
    if (old.lines.length != lines.length || old.halo != halo) return true;
    for (var i = 0; i < lines.length; i++) {
      if (old.lines[i] != lines[i]) return true;
    }
    return false;
  }
}

/// The joints, layers and sizes of a close-up.
class _StrokePainter extends CustomPainter {
  _StrokePainter(this.lines, this.ink);
  final List<(StudyLine, Offset, Offset)> lines;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final joint = Paint()
      ..color = const Color(0x5C2A2018)
      ..strokeWidth = 0.8;
    final edge = Paint()
      ..color = const Color(0xB32A2018)
      ..strokeWidth = 1.2;
    final steel = Paint()
      ..color = Mat.rebar
      ..strokeWidth = 1.4;
    final sizeLine = Paint()
      ..color = ink
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (final (kind, a, b) in lines) {
      switch (kind) {
        case StudyLine.joint:
          canvas.drawLine(a, b, joint);
        case StudyLine.edge:
          canvas.drawLine(a, b, edge);
        case StudyLine.bar:
          canvas.drawLine(a, b, steel);
        case StudyLine.dimension:
          canvas.drawLine(a, b, sizeLine);
          final d = b - a;
          if (d.distance < 1) continue;
          final n = Offset(-d.dy, d.dx) / d.distance * 5;
          canvas
            ..drawLine(a - n, a + n, sizeLine)
            ..drawLine(b - n, b + n, sizeLine);
      }
    }
  }

  @override
  bool shouldRepaint(_StrokePainter old) =>
      old.ink != ink || !listEquals(old.lines, lines);
}
