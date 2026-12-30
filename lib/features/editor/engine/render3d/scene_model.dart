import 'dart:math' as math;
import 'dart:ui' show Color;
import 'package:meta/meta.dart';
import 'package:yusal/features/editor/engine/core/perf/engine_perf.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_analysis.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render3d/bsp.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cleanup.dart';

/// World space for the 3D views, in metres: x to the right of the plan,
/// y up (0 = top of the ground-floor slab), z toward the bottom of the plan
/// (so the top of the drawing is −z).
class Vec3 {
  const Vec3(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;
  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);
  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  Vec3 cross(Vec3 o) =>
      Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(x * x + y * y + z * z);
  Vec3 get unit {
    final l = length;
    return l == 0 ? this : Vec3(x / l, y / l, z / l);
  }

  static Vec3 lerp(Vec3 a, Vec3 b, double t) => a + (b - a) * t;
}

/// Drawing order groups for the painter's algorithm: buried foundation,
/// ground, shadows, the ground-floor surface, rugs lying on it, ceilings,
/// then the rest sorted by depth, then overlays.
enum Layer3 { buried, ground, floorSurface, covering, ceiling, sorted }

class Face3 {
  Face3(this.points, this.color,
      {this.alpha = 1,
      this.layer = Layer3.sorted,
      this.source,
      this.doubleSided = false,
      this.glow = false,
      this.roof = false,
      this.furniture = false,
      this.floorIndex = 0,
      Vec3? normal,
      this.castsShadow = true,
      this.interior = false,
      this.covering = false,
      this.capOnly = false,
      this.ghost = false})
      : normal = normal ?? _normal(points);

  /// The same face over [pts] (a piece of it, or several merged).
  Face3 withPoints(List<Vec3> pts) => Face3(pts, color,
      alpha: alpha,
      layer: layer,
      source: source,
      doubleSided: doubleSided,
      glow: glow,
      roof: roof,
      furniture: furniture,
      floorIndex: floorIndex,
      normal: normal,
      castsShadow: castsShadow,
      interior: interior,
      covering: covering,
      capOnly: capOnly,
      ghost: ghost)
    ..enclosed = enclosed;

  /// The same face of a house whose roof is not on yet: nothing hides it.
  Face3 get uncovered => Face3(points, color,
      alpha: alpha,
      layer: layer,
      source: source,
      doubleSided: doubleSided,
      glow: glow,
      roof: roof,
      furniture: furniture,
      floorIndex: floorIndex,
      normal: normal,
      castsShadow: castsShadow,
      covering: covering,
      capOnly: capOnly,
      ghost: ghost);

  /// The same face in another colour.
  Face3 withColor(Color c) => Face3(points, c,
      alpha: alpha,
      layer: layer,
      source: source,
      doubleSided: doubleSided,
      glow: glow,
      roof: roof,
      furniture: furniture,
      floorIndex: floorIndex,
      normal: normal,
      castsShadow: castsShadow,
      interior: interior,
      covering: covering,
      capOnly: capOnly,
      ghost: ghost)
    ..enclosed = enclosed;
  final List<Vec3> points;
  final Vec3 normal;
  final Color color;
  final double alpha;
  final Layer3 layer;
  final SourceRef? source;
  final bool doubleSided;
  final bool glow;
  final bool roof;
  final bool furniture;
  final bool castsShadow;

  /// Not built yet: drawn as a hologram, faint glass with glowing edges.
  final bool ghost;

  /// Inside the shell (inner walls, furniture, stairs, upper slabs): hidden
  /// by the outer walls and roof unless the roof is off or the house is cut.
  final bool interior;

  /// A pitched roof covering: it rests on the walls, so it is drawn after
  /// them whenever the shell is shown.
  final bool covering;

  /// Floor the face belongs to; −1 for the roof above the top floor.
  final int floorIndex;

  /// The top of a wall that the floor above stands on: drawn only while
  /// that floor is hidden, so the cut-off walls read as solid.
  final bool capOnly;

  /// An inside face within the outer walls: with the shell closed it can
  /// only be seen through a window or doorway (see [SceneModel.portals]).
  bool enclosed = false;

  static Vec3 _normal(List<Vec3> p) {
    var n = const Vec3(0, 0, 0);
    for (var i = 0; i < p.length; i++) {
      final a = p[i];
      final b = p[(i + 1) % p.length];
      n = n +
          Vec3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x),
              (a.x - b.x) * (a.y + b.y));
    }
    return n.unit;
  }
}

/// A solid, opaque box: faces lying flat against it from outside are
/// hidden whenever it shows (see [cleanFaces]).
class SolidBox {
  const SolidBox(this.lo, this.hi,
      {required this.floor,
      required this.roof,
      required this.furniture,
      required this.layer,
      this.source});
  final Vec3 lo;
  final Vec3 hi;
  final int floor;
  final bool roof;
  final bool furniture;
  final Layer3 layer;
  final SourceRef? source;
}

/// A window or doorway hole in the outer walls, corner to corner.
class Portal {
  const Portal(this.lo, this.hi, this.floorIndex);
  final Vec3 lo;
  final Vec3 hi;
  final int floorIndex;
}

class Line3 {
  const Line3(this.a, this.b, this.color, this.width,
      {this.layer = Layer3.buried});
  final Vec3 a;
  final Vec3 b;
  final Color color;
  final double width;
  final Layer3 layer;
}

class Label3 {
  const Label3(this.at, this.title, this.subtitle, this.floorIndex);
  final Vec3 at;
  final String title;
  final String subtitle;
  final int floorIndex;
}

/// A 2D obstacle for walking, in world x / z.
class Collider {
  const Collider(this.x0, this.z0, this.x1, this.z1, this.floorIndex);
  final double x0;
  final double z0;
  final double x1;
  final double z1;
  final int floorIndex;
}

class SceneOptions {
  const SceneOptions(
      {this.roof = true,
      this.furniture = true,
      this.foundation = false,
      this.walk = false,
      this.site = true,
      this.maxFloor = 999});
  final bool roof;
  final bool furniture;
  final bool foundation;
  final bool walk;
  final bool site;
  final int maxFloor;
}

class SceneModel {
  SceneModel(
      this.faces,
      this.lines,
      this.labels,
      this.colliders,
      this.elevations,
      this.width,
      this.depth,
      this.height,
      this.groundLevel,
      this.frontZ);
  final List<Face3> faces;

  /// Openings in the outer walls (and see-through outer walls): with the
  /// roof on, the only places enclosed faces can be seen through.
  final portals = <Portal>[];

  /// Solid wall pieces, for filling the section where the cut plane
  /// passes through them.
  final sections = <SolidBox>[];
  final List<Line3> lines;
  final List<Label3> labels;
  final List<Collider> colliders;

  /// Base elevation of each floor, metres.
  final List<double> elevations;
  final double width;
  final double depth;
  final double height;
  final double groundLevel;

  /// +1 when the main entrance is on the bottom edge of the plan (+z side),
  /// −1 on the top edge; the "front" view looks at that side.
  final double frontZ;

  /// Built on first use and kept with the model: the faces never move, only
  /// the camera does.
  late final BspTree bsp = BspTree.build(faces);

  /// Whether some of the house is not built yet ([Face3.ghost]).
  late final bool hasGhosts = faces.any((f) => f.ghost);
  Vec3 get center => Vec3(width / 2, height / 3, depth / 2);

