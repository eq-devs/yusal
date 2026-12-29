import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_sheets.dart';

/// Draws how sheets and blocks lie, the same on the screen and on paper.

/// Where a point of the thing drawn, in mm, comes on the canvas.
typedef PlaceAt = Offset Function(double u, double v);

class LayoutInk {
  const LayoutInk(
      {required this.line,
      required this.fill,
      required this.panel,
      required this.ink});
  final Color line;
  final Color fill;
  final Color panel;
  final Color ink;
}

/// A slope with every sheet on it, those to trim hatched, each under the
/// number it is ordered and carried by.
void paintFace(Canvas c, FaceSheets f, PlaceAt map, LayoutInk ink) {
  final outline = Path();
  for (final p in f.face.pieces) {
    outline.addPolygon([for (final q in p) map(q.u, q.v)], true);
  }
  Rect at(RoofSheet s) =>
      Rect.fromPoints(map(s.u, s.v), map(s.u + s.width, s.v + s.length));
  c
    ..drawPath(outline, Paint()..color = ink.fill)
    ..save()
    ..clipPath(outline);
  for (final s in f.sheets) {
    if (s.cut) hatch(c, at(s), ink.line);
    c.drawRect(
        at(s),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = ink.line);
  }
  c.restore();
  for (final h in f.face.holes) {
    c.drawPath(Path()..addPolygon([for (final q in h) map(q.u, q.v)], true),
        Paint()..color = ink.panel);
  }
  c.drawPath(
      outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = ink.ink);
  // Numbers only where they can be read.
  for (final s in f.sheets) {
    final r = at(s);
    if (r.width < 16 || r.height < 14) continue;
    writeAt(c, '${s.number}', r.center, ink.ink);
  }
}

/// A wall course by course, the cut blocks hatched.
void paintLaidWall(
    Canvas c, WallLayout lay, PlaceAt map, double scale, LayoutInk ink) {
  final edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.min(1, scale * 40)
    ..color = ink.line;
  for (final course in lay.courses) {
    for (final b in course.blocks) {
      final r = Rect.fromPoints(
          map(b.u, course.z), map(b.u + b.length, course.z + course.height));
      c.drawRect(r, Paint()..color = ink.fill);
      if (!b.whole) hatch(c, r, ink.line);
      c.drawRect(r, edge);
    }
  }
}

void hatch(Canvas c, Rect r, Color color) {
  final p = Paint()
    ..color = color
    ..strokeWidth = 1;
  c
    ..save()
    ..clipRect(r);
  for (var x = r.left - r.height; x < r.right; x += 6) {
    c.drawLine(Offset(x, r.bottom), Offset(x + r.height, r.top), p);
  }
  c.restore();
}

void writeAt(Canvas c, String text, Offset at, Color color, [TextScaler? s]) {
  final p = TextPainter(
      text: TextSpan(
          text: text,
          style: TextStyle(
              fontFamily: fontBody,
              fontFamilyFallback: bodyFallback,
              fontSize: 11,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()])),
      textScaler: s ?? TextScaler.noScaling,
      textDirection: TextDirection.ltr)
    ..layout();
  p
    ..paint(c, at - Offset(p.width / 2, p.height / 2))
    ..dispose();
}
