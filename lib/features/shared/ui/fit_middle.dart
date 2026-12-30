import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Three parts one under the other in a page [high]: the first and the last
/// as tall as they are, the middle one the rest, but never under [least].
/// What then does not fit makes the page longer, so it stands in a scroll
/// view.
class FitMiddle extends MultiChildRenderObjectWidget {
  const FitMiddle(
      {super.key,
      required this.high,
      required this.least,
      required super.children});
  final double high;
  final double least;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFitMiddle(high, least);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderFitMiddle).fit(high, least);
}

class _FitData extends ContainerBoxParentData<RenderBox> {}

class _RenderFitMiddle extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FitData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FitData> {
  _RenderFitMiddle(this._high, this._least);
  double _high;
  double _least;

  void fit(double high, double least) {
    if (high == _high && least == _least) return;
    _high = high;
    _least = least;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FitData) child.parentData = _FitData();
  }

  @override
  void performLayout() {
    final top = firstChild!;
    final house = childAfter(top)!;
    final rows = childAfter(house)!;
    final wide = BoxConstraints.tightFor(width: constraints.maxWidth);
    top.layout(wide, parentUsesSize: true);
    rows.layout(wide, parentUsesSize: true);
    final h = math.max(_least, _high - top.size.height - rows.size.height);
    house.layout(BoxConstraints.tight(Size(constraints.maxWidth, h)));
    (top.parentData! as _FitData).offset = Offset.zero;
    (house.parentData! as _FitData).offset = Offset(0, top.size.height);
    (rows.parentData! as _FitData).offset = Offset(0, top.size.height + h);
    size = Size(constraints.maxWidth, top.size.height + h + rows.size.height);
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