  /// Corners of the box around everything above ground, for framing views.
  late final (Vec3, Vec3) bounds = () {
    var lo = const Vec3(double.infinity, double.infinity, double.infinity);
    var hi = const Vec3(-double.infinity, -double.infinity, -double.infinity);
    for (final f in faces) {
      if (f.layer == Layer3.buried || f.layer == Layer3.ground) continue;
      for (final p in f.points) {
        lo =
            Vec3(math.min(lo.x, p.x), math.min(lo.y, p.y), math.min(lo.z, p.z));
        hi =
            Vec3(math.max(hi.x, p.x), math.max(hi.y, p.y), math.max(hi.z, p.z));
      }
    }
    if (!lo.x.isFinite) {
      lo = Vec3(0, groundLevel, 0);
      hi = Vec3(width, math.max(height, 1), depth);
    }
    return (lo, hi);
  }();
}

/// Palette after the drafting page's three.js materials.
class Mat {
  static const wall = Color(0xffEAE6DF);
  static const bear = Color(0xffE3DED5);
  static const part = Color(0xffF5F3EF);
  static const plinth = Color(0xff6E7472);
  static const roof = Color(0xff394247);
  static const glass = Color(0xff9EC3D2);
  static const frame = Color(0xffF1F1EF);
  static const door = Color(0xff8E6E4C);
  static const found = Color(0xffA9ABA7);
  static const cushion = Color(0xffC9B48A);
  static const rebar = Color(0xffB0502C);
  static const foundMiss = Color(0xffD9483E);
  static const ground = Color(0xff8E9C7F);
  static const wood = Color(0xffC4A177);
  static const tile = Color(0xffD3D6D4);
  static const deck = Color(0xff8A6A48);
  static const ceil = Color(0xffFAFAF8);
  static const slab = Color(0xff9C9F9A);
  static const coping = Color(0xff5B6468);
  static const membrane = Color(0xff4A5054);
  static const pipe = Color(0xff7A8287);
  static const stair = Color(0xffBABEB8);
  static const bed = Color(0xffDCD3C4);
  static const woodF = Color(0xff9F7F5A);
  static const sofa = Color(0xff5F7179);
  static const counter = Color(0xffCCC7BE);
  static const white = Color(0xffF4F4F2);
  static const table = Color(0xff7C5E40);
  static const appl = Color(0xffB8BEC1);
  static const dastTop = Color(0xff8A5A34);
  static const garden = Color(0xff6E8B4E);
  static const paving = Color(0xffB9B6AE);
  static const fence = Color(0xff7B6A55);
  static const rugs = [Color(0xff8E1C1C), Color(0xff6E1630), Color(0xff1F3B5A)];

  static const wallRugs = [
    Color(0xff2B0E16),
    Color(0xff14233A),
    Color(0xff3B1A10)
  ];
  static const korpe = [
    Color(0xffB0302A),
    Color(0xff7A2338),
    Color(0xff2E6A8E)
  ];
  static const sandyq = [
    Color(0xff7A1E1E),
    Color(0xff1F5E63),
    Color(0xff5E3A1E)
  ];
}

/// What removes the hidden faces of a scene and joins the rest; a test
/// puts the first, slower cleanup here to compare the two.
@visibleForTesting
List<Face3> Function(List<Face3> faces, List<SolidBox> solids) sceneCleanup =
    cleanFaces;

/// The facade and roof colours of [e] as drawn.
Color facadeColorOf(ExteriorSpec e) =>
    Color(0xff000000 | (e.facadeColor ?? facadeColors[e.facade]!));
Color roofColorOf(ExteriorSpec e) =>
    Color(0xff000000 | (e.roofColor ?? roofColors[e.roof]!));

SceneModel buildScene(HouseDocument doc, DerivedHouse derived,
    SceneOptions options, String Function(Room) roomName,
    {String areaUnit = 'm²'}) {
  final scene = timed('scene3d.build',
      () => _buildScene(doc, derived, options, roomName, areaUnit: areaUnit));
  sized('scene3d.faces', () => scene.faces.length);
  sized('scene3d.vertices',
      () => scene.faces.fold(0, (n, f) => n + f.points.length));
  sized('scene3d.lines', () => scene.lines.length);
  return scene;
}

