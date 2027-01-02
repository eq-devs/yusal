import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/core/perf/engine_perf.dart';
import 'package:yusal/features/editor/engine/render3d/scene_edges.dart';
import 'package:yusal/features/editor/engine/render3d/scene_gpu.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';

/// Floats to a vertex of [GpuMesh], as shaders/gpu/scene.vert reads them:
/// position, colour (alpha multiplied in), normal and the share of light
/// lost in shadow, the middle of its face, and how it is laid (lift toward
/// the eye, thickness to where it truly is, haze).
const gpuVertexFloats = 17;

/// Floats to a vertex of [GpuEdges], as shaders/gpu/edge.vert reads them:
/// both ends, the two normals of a soft edge, and which corner of the strip
/// this is (end, side, lift, soft).
const gpuEdgeFloats = 16;

/// Triangles to be drawn in one call.
class GpuBatch {
  GpuBatch(this.vertices, [this.floats = gpuVertexFloats]);

  /// [count] vertices of [floats] each, three to a triangle. The renderer
  /// keeps a list it has been given on the GPU: the same list again costs
  /// nothing to send, and a list is never written to once drawn.
  final Float32List vertices;
  final int floats;
  int get count => vertices.length ~/ floats;
}

/// The house as it stands on the GPU: every face shown, lit, from whichever
/// sides it can be seen. It holds nothing that depends on where the eye is,
/// so one serves every frame until the house or its look changes.
class GpuMesh {
  GpuMesh._(this.outer, this.inner, this.caps, this._glass, this._panes,
      this.solids, this.faces, this._picks);

  /// Solid faces that can be seen from outside, drawn first.
  final GpuBatch outer;

  /// Solid faces closed in by the shell. Drawn after [outer], which by then
  /// hides most of them, so their pixels are never worked out.
  final GpuBatch inner;

  /// The cut faces of walls, seen only from above the cut.
  final GpuBatch caps;

  /// See-through faces and, for each, its middle and where it starts and
  /// ends in [_glass].
  final Float32List _glass;
  final List<(Vec3, int, int)> _panes;

  /// Everything solid as bare points, for shadows and corners.
  final Float32List solids;

  /// How many faces and cut faces it holds; for the meter.
  final int faces;

  final List<_Pick> _picks;

  List<int> _order = const [];
  GpuBatch? _sorted;

  /// The see-through faces farthest from [eye] first: they blend in the
  /// order they are sent. The same batch while that order holds.
  GpuBatch? glassFrom(Vec3 eye) {
    if (_panes.isEmpty) return null;
    final far = [for (final p in _panes) (p.$1 - eye).length];
    final order = [for (var i = 0; i < _panes.length; i++) i]..sort((a, b) {
        final d = far[b].compareTo(far[a]);
        return d != 0 ? d : a.compareTo(b);
      });
    final kept = _sorted;
    if (kept != null && listEquals(order, _order)) return kept;
    final out = Float32List(_glass.length);
    var at = 0;
    for (final i in order) {
      final (_, start, end) = _panes[i];
      out.setRange(at, at + end - start, _glass, start);
      at += end - start;
    }
    _order = order;
    return _sorted = GpuBatch(out);
  }

  /// The outline of every face seen from [eye] that a tap can fall on, with
  /// what it belongs to. Worked out when asked, not per frame.
  List<(List<Vec3>, SourceRef?)> picksFrom(Vec3 eye, {required bool caps}) => [
        for (final p in _picks)
          if (p.cap ? caps : _faces(p.normal, p.middle, eye))
            ([for (final q in p.points) q + (eye - q).unit * p.lift], p.source)
      ];
}

/// Whether the side of a face that [normal] stands on shows from [eye]:
/// shaders/gpu/scene.vert asks the same.
bool _faces(Vec3 normal, Vec3 middle, Vec3 eye) {
  final toEye = eye - middle;
  return normal.dot(toEye) >= 0.012 * toEye.length;
}

class _Pick {
  _Pick(this.points, this.normal, this.middle, this.lift, this.source,
      {this.cap = false});
  final List<Vec3> points;
  final Vec3 normal;
  final Vec3 middle;
  final double lift;
  final SourceRef? source;
  final bool cap;
}

