import 'package:flutter/material.dart';
import 'package:indexd_stack_dev/indexd_stack_dev.dart';

import 'package:yusal/features/shared/motion/motion_tokens.dart';

/// Every indexed page switch in the app (bottom tabs, segments, tab bars)
/// goes through this: a lazy [LazyLoadIndexedStack] that builds a page the
/// first time it is shown, keeps it alive afterwards, and switches with the
/// package's quiet `scaleIn` (fade plus a 0.992 ↔ 1 settle). Under reduce
/// motion it is a short plain fade.
class MotionIndexedStack extends StatefulWidget {
  const MotionIndexedStack(
      {super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<MotionIndexedStack> createState() => _MotionIndexedStackState();
}

class _MotionIndexedStackState extends State<MotionIndexedStack> {
  // Cache every page, as IndexedStack did: switching back keeps its scroll
  // and state.
  late final LazyStackController _controller = LazyStackController(
      initialIndex: widget.index, maxCachedPages: widget.children.length);

  @override
  void didUpdateWidget(MotionIndexedStack old) {
    super.didUpdateWidget(old);
    if (widget.index != _controller.currentIndex) {
      _controller.switchTo(widget.index);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    // Opaque pages, so the outgoing one never ghosts through the incoming.
    // A Material (not a ColoredBox) so list tiles keep their ink.
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return LazyLoadIndexedStack(
        controller: _controller,
        animation:
            reduced ? IndexdAnimationType.fade : IndexdAnimationType.scaleIn,
        animationDuration: reduced ? Motion.fast : Motion.enter,
        paintOrder: IndexdPaintOrder.incomingOnTop,
        children: [
          for (final page in widget.children) Material(color: bg, child: page),
        ]);
  }
}
