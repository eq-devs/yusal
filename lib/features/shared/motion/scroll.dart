import 'package:flutter/material.dart';

import 'package:yusal/features/shared/motion/accordion.dart';

/// Scrolling of the app, set on the [MaterialApp] so every list follows
/// it: ANT's default, the accordion. At the ends of a list whose rows are
/// [AccordionItem]s the seams between the rows open and pull together
/// again; a list without any keeps the rubber band. With the platform's
/// reduce-motion setting on, every list keeps the rubber band.
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  static bool _still(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const AccordionPhysics();

  @override
  Widget buildOverscrollIndicator(
      BuildContext context, Widget child, ScrollableDetails details) {
    if (_still(context)) return child;
    return Accordion(direction: details.direction, child: child);
  }
}
