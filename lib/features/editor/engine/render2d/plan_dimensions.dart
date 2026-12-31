import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'dart:math' as math;
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';

/// The dimension chains round a plan, and the clear distances beside the
/// selected opening.
extension PlanDimensions on FloorPlanPainter {
  /// The clear distances along its wall from the selected opening to the
  /// faces of the walls that cross that wall on either side, with ticks,
  /// beside the wall: the figures a builder sets the frame out by.
  void drawOpeningClearances(Canvas canvas, Size size) {
    final p = openings
        .where((o) => o.opening.id == selectedOpening && o.host != null)
        .firstOrNull;
    if (p == null) return;
    final (lo, hi) = openingClearance(base, p);
    final vertical = p.axis.dir == AxisDir.V;
    final c = p.axis.pos.toDouble();
    final pen = Paint()
      ..color = tokens.accent
      ..strokeWidth = px(1.5);
    // Toward the middle of the house, where the plan has room for it.
    final extent = (vertical ? base.axes.v.last.pos : base.axes.h.last.pos);
    final off = px(26) / scale(size) * (c > extent / 2 ? -1 : 1);
    Offset at(double along, double shift) => vertical
        ? point(c + shift, along, size)
        : point(along, c + shift, size);
    for (final (a, b) in [(lo, p.start), (p.end, hi)]) {
      if (b - a < 1) continue;
      canvas.drawLine(at(a, off), at(b, off), pen);
      for (final v in [a, b]) {
        canvas.drawLine(at(v, off * 0.6), at(v, off * 1.4), pen);
      }
      label(canvas, m2dp(b - a), (at(a, off * 1.9) + at(b, off * 1.9)) / 2,
          font: 11, color: tokens.accent, monospace: true, halo: tokens.panel);
    }
  }

  /// Every figure of the dimension chains with where it is drawn, so a
  /// tap can find the figure under it. Same geometry as [drawDimensions].
  List<DimensionSpan> dimensionSpans(Size size, {List<WallInfo>? walls}) {
    final width = base.axes.v.last.pos.toDouble();
    final depth = base.axes.h.last.pos.toDouble();
    walls ??= wallsOf(base, FoundationSpec(bearingMin: bearingMin));
    const eps = 1.0;
    List<double> faces(
        bool vertical, bool Function(PlanRect) touches, double extent) {
      final out = <double>{0, extent};
      for (final w in walls!.where((w) =>
          w.role != WallRole.temporary &&
          (vertical ? !w.horizontal : w.horizontal) &&
          touches(w.rect))) {
        if (vertical) {
          out.addAll([w.rect.left, w.rect.right]);
        } else {
          out.addAll([w.rect.bottom, w.rect.top]);
        }
      }
      return out.where((v) => v >= -eps && v <= extent + eps).toList()..sort();
    }

    final spans = <DimensionSpan>[];
    void chain(List<double> stops, bool horizontal, double offset, String side,
        {required bool before, bool overall = false}) {
      // [offset] in screen pixels from the outer face.
      for (var i = 0; i < stops.length - 1; i++) {
        final a = stops[i];
        final b = stops[i + 1];
        if (b - a < 1) continue;
        final p0 = horizontal
            ? point(a, before ? depth : 0, size)
            : point(before ? 0 : width, a, size);
        final p1 = horizontal
            ? point(b, before ? depth : 0, size)
            : point(before ? 0 : width, b, size);
        final shift = horizontal
            ? Offset(0, before ? -px(offset) : px(offset))
            : Offset(before ? -px(offset) : px(offset), 0);
        final q0 = p0 + shift;
        final q1 = p1 + shift;
        final lengthPx = (q1 - q0).distance;
        final text = '${(b - a).round()}';
        final mid = (q0 + q1) / 2;
        spans.add(DimensionSpan(
            a: a,
            b: b,
            horizontal: horizontal,
            side: side,
            overall: overall,
            from: q0,
            to: q1,
            labelled: lengthPx >= px(text.length * 6.0 + 4),
            label: horizontal
                ? mid + Offset(0, -px(7))
                : mid + Offset(-px(7), 0)));
      }
    }

    chain(faces(true, (r) => r.top >= depth - 600, width), true, 22, 'top',
        before: true);
    chain([0, width], true, 42, 'top', before: true, overall: true);
    chain(faces(true, (r) => r.bottom <= 600, width), true, 26, 'bottom',
        before: false);
    chain(faces(false, (r) => r.left <= 600, depth), false, 22, 'left',
        before: true);
    chain([0, depth], false, 42, 'left', before: true, overall: true);
    chain(
        faces(false, (r) => r.right >= width - 600, depth), false, 22, 'right',
        before: false);
    return spans;
  }

