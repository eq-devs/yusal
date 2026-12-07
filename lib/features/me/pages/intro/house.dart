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

  static const wallPrice = 46000;
  static const areaPrice = 85000;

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
          Paint()..color = IntroPalette.white.withValues(alpha: s.opacity));
    }
    _ground(canvas);
    _shadows(canvas);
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
        Paint()..color = IntroPalette.white.withValues(alpha: .42 * s.ground));
    final grid = Paint()
      ..strokeWidth = 1
      ..color = IntroPalette.ink.withValues(alpha: .06 * s.ground);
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
          ..color = IntroPalette.white.withValues(alpha: .8 * s.ground));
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
            ..color = IntroPalette.shadow.withValues(alpha: .20 * stand * on)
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
            ..color = IntroPalette.shadow.withValues(alpha: .10 * stand * on)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
    }
  }

  void _floors(Canvas canvas) {
    void fill(List<Offset> poly, Color c, double a) {
      if (a <= 0) return;
      canvas.drawPath(
          Path()..addPolygon([for (final p in poly) _pt(p.dx, p.dy)], true),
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

  void _faces(Canvas canvas) {
    final faces =
        <({List<_P3> pts, Color top, Color bottom, double a, bool roof})>[];
    final wallTop = IntroPalette.white.withValues(alpha: .94);
    final wallBottom = Color.lerp(IntroPalette.white, IntroPalette.sand, .8)!;
    void wall(Offset a, Offset b, double h, double alpha) {
      if (h <= .02 || alpha <= 0) return;
      faces.add((
        pts: [
          (x: a.dx, y: a.dy, h: 0),
          (x: b.dx, y: b.dy, h: 0),
          (x: b.dx, y: b.dy, h: h),
          (x: a.dx, y: a.dy, h: h),
        ],
        top: wallTop,
        bottom: wallBottom,
        a: alpha,
        roof: false,
      ));
    }

    for (var i = 0; i < DemoHouse.walls.length; i++) {
      final (a, b) = DemoHouse.walls[i];
      wall(a, b, s.heights[i], s.drawn[i] >= 1 ? 1 : 0);
    }
    for (var i = 0; i < DemoHouse.extension.length; i++) {
      final rise = ((s.extension - i * .08) / .84).clamp(0.0, 1.0);
      final (a, b) = DemoHouse.extension[i];
      wall(a, b, IntroDims.wallHeight * rise, rise > 0 ? 1 : 0);
    }

    if (s.roof > 0) {
      const h0 = IntroDims.wallHeight;
      final up = s.roofDrop + s.roofLift;
      final eave = h0 + up;
      final ridge = h0 + 1.6 + up;
      final orange = IntroPalette.orange.withValues(alpha: .88);
      void roofQuad(List<_P3> pts) => faces
          .add((pts: pts, top: orange, bottom: orange, a: s.roof, roof: true));
      roofQuad([
        (x: -.4, y: 3, h: ridge),
        (x: 8.4, y: 3, h: ridge),
        (x: 8.4, y: 6.4, h: eave),
        (x: -.4, y: 6.4, h: eave),
      ]);
      roofQuad([
        (x: -.4, y: -.4, h: eave),
        (x: 8.4, y: -.4, h: eave),
        (x: 8.4, y: 3, h: ridge),
        (x: -.4, y: 3, h: ridge),
      ]);
      for (final x in [0.0, 8.0]) {
        faces.add((
          pts: [
            (x: x, y: 0, h: eave),
            (x: x, y: 6, h: eave),
            (x: x, y: 3, h: ridge),
          ],
          top: wallTop,
          bottom: wallTop,
          a: s.roof,
          roof: false,
        ));
      }
      if (s.extension >= 1) {
        final er = h0 + 1.0 + up * .6;
        final ee = h0 + up * .6;
        roofQuad([
          (x: 8, y: 4.5, h: er),
          (x: 12.4, y: 4.5, h: er),
          (x: 12.4, y: 6.4, h: ee),
          (x: 8, y: 6.4, h: ee),
        ]);
        roofQuad([
          (x: 8, y: 2.6, h: ee),
          (x: 12.4, y: 2.6, h: ee),
          (x: 12.4, y: 4.5, h: er),
          (x: 8, y: 4.5, h: er),
        ]);
      }
    }

    final projected = [
      for (final f in faces)
        (
          face: f,
          pts: [for (final p in f.pts) _project(p)],
        )
    ]..sort((a, b) {
        double d(List<({Offset at, double depth})> l) =>
            l.fold<double>(0, (s, p) => s + p.depth) / l.length;
        return d(b.pts).compareTo(d(a.pts));
      });

    for (final p in projected) {
      final f = p.face;
      final pts = [for (final q in p.pts) q.at];
      final path = Path()..addPolygon(pts, true);
      final topY = pts.map((e) => e.dy).reduce(math.min);
      final bottomY = pts.map((e) => e.dy).reduce(math.max);
      canvas.drawPath(
          path,
          Paint()
            ..shader = ui.Gradient.linear(
                Offset(0, topY), Offset(0, math.max(bottomY, topY + 1)), [
              f.top.withValues(alpha: f.top.a * f.a),
              f.bottom.withValues(alpha: f.bottom.a * f.a),
            ]));
      // Faces turned from the light are a touch darker; lit roof a touch
      // lighter.
      final lit = _lit(f.pts);
      canvas.drawPath(
          path,
          Paint()
            ..color = lit
                ? IntroPalette.white.withValues(alpha: (f.roof ? .12 : 0) * f.a)
                : IntroPalette.ink.withValues(alpha: .06 * f.a));
      final edge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round;
      if (f.roof) {
        canvas.drawPath(
            path,
            edge
              ..strokeWidth = 1
              ..color = IntroPalette.orangeDeep.withValues(alpha: f.a));
      } else if (f.pts.length == 4) {
        canvas
          ..drawLine(
              pts[2],
              pts[3],
              edge
                ..strokeWidth = 1.5
                ..color = IntroPalette.ink.withValues(alpha: f.a))
          ..drawLine(
              pts[0],
              pts[3],
              Paint()
                ..strokeWidth = 1
                ..color = IntroPalette.ink.withValues(alpha: .35 * f.a))
          ..drawLine(
              pts[1],
              pts[2],
              Paint()
                ..strokeWidth = 1
                ..color = IntroPalette.ink.withValues(alpha: .35 * f.a));
      }
    }
  }

  /// Whether a face turned toward the camera also faces the light.
  bool _lit(List<_P3> pts) {
    final a = pts[0];
    final b = pts[1];
    final c = pts[2];
    final u = (a.x - b.x, a.h - b.h, -(a.y - b.y));
    final v = (c.x - b.x, c.h - b.h, -(c.y - b.y));
    var n = (
      u.$2 * v.$3 - u.$3 * v.$2,
      u.$3 * v.$1 - u.$1 * v.$3,
      u.$1 * v.$2 - u.$2 * v.$1,
    );
    final cam = (-_cosP * _sinY, _sinP, -_cosP * _cosY);
    if (n.$1 * cam.$1 + n.$2 * cam.$2 + n.$3 * cam.$3 < 0) {
      n = (-n.$1, -n.$2, -n.$3);
    }
    const light = (-.55, .7, .45);
    return n.$1 * light.$1 + n.$2 * light.$2 + n.$3 * light.$3 > 0;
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
          Paint()..color = IntroPalette.white.withValues(alpha: .8 * a));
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
        chip('${dec((DemoHouse.length(i) * d).toStringAsFixed(2))} m', at,
            (d * 4).clamp(0.0, 1.0));
      }
    }
    final a = s.labels;
    if (a <= 0) return;
    if (s.fillSplit > 0) {
      chip('${dec('28.8')} m²', _pt(2.4, 3), a * s.fillSplit);
      chip('${dec('19.2')} m²', _pt(6.4, 3), a * s.fillSplit);
    } else if (s.fillWhole > 0) {
      chip('${dec('48.0')} m²', _pt(4, 3), a * s.fillWhole);
    }
    if (s.extensionFloor > 0) {
      chip('${dec('12.0')} m²', _pt(10, 4.5), a * s.extensionFloor);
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
