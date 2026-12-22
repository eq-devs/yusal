import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:yusal/features/shared/motion/motion_tokens.dart';

/// Pages passed sideways with the hand of the accordion (accordion.dart):
/// the seam between two of them opens as they pass and closes as one lands,
/// and the landing goes a hair past its place and back.
class AccordionPagePhysics extends PageScrollPhysics {
  const AccordionPagePhysics({super.parent});

  @override
  AccordionPagePhysics applyTo(ScrollPhysics? ancestor) =>
      AccordionPagePhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring => Motion.pageSpring;
}

/// One page of a [PageView] under [controller]: drawn aside by its half of
/// the open seam. Nothing is laid out or painted again while it moves.
class AccordionPage extends StatelessWidget {
  const AccordionPage(
      {super.key,
      required this.controller,
      required this.index,
      required this.child});
  final PageController controller;
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    return AnimatedBuilder(
        animation: controller,
        child: RepaintBoundary(child: child),
        builder: (context, child) => Transform.translate(
            offset: Offset(_aside(controller.pageOr(index)), 0), child: child));
  }

  double _aside(double page) {
    final between = page - page.floorToDouble();
    final open = Motion.pageSeam / 2 * math.sin(math.pi * between);
    return index <= page ? -open : open;
  }
}

extension PagesAt on PageController {
  /// Where between its pages it is, or [index] before the first layout.
  double pageOr(int index) =>
      hasClients && position.hasContentDimensions && position.hasPixels
          ? page ?? index.toDouble()
          : index.toDouble();
}