/// The form's edges on the GPU, and how to draw them from here.
class GpuEdges {
  GpuEdges(this.batch, this.info);

  /// The same from frame to frame while the edges stay.
  final GpuBatch batch;

  /// The camera, the eye, the line's width and its ink, as the shader's
  /// EdgeInfo has them.
  final Float32List info;
}

/// One frame of the 3D view as the GPU draws it: the house, and the camera
/// it is seen with.
class GpuFrame {
  GpuFrame(this.mvp, this.info, this.opaque, this.translucent,
      {this.mesh,
      this.caps = false,
      this.edges,
      this.ghosts,
      this.ground,
      this.effects,
      this.eye});

  /// The sky and the ground behind the house; null when the canvas under
  /// this picture has them, which is then clear around the house.
  final GpuGround? ground;

  /// What shadows and darkened corners are worked out from; null when the
  /// frame has neither.
  final GpuEffects? effects;

  /// Where the eye is, in the house's coordinates.
  final Vec3? eye;

  /// The form's edges, drawn over the solid faces and behind nothing that
  /// is nearer; null when the style draws none.
  final GpuEdges? edges;

  /// The edges of what is not built yet, in their own ink; null when all
  /// of the house stands.
  final GpuEdges? ghosts;

  /// Column-major, from house coordinates to clip space with depth 0 to 1.
  final Float32List mvp;

  /// [mvp], the eye and the sky, as the shader's FrameInfo has them.
  final Float32List info;

  /// Drawn first, writing depth; what hides most comes first.
  final List<GpuBatch> opaque;

  /// Drawn after, farthest first, over what is there.
  final List<GpuBatch> translucent;

  final GpuMesh? mesh;

  /// Whether the cut faces of walls are seen.
  final bool caps;

  /// The outline of every drawn face that belongs to something, with what
  /// it belongs to: what a tap is tried against.
  late final List<(List<Vec3>, SourceRef?)> picks =
      mesh?.picksFrom(eye!, caps: caps) ?? const [];
}

/// What the house stands on and in front of.
class GpuGround {
  GpuGround(this.batch, this.sky, this.info);

  /// Two triangles; the same while the house stays.
  final GpuBatch batch;

  final ui.Color sky;

  /// The ground's colour, the sky's and how one fades into the other, as
  /// the shader's GroundInfo has them.
  final Float32List info;
}

/// The ground of each model.
final _grounds = Expando<GpuBatch>('gpu ground');

/// Everything solid in the view as bare triangles, and the sun's view of
/// it: what the GPU draws twice more, once from the sun for shadows and
/// once from the eye for the corners.
class GpuEffects {
  GpuEffects(
      this.solids,
      this.count,
      this.light,
      this.lightKey,
      this.sun,
      this.corners,
      this.bias,
      this.camera,
      this.cameraRow,
      this.far,
      this.forward,
      this.right,
      this.up,
      this.sx,
      this.sy);

  /// [count] points of three floats, three to a triangle. The same list
  /// from frame to frame while the house and what is shown of it stay.
  final Float32List solids;
  final int count;

  /// Column-major, from the house to the sun's view.
  final Float32List light;

  /// Changes when the shadows have to be drawn again.
  final String lightKey;

  /// How strong the sun's shadows are, 0 for none, and the corners.
  final double sun;
  final double corners;

  /// How much nearer the sun a point is taken to be, of the whole depth.
  final double bias;

  /// The eye's own matrix and what gives a point's distance from it as a
  /// share of [far].
  final Float32List camera;
  final Float32List cameraRow;
  final double far;
  final Vec3 forward;
  final Vec3 right;
  final Vec3 up;
  final double sx;
  final double sy;
}

/// How far a corner darkens what is near it, in metres.
const gpuCornerReach = 0.55;

/// The side of the square picture the sun's view is drawn on.
const gpuShadowMapSize = 2048;

class _Solids {
  _Solids(this.data, this.count);
  final Float32List data;
  final int count;
  final lights = <String, (Float32List, double)>{};
}

/// The sun's views of each list of solids.
final _solids = Expando<_Solids>('gpu solids');

