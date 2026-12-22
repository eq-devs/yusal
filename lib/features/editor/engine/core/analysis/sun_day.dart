import 'dart:math' as math;

import 'package:meta/meta.dart';

/// One day of the sun over a place: when it rises and sets, in hours of
/// the local clock, and how high it stands at noon, in degrees.
@immutable
class SunDay {
  const SunDay({required this.rise, required this.set, required this.height});

  /// The day a house is shown in until a time of a real day is chosen: long
  /// and high, so no side is left in the dark.
  static const plain = SunDay(rise: 5.478, set: 18.522, height: 58);

  final double rise;
  final double set;
  final double height;

  double get noon => (rise + set) / 2;

  bool isNight(double hour) => hour < rise || hour > set;

  @override
  bool operator ==(Object other) =>
      other is SunDay &&
      other.rise == rise &&
      other.set == set &&
      other.height == height;
  @override
  int get hashCode => Object.hash(rise, set, height);
}

/// The sun on [day] at [lat], [lon] (degrees, north and east), by a clock
/// [offset] hours ahead of UTC. The usual short formulas: right to a
/// minute or two away from the poles.
SunDay sunDay(DateTime day,
    {required double lat, required double lon, required double offset}) {
  const rad = math.pi / 180;
  final n = DateTime.utc(day.year, day.month, day.day)
      .difference(DateTime.utc(day.year))
      .inDays;
  final g = 2 * math.pi / 365 * (n + 0.5 - offset / 24);
  // The equation of time, minutes, and the sun's declination.
  final drift = 229.18 *
      (0.000075 +
          0.001868 * math.cos(g) -
          0.032077 * math.sin(g) -
          0.014615 * math.cos(2 * g) -
          0.040849 * math.sin(2 * g));
  final tilt = 0.006918 -
      0.399912 * math.cos(g) +
      0.070257 * math.sin(g) -
      0.006758 * math.cos(2 * g) +
      0.000907 * math.sin(2 * g) -
      0.002697 * math.cos(3 * g) +
      0.00148 * math.sin(3 * g);
  final noon = 12 + offset - lon / 15 - drift / 60;
  // Sunrise is the sun's upper edge, seen through the air: 90.833°.
  final c = (math.cos(90.833 * rad) - math.sin(lat * rad) * math.sin(tilt)) /
      (math.cos(lat * rad) * math.cos(tilt));
  final half = math.acos(c.clamp(-1.0, 1.0)) / rad / 15;
  return SunDay(
      rise: noon - half,
      set: noon + half,
      height: math.max(1, 90 - (lat - tilt / rad).abs()));
}
