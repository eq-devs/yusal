import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/geometry/wall_gaps.dart';
import 'dart:math' as math;
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';

/// What lies over a plan while it is worked on: drafts, handles, guides,
/// measurements and highlights.
extension PlanOverlay on FloorPlanPainter {
  /// The selected room outlined on its inner faces, a grip on every wall
  /// of it that can be pulled, and the sizes on both sides of the wall in
  /// hand.
  void drawRoomSelection(Canvas canvas, Size size) {
    final room = base.roomsById[selectedRoom];
    if (room == null) return;
    var outline = Path();
    for (final r in room.clearRects) {
      final part = Path()..addRect(rectangle(r, size));
      outline = Path.combine(PathOperation.union, outline, part);
    }
    canvas.drawPath(
        outline,
        Paint()
          ..color = tokens.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = px(2));
    for (final (:line, :at) in roomGrips) {
      final h = line.side.horizontal;
      final middle = (line.from + line.to) / 2;
      Offset on(double cross) =>
          h ? point(cross, middle, size) : point(middle, cross, size);
      final pos = (at ?? line.pos).toDouble();
      if (at != null) {
        final stopped = at == line.min || at == line.max;
        for (final g in base.roomGeometry) {
          for (final r in g.clearRects) {
            final (a, b) = h ? (r.left, r.right) : (r.bottom, r.top);
            final (lo, hi) = h ? (r.bottom, r.top) : (r.left, r.right);
            if (middle < lo || middle > hi) continue;
            if ((a - pos - line.half).abs() > 2 &&
                (b - pos + line.half).abs() > 2) {
              continue;
            }
            drawRoomSpan(canvas, on(a), on(b), b - a,
                stopped && g.id != selectedRoom ? tokens.warnText : tokens.ink);
          }
        }
      }
      final grip = RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: on(pos), width: px(h ? 10 : 30), height: px(h ? 30 : 10)),
          Radius.circular(px(5)));
      canvas
        ..drawRRect(
            grip, Paint()..color = at == null ? tokens.panel : tokens.accent)
        ..drawRRect(
            grip,
            Paint()
              ..color = tokens.accent
              ..style = PaintingStyle.stroke
              ..strokeWidth = px(2));
    }
  }

  /// A dimension line from [a] to [b] with its figure in the middle.
  void drawRoomSpan(
      Canvas canvas, Offset a, Offset b, double length, Color color) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = px(1.5);
    final along = (b - a) / (b - a).distance;
    final tick = Offset(-along.dy, along.dx) * px(5);
    canvas
      ..drawLine(a, b, pen)
      ..drawLine(a - tick, a + tick, pen)
      ..drawLine(b - tick, b + tick, pen);
    final figure = TextPainter(
        text: TextSpan(
            text: '${length.round()}',
            style: mono(
                size: px(14), weight: FontWeight.w600, color: tokens.panel)),
        textDirection: TextDirection.ltr)
      ..layout();
    final width = figure.width + px(14);
    final height = figure.height + px(6);
    // Over the line where it is long enough, beside it where it is not.
    final tight = (b - a).dx.abs() > (b - a).dy.abs()
        ? (b - a).dx.abs() < width + px(24)
        : (b - a).dy.abs() < height + px(24);
    final box = Rect.fromCenter(
        center: (a + b) / 2 +
            (tight
                ? Offset(along.dy.abs() * (width / 2 + px(12)),
                    -along.dx.abs() * (height / 2 + px(12)))
                : Offset.zero),
        width: width,
        height: height);
    canvas.drawRRect(
        RRect.fromRectAndRadius(box, Radius.circular(box.height / 2)),
        Paint()..color = color);
    figure
      ..paint(canvas, box.center - Offset(figure.width / 2, figure.height / 2))
      ..dispose();
  }

  /// What a [PlanOverlayPainter] draws over a [layered] plan.
  void paintOverlay(Canvas canvas, Size size) => drawOverlays(canvas, size,
      base.axes.v.last.pos.toDouble(), base.axes.h.last.pos.toDouble());

  void drawOverlays(Canvas canvas, Size size, double width, double depth) {
    final t = tokens;
    if (selectedOpening != null) drawOpeningClearances(canvas, size);
    if (selectedRoom != null) drawRoomSelection(canvas, size);

    if (wallHandle != null) {
      final rect = rectangle(wallHandle!, size);
      canvas
        ..drawLine(
            rect.topLeft,
            rect.bottomRight,
            Paint()
              ..color = t.accent
              ..strokeWidth = 4)
        ..drawCircle(rect.center, 13, Paint()..color = t.accent);
      final cross = Paint()
        ..color = t.accentInk
        ..strokeWidth = 2;
      canvas
        ..drawLine(rect.center - const Offset(6, 0),
            rect.center + const Offset(6, 0), cross)
        ..drawLine(rect.center - const Offset(0, 6),
            rect.center + const Offset(0, 6), cross);
    }
    if (resizeHandles) {
      // Round grips with two-way arrows on all four sides: each side
      // moves on its own, the far side stays.
      for (final (center, horizontal) in [
        (point(width, depth / 2, size), true),
        (point(width / 2, depth, size), false),
        (point(0, depth / 2, size), true),
        (point(width / 2, 0, size), false),
      ]) {
        final r = px(16);
        canvas
          ..drawCircle(center, r + px(2), Paint()..color = t.panel)
          ..drawCircle(center, r, Paint()..color = t.accent);
        final pen = Paint()
          ..color = t.accentInk
          ..strokeWidth = px(2)
          ..strokeCap = StrokeCap.round;
        final axis = horizontal ? const Offset(1, 0) : const Offset(0, 1);
        final normal = Offset(axis.dy, axis.dx);
        final reach = px(8);
        final head = px(4);
        canvas.drawLine(center - axis * reach, center + axis * reach, pen);
        for (final sign in [-1.0, 1.0]) {
          final tip = center + axis * reach * sign;
          canvas
            ..drawLine(tip, tip - axis * head * sign + normal * head, pen)
            ..drawLine(tip, tip - axis * head * sign - normal * head, pen);
        }
      }
    }
    void pill(String value, Offset at, Color color) {
      final tp = TextPainter(
          text: TextSpan(
              text: value,
              style: TextStyle(
                  fontFamily: fontBody,
                  fontFamilyFallback: bodyFallback,
                  color: color,
                  fontSize: px(14),
                  fontWeight: FontWeight.w700)),
          textDirection: TextDirection.ltr)
        ..layout();
      final box = Rect.fromCenter(
          center: at, width: tp.width + px(16), height: tp.height + px(8));
      final shape = RRect.fromRectAndRadius(box, Radius.circular(px(10)));
      canvas
        ..drawRRect(shape, Paint()..color = t.panel.withValues(alpha: 0.94))
        ..drawRRect(
            shape,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = px(1.2));
      tp.paint(canvas, box.center - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }

    if (coach != null) {
      final a = point(coach!.$1.dx, coach!.$1.dy, size);
      final b = point(coach!.$2.dx, coach!.$2.dy, size);
      final guide = Paint()
        ..color = t.accent.withValues(alpha: 0.8)
        ..strokeWidth = px(3)
        ..strokeCap = StrokeCap.round;
      final length = (b - a).distance;
      final unit = (b - a) / length;
      final dash = px(10);
      for (var d = px(24); d < length - dash; d += dash * 2) {
        canvas.drawLine(a + unit * d, a + unit * (d + dash), guide);
      }
      final n = Offset(-unit.dy, unit.dx) * px(8);
      canvas
        ..drawLine(b, b - unit * px(12) + n, guide)
        ..drawLine(b, b - unit * px(12) - n, guide);
    }
    if (draft != null) {
      final rect = rectangle(draft!, size);
      final tone = draftInvalid ? t.crit : t.accent;
      canvas
        ..drawRect(rect, Paint()..color = tone.withValues(alpha: 0.15))
        ..drawRect(
            rect,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = tone
              ..strokeWidth = 3);
      if (draftIsLine && draftLabel != null) {
        // Beside the middle of the line: never under the start handle or
        // the finger at the free end.
        final vertical = rect.width < rect.height;
        pill(
            draftLabel!,
            rect.center + (vertical ? Offset(-px(34), 0) : Offset(0, -px(24))),
            tone);
      } else {
        label(
            canvas,
            draftLabel ??
                (draftIsLine
                    ? tr3('松手分房', 'Жіберсеңіз бөлінеді',
                        'Отпустите, чтобы разделить', 'Release to split',
                        ky: 'Бөлүү үчүн коё бериңиз',
                        uz: 'Boʻlish uchun qoʻyib yuboring')
                    : '${dec(((draft!.right - draft!.left) / 1000).toStringAsFixed(1))} × '
                        '${dec(((draft!.top - draft!.bottom) / 1000).toStringAsFixed(1))} $unitM'),
            Offset(rect.center.dx, rect.top - 18),
            color: tone);
      }
    }
    if (showGaps) {
      for (final g in findWallGaps(base)) {
        final a = point(g.x0, g.y0, size);
        final b = point(g.x1, g.y1, size);
        final length = (b - a).distance;
        if (length < 1) continue;
        final dir = (b - a) / length;
        final pen = Paint()
          ..color = t.warn
          ..strokeWidth = px(2)
          ..strokeCap = StrokeCap.round;
        final dash = px(5);
        final gap = px(4);
        for (var d = 0.0; d < length; d += dash + gap) {
          canvas.drawLine(
              a + dir * d, a + dir * math.min(length, d + dash), pen);
        }
        // A warning triangle at the middle, as CAD marks a wall that
        // does not connect.
        final c = (a + b) / 2;
        final r = px(9);
        final sign = Path()
          ..moveTo(c.dx, c.dy - r)
          ..lineTo(c.dx + r * 0.95, c.dy + r * 0.7)
          ..lineTo(c.dx - r * 0.95, c.dy + r * 0.7)
          ..close();
        canvas
          ..drawPath(sign, Paint()..color = t.warn)
          ..drawPath(
              sign,
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = px(1.5)
                ..strokeJoin = StrokeJoin.round
                ..color = t.panel)
          ..drawLine(
              c.translate(0, -r * 0.35),
              c.translate(0, r * 0.2),
              Paint()
                ..color = t.panel
                ..strokeWidth = px(1.6)
                ..strokeCap = StrokeCap.round)
          ..drawCircle(
              c.translate(0, r * 0.45), px(0.9), Paint()..color = t.panel);
      }
    }
    for (final (ga, gb) in guides) {
      final a = point(ga.dx, ga.dy, size);
      final b = point(gb.dx, gb.dy, size);
      final length = (b - a).distance;
      if (length < 1) continue;
      final dir = (b - a) / length;
      final pen = Paint()
        ..color = t.accent.withValues(alpha: 0.85)
        ..strokeWidth = px(1.5);
      final dash = px(6);
      final gap = px(5);
      for (var d = 0.0; d < length; d += dash + gap) {
        canvas.drawLine(a + dir * d, a + dir * math.min(length, d + dash), pen);
      }
    }
    if (draftEnd != null) {
      final end = point(draftEnd!.dx, draftEnd!.dy, size);
      final tone = draftInvalid ? t.crit : t.ok;
      if (draftConnected && !draftInvalid) {
        canvas
          ..drawCircle(
              end,
              px(13),
              Paint()
                ..color = tone
                ..style = PaintingStyle.stroke
                ..strokeWidth = px(3))
          ..drawCircle(end, px(6), Paint()..color = tone);
      } else {
        canvas
          ..drawCircle(end, px(7), Paint()..color = t.panel)
          ..drawCircle(
              end,
              px(7),
              Paint()
                ..color = tone
                ..style = PaintingStyle.stroke
                ..strokeWidth = px(2));
      }
    }
    if (editableWall != null) {
      final a = point(editableWall!.left, editableWall!.bottom, size);
      final b = point(editableWall!.right, editableWall!.top, size);
      final color = draftInvalid ? t.crit : t.accent;
      canvas.drawLine(
          a,
          b,
          Paint()
            ..color = color.withValues(alpha: 0.45)
            ..strokeWidth = px(10)
            ..strokeCap = StrokeCap.round);
      final grips = wallGrips(a, b, zoom: handleScale);
      for (final p in [grips.start, grips.end]) {
        if (p != a && p != b) {
          canvas.drawLine(
              (p - a).distance < (p - b).distance ? a : b,
              p,
              Paint()
                ..color = color.withValues(alpha: 0.6)
                ..strokeWidth = px(2));
        }
      }
      for (final p in [
        grips.start,
        grips.end,
        if (grips.middle != null) grips.middle!
      ]) {
        canvas
          ..drawCircle(p, px(12), Paint()..color = t.panel)
          ..drawCircle(p, px(9), Paint()..color = color);
      }
      if (draftLabel != null && draft == null) {
        pill(
            draftLabel!,
            (a + b) / 2 +
                ((a - b).dx.abs() < (a - b).dy.abs()
                    ? Offset(-px(38), 0)
                    : Offset(0, -px(26))),
            color);
      }
    }
    for (final attachment in wallAttachments) {
      final center = point(attachment.dx, attachment.dy, size);
      final radius = px(13);
      canvas
        ..drawCircle(center, radius + px(2), Paint()..color = t.panel)
        ..drawCircle(center, radius, Paint()..color = t.accent);
      final pen = Paint()
        ..color = t.accentInk
        ..strokeWidth = px(2);
      final span = px(5);
      canvas
        ..drawLine(center - Offset(span, 0), center + Offset(span, 0), pen)
        ..drawLine(center - Offset(0, span), center + Offset(0, span), pen);
    }
    if (wallSeed != null) {
      final center = point(wallSeed!.dx, wallSeed!.dy, size);
      canvas
        ..drawCircle(center, px(23), Paint()..color = t.panel)
        ..drawCircle(center, px(21), Paint()..color = t.accent);
      final plus = Paint()
        ..color = t.accentInk
        ..strokeWidth = px(2.5)
        ..strokeCap = StrokeCap.round;
      canvas
        ..drawLine(center - Offset(px(8), 0), center + Offset(px(8), 0), plus)
        ..drawLine(center - Offset(0, px(8)), center + Offset(0, px(8)), plus);
    }
    if (furnitureDraft != null) {
      drawFurniture(canvas, size, furnitureDraft!, ghost: true);
    }
    for (final h in highlights) {
      final r = rectangle(h, size);
      final glow = 0.55 + 0.45 * (1 - (pulse?.value ?? 0));
      canvas
        ..drawRect(r, Paint()..color = t.accent.withValues(alpha: 0.28 * glow))
        ..drawRect(
            r,
            Paint()
              ..color = t.accent.withValues(alpha: glow)
              ..style = PaintingStyle.stroke
              ..strokeWidth = px(3));
    }
    if (focus != null) {
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..color = t.crit
        ..strokeWidth = px(3);
      final rect = rectangle(focus!, size);
      if (rect.width == 0 && rect.height == 0) {
        canvas.drawCircle(rect.center, px(18), stroke);
      } else {
        canvas.drawRect(rect.inflate(px(4)), stroke);
      }
    }
    for (final c in preview) {
      canvas.drawRect(
          Rect.fromPoints(
              point(base.axes.v[c.i].pos.toDouble(),
                  base.axes.h[c.j + 1].pos.toDouble(), size),
              point(base.axes.v[c.i + 1].pos.toDouble(),
                  base.axes.h[c.j].pos.toDouble(), size)),
          Paint()..color = t.accent.withValues(alpha: 0.3));
    }
    if (measure.isNotEmpty) {
      final a = point(measure.first.dx, measure.first.dy, size);
      final dot = Paint()..color = t.crit;
      canvas.drawCircle(a, px(4), dot);
      if (measure.length > 1) {
        final b = point(measure[1].dx, measure[1].dy, size);
        canvas
          ..drawLine(
              a,
              b,
              Paint()
                ..color = t.crit
                ..strokeWidth = px(2))
          ..drawCircle(b, px(4), dot);
        final mm = (measure[1] - measure[0]).distance;
        label(canvas, '${(mm / 1000).toStringAsFixed(3)} $unitM',
            (a + b) / 2 - Offset(0, px(12)),
            color: t.crit, monospace: true, halo: t.panel);
      }
    }
  }
}