SceneModel _buildScene(HouseDocument doc, DerivedHouse derived,
    SceneOptions options, String Function(Room) roomName,
    {String areaUnit = 'm²'}) {
  final faces = <Face3>[];
  final lines = <Line3>[];
  final labels = <Label3>[];
  final colliders = <Collider>[];
  final solids = <SolidBox>[];
  final portals = <Portal>[];
  final sections = <SolidBox>[];
  // Inside of each floor (world x / z), for telling enclosed faces.
  final insides = <int, List<(double, double, double, double)>>{};
  final w = doc.footprint.width / 1000;
  final d = doc.footprint.depth / 1000;
  final spec = doc.extras.foundation;
  final gl = -spec.plinth / 1000;
  double px(num v) => v / 1000;
  double pz(num v) => d - v / 1000;
  final facade = facadeColorOf(doc.extras.exterior);
  final roofColor = roofColorOf(doc.extras.exterior);

  void box(double x0, double y0, double z0, double x1, double y1, double z1,
      Color color,
      {double alpha = 1,
      Layer3 layer = Layer3.sorted,
      SourceRef? source,
      bool roof = false,
      bool furniture = false,
      int floor = 0,
      bool shadow = true,
      bool top = true,
      bool bottom = false,
      bool glow = false,
      bool interior = false,
      bool covering = false,
      bool capTop = false}) {
    if (x1 - x0 <= 1e-4 || y1 - y0 <= 1e-4 || z1 - z0 <= 1e-4) return;
    Vec3 p(double x, double y, double z) => Vec3(x, y, z);
    if (alpha >= 1 && !glow) {
      solids.add(SolidBox(Vec3(x0, y0, z0), Vec3(x1, y1, z1),
          floor: floor, roof: roof, furniture: furniture, layer: layer));
    }
    void f(List<Vec3> pts, {Layer3? l, bool cap = false}) =>
        faces.add(Face3(pts, color,
            capOnly: cap,
            alpha: alpha,
            layer: l ?? layer,
            source: source,
            roof: roof,
            furniture: furniture,
            floorIndex: floor,
            castsShadow: shadow,
            glow: glow,
            interior: interior || furniture,
            covering: covering));
    // Counter-clockwise seen from outside.
    if (top) {
      f([p(x0, y1, z0), p(x0, y1, z1), p(x1, y1, z1), p(x1, y1, z0)],
          cap: capTop);
    }
    if (bottom) f([p(x0, y0, z0), p(x1, y0, z0), p(x1, y0, z1), p(x0, y0, z1)]);
    f([p(x0, y0, z1), p(x1, y0, z1), p(x1, y1, z1), p(x0, y1, z1)]); // +z
    f([p(x1, y0, z0), p(x0, y0, z0), p(x0, y1, z0), p(x1, y1, z0)]); // −z
    f([p(x1, y0, z1), p(x1, y0, z0), p(x1, y1, z0), p(x1, y1, z1)]); // +x
    f([p(x0, y0, z0), p(x0, y0, z1), p(x0, y1, z1), p(x0, y1, z0)]); // −x
  }

  // Plan rect (mm) to world box.
  void planBox(PlanRect r, double y0, double y1, Color color,
          {double alpha = 1,
          Layer3 layer = Layer3.sorted,
          SourceRef? source,
          bool roof = false,
          bool furniture = false,
          int floor = 0,
          bool shadow = true,
          bool top = true,
          bool bottom = false,
          bool glow = false,
          bool interior = false,
          bool covering = false,
          bool capTop = false}) =>
      box(px(r.left), y0, pz(r.top), px(r.right), y1, pz(r.bottom), color,
          alpha: alpha,
          layer: layer,
          source: source,
          roof: roof,
          furniture: furniture,
          floor: floor,
          shadow: shadow,
          top: top,
          bottom: bottom,
          glow: glow,
          interior: interior,
          covering: covering,
          capTop: capTop);

  final elevations = <double>[];
  var elevation = 0.0;
  final visibleFloors = math.min(options.maxFloor, doc.floors.length - 1);
  for (var f = 0; f < doc.floors.length; f++) {
    final floor = doc.floors[f];
    final g = derived.floors[f];
    final h = floor.height / 1000;
    elevations.add(elevation);
    if (f > visibleFloors) {
      elevation += h;
      continue;
    }
    final slab = doc.defaults.slabThickness / 1000;
    // Floor slab under this floor (ground floor: on the plinth).
    final outline = g.base.outside.isEmpty
        ? [
            PlanRect(0, 0, doc.footprint.width.toDouble(),
                doc.footprint.depth.toDouble())
          ]
        : insideRects(g.base);
    insides[f] = [
      for (final r in outline)
        (px(r.left), pz(r.top), px(r.right), pz(r.bottom))
    ];
    // An upper slab stops at the outer walls' inner faces: run on to the
    // outside it showed on the facade as a grey band fighting the walls.
    final outerRects = [
      for (final w in wallsOf(g.base, spec))
        if (w.role == WallRole.exterior) w.rect
    ];
    for (final r in f == 0 ? outline : _subtract(outline, outerRects)) {
      planBox(r, elevation - slab, elevation, Mat.slab,
          layer: f == 0 ? Layer3.floorSurface : Layer3.sorted,
          floor: f,
          top: f != 0,
          interior: f != 0);
    }
    // Room floors: wood in living spaces, tiles in wet rooms.
    for (final room in floor.rooms) {
      final s = g.base.roomGeometry.firstWhere((r) => r.id == room.id);
      final wet = room.type == RoomType.kitchen ||
          room.type == RoomType.bathroom ||
          room.type == RoomType.custom;
      for (final r in s.clearRects) {
        faces.add(Face3([
          Vec3(px(r.left), elevation + 0.002, pz(r.top)),
          Vec3(px(r.left), elevation + 0.002, pz(r.bottom)),
          Vec3(px(r.right), elevation + 0.002, pz(r.bottom)),
          Vec3(px(r.right), elevation + 0.002, pz(r.top)),
        ], wet ? Mat.tile : Mat.wood,
            layer: f == 0 ? Layer3.floorSurface : Layer3.sorted,
            source: RoomSource(room.id),
            floorIndex: f,
            castsShadow: false,
            interior: f != 0));
      }
      if (s.clearRects.isNotEmpty) {
        final l = s.labelAnchor;
        labels.add(Label3(
            Vec3(px(l.x), elevation + 1.2, pz(l.y)),
            roomName(room),
            '${(s.area(doc.extras.areaBasis) / 1e6).toStringAsFixed(1)} $areaUnit',
            f));
      }
    }
    // Walls, split around openings by the core.
    final walls = wallsOf(g.base, spec);
    // Wall pieces of the floor above that stand on this one: a wall top
    // under them is hidden, and its edge would show as a light line.
    final above = [
      if (f < visibleFloors)
        for (final e in derived.scene3d
            .where((e) => e.floorIndex == f + 1 && e.kind == 'WallPiece'))
          (
            PlanRect(
                e.vertices.map((v) => v.x).reduce(math.min),
                e.vertices.map((v) => v.y).reduce(math.min),
                e.vertices.map((v) => v.x).reduce(math.max),
                e.vertices.map((v) => v.y).reduce(math.max)),
            e.vertices.map((v) => v.z).reduce(math.min) / 1000
          )
    ];
    final outerWalls = [
      for (final w in walls)
        if (w.role == WallRole.exterior) w.rect
    ];
    for (final e in derived.scene3d
        .where((e) => e.floorIndex == f && e.kind == 'WallPiece')) {
      final xs = e.vertices.map((v) => v.x);
      final ys = e.vertices.map((v) => v.y);
      final zs = e.vertices.map((v) => v.z);
      final whole = PlanRect(xs.reduce(math.min), ys.reduce(math.min),
          xs.reduce(math.max), ys.reduce(math.max));
      final source = e.source as WallSource?;
      final info =
          walls.where((w) => w.segment.ref == source?.wall).firstOrNull;
      if (e.vertices.length != 8) {
        // A wall of an attic, its top cut along the roof: drawn as the
        // core shaped it.
        final pts = [
          for (final v in e.vertices) Vec3(px(v.x), v.z / 1000, pz(v.y))
        ];
        final exterior = info?.role == WallRole.exterior;
        final color = switch (info?.role) {
          WallRole.bearing => Mat.bear,
          WallRole.partition => Mat.part,
          _ => Mat.wall
        };
        for (final face in e.faces) {
          // Where the roof comes down to a piece's foot, corners meet.
          final ring = <Vec3>[];
          for (final i in face) {
            final p = pts[i];
            if (ring.isEmpty || (ring.last - p).length > 1e-4) ring.add(p);
          }
          while (ring.length > 1 && (ring.first - ring.last).length <= 1e-4) {
            ring.removeLast();
          }
          if (ring.length < 3) continue;
          var f3 = Face3(ring, color,
              source: source, floorIndex: f, interior: !exterior);
          if (f3.normal.length < 0.5) continue;
          if (exterior && _facesOut(f3, insides[f] ?? const [])) {
            f3 = f3.withColor(facade);
          }
          faces.add(f3);
        }
        final z0 = zs.reduce(math.min) / 1000;
        if (z0 - elevation < 0.3 &&
            zs.reduce(math.max) / 1000 - elevation > 1.6) {
          colliders.add(Collider(px(whole.left), pz(whole.top), px(whole.right),
              pz(whole.bottom), f));
        }
        continue;
      }
      // An inner wall runs on through the outer wall it meets, to the
      // outside face; that end would show on the facade as a strip of
      // another colour fighting with the outer wall. Stop it at the
      // outer wall's inner face.
      final cut = info?.role == WallRole.exterior
          ? const <PlanRect>[]
          : [
              for (final o in outerWalls)
                if (o.left < whole.right &&
                    o.right > whole.left &&
                    o.bottom < whole.top &&
                    o.top > whole.bottom)
                  o
            ];
      for (final r in cut.isEmpty ? [whole] : _subtract([whole], cut)) {
        final z0 = zs.reduce(math.min) / 1000;
        final z1 = zs.reduce(math.max) / 1000;
        final color = e.materialRole == 'wallTemporary'
            ? Mat.part
            : switch (info?.role) {
                WallRole.bearing => Mat.bear,
                WallRole.partition => Mat.part,
                _ => Mat.wall
              };
        final covered = above.any((a) =>
            (a.$2 - z1).abs() < slab + 0.02 &&
            a.$1.left <= r.left + 1 &&
            a.$1.right >= r.right - 1 &&
            a.$1.bottom <= r.bottom + 1 &&
            a.$1.top >= r.top - 1);
        if (e.materialRole == 'wallTemporary' &&
            info?.role == WallRole.exterior) {
          portals.add(Portal(Vec3(px(r.left), z0, pz(r.top)),
              Vec3(px(r.right), z1, pz(r.bottom)), f));
        }
        if (e.materialRole != 'wallTemporary') {
          sections.add(SolidBox(Vec3(px(r.left), z0, pz(r.top)),
              Vec3(px(r.right), z1, pz(r.bottom)),
              floor: f,
              roof: false,
              furniture: false,
              layer: Layer3.sorted,
              source: source));
        }
        final first = faces.length;
        planBox(r, z0, z1, color,
            alpha: e.materialRole == 'wallTemporary' ? 0.45 : 1,
            source: source,
            floor: f,
            capTop: covered,
            interior: info?.role != WallRole.exterior);
        // The facade finish shows on the outside faces only; inside, the
        // wall stays plastered.
        if (info?.role == WallRole.exterior &&
            e.materialRole != 'wallTemporary') {
          for (var i = first; i < faces.length; i++) {
            if (_facesOut(faces[i], insides[f] ?? const [])) {
              faces[i] = faces[i].withColor(facade);
            }
          }
        }
        if (z0 - elevation < 0.3 && z1 - elevation > 0.3) {
          colliders.add(
              Collider(px(r.left), pz(r.top), px(r.right), pz(r.bottom), f));
        }
      }
    }
    // Low walls: knee walls, bars and balustrades, as high as they are.
    for (final low in g.base.lowWalls) {
      final top = elevation + low.height / 1000;
      final source = WallSource(low.ref);
      sections.add(SolidBox(
          Vec3(px(low.rect.left), elevation, pz(low.rect.top)),
          Vec3(px(low.rect.right), top, pz(low.rect.bottom)),
          floor: f,
          roof: false,
          furniture: false,
          layer: Layer3.sorted,
          source: source));
      planBox(low.rect, elevation, top, Mat.part,
          source: source, floor: f, interior: true);
      colliders.add(Collider(px(low.rect.left), pz(low.rect.top),
          px(low.rect.right), pz(low.rect.bottom), f));
    }
    // Plinth under the exterior walls of the ground floor.
    if (f == 0) {
      for (final wall in walls.where((w) => w.role == WallRole.exterior)) {
        final r = wall.rect;
        planBox(PlanRect(r.left - 45, r.bottom - 45, r.right + 45, r.top + 45),
            gl, 0, Mat.plinth,
            floor: f);
      }
    }
    // Windows (glass + frame) and doors (leaf swung open).
    for (final p in g.openings.where((p) => p.status == 'ok')) {
      final o = p.opening;
      final horizontal = p.axis.dir == AxisDir.H;
      final hostIndex =
          g.base.wallSegments.indexWhere((s) => s.ref == p.host!.ref);
      final host = g.base.wallRects[hostIndex];
      final c0 = horizontal ? host.bottom : host.left;
      final c1 = horizontal ? host.top : host.right;
      final c = (c0 + c1) / 2;
      final y0 = elevation + o.sill / 1000;
      final y1 = y0 + o.height / 1000;
      final source = OpeningSource(o.id);
      final inner = p.host?.kind != 'exterior';
      if (o is! WindowOpening && o.sill == 0) {
        // The floor runs on under a door: each room's finish to the middle
        // of the wall, and the room's own all the way under a door to the
        // outside.
        final (below, above) = roomsBeside(p, g.base);
        void threshold(String? id, double from, double to) {
          final room = floor.rooms.where((r) => r.id == id).firstOrNull;
          if (room == null || to - from < 1) return;
          final r = horizontal
              ? PlanRect(p.start, from, p.end, to)
              : PlanRect(from, p.start, to, p.end);
          final wet = room.type == RoomType.kitchen ||
              room.type == RoomType.bathroom ||
              room.type == RoomType.custom;
          faces.add(Face3([
            Vec3(px(r.left), elevation + 0.002, pz(r.top)),
            Vec3(px(r.left), elevation + 0.002, pz(r.bottom)),
            Vec3(px(r.right), elevation + 0.002, pz(r.bottom)),
            Vec3(px(r.right), elevation + 0.002, pz(r.top)),
          ], wet ? Mat.tile : Mat.wood,
              layer: f == 0 ? Layer3.floorSurface : Layer3.sorted,
              source: RoomSource(room.id),
              floorIndex: f,
              castsShadow: false,
              interior: f != 0));
        }

        threshold(below ?? above, c0, above == null || below == null ? c1 : c);
        if (below != null && above != null) threshold(above, c, c1);
      }
      if (!inner) {
        final hole = horizontal
            ? PlanRect(p.start, c0, p.end, c1)
            : PlanRect(c0, p.start, c1, p.end);
        portals.add(Portal(Vec3(px(hole.left), y0, pz(hole.top)),
            Vec3(px(hole.right), y1, pz(hole.bottom)), f));
      }
      void along(
          double a0, double a1, double ya, double yb, double t, Color color,
          {double alpha = 1, bool glow = false, bool doubleSided = false}) {
        final r = horizontal
            ? PlanRect(a0, c - t / 2, a1, c + t / 2)
            : PlanRect(c - t / 2, a0, c + t / 2, a1);
        planBox(r, ya, yb, color,
            alpha: alpha,
            source: source,
            floor: f,
            glow: glow,
            bottom: true,
            shadow: !glow,
            interior: inner);
      }

      if (o is DoorOpening) {
        final len = p.end - p.start - 40;
        final sign = o.opensTo == OpeningSide.positiveSide ? 1.0 : -1.0;
        final face = sign > 0 ? c1 : c0;
        final hinge = o.hinge == Hinge.start ? p.start + 20 : p.end - 60;
        final leaf = horizontal
            ? PlanRect(hinge, sign > 0 ? face : face - len, hinge + 40,
                sign > 0 ? face + len : face)
            : PlanRect(sign > 0 ? face : face - len, hinge,
                sign > 0 ? face + len : face, hinge + 40);
        planBox(leaf, y0, y1 - 0.02, Mat.door,
            source: source, floor: f, interior: true);
        continue;
      }
      const ft = 70.0;
      const fd = 100.0;
      final sliding = o is SlidingOpening;
      final mid = (p.start + p.end) / 2;
      along(p.start, sliding ? mid + 50 : p.end, y0, y1, 20, Mat.glass,
          alpha: 0.32, glow: true);
      if (sliding) {
        along(mid - 50, p.end, y0, y1, 20, Mat.glass, alpha: 0.32, glow: true);
      }
      along(p.start, p.end, y0, y0 + ft / 1000, fd, Mat.frame);
      along(p.start, p.end, y1 - ft / 1000, y1, fd, Mat.frame);
      along(p.start, p.start + ft, y0, y1, fd, Mat.frame);
      along(p.end - ft, p.end, y0, y1, fd, Mat.frame);
      if (!sliding && p.end - p.start > 1300) {
        along(mid - ft / 2, mid + ft / 2, y0, y1, fd, Mat.frame);
      }
      if (sliding) along(mid - ft, mid + ft, y0, y1, fd, Mat.frame);
      if (p.host?.kind == 'exterior' && o.sill > 0) {
        // Sill board on the outside face.
        final out = switch (p.axis.id) {
          '@left' || '@bottom' => -1.0,
          '@right' || '@top' => 1.0,
          // Along a cut-out: outdoors is the side without a room.
          _ => roomsBeside(p, g.base).$1 == null ? -1.0 : 1.0
        };
        final fz = out < 0 ? c0 : c1;
        final r = horizontal
            ? PlanRect(p.start - 50, out < 0 ? fz - 80 : fz, p.end + 50,
                out < 0 ? fz : fz + 80)
            : PlanRect(out < 0 ? fz - 80 : fz, p.start - 50,
                out < 0 ? fz : fz + 80, p.end + 50);
        planBox(r, y0 - 0.04, y0, Mat.plinth, source: source, floor: f);
      }
    }
    // Stairs.
    for (final s in g.stairs) {
      for (final step in [...s.steps, ...s.landings]) {
        planBox(step.rect, elevation, elevation + step.height / 1000, Mat.stair,
            source: StairSource(s.stairId), floor: f, interior: true);
      }
    }
    // Ceiling of this floor for the walk-through.
    if (options.walk) {
      for (final r in outline) {
        faces.add(Face3([
          Vec3(px(r.left), elevation + h - slab - 0.005, pz(r.top)),
          Vec3(px(r.right), elevation + h - slab - 0.005, pz(r.top)),
          Vec3(px(r.right), elevation + h - slab - 0.005, pz(r.bottom)),
          Vec3(px(r.left), elevation + h - slab - 0.005, pz(r.bottom)),
        ], Mat.ceil, layer: Layer3.ceiling, floorIndex: f, castsShadow: false));
      }
    }
    // Furniture.
    if (options.furniture || options.walk) {
      for (final item
          in doc.extras.furniture.where((i) => i.floorId == floor.id)) {
        furnitureFaces(item, elevation, f, box, faces, d);
      }
    }
    elevation += h;
  }

  // Roof over the top floor.
  final top = elevation;
  final showRoof = options.roof && visibleFloors >= doc.floors.length - 1;
  final roof = doc.roof;
  // Built for the walk-through too: from outside, the house must not
  // lose its roof (it is hidden again once the walker steps inside).
  if (showRoof) {
    if (roof.type == RoofType.flat) {
      // Slab on the walls, insulation and membrane inside the parapet,
      // scuppers and downpipes at the back, a roof hatch.
      final slab = doc.defaults.slabThickness / 1000;
      final parT = doc.defaults.outerWallThickness / 1000;
      final parH = roof.parapetHeight! / 1000;
      final rs = top + slab;
      final rt = rs + 0.25;
      final topBase = derived.floors.last.base;
      if (topBase.outside.isNotEmpty) {
        // An outline with cut-outs: slab and membrane over the building,
        // parapets along its outside walls.
        final rects = insideRects(topBase);
        final outer = [
          for (final x in wallsOf(topBase, spec))
            if (x.role == WallRole.exterior) x.rect
        ];
        for (final r in rects) {
          planBox(r, top, rs, Mat.wall, roof: true, floor: -1, covering: true);
        }
        // The membrane stops at the parapets' inner faces.
        for (final r in _subtract(rects, outer)) {
          planBox(r, rs, rt, Mat.membrane,
              roof: true, floor: -1, covering: true);
        }
        // One parapet per wall line, as on a rectangular roof, so each
        // long face sorts against the membrane as a whole.
        if (parH > slab) {
          for (final r in _joinRuns(outer)) {
            planBox(r, rs, top + parH, facade,
                roof: true, floor: -1, covering: true);
            planBox(
                PlanRect(r.left - 40, r.bottom - 40, r.right + 40, r.top + 40),
                top + parH,
                top + parH + 0.05,
                Mat.coping,
                roof: true,
                floor: -1,
                covering: true);
          }
        }
        final hatch = rects.reduce((a, b) => a.area >= b.area ? a : b);
        final cx = (hatch.left + hatch.right) / 2;
        final cy = (hatch.bottom + hatch.top) / 2;
        planBox(PlanRect(cx - 400, cy - 400, cx + 400, cy + 400), rt, rt + 0.35,
            Mat.coping,
            roof: true, floor: -1, covering: true);
      } else {
        box(0, top, 0, w, rs, d, Mat.wall,
            roof: true, floor: -1, covering: true);
        box(parT, rs, parT, w - parT, rt, d - parT, Mat.membrane,
            roof: true, floor: -1, covering: true);
        if (parH > slab) {
          for (final (x0, z0, x1, z1) in [
            (0.0, 0.0, w, parT),
            (0.0, d - parT, w, d),
            (0.0, parT, parT, d - parT),
            (w - parT, parT, w, d - parT)
          ]) {
            box(x0, rs, z0, x1, top + parH, z1, facade,
                roof: true, floor: -1, covering: true);
            box(x0 - 0.04, top + parH, z0 - 0.04, x1 + 0.04, top + parH + 0.05,
                z1 + 0.04, Mat.coping,
                roof: true, floor: -1, covering: true);
          }
        }
        for (final x in [1.5, w - 1.5]) {
          if (x < 0.5 || x > w - 0.5) continue;
          box(x - 0.15, rt, -0.18, x + 0.15, rt + 0.12, parT, Mat.coping,
              roof: true, floor: -1);
          box(x - 0.06, gl, -0.35, x + 0.06, rt + 0.1, -0.23, Mat.pipe,
              roof: true, floor: -1);
        }
        box(w / 2 - 0.4, rt, d / 2 - 0.4, w / 2 + 0.4, rt + 0.35, d / 2 + 0.4,
            Mat.coping,
            roof: true, floor: -1, covering: true);
      }
    } else {
      for (final e in derived.scene3d.where((e) => e.floorIndex == -1)) {
        final pts = [
          for (final v in e.vertices) Vec3(px(v.x), v.z / 1000, pz(v.y))
        ];
        for (final face in e.faces) {
          faces.add(Face3([for (final i in face) pts[i]],
              e.kind == 'RoofPlane' ? roofColor : facade,
              roof: true,
              floorIndex: -1,
              doubleSided: e.kind == 'RoofPlane',
              covering: e.kind == 'RoofPlane'));
        }
      }
    }
  }

  // Balconies: a slab at their floor's level with a glass railing on
  // posts; canopies: a light roof on two posts over a ground floor door.
  final slabT = doc.defaults.slabThickness / 1000;
  for (final b in doc.extras.balconies) {
    final f = doc.floors.indexWhere((x) => x.id == b.floorId);
    final r = balconyRect(doc, b);
    if (f < 0 || f > visibleFloors || r == null || f >= elevations.length) {
      continue;
    }
    final z = elevations[f];
    PlanRect along((double, double, double, double) e, double half) {
      final (x0, y0, x1, y1) = e;
      return y0 == y1
          ? PlanRect(math.min(x0, x1), y0 - half, math.max(x0, x1), y0 + half)
          : PlanRect(x0 - half, math.min(y0, y1), x0 + half, math.max(y0, y1));
    }

    if (b.kind == BalconyKind.balcony) {
      planBox(r, z - slabT, z, Mat.slab, floor: f, bottom: true);
      const rail = Balcony.railing / 1000;
      for (final e in balconyEdges(b, r)) {
        planBox(along(e, 30), z + rail - 0.05, z + rail, Mat.coping, floor: f);
        planBox(along(e, 8), z + 0.08, z + rail - 0.05, Mat.glass,
            alpha: 0.35, floor: f, shadow: false);
        final (x0, y0, x1, y1) = e;
        final len = (x1 - x0).abs() + (y1 - y0).abs();
        final n = math.max(1, (len / 1200).ceil());
        for (var k = 0; k <= n; k++) {
          final x = x0 + (x1 - x0) * k / n;
          final y = y0 + (y1 - y0) * k / n;
          planBox(
              PlanRect(x - 25, y - 25, x + 25, y + 25), z, z + rail, Mat.coping,
              floor: f);
        }
      }
    } else {
      const h = Balcony.canopyHeight / 1000;
      planBox(r, h, h + 0.12, roofColor, floor: f, bottom: true);
      final (x0, y0, x1, y1) = balconyEdges(b, r).first;
      final dx = (x1 - x0).sign * 100;
      final dy = (y1 - y0).sign * 100;
      // Posts stand just inside the outer corners.
      final inward = switch (b.side) {
        HouseSide.front => (0.0, 100.0),
        HouseSide.back => (0.0, -100.0),
        HouseSide.left => (100.0, 0.0),
        HouseSide.right => (-100.0, 0.0),
      };
      for (final (x, y) in [(x0 + dx, y0 + dy), (x1 - dx, y1 - dy)]) {
        final cx = x + inward.$1;
        final cy = y + inward.$2;
        planBox(PlanRect(cx - 50, cy - 50, cx + 50, cy + 50), 0, h, Mat.deck,
            floor: f);
      }
    }
  }

  // Chimneys: a stack through every floor and out over the roof, with a
  // cap, and the stove or fireplace at its foot.
  for (final c in doc.extras.chimneys) {
    final half = c.size / 2;
    final r = PlanRect(c.x - half, c.y - half, c.x + half, c.y + half);
    final color =
        c.kind == ChimneyKind.brick ? const Color(0xffA4553A) : Mat.pipe;
    final stove = Chimney.stoveSize[c.stove];
    if (stove != null) {
      final (sw, sd, sh) = stove;
      planBox(
          PlanRect(c.x - sw / 2, c.y - sd / 2, c.x + sw / 2, c.y + sd / 2),
          0,
          sh / 1000,
          c.stove == StoveKind.stove ? Mat.ceil : const Color(0xff6B4A3A));
    }
    for (var f = 0; f <= visibleFloors && f < elevations.length; f++) {
      planBox(
          r, elevations[f], elevations[f] + doc.floors[f].height / 1000, color,
          floor: f);
    }
    if (visibleFloors == doc.floors.length - 1) {
      final top = chimneyTop(doc, c.x.toDouble(), c.y.toDouble()) / 1000;
      final roofAt = doc.floors.fold(0.0, (s, f) => s + f.height) / 1000;
      // Drawn with the roof covering, which would otherwise hide it.
      planBox(r, roofAt, top, color, roof: true, floor: -1, covering: true);
      planBox(PlanRect(r.left - 40, r.bottom - 40, r.right + 40, r.top + 40),
          top, top + 0.06, Mat.coping,
          roof: true, floor: -1, covering: true);
    }
  }

  // Site furniture (terrace, porch) sits outside the plan already.
  // Foundation strips with cushion and reinforcement.
  if (options.foundation && !options.walk) {
    final takeoff = foundationTakeoff(doc, derived);
    var stirrups = 0;
    final slabT = spec.slabThickness / 1000;
    for (final r in takeoff.slabRects) {
      planBox(r, -slabT, -0.002, Mat.found,
          alpha: 0.5, layer: Layer3.buried, bottom: true, shadow: false);
      planBox(r, -slabT - spec.cushion / 1000, -slabT, Mat.cushion,
          layer: Layer3.buried, bottom: true, shadow: false);
    }
    final bs = basementTakeoff(doc);
    if (bs != null) {
      // Basement: concrete walls and floor on a gravel bed.
      final r = bs.rect;
      const t = BasementSpec.wall * 1.0;
      final top = bs.top / 1000;
      final fl = bs.floorTop / 1000;
      const slabB = BasementSpec.floor / 1000;
      for (final w in [
        PlanRect(r.left, r.bottom, r.right, r.bottom + t),
        PlanRect(r.left, r.top - t, r.right, r.top),
        PlanRect(r.left, r.bottom + t, r.left + t, r.top - t),
        PlanRect(r.right - t, r.bottom + t, r.right, r.top - t),
      ]) {
        planBox(w, fl, top, Mat.found,
            alpha: 0.5, layer: Layer3.buried, bottom: true, shadow: false);
      }
      planBox(r, fl - slabB, fl, Mat.found,
          alpha: 0.5, layer: Layer3.buried, bottom: true, shadow: false);
      planBox(r, fl - slabB - BasementSpec.bed / 1000, fl - slabB, Mat.cushion,
          layer: Layer3.buried, bottom: true, shadow: false);
    }
    final beam = spec.height / 1000;
    final pr = spec.pileDia / 2.0;
    for (final p in takeoff.piles) {
      planBox(PlanRect(p.x - pr, p.y - pr, p.x + pr, p.y + pr),
          -beam - spec.pileDepth / 1000, -beam, Mat.found,
          alpha: 0.5, layer: Layer3.buried, bottom: true, shadow: false);
    }
    for (final s in takeoff.strips) {
      final hh = s.height / 1000;
      final color = s.exists ? Mat.found : Mat.foundMiss;
      planBox(s.rect, -hh, -0.002, color,
          alpha: s.exists ? 0.5 : 0.55,
          layer: Layer3.buried,
          bottom: true,
          shadow: false);
      if (!s.exists) continue;
      planBox(s.cushion, -hh - spec.cushion / 1000, -hh, Mat.cushion,
          layer: Layer3.buried, bottom: true, shadow: false);
      final main = s.main;
      final cover = spec.cover / 1000 + 0.01;
      final r = s.rect;
      final horizontal = s.wall.horizontal;
      final a0 = horizontal ? px(r.left) : pz(r.top);
      final a1 = horizontal ? px(r.right) : pz(r.bottom);
      final cc =
          horizontal ? pz((r.bottom + r.top) / 2) : px((r.left + r.right) / 2);
      final half = s.width / 2000 - cover;
      final bars = main ? math.max(spec.topBars, spec.bottomBars) : 2;
      for (final y in [-hh + cover, -cover]) {
        for (var i = 0; i < bars; i++) {
          final o = bars == 1 ? 0.0 : -half + i * 2 * half / (bars - 1);
          final a = horizontal ? Vec3(a0, y, cc + o) : Vec3(cc + o, y, a0);
          final b = horizontal ? Vec3(a1, y, cc + o) : Vec3(cc + o, y, a1);
          lines.add(Line3(a, b, Mat.rebar, 2.2));
        }
      }
      final step = spec.stirrupStep / 1000;
      for (var a = a0 + 0.1; a < a1 - 0.05 && stirrups < 500; a += step) {
        stirrups++;
        final y0 = -hh + spec.cover / 1000;
        final y1 = -spec.cover / 1000;
        final h0 = cc - half - 0.01;
        final h1 = cc + half + 0.01;
        Vec3 v(double across, double y) =>
            horizontal ? Vec3(a, y, across) : Vec3(across, y, a);
        final loop = [v(h0, y0), v(h1, y0), v(h1, y1), v(h0, y1)];
        for (var k = 0; k < 4; k++) {
          lines.add(Line3(loop[k], loop[(k + 1) % 4], Mat.rebar, 1));
        }
      }
    }
  }

  // The plot: outbuildings with small gable roofs, fence, garden, well.
  final site = doc.extras.site;
  if (site != null && options.site && !options.walk) {
    // Plot millimetres to world metres around the house.
    double sx(num x) => px(x - site.houseX);
    double sz(num y) => pz(y - site.houseY);
    for (final item in site.items) {
      final x0 = sx(item.x);
      final x1 = sx(item.right);
      final z0 = sz(item.top);
      final z1 = sz(item.y);
      final h = siteHeights[item.kind]! / 1000;
      switch (item.kind) {
        case SiteKind.garden || SiteKind.yard || SiteKind.septic:
          box(
              x0,
              gl,
              z0,
              x1,
              gl + h,
              z1,
              item.kind == SiteKind.garden
                  ? Mat.garden
                  : item.kind == SiteKind.yard
                      ? Mat.paving
                      : Mat.slab,
              layer: Layer3.ground,
              shadow: false);
        case SiteKind.well:
          box(x0, gl, z0, x1, gl + h, z1, Mat.coping);
        case SiteKind.gate:
          final across = x1 - x0 >= z1 - z0;
          final c = across ? (z0 + z1) / 2 : (x0 + x1) / 2;
          if (across) {
            box(x0, gl, c - 0.04, x1, gl + h, c + 0.04, Mat.door);
          } else {
            box(c - 0.04, gl, z0, c + 0.04, gl + h, z1, Mat.door);
          }
        default:
          final color = switch (item.kind) {
            SiteKind.barn || SiteKind.shed => Mat.woodF,
            SiteKind.bathhouse || SiteKind.toilet => Mat.wood,
            SiteKind.greenhouse => Mat.glass,
            _ => Mat.wall,
          };
          final glass = item.kind == SiteKind.greenhouse;
          box(x0, gl, z0, x1, gl + h, z1, color,
              alpha: glass ? 0.55 : 1, top: false);
          // Gable roof along the longer side, 0.25 m overhang.
          const o = 0.25;
          final alongX = x1 - x0 >= z1 - z0;
          final span = alongX ? z1 - z0 : x1 - x0;
          final rise = math.min(1.4, span * 0.35);
          final top = gl + h;
          Vec3 p(double along, double across, double y) =>
              alongX ? Vec3(along, y, across) : Vec3(across, y, along);
          final a0 = (alongX ? x0 : z0) - o;
          final a1 = (alongX ? x1 : z1) + o;
          final c0 = (alongX ? z0 : x0) - o;
          final c1 = (alongX ? z1 : x1) + o;
          final mid = (c0 + c1) / 2;
          final eave = top - o * rise / (span / 2);
          for (final side in [c0, c1]) {
            faces.add(Face3([
              p(a0, side, eave),
              p(a1, side, eave),
              p(a1, mid, top + rise),
              p(a0, mid, top + rise)
            ], glass ? Mat.glass : Mat.roof,
                alpha: glass ? 0.6 : 1, doubleSided: true));
          }
          for (final end in [alongX ? x0 : z0, alongX ? x1 : z1]) {
            faces.add(Face3([
              p(end, c0 + o, top),
              p(end, c1 - o, top),
              p(end, mid, top + rise)
            ], color, alpha: glass ? 0.55 : 1, doubleSided: true));
          }
      }
    }
    if (site.fence) {
      const t = 0.06;
      const h = 1.6;
      final gates = site.items.where((i) => i.kind == SiteKind.gate);
      for (final (ax, ay, bx, by) in [
        (0, 0, site.width, 0),
        (site.width, 0, site.width, site.depth),
        (0, site.depth, site.width, site.depth),
        (0, 0, 0, site.depth)
      ]) {
        final horizontal = ay == by;
        final lo = horizontal ? ax : ay;
        final hi = horizontal ? bx : by;
        final cuts = [
          for (final g in gates)
            if (horizontal
                ? (g.y - 600 <= ay && g.top + 600 >= ay)
                : (g.x - 600 <= ax && g.right + 600 >= ax))
              horizontal ? (g.x, g.right) : (g.y, g.top)
        ]..sort((a, b) => a.$1.compareTo(b.$1));
        var from = lo;
        for (final (c0, c1) in [...cuts, (hi, hi)]) {
          final to = c0.clamp(lo, hi);
          if (to > from) {
            if (horizontal) {
              final z = sz(ay);
              box(sx(from), gl, z - t, sx(to), gl + h, z + t, Mat.fence,
                  shadow: false);
            } else {
              final x = sx(ax);
              box(x - t, gl, sz(to), x + t, gl + h, sz(from), Mat.fence,
                  shadow: false);
            }
          }
          from = math.max(from, c1.clamp(lo, hi));
        }
      }
    }
  }

  // Walk spots: outside the front door and in every room.
  final entrance = derived.floors.first.openings
      .where((p) => p.opening.id == doc.mainEntranceOpeningId)
      .firstOrNull;
  var frontZ = 1.0;
  if (entrance != null && entrance.axis.id == '@top') frontZ = -1.0;
  for (final face in faces) {
    if (!face.interior || face.floorIndex < 0) continue;
    final rects = insides[face.floorIndex] ?? const [];
    face.enclosed = face.points.every((p) => rects.any((r) =>
        p.x >= r.$1 - 0.01 &&
        p.x <= r.$3 + 0.01 &&
        p.z >= r.$2 - 0.01 &&
        p.z <= r.$4 + 0.01));
  }
  sized('scene3d.rawFaces', () => faces.length);
  sized('scene3d.solids', () => solids.length);
  final clean = timed('scene3d.clean', () => sceneCleanup(faces, solids));
  return SceneModel(clean, lines, labels, colliders, elevations, w, d,
      math.max(top, 1), gl, frontZ)
    ..portals.addAll(portals)
    ..sections.addAll(sections);
}

