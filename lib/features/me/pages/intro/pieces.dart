/// The small pieces every chapter of the intro is set in: text, places and
/// the figure that rolls.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/me/pages/intro/motion.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';
import 'package:yusal/service/settings/settings.dart';

/// Places [child] with its centre at [c].
Widget centredAt(Offset c, Widget child) => Positioned(
    left: c.dx,
    top: c.dy,
    child: FractionalTranslation(
        translation: const Offset(-.5, -.5), child: child));

/// The intro's own text style, in its palette.
TextStyle introText(double size,
        {FontWeight weight = FontWeight.w500,
        Color? color,
        double height = 1.2,
        bool tabular = false}) =>
    TextStyle(
        fontFamily: fontBody,
        fontFamilyFallback: bodyFallback,
        fontSize: size,
        fontWeight: weight,
        color: color ?? IntroPalette.ink,
        height: height,
        decoration: TextDecoration.none,
        fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null);

/// [v] in tenge, its digits grouped.
String introMoney(int v) => '${groupDigits(v)}\u00a0₸';

/// A figure whose changed digits roll in one column at a time, from the
/// right: the old digit leaves upward as the new one comes up from below.
class RollingFigure extends StatelessWidget {
  const RollingFigure(
      {super.key,
      required this.from,
      required this.to,
      required this.t,
      this.size = IntroDims.pillFigure});
  final String from;
  final String to;
  final double t;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = introText(size, weight: FontWeight.w700, tabular: true);
    final n = math.max(from.length, to.length);
    final a = from.padLeft(n);
    final b = to.padLeft(n);
    final scaler = MediaQuery.textScalerOf(context);
    double widthOf(String c) => (TextPainter(
            text: TextSpan(text: c, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler)
          ..layout())
        .width;
    final line = scaler.scale(size) * 1.2;
    return Semantics(
      label: to,
      child: ExcludeSemantics(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var j = 0; j < n; j++)
            () {
              final k = n - 1 - j;
              final pr = IntroMotion.ease(t - .028 * k, .52);
              final same = a[j] == b[j] || pr >= 1;
              final w = same
                  ? widthOf(b[j])
                  : lerpD(widthOf(a[j]), widthOf(b[j]), pr);
              if (same) {
                return SizedBox(width: w, child: Text(b[j], style: style));
              }
              return ClipRect(
                child: SizedBox(
                  width: w,
                  height: line,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Transform.translate(
                        offset: Offset(0, -pr * line),
                        child: Opacity(
                            opacity: 1 - pr, child: Text(a[j], style: style))),
                    Transform.translate(
                        offset: Offset(0, (1 - pr) * line),
                        child: Opacity(
                            opacity: pr, child: Text(b[j], style: style))),
                  ]),
                ),
              );
            }(),
        ]),
      ),
    );
  }
}