/// The solids of a model for what is shown of it, kept apart from the mesh:
/// they stay when only its colours change (the hour, the style, a pick).
final _solidPoints = Expando<(String, Float32List)>('gpu solid points');

/// The solids of a model last drawn at rest. A fast frame (the section
/// slider moving) keeps the shadows it has but draws no new ones for every
/// cut it passes.
final _settled = Expando<Float32List>('gpu settled solids');

/// The last few looks of a model on the GPU.
final _meshes = Expando<Map<Object, GpuMesh>>('gpu meshes');
const _meshesKept = 4;

/// The strips of each list of edges.
final _strips = Expando<GpuBatch>('gpu edges');

/// The sun's view of [points]: a box around them, looked at along [sun].
(Float32List, double) _lightMatrix(Float32List points, int count, Vec3 sun) {
  final l = sun.unit;
  final r = const Vec3(0, 1, 0).cross(l).unit;
  final u = l.cross(r);
  var x0 = double.infinity;
  var x1 = -double.infinity;
  var y0 = double.infinity;
  var y1 = -double.infinity;
  var z0 = double.infinity;
  var z1 = -double.infinity;
  for (var i = 0; i < count * 3; i += 3) {
    final p = Vec3(points[i], points[i + 1], points[i + 2]);
    final x = r.dot(p);
    final y = u.dot(p);
    final z = l.dot(p);
    if (x < x0) x0 = x;
    if (x > x1) x1 = x;
    if (y < y0) y0 = y;
    if (y > y1) y1 = y;
    if (z < z0) z0 = z;
    if (z > z1) z1 = z;
  }
  if (count == 0) {
    x0 = y0 = z0 = 0;
    x1 = y1 = z1 = 1;
  }
  final hx = math.max((x1 - x0) / 2, 0.5) * 1.02;
  final hy = math.max((y1 - y0) / 2, 0.5) * 1.02;
  final cx = (x0 + x1) / 2;
  final cy = (y0 + y1) / 2;
  final depth = math.max(z1 - z0, 1.0) + 1;
  final m = Float32List(16);
  void row(int i, Vec3 v, double scale, double extra) {
    m[i] = v.x * scale;
    m[4 + i] = v.y * scale;
    m[8 + i] = v.z * scale;
    m[12 + i] = extra;
  }

  row(0, r, 1 / hx, -cx / hx);
  row(1, u, 1 / hy, -cy / hy);
  // Nearest the sun is 0.
  row(2, l, -1 / depth, (z1 + 0.5) / depth);
  m[15] = 1;
  return (m, depth);
}

/// How much nearer the eye than the surface under it a face is drawn, in
/// metres, so that a floor finish or a rug laid on a slab does not flicker
/// against it. The canvas painter gets the same from the order it draws in.
const _lift = 0.02;
const _roofLift = 1.2;
const _roofThickness = 0.16;

/// Metres toward the eye for each [ScenePainter.liftRank].
const _lifts = [0.0, _lift, _lift * 2, _roofLift];

/// Floats gathered one after another.
class _Floats {
  Float32List _data = Float32List(4096);
  int length = 0;

  void add(double v) {
    if (length == _data.length) {
      _data = Float32List(_data.length * 2)..setAll(0, _data);
    }
    _data[length++] = v;
  }

  void point(Vec3 p) {
    add(p.x);
    add(p.y);
    add(p.z);
  }

  Float32List take() =>
      Float32List.fromList(Float32List.sublistView(_data, 0, length));
}

/// Whether the GPU draws this view. It draws the house seen from outside;
/// walking through it and the see-through ground of the foundation view
/// stay with the canvas painter.
// Holographic cost views omit the ground and sort the foundation with
// the other translucent geometry.
bool gpuDraws(ScenePainter p) =>
    !p.walk && (!p.settings.foundation || p.settings.hologram);

/// The house of [p] for the GPU, made once for its look and kept. The faces
/// shown, their cut at the section height and their colours are the canvas
/// painter's own; what differs is that depth is left to the GPU, so nothing
/// is sorted or split here.
GpuMesh gpuMesh(ScenePainter p) {
  final kept = _meshes[p.model] ??= {};
  final key = (p.settings, p.northAngleDeg, p.selected);
  // Taken out and put back: the map's order is the order of use.
  final GpuMesh mesh =
      kept.remove(key) ?? timed('scene3d.mesh', () => _buildMesh(p));
  kept[key] = mesh;
  if (kept.length > _meshesKept) kept.remove(kept.keys.first);
  return mesh;
}

