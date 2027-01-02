/// Draws the model as one frame, on the GPU or on the canvas, and answers
/// what is under a finger.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/perf/engine_perf.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render3d/scene_edges.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu_frame.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_camera.dart';
import 'package:yusal/features/editor/engine/render3d/scene_settings.dart';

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

  /// While a finger turns or zooms the view the canvas skips sun shadows
  /// and batches the plain faces into one draw, then draws everything when
  /// it rests (the "interactive quality" switch of CAD and map viewers).
  /// The GPU draws a turning view in full.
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
    // Where the device can, the GPU draws the house, which keeps what is in
    // front in front for every pixel; nothing is sorted or split.
    final gpuImage = _gpuPicture(size);
    // Then the sky, the ground and its shadow are in that picture too.
    final whole = _gpuFrame?.ground != null;
    if (!whole) canvas.drawRect(Offset.zero & size, Paint()..color = sky);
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
    final ground = groundColor;
    final groundPoly = clipNear([
      if (!whole)
        for (final p in groundCorners) camera.toCamera(p)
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
      final (farY, nearY) = groundFade(size);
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
    if (!whole && !night && light.y > 0.05 && !walk && !fast && !lineDrawing) {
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
      _items.add(_Item(
          shadow, Colors.black.withValues(alpha: groundShadow), 0, 2, null));
    }

    // Without the GPU the faces come out of the BSP tree farthest first, so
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
          Paint()
            ..filterQuality = FilterQuality.low
            ..blendMode = whole ? BlendMode.src : BlendMode.srcOver);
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

  /// The house on the GPU, every pixel of the screen, still or turning;
  /// null where the canvas has to paint it.
  ui.Image? _gpuPicture(Size size) {
    _gpuFrame = null;
    final renderer = gpu;
    if (renderer == null || !gpuDraws(this) || size.isEmpty) return null;
    try {
      final frame = buildGpuFrame(this, size);
      final scale =
          math.min(pixelRatio, 4096 / math.max(size.width, size.height));
      final image = renderer.draw(
          frame,
          math.max(1, (size.width * scale).round()),
          math.max(1, (size.height * scale).round()));
      _gpuFrame = frame;
      _gpuSize = size;
      sized('scene3d.gpuFaces', () => frame.mesh?.faces ?? 0);
      return image;
    } catch (e) {
      // From here on the canvas paints, this frame included.
      SceneGpu.fail(e);
      return null;
    }
  }

  /// How dark the house's shadow on the ground is.
  static const groundShadow = 0.22;

  /// The ground is one large square: its corners, in order around it.
  List<Vec3> get groundCorners {
    const span = 70.0;
    final c = model.center;
    final g = model.groundLevel;
    return [
      Vec3(c.x - span, g, c.z - span),
      Vec3(c.x - span, g, c.z + span),
      Vec3(c.x + span, g, c.z + span),
      Vec3(c.x + span, g, c.z - span),
    ];
  }

  /// The page under the house where there is one in place of the ground.
  Color get groundColor =>
      settings.backdrop ??
      switch (settings.style) {
        SceneStyle.lines => paper,
        SceneStyle.white => settings.night
            ? _lit(const Color(0xffE4E3DF), true)
            : const Color(0xffE4E3DF),
        _ => _lit(Mat.ground, settings.night),
      };

  /// The heights on the screen where the ground has faded into the sky and
  /// where the fading starts: it stands in for haze.
  (double, double) groundFade(Size size) {
    final focal = size.height / 2 / math.tan(camera.fov / 2);
    var dir = Vec3(camera.forward.x, 0, camera.forward.z);
    dir = dir.length < 1e-3 ? const Vec3(0, 0, -1) : dir.unit;
    double screenY(double distance) {
      final q = camera.toCamera(Vec3(camera.eye.x + dir.x * distance,
          model.groundLevel, camera.eye.z + dir.z * distance));
      return project(q, size, focal)?.dy ?? 0;
    }

    return (screenY(110), screenY(40));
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
