import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';
import 'package:yusal/service/settings/settings.dart';

/// The demo house, in metres on the plan (y down): an 8 × 6 outline with
/// one inner wall, and a 4 × 3 room the voice adds on the right.
abstract final class DemoHouse {
  /// Drawn in this order: bottom, right, top, left (closes), inner.
  static const walls = [
    (Offset(0, 6), Offset(8, 6)),
    (Offset(8, 6), Offset(8, 0)),
    (Offset(8, 0), Offset.zero),
    (Offset.zero, Offset(0, 6)),
    (Offset(4.8, 0), Offset(4.8, 6)),
  ];
  static const extension = [
    (Offset(8, 3), Offset(12, 3)),
    (Offset(12, 3), Offset(12, 6)),
    (Offset(12, 6), Offset(8, 6)),
  ];
  static const roomA = [
    Offset.zero,
    Offset(4.8, 0),
    Offset(4.8, 6),
    Offset(0, 6)
  ];
  static const roomB = [
    Offset(4.8, 0),
    Offset(8, 0),
    Offset(8, 6),
    Offset(4.8, 6)
  ];
  static const whole = [Offset.zero, Offset(8, 0), Offset(8, 6), Offset(0, 6)];
  static const roomC = [
    Offset(8, 3),
    Offset(12, 3),
    Offset(12, 6),
    Offset(8, 6)
  ];

  /// What the app itself says of a house this size, in tenge:
  /// test/intro_prices_test.dart.
  static const wallPrice = 90000;
  static const areaPrice = 185000;

  static double length(int i) => (walls[i].$2 - walls[i].$1).distance;

  /// The example estimate after [walls] walls, and with the added room.
  static int price(int walls, {bool extended = false}) {
    var p = 0.0;
    for (var i = 0; i < walls; i++) {
      p += length(i) * wallPrice;
    }
    if (walls >= 4) p += 48 * areaPrice;
    if (extended) p += 11 * wallPrice + 12 * areaPrice;
    return p.round();
  }
}

/// Everything about the model at one moment.
class HouseScene {
  HouseScene({
    required this.side,
    this.center = const Offset(.5, .46),
    this.scale = 1,
    this.opacity = 1,
    this.yaw = 0,
    this.pitch = 90,
    this.look = const Offset(4, 3),
    List<double>? drawn,
    List<double>? heights,
    this.activeWall,
    this.fillWhole = 0,
    this.fillSplit = 0,
    this.extension = 0,
    this.extensionFloor = 0,
    this.roof = 0,
    this.roofDrop = 0,
    this.roofLift = 0,
    this.squash = 1,
    this.ground = 0,
    this.labels = 0,
    this.tiltX = 0,
    this.tiltY = 0,
  })  : drawn = drawn ?? List.filled(5, 0),
        heights = heights ?? List.filled(5, 0);

  /// The stage square's side, in points.
  final double side;

  /// The plan's centre, as fractions of the stage.
  final Offset center;
  final double scale;
  final double opacity;

  /// Degrees: turn about the vertical, and elevation (90 looks straight
  /// down, the plan).
  final double yaw;
  final double pitch;

  /// The point on the plan the camera looks at, in metres.
  final Offset look;

  /// How much of each wall is drawn, 0..1, and how tall it stands, metres.
  final List<double> drawn;
  final List<double> heights;

  /// The wall being drawn, whose length rides on it.
  final int? activeWall;

  /// The fills of the closed outline and of the two rooms.
  final double fillWhole;
  final double fillSplit;

  /// The added room: its walls' rise 0..1 and its floor.
  final double extension;
  final double extensionFloor;

  /// The roof's opacity, metres above its seat while dropping, and lift.
  final double roof;
  final double roofDrop;
  final double roofLift;

  /// Vertical squash when the roof seats.
  final double squash;

  /// The sheet lying down as the ground, 0..1.
  final double ground;

  /// Room labels' opacity.
  final double labels;
  final double tiltX;
  final double tiltY;
}

typedef _P3 = ({double x, double y, double h});

enum _Kind { window, door, opening }

/// A window, a door or a doorway on a wall face; with no kind, a line
/// (a roof's standing seam).
class _Decal {
  const _Decal(this.pts, this.kind, {this.mullion});
  const _Decal.line(this.pts)
      : kind = null,
        mullion = null;
  final List<_P3> pts;
  final _Kind? kind;
  final List<_P3>? mullion;
}