GpuMesh _buildMesh(ScenePainter p) {
  final settings = p.settings;
  final model = p.model;
  final light = p.sun;
  final cutY = settings.cut ? settings.cutHeight : double.infinity;
  final shell = p.roofOn && !cutY.isFinite;
  final outer = _Floats();
  final inner = _Floats();
  final caps = _Floats();
  final glass = _Floats();
  final panes = <(Vec3, int, int)>[];
  final picks = <_Pick>[];
  var faces = 0;

  void fan(_Floats w, List<Vec3> pts, ui.Color c, double alpha, Vec3 n,
      double share, Vec3 middle, double lift, double thickness, bool haze) {
    for (var k = 1; k < pts.length - 1; k++) {
      for (final i in [0, k, k + 1]) {
        w
          ..point(pts[i])
          ..add(c.r * alpha)
          ..add(c.g * alpha)
          ..add(c.b * alpha)
          ..add(alpha)
          ..point(n)
          ..add(share)
          ..point(middle)
          ..add(lift)
          ..add(thickness)
          ..add(haze ? 1 : 0);
      }
    }
  }

  final solidsKey = '${p.roofOn} ${settings.furniture} ${settings.maxFloor} '
      '$cutY';
  final known = _solidPoints[model];
  final gather = known?.$1 == solidsKey ? null : _Floats();
  void solid(List<Vec3> pts) {
    if (gather == null) return;
    for (var k = 1; k < pts.length - 1; k++) {
      gather
        ..point(pts[0])
        ..point(pts[k])
        ..point(pts[k + 1]);
    }
  }

  for (final f in model.faces) {
    if (!p.visible(f)) continue;
    if (f.layer == Layer3.buried || f.layer == Layer3.ceiling) continue;
    var pts = f.points;
    if (cutY.isFinite) {
      if (f.floorIndex < 0) continue;
      if (pts.every((q) => q.y > cutY)) continue;
      if (pts.any((q) => q.y > cutY)) {
        pts = ScenePainter.clip(pts, (q) => cutY - q.y);
        if (pts.length < 3) continue;
      }
    }
    faces++;
    final alpha = p.faceAlpha(f);
    if (alpha >= 1) solid(pts);
    var middle = const Vec3(0, 0, 0);
    for (final q in f.points) {
      middle = middle + q;
    }
    middle = middle * (1 / f.points.length);
    final haze = p.hazes(f);
    // Each side that can be seen is a face of its own, with its own light;
    // the shader shows the one toward the eye.
    final both = f.doubleSided || f.alpha < 1 || cutY.isFinite;
    for (final front in [true, if (both) false]) {
      final n = front ? f.normal : f.normal * -1;
      var rank = ScenePainter.liftRank(f, shell);
      if (rank == 3 && !front) rank = 0;
      // The roof is two sheets, and the one drawn is the lower: it takes
      // the light and shadow of the upper.
      final thickness = rank == 3 ? _roofThickness : 0.0;
      final lift = _lifts[rank];
      // Faces that belong to nothing (roof, slabs) still hide what is
      // behind them from a tap; glass only when it is a window that can be
      // picked.
      if (f.source != null || f.alpha >= 1) {
        picks.add(_Pick(pts, n, middle, lift, f.source));
      }
      final color = p.lit(f, n, light);
      final into = alpha < 1
          ? glass
          : f.enclosed && shell
              ? inner
              : outer;
      final start = into.length;
      fan(
          into,
          pts,
          color,
          alpha,
          n,
          alpha >= 1 ? p.shadowShare(f, n, light) : 0,
          middle,
          lift,
          thickness,
          haze);
      if (alpha < 1) panes.add((middle, start, into.length));
    }
  }
  // The cut faces of walls, filled solid as in a drawn section.
  if (cutY.isFinite) {
    for (final b in model.sections) {
      if (b.floor > settings.maxFloor ||
          b.lo.y >= cutY - 1e-3 ||
          b.hi.y <= cutY + 1e-3) {
        continue;
      }
      faces++;
      List<Vec3> at(double y) => [
            Vec3(b.lo.x, y, b.lo.z),
            Vec3(b.lo.x, y, b.hi.z),
            Vec3(b.hi.x, y, b.hi.z),
            Vec3(b.hi.x, y, b.lo.z),
          ];
      solid(at(cutY));
      final pts = at(cutY + _sectionLift);
      const none = Vec3(0, 0, 0);
      if (b.source != null) {
        picks.add(_Pick(pts, none, none, 0, b.source, cap: true));
      }
      fan(
          caps,
          pts,
          b.source != null && b.source == p.selected
              ? ScenePainter.sectionSelected
              : ScenePainter.sectionFill,
          1,
          none,
          0,
          none,
          0,
          0,
          false);
    }
  }
  final Float32List solids;
  if (gather == null) {
    solids = known!.$2;
  } else {
    solids = gather.take();
    _solidPoints[model] = (solidsKey, solids);
  }
  return GpuMesh._(GpuBatch(outer.take()), GpuBatch(inner.take()),
      GpuBatch(caps.take()), glass.take(), panes, solids, faces, picks);
}

