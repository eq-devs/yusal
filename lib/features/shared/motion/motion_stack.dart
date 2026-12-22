import 'package:flutter/material.dart';

import 'package:yusal/features/shared/motion/motion_tokens.dart';

/// Every indexed page switch in the app (bottom tabs, segments, tab bars)
/// goes through this: the pages stand side by side and slide with the
/// choice, the next one in from the side its tab is on. A page is built
/// the first time it is shown and kept alive afterwards. Under reduce
/// motion it is a direct switch.
class MotionIndexedStack extends StatefulWidget {
  const MotionIndexedStack(
      {super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<MotionIndexedStack> createState() => _MotionIndexedStackState();
}

class _MotionIndexedStackState extends State<MotionIndexedStack>
    with SingleTickerProviderStateMixin {
  late final _built = {widget.index};

  /// The page left and the page shown; the same one at rest.
  late int _from = widget.index;
  late final _way = AnimationController(
      vsync: this, duration: Motion.pages, value: 1)
    ..addStatusListener((s) {
      if (s.isCompleted) setState(() => _from = widget.index);
    });

  @override
  void didUpdateWidget(MotionIndexedStack old) {
    super.didUpdateWidget(old);
    if (widget.index == old.index) return;
    _built.add(widget.index);
    if (Motion.reduced(context)) {
      _from = widget.index;
      _way.value = 1;
      return;
    }
    // Turned back half way: the same two pages go back from where they are.
    final back = _way.isAnimating && widget.index == _from;
    final at = back ? 1 - _way.value : 0.0;
    _from = old.index;
    _way
      ..value = at
      ..animateTo(1, curve: Motion.settle);
  }

  @override
  void dispose() {
    _way.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Opaque pages, so neither ghosts through the other.
    // A Material (not a ColoredBox) so list tiles keep their ink.
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final to = widget.index;
    final side = (to - _from).sign.toDouble();
    return ClipRect(
        child: Stack(fit: StackFit.expand, children: [
      for (var i = 0; i < widget.children.length; i++)
        if (!_built.contains(i))
          const SizedBox.shrink()
        else
          Offstage(
              key: ValueKey(i),
              offstage: i != to && i != _from,
              child: TickerMode(
                  enabled: i == to,
                  child: IgnorePointer(
                      ignoring: i != to,
                      child: ExcludeFocus(
                          excluding: i != to,
                          child: AnimatedBuilder(
                              animation: _way,
                              child: RepaintBoundary(
                                  child: Material(
                                      color: bg, child: widget.children[i])),
                              builder: (context, child) =>
                                  FractionalTranslation(
                                      translation: Offset(
                                          i == to
                                              ? side * (1 - _way.value)
                                              : i == _from
                                                  ? -side * _way.value
                                                  : 0,
                                          0),
                                      child: child))))))
    ]));
  }
}
