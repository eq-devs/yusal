import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/widgets.dart'
    show Frost, frostedGlass, glassAlpha;

/// The bar's material, after liquid glass: the page shows through a deep
/// blur, a bright line runs along the top edge where light would catch
/// the rim, and the rim itself fades from light to nothing. With reduce
/// transparency on it is a plain raised surface.
class GlassPill extends StatelessWidget {
  const GlassPill(
      {super.key,
      required this.child,
      this.height,
      this.width,
      this.radius = YRadius.pill});
  final Widget child;
  final double? height;
  final double? width;

  /// The corner radius: a pill by default, less for a panel that grows
  /// out of one.
  final double radius;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final glass = frostedGlass(context, small: true);
    return DecoratedBox(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            // Flat: one quiet shadow lifts the bar off the page, no more.
            boxShadow: [
              if (glass)
                BoxShadow(
                    color: t.shadow.withValues(alpha: t.shadow.a * 1.3),
                    blurRadius: 28,
                    spreadRadius: -4,
                    offset: const Offset(0, 12)),
              BoxShadow(
                  color: t.shadow, blurRadius: 6, offset: const Offset(0, 2)),
            ]),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Frost(
                sigma: 26,
                small: true,
                child: CustomPaint(
                    foregroundPainter:
                        glass ? _RimPainter(dark: t.dark, line: t.line, radius: radius) : null,
                    child: Container(
                        width: width,
                        height: height,
                        decoration: BoxDecoration(
                            gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  t.elevated.withValues(
                                      alpha: glassAlpha(context, t.dark ? 0.66 : 0.74,
                                          small: true)),
                                  t.elevated.withValues(
                                      alpha: glassAlpha(context, t.dark ? 0.52 : 0.58,
                                          small: true)),
                                ]),
                            borderRadius:
                                BorderRadius.circular(radius),
                            border: glass
                                ? null
                                : Border.all(color: t.line)),
                        child: child)))));
  }
}

/// The glass's rim: a gradient hairline, brightest at the top, and a
/// soft highlight just inside the upper edge.
class _RimPainter extends CustomPainter {
  const _RimPainter(
      {required this.dark, required this.line, required this.radius});
  final double radius;
  final bool dark;
  final Color line;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(math.min(radius, size.height / 2)));
    final bright = YTokens.glint.withValues(alpha: dark ? 0.34 : 0.95);
    canvas
      ..drawRRect(
          shape.deflate(0.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [bright, line.withValues(alpha: 0.5)]).createShader(rect))
      ..save()
      ..clipRRect(shape)
      ..drawRRect(
          shape.deflate(1.5).shift(const Offset(0, 1.5)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2)
            ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.center,
                colors: [
                  YTokens.glint.withValues(alpha: dark ? 0.16 : 0.6),
                  YTokens.glint.withValues(alpha: 0),
                ]).createShader(rect))
      ..restore();
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.dark != dark || old.line != line || old.radius != radius;
}
