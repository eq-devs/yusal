import 'dart:math' as math;

import 'package:flutter/animation.dart';

/// A spring given as Apple gives it: how long it takes and how much it
/// bounces (0 none, 0.15 slight, 0.3 noticeable).
class IntroSpring {
  const IntroSpring(this.duration, this.bounce);
  final double duration;
  final double bounce;

  /// Where a step from 0 to 1 is [t] seconds after it starts: 0 before,
  /// settling on 1, overshooting a little when it bounces.
  double at(double t) {
    if (t <= 0) return 0;
    final w = 2 * math.pi / duration;
    final z = 1 - bounce;
    if (z >= 1) return 1 - math.exp(-w * t) * (1 + w * t);
    final wd = w * math.sqrt(1 - z * z);
    return 1 -
        math.exp(-z * w * t) *
            (math.cos(wd * t) + z * w / wd * math.sin(wd * t));
  }

  /// Seconds until it is, to the eye, at rest.
  double get settles => duration * 1.6;
}

/// The intro's motion: five springs and three curves. Nothing is linear,
/// nothing starts or stops at full speed, and exits are shorter than
/// entrances.
abstract final class IntroMotion {
  static const settle = IntroSpring(.50, 0);
  static const page = IntroSpring(.55, 0);
  static const snap = IntroSpring(.35, .15);
  static const lock = IntroSpring(.45, .30);
  static const rise = IntroSpring(.70, .20);

  static const easeOut = Cubic(.22, 1, .36, 1);
  static const easeIn = Cubic(.40, 0, 1, 1);
  static const easeInOut = Cubic(.65, 0, .35, 1);

  /// Under reduce motion everything fades in this long.
  static const fade = .2;

  /// [curve] over [duration] seconds, [t] seconds after the start.
  static double ease(double t, double duration, [Curve curve = easeOut]) =>
      curve.transform((t / duration).clamp(0.0, 1.0));

  /// 0 → 1 → 0 bump of [height] over a [snap] spring: a press or a pop.
  static double bump(double t, {double height = .25}) {
    if (t <= 0 || t > 1.2) return 0;
    final up = ease(t, .12);
    final down = snap.at(t - .12);
    return height * (up - down).clamp(-.2, 1.0);
  }
}

/// Linear blend.
double lerpD(double a, double b, double t) => a + (b - a) * t;

/// [v] mapped from [a]..[b] to 0..1, clamped.
double span(double v, double a, double b) =>
    ((v - a) / (b - a)).clamp(0.0, 1.0);