/// Whether [face] is an upright face looking out of the building: a step
/// out from its middle lands outside every rectangle of [inside].
bool _facesOut(Face3 face, List<(double, double, double, double)> inside) {
  final n = face.normal;
  if (n.y.abs() > 0.5 || inside.isEmpty) return false;
  var cx = 0.0;
  var cz = 0.0;
  for (final p in face.points) {
    cx += p.x;
    cz += p.z;
  }
  cx = cx / face.points.length + n.x * 0.05;
  cz = cz / face.points.length + n.z * 0.05;
  return !inside.any((r) => cx > r.$1 && cx < r.$3 && cz > r.$2 && cz < r.$4);
}

/// Rectangles on the same line that touch or overlap, joined into runs.
List<PlanRect> _joinRuns(List<PlanRect> rects) {
  final out = <PlanRect>[];
  for (final r in [...rects]..sort((a, b) => a.left != b.left
      ? a.left.compareTo(b.left)
      : a.bottom.compareTo(b.bottom))) {
    final i = out.indexWhere((o) =>
        (o.bottom == r.bottom &&
            o.top == r.top &&
            r.left <= o.right &&
            o.left <= r.right) ||
        (o.left == r.left &&
            o.right == r.right &&
            r.bottom <= o.top &&
            o.bottom <= r.top));
    if (i < 0) {
      out.add(r);
    } else {
      final o = out[i];
      out[i] = PlanRect(math.min(o.left, r.left), math.min(o.bottom, r.bottom),
          math.max(o.right, r.right), math.max(o.top, r.top));
    }
  }
  return out;
}