/// [edges] as strips for the GPU, two triangles each, made once.
GpuBatch _edgeStrips(List<SceneEdge> edges) => _strips[edges] ??= () {
      const none = Vec3(0, 0, 0);
      final w = _Floats();
      for (final e in edges) {
        for (final (end, side) in const [
          (0.0, -1.0),
          (0.0, 1.0),
          (1.0, 1.0),
          (0.0, -1.0),
          (1.0, 1.0),
          (1.0, -1.0),
        ]) {
          w
            ..point(e.a)
            ..point(e.b)
            ..point(e.n1 ?? none)
            ..point(e.n2 ?? none)
            ..add(end)
            ..add(side)
            ..add(_lifts[e.lift])
            ..add(e.soft ? 1 : 0);
        }
      }
      return GpuBatch(w.take(), gpuEdgeFloats);
    }();

/// The frame [p] would paint on a canvas of [size], for the GPU: the house
/// as [gpuMesh] keeps it, seen with this frame's camera.
GpuFrame buildGpuFrame(ScenePainter p, ui.Size size) {
  final camera = p.camera;
  final settings = p.settings;
  final cutY = settings.cut ? settings.cutHeight : double.infinity;
  final eye = camera.eye;
  final forward = camera.forward;
  final focal = size.height / 2 / math.tan(camera.fov / 2);
  final mvp = gpuCameraMatrix(camera, size);
  final sky = p.sky;
  final mesh = gpuMesh(p);
  final caps = cutY.isFinite && eye.y > cutY + 0.01;
  final glass = mesh.glassFrom(eye);

  GpuEdges? inked(List<SceneEdge> list, ui.Color ink) {
    final strips = _edgeStrips(list);
    if (strips.count == 0) return null;
    return GpuEdges(
        strips,
        Float32List(28)
          ..setAll(0, mvp)
          ..setAll(16, [eye.x, eye.y, eye.z, p.edgeWidth / 2 / focal])
          ..setAll(20, [forward.x, forward.y, forward.z, gpuNear])
          ..setAll(24, [ink.r * ink.a, ink.g * ink.a, ink.b * ink.a, ink.a]));
  }

  final edgeY = cutY.isFinite ? cutY + _sectionLift : 0.0;
  final edges = p.drawsEdges && (!p.fast || p.hasEdges(edgeY))
      ? inked(p.edges(edgeY), p.edgeColor)
      : null;
  final ghosts = p.drawsGhosts ? inked(p.ghostEdges, p.ghostColor) : null;

  // Shadows and corners, where the renderer can and the style has light.
  GpuEffects? effects;
  if (!p.fast) _settled[p.model] = mesh.solids;
  if (identical(_settled[p.model], mesh.solids) &&
      !settings.hologram &&
      SceneGpu.effects &&
      (p.gpu?.shades ?? false) &&
      settings.style != SceneStyle.lines) {
    final light = p.sun;
    final night = settings.night;
    final points = mesh.solids;
    final solids = _solids[points] ??= _Solids(points, points.length ~/ 3);
    final lightKey = '${light.x.toStringAsFixed(4)} '
        '${light.y.toStringAsFixed(4)} ${light.z.toStringAsFixed(4)}';
    final (matrix, depth) = solids.lights[lightKey] ??=
        _lightMatrix(solids.data, solids.count, light);
    if (solids.lights.length > 8) {
      solids.lights
        ..clear()
        ..[lightKey] = (matrix, depth);
    }
    effects = GpuEffects(
        solids.data,
        solids.count,
        matrix,
        lightKey,
        night ? 0 : 1,
        night ? 0.45 : 0.6,
        0.04 / depth,
        mvp,
        Float32List.fromList([
          forward.x / gpuFar,
          forward.y / gpuFar,
          forward.z / gpuFar,
          -forward.dot(eye) / gpuFar
        ]),
        gpuFar,
        forward,
        camera.right,
        camera.up,
        focal / (size.width / 2),
        focal / (size.height / 2));
  }
  return GpuFrame(mvp, gpuFrameInfo(mvp, eye, sky),
      [mesh.outer, if (caps) mesh.caps, mesh.inner], [if (glass != null) glass],
      mesh: mesh,
      caps: caps,
      edges: edges,
      ghosts: ghosts,
      ground: _ground(p, size, effects != null && effects.sun > 0),
      effects: effects,
      eye: eye);
}