  /// The labelled figure under [local], if any. [reach] is in the same
  /// units as [px], so the target stays finger-sized at any zoom.
  DimensionSpan? dimensionAt(Offset local, Size size, {double reach = 16}) {
    for (final s in dimensionSpans(size)) {
      if (!s.labelled) continue;
      // The figure and a finger's width round it (44 px at least), never
      // the whole line: the band beside the drawing stays blank to a tap.
      final digits = '${(s.b - s.a).round()}'.length;
      final half = math.min(math.max(px(22), px(digits * 3.1 + 10)),
          math.max(px(22), (s.to - s.from).distance / 2 - px(4)));
      final box = s.horizontal
          ? Rect.fromCenter(
              center: s.label, width: half * 2, height: px(reach) * 2)
          : Rect.fromCenter(
              center: s.label, width: px(reach) * 2, height: half * 2);
      if (box.contains(local)) return s;
    }
    return null;
  }

  /// Chains of wall-face dimensions on four sides plus the overall sizes,
  /// in millimetres, like a construction drawing.
  void drawDimensions(Canvas canvas, Size size, List<WallInfo> walls,
      double width, double depth) {
    final t = tokens;
    final pen = Paint()
      ..color = t.dim
      ..strokeWidth = math.max(0.6, px(0.9));
    for (final s in dimensionSpans(size, walls: walls)) {
      final q0 = s.from;
      final q1 = s.to;
      canvas.drawLine(q0, q1, pen);
      final tick = px(4);
      for (final q in [q0, q1]) {
        canvas
          ..drawLine(q + Offset(-tick, tick), q + Offset(tick, -tick), pen)
          ..drawLine(
              s.horizontal
                  ? q + Offset(0, -tick * 1.4)
                  : q + Offset(-tick * 1.4, 0),
              s.horizontal
                  ? q + Offset(0, tick * 1.4)
                  : q + Offset(tick * 1.4, 0),
              pen);
      }
      if (!s.labelled) continue;
      final picked = s.sameAs(selectedDimension);
      label(canvas, '${(s.b - s.a).round()}', s.label,
          font: 10,
          color: picked ? t.accent : t.dim,
          weight: picked ? FontWeight.w700 : FontWeight.w400,
          monospace: true,
          halo: t.panel.withValues(alpha: 0.85),
          angle: s.horizontal ? 0 : -math.pi / 2);
    }
  }
}

/// One figure of a dimension chain: the clear distance from [a] to [b]
/// along the plan's x ([horizontal]) or y, drawn on [side] of the house.
class DimensionSpan {
  const DimensionSpan(
      {required this.a,
      required this.b,
      required this.horizontal,
      required this.side,
      required this.overall,
      required this.from,
      required this.to,
      required this.label,
      required this.labelled});
  final double a;
  final double b;
  final bool horizontal;
  final bool overall;
  final bool labelled;
  final String side;

  /// Ends of the dimension line and the centre of its figure, in the
  /// painter's own coordinates.
  final Offset from;
  final Offset to;
  final Offset label;
  double get length => b - a;
  bool sameAs(DimensionSpan? o) =>
      o != null &&
      o.side == side &&
      o.overall == overall &&
      (o.a - a).abs() < 1 &&
      (o.b - b).abs() < 1;
}

/// Along the wall of [p], from the face of the nearest wall crossing that
/// wall before the opening to the face of the nearest one after it, or the
/// ends of the wall where nothing crosses: the stretch the opening's
/// clear distances are measured in.
(double, double) openingClearance(FloorBase base, OpeningPlacement p) {
  final host = p.host!;
  final vertical = p.axis.dir == AxisDir.V;
  final c = p.axis.pos.toDouble();
  var lo = host.start.pos.toDouble();
  var hi = host.end.pos.toDouble();
  for (var k = 0; k < base.wallSegments.length; k++) {
    final w = base.wallSegments[k];
    if ((w.axis.dir == AxisDir.V) == vertical) continue;
    final r = base.wallRects[k];
    final crosses =
        vertical ? r.left <= c && r.right >= c : r.bottom <= c && r.top >= c;
    if (!crosses) continue;
    final near = vertical ? r.bottom : r.left;
    final far = vertical ? r.top : r.right;
    if (far <= p.start && far > lo) lo = far;
    if (near >= p.end && near < hi) hi = near;
  }
  return (lo, hi);
}
