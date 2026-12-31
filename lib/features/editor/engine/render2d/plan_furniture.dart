import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'dart:math' as math;
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';

/// How each piece of furniture looks on the plan.
extension PlanFurniture on FloorPlanPainter {
  void drawFurniture(Canvas canvas, Size size, FurnitureItem f,
      {bool ghost = false}) {
    final t = tokens;
    final r = rectangle(
        PlanRect(f.x.toDouble(), f.y.toDouble(), f.right.toDouble(),
            f.top.toDouble()),
        size);
    final selected = f.id == selectedFurniture;
    // Furniture stays quiet behind the walls, rooms and dimensions: its
    // colours are pulled toward the room floor.
    final furn = Tokens.mix(t.furn, 0.6, t.room);
    final furnLine = Tokens.mix(t.furnLine, 0.6, t.room);
    final rug = Tokens.mix(t.rug, 0.55, t.room);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..color = selected || ghost ? t.accent : furnLine
      ..strokeWidth = px(selected ? 2 : 1);
    final fill = Paint();
    final kz = Tokens.mix(rug, 0.30, furn);
    double alpha(double a) => ghost ? a * 0.6 : a;
    switch (f.kind) {
      case FurnitureKind.terrace || FurnitureKind.porch:
        fill.color = furn.withValues(alpha: alpha(0.45));
        canvas.drawRect(r, fill);
        final planks = Paint()
          ..color = furnLine.withValues(alpha: 0.5)
          ..strokeWidth = px(0.8);
        final vertical = r.height > r.width;
        for (var d = px(12); d < (vertical ? r.width : r.height); d += px(12)) {
          vertical
              ? canvas.drawLine(Offset(r.left + d, r.top),
                  Offset(r.left + d, r.bottom), planks)
              : canvas.drawLine(Offset(r.left, r.top + d),
                  Offset(r.right, r.top + d), planks);
        }
        if (selected || ghost) canvas.drawRect(r, stroke);
      case FurnitureKind.rug:
        fill.color = Tokens.mix(rug, 0.16, t.room).withValues(alpha: alpha(1));
        canvas
          ..drawRect(r, fill)
          ..drawRect(
              r,
              Paint()
                ..style = PaintingStyle.stroke
                ..color = selected ? t.accent : rug
                ..strokeWidth = px(selected ? 2 : 1.4));
      case FurnitureKind.alasha:
        fill.color = Tokens.mix(rug, 0.16, t.room).withValues(alpha: alpha(1));
        canvas
          ..drawRect(r, fill)
          ..drawRect(
              r,
              Paint()
                ..style = PaintingStyle.stroke
                ..color = selected ? t.accent : rug
                ..strokeWidth = px(selected ? 2 : 1.2));
      case FurnitureKind.wallRug:
        canvas.drawRect(
            r.width < r.height
                ? Rect.fromLTRB(
                    r.left - px(1.5), r.top, r.right + px(1.5), r.bottom)
                : Rect.fromLTRB(
                    r.left, r.top - px(1.5), r.right, r.bottom + px(1.5)),
            Paint()..color = rug.withValues(alpha: alpha(1)));
        if (selected) canvas.drawRect(r.inflate(px(3)), stroke);
      case FurnitureKind.dastarkhan:
        fill.color = furn.withValues(alpha: alpha(1));
        canvas
          ..drawOval(r, fill)
          ..drawOval(r, stroke);
      case FurnitureKind.korpe || FurnitureKind.cushion || FurnitureKind.sandyq:
        fill.color = kz.withValues(alpha: alpha(1));
        canvas
          ..drawRect(r, fill)
          ..drawRect(
              r,
              Paint()
                ..style = PaintingStyle.stroke
                ..color = selected ? t.accent : rug
                ..strokeWidth = px(selected ? 2 : 1));
      default:
        fill.color = furn.withValues(alpha: alpha(1));
        canvas
          ..drawRect(r, fill)
          ..drawRect(r, stroke);
        final detail = Paint()
          ..style = PaintingStyle.stroke
          ..color = furnLine
          ..strokeWidth = px(0.8);
        switch (f.kind) {
          case FurnitureKind.bed || FurnitureKind.singleBed:
            // Pillows at the end nearest the longer edge's wall: right side.
            final long = r.width >= r.height;
            final pillow = long
                ? Rect.fromLTWH(r.right - r.width * 0.16,
                    r.top + r.height * 0.1, r.width * 0.12, r.height * 0.8)
                : Rect.fromLTWH(r.left + r.width * 0.1, r.top + r.height * 0.04,
                    r.width * 0.8, r.height * 0.12);
            canvas
              ..drawRRect(
                  RRect.fromRectAndRadius(pillow, Radius.circular(px(3))),
                  detail)
              ..drawLine(
                  long
                      ? Offset(r.right - r.width * 0.2, r.top)
                      : Offset(r.left, r.top + r.height * 0.2),
                  long
                      ? Offset(r.right - r.width * 0.2, r.bottom)
                      : Offset(r.right, r.top + r.height * 0.2),
                  detail);
          case FurnitureKind.bathtub:
            canvas.drawRRect(
                RRect.fromRectAndRadius(r.deflate(r.shortestSide * 0.12),
                    Radius.circular(r.shortestSide * 0.3)),
                detail);
          case FurnitureKind.toilet:
            canvas.drawOval(
                Rect.fromCenter(
                    center: r.center + Offset(0, r.height * 0.1),
                    width: r.width * 0.75,
                    height: r.height * 0.6),
                detail);
          case FurnitureKind.basin || FurnitureKind.sink:
            canvas.drawOval(r.deflate(r.shortestSide * 0.18), detail);
          case FurnitureKind.stove:
            for (final dx in [0.3, 0.7]) {
              for (final dy in [0.3, 0.7]) {
                canvas.drawCircle(
                    Offset(r.left + r.width * dx, r.top + r.height * dy),
                    r.shortestSide * 0.13,
                    detail);
              }
            }
          case FurnitureKind.wardrobe ||
                FurnitureKind.pantry ||
                FurnitureKind.shelf ||
                FurnitureKind.shoeCabinet:
            canvas.drawLine(r.topLeft, r.bottomRight, detail);
          case FurnitureKind.shower:
            canvas
              ..drawLine(r.topLeft, r.bottomRight, detail)
              ..drawLine(r.topRight, r.bottomLeft, detail);
          default:
        }
    }
    final name = f.label ?? furnitureName(f.kind);
    final w = r.width;
    final h = r.height;
    if (!showLabels || !furnitureLabels && !selected) {
      // Previews draw shapes only.
    } else if (f.kind == FurnitureKind.rug) {
      // Rug names sit along the lower edge, clear of what stands on them.
      if (FloorPlanPainter.captionedRug(f) &&
          w > px(name.length * 7.0 + 16) &&
          h > px(40)) {
        label(canvas, name, Offset(r.center.dx, r.bottom - px(11)),
            font: 10.5, color: rug);
      }
    } else if (f.kind == FurnitureKind.terrace ||
        f.kind == FurnitureKind.porch) {
      // Outside the house: name on the far edge, away from the dimensions.
      final depth = base.axes.h.last.pos;
      final y = f.y >= depth
          ? r.top + px(10)
          : f.top <= 0
              ? r.bottom - px(10)
              : r.center.dy;
      if (w > px(name.length * 6.0)) {
        label(canvas, name, Offset(r.center.dx, y),
            font: 10, color: t.muted, weight: FontWeight.w400);
      }
    } else if (f.kind != FurnitureKind.wallRug &&
        f.kind != FurnitureKind.cushion &&
        (w > px(36) || h > px(60))) {
      final vertical = h > w * 1.6;
      final room = vertical ? h : w;
      if (room > px(name.length * 7.0)) {
        label(canvas, name, r.center,
            font: 9.5,
            color: t.muted,
            weight: FontWeight.w400,
            angle: vertical ? -math.pi / 2 : 0,
            maxWidth: (vertical ? h : w) - px(4),
            maxLines: 1);
      }
    }
    if (selected && !ghost) {
      // Corner grip for resizing and a round grip for turning.
      final grip = Paint()..color = t.accent;
      canvas
        ..drawCircle(r.bottomRight, px(7), Paint()..color = t.panel)
        ..drawCircle(r.bottomRight, px(5.5), grip);
      final turn = Offset(r.center.dx, r.top - px(18));
      canvas
        ..drawLine(
            Offset(r.center.dx, r.top),
            turn,
            Paint()
              ..color = t.accent
              ..strokeWidth = px(1.5))
        ..drawCircle(turn, px(7), Paint()..color = t.panel)
        ..drawCircle(
            turn,
            px(6),
            Paint()
              ..color = t.accent
              ..style = PaintingStyle.stroke
              ..strokeWidth = px(2));
    }
  }
}
