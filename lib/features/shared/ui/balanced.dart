import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Wraps a few lines of text evenly: [child] gets the narrowest width that
/// keeps its number of lines, so the last line is never one word, or one
/// character, left on its own. The text takes the room it would have
/// taken, no taller and no narrower, so nothing around it moves; one line
/// is left as it is, and so is text that is cut short. For a title or a
/// short message, above all a centred one. [alignment] places the lines
/// in that room: say the start for text that is not centred.
class Balanced extends SingleChildRenderObjectWidget {
  const Balanced(
      {super.key,
      this.alignment = Alignment.center,
      required Widget super.child});
  final AlignmentGeometry alignment;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBalanced(
      alignment: alignment, textDirection: Directionality.maybeOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderBalanced)
        ..alignment = alignment
        ..textDirection = Directionality.maybeOf(context);
}

class _RenderBalanced extends RenderAligningShiftedBox {
  _RenderBalanced({required super.alignment, required super.textDirection});

  /// What [child] is laid out in: [constraints] with no least size, and
  /// no wider than keeps its lines even.
  BoxConstraints _even(RenderBox child, BoxConstraints constraints) {
    final loose = constraints.loosen();
    final widest = loose.maxWidth;
    if (!widest.isFinite) return loose;
    // All of it on one line: how long the words are, and how tall a line.
    final line = child.getDryLayout(const BoxConstraints());
    if (line.width <= widest || line.height <= 0) return loose;
    final full = child.getDryLayout(loose);
    final lines = (full.height / line.height).round();
    // No narrower than the words shared out over the lines: text that is
    // cut short has more than fits, and stays as it is. And no narrower
    // than its longest word, which would be broken in two. Writing with
    // no spaces counts as one word longer than the line, though it can
    // break at any character: it is shared out freely.
    final word = child.getMinIntrinsicWidth(double.infinity);
    var low = math.max(line.width / lines, word <= widest ? word : 0.0);
    var high = widest;
    if (lines < 2 || low >= high) return loose;
    while (high - low > 0.5) {
      final width = (low + high) / 2;
      final tall = child.getDryLayout(loose.copyWith(maxWidth: width)).height;
      if (tall > full.height) {
        low = width;
      } else {
        high = width;
      }
    }
    return loose.copyWith(
        maxWidth: high.ceilToDouble().clamp(0, widest).toDouble());
  }

  /// The room for [child], [laid] out evenly: as wide as it would have
  /// been left alone.
  Size _room(RenderBox child, BoxConstraints constraints, Size laid) =>
      constraints.constrain(
          Size(child.getDryLayout(constraints.loosen()).width, laid.height));

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    return _room(
        child, constraints, child.getDryLayout(_even(child, constraints)));
  }

  @override
  double? computeDryBaseline(
      BoxConstraints constraints, TextBaseline baseline) {
    final child = this.child;
    if (child == null) return null;
    final inner = _even(child, constraints);
    final at = child.getDryBaseline(inner, baseline);
    if (at == null) return null;
    final laid = child.getDryLayout(inner);
    final spare = _room(child, constraints, laid) - laid as Offset;
    return at + resolvedAlignment.alongOffset(spare).dy;
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_even(child, constraints), parentUsesSize: true);
    size = _room(child, constraints, child.size);
    alignChild();
  }
}
