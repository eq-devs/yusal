import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:yusal/features/me/pages/intro/tilt.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';

const _round = 999.0;

/// The one light in the room: up and to the left, in screen space.
const kLight = Offset(-.45, -.89);

/// Frosted glass: a backdrop blur, a white tint, a lit rim, and a sheen
/// band and glare spot that travel with the phone's tilt. [real] false
/// skips the backdrop blur (a "faux" pane) to keep to four real blurs on
/// screen. Under increased contrast it is a solid cream pane.
class IntroGlass extends StatelessWidget {
  const IntroGlass({
    super.key,
    required this.tilt,
    required this.radius,
    required this.child,
    this.real = true,
    this.elevation = 0,
    this.shape = BoxShape.rectangle,
  });

  final IntroTilt tilt;
  final double radius;
  final Widget child;
  final bool real;

  /// Height above the ground for the ambient shadow; 0 for none.
  final double elevation;
  final BoxShape shape;

  @override
  Widget build(BuildContext context) {
    final solid = MediaQuery.highContrastOf(context);
    final r = shape == BoxShape.circle
        ? const BorderRadius.all(Radius.circular(_round))
        : BorderRadius.all(Radius.circular(radius));
    Widget pane = Stack(fit: StackFit.passthrough, children: [
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: solid
                ? IntroPalette.paper.withValues(alpha: IntroDims.solidOpacity)
                : IntroPalette.white.withValues(
                    alpha: real
                        ? IntroDims.tintOpacity
                        : IntroDims.fauxTintOpacity),
            gradient: solid
                ? null
                : LinearGradient(
                    begin: Alignment(kLight.dx, kLight.dy),
                    end: Alignment(-kLight.dx, -kLight.dy),
                    colors: [
                        IntroPalette.white.withValues(alpha: .14),
                        IntroPalette.ink.withValues(alpha: .04),
                      ]),
          ),
        ),
      ),
      if (!solid)
        Positioned.fill(
            child: IgnorePointer(
                child: CustomPaint(painter: _LightPainter(tilt)))),
      child,
    ]);
    pane = ClipRRect(borderRadius: r, child: pane);
    if (real && !solid) {
      pane = ClipRRect(
        borderRadius: r,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
              sigmaX: IntroDims.blurSigma, sigmaY: IntroDims.blurSigma),
          child: pane,
        ),
      );
    }
    pane = CustomPaint(
      foregroundPainter: _RimPainter(r, solid),
      child: pane,
    );
    if (elevation > 0) {
      pane = CustomPaint(
          painter: AmbientShadow(tilt, elevation: elevation, radius: r),
          child: pane);
    }
    return pane;
  }
}

/// The sheen band and the glare spot, both driven by the same tilt.
class _LightPainter extends CustomPainter {
  _LightPainter(this.tilt) : super(repaint: tilt);
  final IntroTilt tilt;

  @override
  void paint(Canvas canvas, Size size) {
    final x = tilt.x;
    final y = tilt.y;
    final rect = Offset.zero & size;
    final band = rect.shift(Offset(x * .6 * size.width, y * .35 * size.height));
    const a = IntroDims.sheenOpacity;
    canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(
            begin: const Alignment(-1, -.47),
            end: const Alignment(1, .47),
            stops: const [0, .42, .5, .58, 1],
            colors: [
              IntroPalette.white.withValues(alpha: 0),
              IntroPalette.white.withValues(alpha: 0),
              IntroPalette.white.withValues(alpha: a),
              IntroPalette.white.withValues(alpha: 0),
              IntroPalette.white.withValues(alpha: 0),
            ],
          ).createShader(band));
    final c =
        Offset((.30 + .30 * x) * size.width, (.22 + .25 * y) * size.height);
    final radius = .45 * size.shortestSide;
    canvas.drawCircle(
        c,
        radius,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = RadialGradient(colors: [
            IntroPalette.white.withValues(alpha: IntroDims.glareOpacity),
            IntroPalette.white.withValues(alpha: 0),
          ]).createShader(Rect.fromCircle(center: c, radius: radius)));
  }

  @override
  bool shouldRepaint(_LightPainter old) => old.tilt != tilt;
}