/// The sky and ground of [p], with the house's shadow on it when [sunny];
/// null in the cost view taken apart, which stands on a drafting grid.
GpuGround? _ground(ScenePainter p, ui.Size size, bool sunny) {
  if (p.settings.hologram) return null;
  final batch = _grounds[p.model] ??= () {
    final [a, b, c, d] = p.groundCorners;
    final w = _Floats();
    [a, b, c, a, c, d].forEach(w.point);
    return GpuBatch(w.take(), 3);
  }();
  final sky = p.sky;
  final ground = p.groundColor;
  final (far, near) = p.groundFade(size);
  // From heights on the canvas, downward, to clip heights, upward.
  final grows = (near - far).abs() > 1 ? size.height / 2 / (near - far) : 0.0;
  final middle = grows == 0 ? 1.0 : (size.height / 2 - far) / (near - far);
  return GpuGround(
      batch,
      sky,
      Float32List(12)
        ..setAll(0, [ground.r, ground.g, ground.b, 1])
        ..setAll(4, [sky.r, sky.g, sky.b, 1])
        ..setAll(8, [
          middle,
          -grows,
          if (sunny && p.sun.y > 0.05) ScenePainter.groundShadow else 0,
          0
        ]));
}

/// The shader's FrameInfo: the camera, where it stands and the sky.
Float32List gpuFrameInfo(Float32List mvp, Vec3 eye, ui.Color sky) =>
    Float32List(24)
      ..setAll(0, mvp)
      ..setAll(16, [eye.x, eye.y, eye.z, 0])
      ..setAll(20, [sky.r, sky.g, sky.b, 1]);

/// How far above the cut its solid fill is drawn, to cover the open tops
/// of the walls it closes.
const _sectionLift = 0.05;

/// Nearest and farthest the GPU draws, in metres from the eye.
const gpuNear = 0.05;
const gpuFar = 600.0;

/// [camera] on a canvas of [size] as one matrix: a point of the house lands
/// where [ScenePainter.project] puts it, with its distance kept as depth.
Float32List gpuCameraMatrix(Camera camera, ui.Size size) {
  final focal = size.height / 2 / math.tan(camera.fov / 2);
  final sx = focal / (size.width / 2);
  final sy = focal / (size.height / 2);
  const k = gpuFar / (gpuFar - gpuNear);
  final r = camera.right;
  final u = camera.up;
  final f = camera.forward;
  final e = camera.eye;
  final m = Float32List(16);
  void row(int i, Vec3 v, double scale, double extra) {
    m[i] = v.x * scale;
    m[4 + i] = v.y * scale;
    m[8 + i] = v.z * scale;
    m[12 + i] = -v.dot(e) * scale + extra;
  }

  row(0, r, sx, 0);
  row(1, u, sy, 0);
  row(2, f, k, -gpuNear * k);
  row(3, f, 1, 0);
  return m;
}