/// One flat face of the model. [normal] (world x, up, z = -plan y) is
/// given, or found from the points and turned away from [inside].
class _Face {
  const _Face(this.pts, this.color,
      {this.alpha = 1,
      this.normal,
      this.inside,
      this.decals = const [],
      this.ao = false,
      this.flat = false,
      this.k = .26});
  final List<_P3> pts;
  final Color color;
  final double alpha;
  final (double, double, double)? normal;
  final _P3? inside;
  final List<_Decal> decals;

  /// Darker toward its foot.
  final bool ao;

  /// Unlit: a cut, not a surface.
  final bool flat;

  /// How far it darkens facing away from the light.
  final double k;
}

/// A convex piece (a wall, a post), sorted as one by its centre.
class _Solid {
  _Solid(this.faces, this.centre);
  final List<_Face> faces;
  final _P3 centre;
}

/// Draws the house: from straight above it is the plan being drawn; as
/// the camera tips down it stands up in 3D. A hand-rolled projection,
/// faces sorted back to front, lit from the one light.
class HousePainter extends CustomPainter {
  HousePainter(this.s);
  final HouseScene s;

  static const _distance = 30.0;

  late double _k;
  late double _cosY;
  late double _sinY;
  late double _cosP;
  late double _sinP;
  late Offset _c;

  ({Offset at, double depth}) _project(_P3 p) {
    final x = p.x - s.look.dx;
    final z = -(p.y - s.look.dy);
    final y = p.h;
    final x1 = x * _cosY - z * _sinY;
    final z1 = x * _sinY + z * _cosY;
    final up = y * _cosP + z1 * _sinP;
    final depth = _distance - y * _sinP + z1 * _cosP;
    final f = _distance / math.max(depth, 1);
    return (at: _c + Offset(x1, -up * s.squash) * _k * f, depth: depth);
  }

  Offset _pt(double x, double y, [double h = 0]) =>
      _project((x: x, y: y, h: h)).at;

  bool _ready = false;
  void _setup() {
    if (_ready) return;
    _ready = true;
    final yaw = s.yaw * math.pi / 180;
    final pitch = s.pitch * math.pi / 180;
    _cosY = math.cos(yaw);
    _sinY = math.sin(yaw);
    _cosP = math.cos(pitch);
    _sinP = math.sin(pitch);
    _k = IntroDims.metre * s.side * s.scale;
    _c = Offset(s.center.dx * s.side, s.center.dy * s.side);
  }

  /// Where a point of the plan, [h] metres up, lands on the stage.
  Offset planPoint(Offset p, [double h = 0]) {
    _setup();
    return _pt(p.dx, p.dy, h);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (s.opacity <= 0) return;
    _setup();

    if (s.opacity < 1) {
      canvas.saveLayer(Offset.zero & size,
          Paint()..color = IntroPalette.card.withValues(alpha: s.opacity));
    }
    _ground(canvas);
    _shadows(canvas);
    _plinths(canvas);
    _floors(canvas);
    _strokes(canvas);
    _faces(canvas);
    _labels(canvas);
    if (s.opacity < 1) canvas.restore();
  }

  void _ground(Canvas canvas) {
    if (s.ground <= 0) return;
    const hw = .46 / IntroDims.metre;
    const hh = .40 / IntroDims.metre;
    final l = s.look.dx - hw;
    final r = s.look.dx + hw;
    final t = s.look.dy - hh;
    final b = s.look.dy + hh;
    final quad = Path()
      ..addPolygon([_pt(l, t), _pt(r, t), _pt(r, b), _pt(l, b)], true);
    canvas.drawPath(quad,
        Paint()..color = IntroPalette.surface.withValues(alpha: s.ground));
    final grid = Paint()
      ..strokeWidth = 1
      ..color = IntroPalette.line.withValues(alpha: s.ground);
    for (var x = l.ceilToDouble(); x <= r; x++) {
      canvas.drawLine(_pt(x, t), _pt(x, b), grid);
    }
    for (var y = t.ceilToDouble(); y <= b; y++) {
      canvas.drawLine(_pt(l, y), _pt(r, y), grid);
    }
    canvas.drawPath(
        quad,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = IntroPalette.line.withValues(alpha: s.ground));
  }