/// A 1 pt rim lit from [kLight], and a faint outer hairline.
class _RimPainter extends CustomPainter {
  _RimPainter(this.radius, this.solid);
  final BorderRadius radius;
  final bool solid;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rr = radius.toRRect(rect);
    canvas
      ..drawRRect(
          rr.inflate(.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = IntroPalette.ink.withValues(alpha: solid ? .2 : .06))
      ..drawRRect(
          rr.deflate(.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..shader = solid
                ? null
                : LinearGradient(
                    begin: Alignment(kLight.dx, kLight.dy),
                    end: Alignment(-kLight.dx, -kLight.dy),
                    colors: [
                        IntroPalette.white
                            .withValues(alpha: IntroDims.rimLight),
                        IntroPalette.white.withValues(alpha: IntroDims.rimDark),
                      ]).createShader(rect)
            ..color = IntroPalette.white.withValues(alpha: 0));
  }

  @override
  bool shouldRepaint(_RimPainter old) =>
      old.radius != radius || old.solid != solid;
}

/// Soft, warm shadow in three layers from the one light: a tight contact
/// shadow, a key shadow and a wide ambient one. The two outer layers move
/// opposite to the tilt, as if the object hovered over the ground.
class AmbientShadow extends CustomPainter {
  AmbientShadow(this.tilt,
      {required this.elevation, required this.radius, this.opacity = 1})
      : super(repaint: tilt);
  final IntroTilt tilt;
  final double elevation;
  final BorderRadius radius;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final e = elevation;
    final x = tilt.x;
    final y = tilt.y;
    final rr = radius.toRRect(Offset.zero & size);
    // Light passes through glass: no shadow shows under the pane itself.
    canvas
      ..save()
      ..clipPath(Path.combine(
          PathOperation.difference,
          Path()..addRect((Offset.zero & size).inflate(80)),
          Path()..addRRect(rr.deflate(.5))));
    void layer(Offset o, double blur, double alpha, double spread) {
      canvas.drawRRect(
          rr.shift(o).inflate(spread),
          Paint()
            ..color = IntroPalette.shadow.withValues(alpha: alpha * opacity)
            ..maskFilter =
                MaskFilter.blur(BlurStyle.normal, math.max(blur, .1)));
    }

    layer(const Offset(0, 1) * e, 1.5, .14, 0);
    layer(Offset(4 - 7 * x, 9 - 5 * y) * e, 10 * e, .12, -2);
    layer(Offset(2 - 10 * x, 18 - 7 * y) * e, 26 * e, .08, -4);
    canvas.restore();
  }

  @override
  bool shouldRepaint(AmbientShadow old) =>
      old.elevation != elevation ||
      old.radius != radius ||
      old.opacity != opacity ||
      old.tilt != tilt;
}

/// The ground: three brand orbs, heavily blurred, which the glass frosts.
/// They drift slowly across the chapters and opposite to the tilt.
class IntroBackdrop extends StatelessWidget {
  const IntroBackdrop({super.key, required this.tilt, required this.page});
  final IntroTilt tilt;
  final ValueListenable<double> page;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        Widget orb(Color c, double d, double x, double y, double a) =>
            Positioned(
              left: x * w - d * w / 2 + .15 * w,
              top: y * h - d * w / 2 + .05 * h,
              width: d * w,
              height: d * w,
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      shape: BoxShape.circle, color: c.withValues(alpha: a))),
            );
        final orbs = RepaintBoundary(
          child: ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
                sigmaX: IntroDims.orbBlurSigma,
                sigmaY: IntroDims.orbBlurSigma,
                tileMode: TileMode.decal),
            child: Stack(clipBehavior: Clip.none, children: [
              orb(IntroPalette.orange, .95, .78, .22, .22),
              orb(IntroPalette.sand, 1.10, .18, .55, .55),
              orb(IntroPalette.taupe, .80, .80, .86, .18),
            ]),
          ),
        );
        return ColoredBox(
          color: IntroPalette.paper,
          child: ListenableBuilder(
            listenable: Listenable.merge([tilt, page]),
            builder: (_, child) => Transform.translate(
                offset: tilt.layer(IntroDims.layerBackdrop) +
                    Offset(-.06 * page.value * w, 0),
                child: child),
            child: OverflowBox(
                maxWidth: w * 1.3,
                maxHeight: h * 1.1,
                child: SizedBox(width: w * 1.3, height: h * 1.1, child: orbs)),
          ),
        );
      });
}