/// [area] less [holes], as rectangles merged row by row.
List<PlanRect> _subtract(List<PlanRect> area, List<PlanRect> holes) {
  final xs = {
    for (final r in [...area, ...holes]) ...[r.left, r.right]
  }.toList()
    ..sort();
  final ys = {
    for (final r in [...area, ...holes]) ...[r.bottom, r.top]
  }.toList()
    ..sort();
  bool keep(int i, int j) {
    final x = (xs[i] + xs[i + 1]) / 2;
    final y = (ys[j] + ys[j + 1]) / 2;
    return area.any((r) => r.contains(x, y)) &&
        !holes.any((r) => r.contains(x, y));
  }

  final open = <(int, int), int>{};
  final out = <PlanRect>[];
  for (var j = 0; j <= ys.length - 1; j++) {
    final runs = <(int, int)>{};
    if (j < ys.length - 1) {
      var i = 0;
      while (i < xs.length - 1) {
        if (!keep(i, j)) {
          i++;
          continue;
        }
        final start = i;
        while (i < xs.length - 1 && keep(i, j)) {
          i++;
        }
        runs.add((start, i));
      }
    }
    for (final run in open.keys.toList()) {
      if (!runs.contains(run)) {
        final j0 = open.remove(run)!;
        out.add(PlanRect(xs[run.$1], ys[j0], xs[run.$2], ys[j]));
      }
    }
    for (final run in runs) {
      open.putIfAbsent(run, () => j);
    }
  }
  return out;
}