  double get _stand =>
      (s.heights.fold<double>(0, math.max) / IntroDims.wallHeight).clamp(0, 1);

  void _shadows(Canvas canvas) {
    final stand = _stand;
    if (stand <= 0) return;
    for (final (poly, on) in [
      (DemoHouse.whole, 1.0),
      (DemoHouse.roomC, s.extension),
    ]) {
      if (on <= 0) continue;
      final pts = [for (final p in poly) _pt(p.dx, p.dy)];
      canvas.drawPath(
          Path()..addPolygon(_inflate(pts, 6), true),
          Paint()
            ..color = IntroPalette.shadow.withValues(alpha: .12 * stand * on)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
      final shear = Offset(.35 - .5 * s.tiltX, .25 - .3 * s.tiltY) *
          IntroDims.wallHeight *
          stand;
      final cast = [
        ...pts,
        for (final p in poly) _pt(p.dx + shear.dx, p.dy + shear.dy),
      ];
      canvas.drawPath(
          Path()..addPolygon(_hull(cast), true),
          Paint()
            ..color = IntroPalette.shadow.withValues(alpha: .06 * stand * on)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    }
  }

  /// The slab the house stands on: it rises with the walls, so the plan
  /// lies flat and the model sits on something.
  void _plinths(Canvas canvas) {
    final h = _base;
    if (h <= .005) return;
    const m = _t / 2 + .25;
    final slabs = [
      (const Rect.fromLTRB(-m, -m, 8 + m, 6 + m), 1.0),
      if (s.extension > 0)
        (
          const Rect.fromLTRB(8, 3 - m, 12 + m, 6 + m),
          s.extension.clamp(0.0, 1.0)
        ),
    ];
    final color = IntroPalette.surface;
    for (final (r, a) in slabs) {
      for (final f in [
        _Face(
            [
              (x: r.left, y: r.bottom, h: 0),
              (x: r.right, y: r.bottom, h: 0),
              (x: r.right, y: r.bottom, h: h),
              (x: r.left, y: r.bottom, h: h),
            ],
            color,
            normal: (0, 0, -1),
            alpha: a),
        _Face(
            [
              (x: r.left, y: r.top, h: 0),
              (x: r.right, y: r.top, h: 0),
              (x: r.right, y: r.top, h: h),
              (x: r.left, y: r.top, h: h),
            ],
            color,
            normal: (0, 0, 1),
            alpha: a),
        _Face(
            [
              (x: r.right, y: r.top, h: 0),
              (x: r.right, y: r.bottom, h: 0),
              (x: r.right, y: r.bottom, h: h),
              (x: r.right, y: r.top, h: h),
            ],
            color,
            normal: (1, 0, 0),
            alpha: a),
        _Face(
            [
              (x: r.left, y: r.top, h: 0),
              (x: r.left, y: r.bottom, h: 0),
              (x: r.left, y: r.bottom, h: h),
              (x: r.left, y: r.top, h: h),
            ],
            color,
            normal: (-1, 0, 0),
            alpha: a),
      ]) {
        _face(canvas, f);
      }
    }
    for (final (r, a) in slabs) {
      _face(
          canvas,
          _Face(
              [
                (x: r.left, y: r.top, h: h),
                (x: r.right, y: r.top, h: h),
                (x: r.right, y: r.bottom, h: h),
                (x: r.left, y: r.bottom, h: h),
              ],
              color,
              normal: (0, 1, 0),
              alpha: a,
              k: .1));
    }
  }

  void _floors(Canvas canvas) {
    final h = _base;
    void fill(List<Offset> poly, Color c, double a) {
      if (a <= 0) return;
      canvas.drawPath(
          Path()..addPolygon([for (final p in poly) _pt(p.dx, p.dy, h)], true),
          Paint()..color = c.withValues(alpha: c.a * a));
    }

    final sand = IntroPalette.sand.withValues(alpha: .5);
    fill(DemoHouse.whole, sand, s.fillWhole * (1 - s.fillSplit));
    fill(DemoHouse.roomA, sand, s.fillSplit);
    fill(DemoHouse.roomB, IntroPalette.taupe.withValues(alpha: .22),
        s.fillSplit);
    fill(DemoHouse.roomC, IntroPalette.taupe.withValues(alpha: .22),
        s.extensionFloor);
  }

  /// Walls still flat on the plan: thick ink strokes, drawn from one end.
  void _strokes(Canvas canvas) {
    final ink = Paint()
      ..color = IntroPalette.ink
      ..strokeWidth = IntroDims.wallStroke * s.scale.clamp(.5, 1)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < DemoHouse.walls.length; i++) {
      final d = s.drawn[i];
      if (d <= 0) continue;
      final h = s.heights[i];
      // Fades out as the wall gets up.
      final flat = (1 - h / .4).clamp(0.0, 1.0);
      if (flat <= 0) continue;
      final (a, b) = DemoHouse.walls[i];
      final end = Offset.lerp(a, b, d)!;
      canvas
        ..drawLine(_pt(a.dx, a.dy), _pt(end.dx, end.dy),
            ink..color = IntroPalette.ink.withValues(alpha: flat))
        ..drawCircle(_pt(end.dx, end.dy), ink.strokeWidth * .9,
            Paint()..color = IntroPalette.orange.withValues(alpha: flat));
    }
  }

  // ── The model in 3D ────────────────────────────────────────────────

  /// Wall thickness and the plinth's height, metres.
  static const _t = .2;
  static const _plinth = .15;

  /// The one light, from the front left and above (world x, up, z).
  static const _light = (-.348, .796, -.497);

  /// The plinth's height now: it rises with the walls.
  double get _base => _plinth * _stand;

  /// How far the model's floor is above the ground now, metres.
  double get baseHeight => _base;

  /// The camera, in world coordinates (x, up, z = -plan y).
  ({double x, double y, double z}) get _eye {
    final v = (-_cosP * _sinY, _sinP, -_cosP * _cosY);
    return (
      x: s.look.dx + _distance * v.$1,
      y: _distance * v.$2,
      z: -s.look.dy + _distance * v.$3,
    );
  }

  /// [base] darkened toward the shade as the face [n] turns from the
  /// light: Lambert, kept gentle so the model stays the app's flat white.
  Color _shade(Color base, (double, double, double) n, [double k = .26]) {
    final d = n.$1 * _light.$1 + n.$2 * _light.$2 + n.$3 * _light.$3;
    return Color.lerp(base, IntroPalette.shade, (1 - d.clamp(0.0, 1.0)) * k)!;
  }

  void _faces(Canvas canvas) {
    final solids = <_Solid>[];
    final base = _base;
    final hs = [
      for (var i = 0; i < 5; i++) s.drawn[i] >= 1 ? s.heights[i] : 0.0
    ];
    final es = [
      for (var i = 0; i < 3; i++)
        IntroDims.wallHeight * ((s.extension - i * .08) / .84).clamp(0.0, 1.0)
    ];
    // Corner posts: where two walls meet, as tall as the lower of them.
    final posts = [
      (const Offset(0, 6), -1, 1, math.min(hs[3], hs[0]), 0.0),
      (const Offset(8, 6), 1, 1, math.min(hs[0], hs[1]), es[2]),
      (const Offset(8, 0), 1, -1, math.min(hs[1], hs[2]), 0.0),
      (Offset.zero, -1, -1, math.min(hs[2], hs[3]), 0.0),
      (const Offset(12, 3), 1, -1, math.min(es[0], es[1]), 0.0),
      (const Offset(12, 6), 1, 1, math.min(es[1], es[2]), 0.0),
    ];
    for (final (p, sx, sy, h, cover) in posts) {
      if (h > .02) solids.add(_post(p, sx, sy, h, base, cover));
    }
    // Walls, each with what stands at its two ends.
    final ends = [
      (posts[0].$4, posts[1].$4),
      (posts[1].$4, posts[2].$4),
      (posts[2].$4, posts[3].$4),
      (posts[3].$4, posts[0].$4),
      (hs[2], hs[0]),
    ];
    for (var i = 0; i < 5; i++) {
      final (a, b) = DemoHouse.walls[i];
      if (hs[i] > .02) {
        solids.add(
            _wall(a, b, hs[i], base, ends[i].$1, ends[i].$2, _openings[i]));
      }
    }
    final extEnds = [
      (hs[1], posts[4].$4),
      (posts[4].$4, posts[5].$4),
      (posts[5].$4, posts[1].$4),
    ];
    for (var i = 0; i < 3; i++) {
      final (a, b) = DemoHouse.extension[i];
      if (es[i] > .02) {
        solids.add(_wall(
            a, b, es[i], base, extEnds[i].$1, extEnds[i].$2, _extOpenings[i]));
      }
    }
    // Back to front, a solid at a time; inside one, only the faces that
    // look at the camera.
    solids.sort(
        (x, y) => _project(y.centre).depth.compareTo(_project(x.centre).depth));
    for (final solid in solids) {
      for (final f in solid.faces) {
        _face(canvas, f);
      }
    }
    if (s.roof > 0) {
      final up = s.roofDrop + s.roofLift;
      _roof(canvas,
          x0: -.1,
          x1: 8.1,
          north: -.1,
          south: 6.1,
          ridgeAt: 3,
          eave: base + IntroDims.wallHeight + up,
          rise: 1.6,
          gables: (true, true),
          alpha: s.roof);
      if (s.extension >= 1) {
        _roof(canvas,
            x0: 8.1,
            x1: 12.1,
            north: 2.9,
            south: 6.1,
            ridgeAt: 4.5,
            eave: base + IntroDims.wallHeight + up * .6,
            rise: 1.0,
            gables: (false, true),
            alpha: s.roof,
            tuckWest: true);
      }
    }
  }

  // What is cut into each wall: (where along it 0..1, kind).
  static const _openings = [
    [(.22, _Kind.door), (.47, _Kind.window), (.78, _Kind.window)],
    [(.3, _Kind.window), (.75, _Kind.window)],
    [(.3, _Kind.window), (.7, _Kind.window)],
    [(.5, _Kind.window)],
    [(.5, _Kind.opening)],
  ];
  static const _extOpenings = [
    <(double, _Kind)>[],
    [(.5, _Kind.window)],
    [(.5, _Kind.window)],
  ];

  /// A wall as a solid [_t] thick, cut short at both ends by half that,
  /// where a post or another wall stands. An end shows only above what
  /// stands there ([endA], [endB] metres).
  _Solid _wall(Offset a, Offset b, double h, double base, double endA,
      double endB, List<(double, _Kind)> openings) {
    final len = (b - a).distance;
    final d = (b - a) / len;
    final n = Offset(-d.dy, d.dx);
    const half = _t / 2;
    final a1 = a + d * half;
    final b1 = b - d * half;
    final top = base + h;
    _P3 p(Offset o, double hh) => (x: o.dx, y: o.dy, h: hh);
    final faces = <_Face>[];
    for (final side in [1.0, -1.0]) {
      final o = n * (half * side);
      final decals = <_Decal>[];
      for (final (u, kind) in openings) {
        final c = a + d * (u * len);
        final (w, lo, hi) = switch (kind) {
          _Kind.window => (1.2, .9, 2.1),
          _Kind.door => (1.0, 0.0, 2.1),
          _Kind.opening => (.9, 0.0, 2.1),
        };
        if (h <= lo + .05) continue;
        final c0 = c - d * (w / 2) + o;
        final c1 = c + d * (w / 2) + o;
        decals.add(_Decal([
          p(c0, base + lo),
          p(c1, base + lo),
          p(c1, base + math.min(hi, h)),
          p(c0, base + math.min(hi, h)),
        ], kind,
            mullion: kind == _Kind.window && h > (lo + hi) / 2
                ? [p(c + o, base + lo), p(c + o, base + math.min(hi, h))]
                : null));
      }
      faces.add(_Face(
          [
            p(a1 + o, base),
            p(b1 + o, base),
            p(b1 + o, top),
            p(a1 + o, top),
          ],
          IntroPalette.wall,
          normal: (n.dx * side, 0, -n.dy * side),
          decals: decals,
          ao: true));
    }
    for (final (e, dir, cover) in [(a1, -d, endA), (b1, d, endB)]) {
      if (h <= cover + .02) continue;
      faces.add(_Face(
          [
            p(e + n * half, base + cover),
            p(e - n * half, base + cover),
            p(e - n * half, top),
            p(e + n * half, top),
          ],
          IntroPalette.wall,
          normal: (dir.dx, 0, -dir.dy)));
    }
    faces.add(_cap([
      p(a1 + n * half, top),
      p(b1 + n * half, top),
      p(b1 - n * half, top),
      p(a1 - n * half, top),
    ]));
    return _Solid(faces, p((a + b) / 2, base + h / 2));
  }

  /// A corner post: its two outer faces and its cap. [cover] metres of
  /// the x face are hidden by the added room's wall.
  _Solid _post(Offset c, int sx, int sy, double h, double base, double cover) {
    const half = _t / 2;
    final top = base + h;
    final x0 = c.dx - half;
    final x1 = c.dx + half;
    final y0 = c.dy - half;
    final y1 = c.dy + half;
    final fx = sx > 0 ? x1 : x0;
    final fy = sy > 0 ? y1 : y0;
    final faces = <_Face>[
      if (h > cover + .02)
        _Face(
            [
              (x: fx, y: y0, h: base + cover),
              (x: fx, y: y1, h: base + cover),
              (x: fx, y: y1, h: top),
              (x: fx, y: y0, h: top),
            ],
            IntroPalette.wall,
            normal: (sx.toDouble(), 0, 0),
            ao: true),
      _Face(
          [
            (x: x0, y: fy, h: base),
            (x: x1, y: fy, h: base),
            (x: x1, y: fy, h: top),
            (x: x0, y: fy, h: top),
          ],
          IntroPalette.wall,
          normal: (0, 0, -sy.toDouble()),
          ao: true),
      _cap([
        (x: x0, y: y0, h: top),
        (x: x1, y: y0, h: top),
        (x: x1, y: y1, h: top),
        (x: x0, y: y1, h: top),
      ]),
    ];
    return _Solid(faces, (x: c.dx, y: c.dy, h: base + h / 2));
  }

  /// A wall's top, cut like a section: the ink of the plan it rose from.
  _Face _cap(List<_P3> pts) =>
      _Face(pts, IntroPalette.ink, normal: (0, 1, 0), flat: true);

  /// A gable roof over [x0]..[x1] × [north]..[south] (the walls' outer
  /// faces), its ridge along x at [ridgeAt], with eaves, a fascia, gable ends and
  /// standing seams. Seen from above it is convex, so culling alone
  /// orders it: gables, then edges, then the two slopes.
  void _roof(Canvas canvas,
      {required double x0,
      required double x1,
      required double north,
      required double south,
      required double ridgeAt,
      required double eave,
      required double rise,
      required (bool, bool) gables,
      required double alpha,
      bool tuckWest = false}) {
    const o = .4;
    const th = .14;
    // Lifted, the roof also slides back, off the rooms.
    final back = -1.6 * s.roofLift;
    final y0 = north + back;
    final y1 = south + back;
    final ridgeY = ridgeAt + back;
    final ridge = eave + rise;
    final l = tuckWest ? x0 : x0 - o;
    final r = x1 + o;
    final f = y1 + o;
    final b = y0 - o;
    // The slopes extend past the walls: heights at the overhanging edge.
    final eaveF = eave - rise * o / (y1 - ridgeY);
    final eaveB = eave - rise * o / (ridgeY - y0);
    final inside = (x: (x0 + x1) / 2, y: ridgeY, h: eave);
    final wall = IntroPalette.wall;
    final roof = IntroPalette.orange;
    final edge = IntroPalette.orangeDeep;
    final faces = <_Face>[
      if (gables.$1)
        _Face([
          (x: x0, y: y0, h: eave),
          (x: x0, y: y1, h: eave),
          (x: x0, y: ridgeY, h: ridge),
        ], wall, alpha: alpha, inside: inside),
      if (gables.$2)
        _Face([
          (x: x1, y: y0, h: eave),
          (x: x1, y: y1, h: eave),
          (x: x1, y: ridgeY, h: ridge),
        ], wall, alpha: alpha, inside: inside),
      // Fascia along both eaves.
      for (final (y, e) in [(f, eaveF), (b, eaveB)])
        _Face([
          (x: l, y: y, h: e),
          (x: r, y: y, h: e),
          (x: r, y: y, h: e - th),
          (x: l, y: y, h: e - th),
        ], edge, alpha: alpha, inside: inside),
      // The rakes: the slopes' edges over the gables.
      for (final x in [if (!tuckWest) l, r])
        for (final (y, e) in [(f, eaveF), (b, eaveB)])
          _Face([
            (x: x, y: y, h: e),
            (x: x, y: ridgeY, h: ridge),
            (x: x, y: ridgeY, h: ridge - th),
            (x: x, y: y, h: e - th),
          ], edge, alpha: alpha, inside: inside),
    ];
    for (final (y, e) in [(f, eaveF), (b, eaveB)]) {
      final seams = <_Decal>[];
      for (var x = l + .55; x < r - .3; x += .7) {
        seams.add(_Decal.line([
          (x: x, y: ridgeY, h: ridge),
          (x: x, y: y, h: e),
        ]));
      }
      faces.add(_Face([
        (x: l, y: ridgeY, h: ridge),
        (x: r, y: ridgeY, h: ridge),
        (x: r, y: y, h: e),
        (x: l, y: y, h: e),
      ], roof, alpha: alpha, inside: inside, decals: seams, k: .2));
    }
    for (final face in faces) {
      _face(canvas, face);
    }
  }

  (double, double, double) _normalOf(_Face f) {
    if (f.normal case final n?) return n;
    final p = f.pts;
    final u = (p[1].x - p[0].x, p[1].h - p[0].h, -(p[1].y - p[0].y));
    final v = (p[2].x - p[0].x, p[2].h - p[0].h, -(p[2].y - p[0].y));
    var n = (
      u.$2 * v.$3 - u.$3 * v.$2,
      u.$3 * v.$1 - u.$1 * v.$3,
      u.$1 * v.$2 - u.$2 * v.$1,
    );
    final len = math.sqrt(n.$1 * n.$1 + n.$2 * n.$2 + n.$3 * n.$3);
    if (len == 0) return (0, 1, 0);
    n = (n.$1 / len, n.$2 / len, n.$3 / len);
    if (f.inside case final i?) {
      final w = (p[0].x - i.x, p[0].h - i.h, -(p[0].y - i.y));
      if (n.$1 * w.$1 + n.$2 * w.$2 + n.$3 * w.$3 < 0) {
        n = (-n.$1, -n.$2, -n.$3);
      }
    }
    return n;
  }

  void _face(Canvas canvas, _Face f) {
    if (f.alpha <= 0) return;
    final n = _normalOf(f);
    var cx = 0.0;
    var cy = 0.0;
    var ch = 0.0;
    for (final q in f.pts) {
      cx += q.x;
      cy += q.y;
      ch += q.h;
    }
    final k = f.pts.length.toDouble();
    final eye = _eye;
    final toEye = (eye.x - cx / k, eye.y - ch / k, eye.z + cy / k);
    if (n.$1 * toEye.$1 + n.$2 * toEye.$2 + n.$3 * toEye.$3 <= 0) return;

    final pts = [for (final q in f.pts) _project(q).at];
    final path = Path()..addPolygon(pts, true);
    final lit = f.flat ? f.color : _shade(f.color, n, f.k);
    final a = f.alpha * (f.flat ? .9 : 1);
    final paint = Paint()..color = lit.withValues(alpha: lit.a * a);
    if (f.ao) {
      // Ambient occlusion: a little darker where the wall meets the
      // ground, fading out a metre up.
      final low = f.pts.map((q) => q.h).reduce(math.min);
      final bottom = [
        for (final q in f.pts)
          if (q.h == low) q
      ];
      final mid = (
        x: bottom.map((q) => q.x).reduce((x, y) => x + y) / bottom.length,
        y: bottom.map((q) => q.y).reduce((x, y) => x + y) / bottom.length,
      );
      final from = _project((x: mid.x, y: mid.y, h: low)).at;
      final to = _project((x: mid.x, y: mid.y, h: low + 1.2)).at;
      if ((to - from).distance > .5) {
        final dark = Color.lerp(lit, IntroPalette.shade, .10)!;
        paint.shader = ui.Gradient.linear(from, to, [
          dark.withValues(alpha: dark.a * a),
          lit.withValues(alpha: lit.a * a),
        ]);
      }
    }
    canvas.drawPath(path, paint);

    final line = math.max(.6, .018 * _k);
    for (final d in f.decals) {
      final q = [for (final x in d.pts) _project(x).at];
      if (d.kind == null) {
        canvas.drawLine(
            q[0],
            q[1],
            Paint()
              ..strokeWidth = line * .8
              ..color = IntroPalette.orangeDeep.withValues(alpha: .35 * a));
        continue;
      }
      final fill = switch (d.kind!) {
        _Kind.window => Color.lerp(IntroPalette.info, IntroPalette.paper, .55)!,
        _Kind.door => IntroPalette.taupe,
        _Kind.opening =>
          Color.lerp(IntroPalette.surface, IntroPalette.shade, .12)!,
      };
      final c = _shade(fill, n, .18);
      final shape = Path()..addPolygon(q, true);
      canvas.drawPath(shape, Paint()..color = c.withValues(alpha: c.a * a));
      if (d.kind != _Kind.opening) {
        canvas.drawPath(
            shape,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = line
              ..strokeJoin = StrokeJoin.round
              ..color = IntroPalette.ink.withValues(alpha: .45 * a));
      }
      if (d.mullion case final m?) {
        canvas.drawLine(
            _project(m[0]).at,
            _project(m[1]).at,
            Paint()
              ..strokeWidth = line
              ..color = IntroPalette.ink.withValues(alpha: .35 * a));
      }
    }
  }

  void _labels(Canvas canvas) {
    if (s.side < 240) return;
    void chip(String text, Offset at, double a) {
      if (a <= 0) return;
      final tp = TextPainter(
          text: TextSpan(
              text: text,
              style: TextStyle(
                  fontFamily: fontBody,
                  fontFamilyFallback: bodyFallback,
                  fontSize: IntroDims.stageLabel,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: IntroPalette.ink.withValues(alpha: a))),
          textDirection: TextDirection.ltr)
        ..layout();
      final box = Rect.fromCenter(
          center: at, width: tp.width + 10, height: tp.height + 4);
      canvas.drawRRect(
          RRect.fromRectAndRadius(box, const Radius.circular(IntroDims.rLabel)),
          Paint()..color = IntroPalette.surface.withValues(alpha: a));
      tp.paint(canvas, box.topLeft + const Offset(5, 2));
    }

    if (s.activeWall case final i?) {
      final d = s.drawn[i];
      if (d > 0 && s.heights[i] < .2) {
        final (a, b) = DemoHouse.walls[i];
        final mid = Offset.lerp(a, Offset.lerp(a, b, d), .5)!;
        final out = mid - const Offset(4, 3);
        final dir = out / out.distance;
        final at = _pt(mid.dx, mid.dy) + dir * 16;
        chip('${dec((DemoHouse.length(i) * d).toStringAsFixed(2))} $unitM', at,
            (d * 4).clamp(0.0, 1.0));
      }
    }
    final a = s.labels;
    if (a <= 0) return;
    if (s.fillSplit > 0) {
      chip('${dec('28.8')} $unitM2', _pt(2.4, 3), a * s.fillSplit);
      chip('${dec('19.2')} $unitM2', _pt(6.4, 3), a * s.fillSplit);
    } else if (s.fillWhole > 0) {
      chip('${dec('48.0')} $unitM2', _pt(4, 3), a * s.fillWhole);
    }
    if (s.extensionFloor > 0) {
      chip('${dec('12.0')} $unitM2', _pt(10, 4.5), a * s.extensionFloor);
    }
  }

  static List<Offset> _inflate(List<Offset> pts, double by) {
    final c = pts.reduce((a, b) => a + b) / pts.length.toDouble();
    return [
      for (final p in pts)
        p +
            ((p - c).distance == 0
                ? Offset.zero
                : (p - c) / (p - c).distance * by)
    ];
  }

  static List<Offset> _hull(List<Offset> pts) {
    final p = [...pts]..sort(
        (a, b) => a.dx != b.dx ? a.dx.compareTo(b.dx) : a.dy.compareTo(b.dy));
    double cross(Offset o, Offset a, Offset b) =>
        (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
    final lower = <Offset>[];
    final upper = <Offset>[];
    for (final q in p) {
      while (lower.length >= 2 &&
          cross(lower[lower.length - 2], lower.last, q) <= 0) {
        lower.removeLast();
      }
      lower.add(q);
    }
    for (final q in p.reversed) {
      while (upper.length >= 2 &&
          cross(upper[upper.length - 2], upper.last, q) <= 0) {
        upper.removeLast();
      }
      upper.add(q);
    }
    return [...lower..removeLast(), ...upper..removeLast()];
  }

  @override
  bool shouldRepaint(HousePainter old) => true;
}
