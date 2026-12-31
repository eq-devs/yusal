/// What each part of the demo house costs, and the lines that tie a price
/// to its part.
library;

import 'package:flutter/material.dart';
import 'package:yusal/features/me/pages/intro/copy.dart';
import 'package:yusal/features/me/pages/intro/house.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';

/// The parts of the house and what each costs: its name, the point of
/// the model its price hangs from (plan metres and a height), where the
/// tag sits on the stage, and the price. Before the voice adds its room
/// ([extended] false, chapter 1) the house has 34 m of wall instead of
/// 45 and 48 m² instead of 60, and the parts add up to the same
/// [DemoHouse.price] the walls reached.
List<(String, Offset, double, Offset, int)> housePrices(bool block, double lift,
    {bool extended = true}) {
  int area(int v) => extended ? v : v * 48 ~/ 60;
  return [
    (
      introStages()[2],
      Offset(6.5, 4.6 - 1.6 * lift),
      IntroDims.wallHeight + lift + .7,
      const Offset(.80, .07),
      area(4180000)
    ),
    (
      introFloors,
      const Offset(1.6, 1.6),
      .15,
      const Offset(.17, .13),
      area(1960000)
    ),
    (
      introOpenings,
      extended ? const Offset(10, 6.1) : const Offset(6.24, 6.1),
      1.5,
      const Offset(.87, .50),
      area(1700000)
    ),
    (
      introStages()[1],
      const Offset(2.4, 6.1),
      1.5,
      const Offset(.15, .60),
      (extended ? 45 : 34) * (block ? 74000 : DemoHouse.wallPrice)
    ),
    (
      introStages()[0],
      const Offset(6, 6.45),
      .05,
      const Offset(.52, .70),
      area(3260000)
    ),
  ];
}

/// The thin lines from each part of the model to its price.
class PriceLinePainter extends CustomPainter {
  PriceLinePainter(
      {required this.anchors,
      required this.tags,
      required this.shown,
      required this.focus});
  final List<Offset> anchors;
  final List<Offset> tags;
  final List<double> shown;
  final List<double> focus;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < anchors.length; i++) {
      final a = shown[i];
      if (a <= 0) continue;
      final c =
          Color.lerp(IntroPalette.inkSoft, IntroPalette.orange, focus[i])!;
      // The line grows out of the part toward its tag.
      final end = Offset.lerp(anchors[i], tags[i], a)!;
      canvas
        ..drawLine(
            anchors[i],
            end,
            Paint()
              ..strokeWidth = 1 + .5 * focus[i]
              ..color = c.withValues(alpha: (.45 + .55 * focus[i]) * a))
        ..drawCircle(anchors[i], 3 + 1.5 * focus[i],
            Paint()..color = IntroPalette.paper.withValues(alpha: a))
        ..drawCircle(anchors[i], 2 + 1.5 * focus[i],
            Paint()..color = c.withValues(alpha: a));
    }
  }

  @override
  bool shouldRepaint(PriceLinePainter old) => true;
}