/// The drafts, handles, guides, measurements and highlights over a
/// [FloorPlanPainter.layered] plan, from the same painter's fields. Cheap,
/// so it repaints whenever the editor rebuilds.
class PlanOverlayPainter extends CustomPainter {
  PlanOverlayPainter(this.plan) : super(repaint: plan.pulse);
  final FloorPlanPainter plan;

  @override
  void paint(Canvas canvas, Size size) => plan.paintOverlay(canvas, size);

  @override
  bool shouldRepaint(covariant PlanOverlayPainter oldDelegate) => true;
}

/// Screen grips for editing one wall from [a] to [b] (canvas-local pixels).
/// Short walls get their end grips pushed apart and lose the middle grip so
/// each grip keeps a finger-sized target; the wall body still moves the wall.
({Offset start, Offset end, Offset? middle}) wallGrips(Offset a, Offset b,
    {required double zoom, double minimumGap = 44}) {
  final length = (b - a).distance * zoom;
  if (length >= minimumGap * 2) return (start: a, end: b, middle: (a + b) / 2);
  final direction =
      length == 0 ? const Offset(1, 0) : (b - a) / (b - a).distance;
  final center = (a + b) / 2;
  final half = minimumGap / zoom;
  return (
    start: center - direction * half,
    end: center + direction * half,
    middle: null
  );
}