typedef BoxFaceFn = void Function(double x0, double y0, double z0, double x1,
    double y1, double z1, Color color,
    {double alpha,
    Layer3 layer,
    SourceRef? source,
    bool roof,
    bool furniture,
    int floor,
    bool shadow,
    bool top,
    bool bottom,
    bool glow,
    bool interior});

/// Simple, plain-coloured shapes for each piece of furniture: few faces
/// and no patterns, so furniture stays cheap to draw (Kazakh textiles
/// keep their reds and blues as flat colour).
void furnitureFaces(FurnitureItem item, double elevation, int floor,
    BoxFaceFn box, List<Face3> faces, double planDepth) {
  final w = item.width / 1000;
  final dp = item.depth / 1000;
  final h = item.height / 1000;
  final x0 = item.x / 1000 + 0.01;
  // Plan y grows up the drawing, world z grows down it.
  final v = item.variant % 3;
  final y0 = elevation + item.elevation / 1000;
  final z1 = planDepth - item.y / 1000 - 0.01;
  final z0 = z1 - dp + 0.02;
  final x1 = x0 + w - 0.02;
  final source = FurnitureSource(item.id);
  void b(double ax0, double ay0, double az0, double ax1, double ay1, double az1,
          Color c,
          {bool shadow = true, bool covering = false}) =>
      box(ax0, ay0, az0, ax1, ay1, az1, c,
          source: source,
          furniture: true,
          floor: floor,
          shadow: shadow,
          // Rugs on the ground floor lie under everything else.
          layer: covering && floor == 0 ? Layer3.covering : Layer3.sorted);
  switch (item.kind) {
    case FurnitureKind.rug:
      b(x0, y0, z0, x1, y0 + 0.015, z1, Mat.rugs[v],
          shadow: false, covering: true);
    case FurnitureKind.alasha:
      b(x0, y0, z0, x1, y0 + 0.012, z1, const Color(0xff7E1E1E),
          shadow: false, covering: true);
    case FurnitureKind.wallRug:
      b(x0, y0, z0, x1, y0 + h, z1, Mat.wallRugs[v]);
    case FurnitureKind.korpe || FurnitureKind.cushion:
      b(x0, y0, z0, x1, y0 + h, z1, Mat.korpe[v]);
    case FurnitureKind.dastarkhan:
      final cx = (x0 + x1) / 2;
      final cz = (z0 + z1) / 2;
      final r = math.min(w, dp) / 2;
      const n = 16;
      List<Vec3> ring(double y, double rr) => [
            for (var k = 0; k < n; k++)
              Vec3(cx + rr * math.cos(k * 2 * math.pi / n), y,
                  cz + rr * math.sin(k * 2 * math.pi / n))
          ];
      final topRing = ring(y0 + h, r);
      final midRing = ring(y0 + h - 0.05, r);
      final legTop = ring(y0 + h - 0.05, r * 0.75);
      final legBottom = ring(y0, r * 0.8);
      faces.add(Face3(topRing.reversed.toList(), Mat.dastTop,
          source: source, furniture: true, floorIndex: floor));
      for (var k = 0; k < n; k++) {
        final k1 = (k + 1) % n;
        faces
          ..add(Face3(
              [topRing[k], topRing[k1], midRing[k1], midRing[k]], Mat.dastTop,
              source: source, furniture: true, floorIndex: floor))
          ..add(Face3(
              [legTop[k], legTop[k1], legBottom[k1], legBottom[k]], Mat.table,
              source: source, furniture: true, floorIndex: floor));
      }
    case FurnitureKind.sandyq:
      b(x0, y0, z0, x1, y0 + h, z1, Mat.sandyq[v]);
      // Folded quilts stacked on the chest (жүк), as one block.
      b(x0 + 0.03, y0 + h, z0 + 0.02, x1 - 0.03, y0 + h + 0.5, z1 - 0.01,
          Mat.korpe[v]);
    case FurnitureKind.bed || FurnitureKind.singleBed:
      b(x0, y0, z0, x1, y0 + h, z1, Mat.bed);
      final long = w >= dp;
      // Quilt and a pillow.
      if (long) {
        b(x0 + 0.04, y0 + h, z0 + 0.04, x1 - 0.42, y0 + h + 0.06, z1 - 0.04,
            Mat.korpe[2]);
        b(x1 - 0.38, y0 + h, z0 + 0.12, x1 - 0.06, y0 + h + 0.14, z1 - 0.12,
            Mat.korpe[1]);
      } else {
        b(x0 + 0.04, y0 + h, z0 + 0.42, x1 - 0.04, y0 + h + 0.06, z1 - 0.04,
            Mat.korpe[2]);
        b(x0 + 0.12, y0 + h, z0 + 0.06, x1 - 0.12, y0 + h + 0.14, z0 + 0.38,
            Mat.korpe[1]);
      }
    case FurnitureKind.sofa:
      b(x0, y0, z0, x1, y0 + h * 0.5, z1, Mat.sofa);
      final long = w >= dp;
      long
          ? b(x0, y0 + h * 0.5, z0, x1, y0 + h, z0 + 0.2, Mat.sofa)
          : b(x0, y0 + h * 0.5, z0, x0 + 0.2, y0 + h, z1, Mat.sofa);
    case FurnitureKind.table || FurnitureKind.diningTable || FurnitureKind.desk:
      b(x0, y0 + h - 0.04, z0, x1, y0 + h, z1, Mat.table);
      for (final (lx, lz) in [
        (x0, z0),
        (x1 - 0.05, z0),
        (x0, z1 - 0.05),
        (x1 - 0.05, z1 - 0.05)
      ]) {
        b(lx, y0, lz, lx + 0.05, y0 + h - 0.04, lz + 0.05, Mat.table);
      }
    case FurnitureKind.terrace || FurnitureKind.porch:
      b(x0, y0 - 0.25, z0, x1, y0 + h - 0.25, z1, Mat.deck);
    default:
      final color = switch (item.kind) {
        FurnitureKind.wardrobe ||
        FurnitureKind.pantry ||
        FurnitureKind.shelf ||
        FurnitureKind.shoeCabinet ||
        FurnitureKind.tvStand ||
        FurnitureKind.hooks =>
          Mat.woodF,
        FurnitureKind.counter => Mat.counter,
        FurnitureKind.bathtub ||
        FurnitureKind.toilet ||
        FurnitureKind.basin ||
        FurnitureKind.sink ||
        FurnitureKind.fridge ||
        FurnitureKind.shower =>
          Mat.white,
        FurnitureKind.stove ||
        FurnitureKind.washer ||
        FurnitureKind.boiler =>
          Mat.appl,
        FurnitureKind.chair || FurnitureKind.bench => Mat.table,
        _ => Mat.counter
      };
      b(x0, y0, z0, x1, y0 + h, z1, color);
  }
}
