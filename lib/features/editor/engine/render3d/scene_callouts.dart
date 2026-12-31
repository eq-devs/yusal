/// The lines drawn over the 3D view: from the labels to their parts, and
/// the joints and sizes of a close-up.
library;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/render3d/scene_marks.dart';
import 'package:yusal/features/editor/engine/render3d/scene_model.dart';

/// The lines from the labels to the parts they are about.
class TagLeaderPainter extends CustomPainter {
  TagLeaderPainter(this.lines, this.halo);
  final List<(Offset, Offset, Color)> lines;
  final Color halo;

  @override
  void paint(Canvas canvas, Size size) {
    final under = Paint()
      ..color = halo.withValues(alpha: 0.8)
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    final over = Paint()
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final (from, to, color) in lines) {
      over.color = color;
      canvas
        ..drawLine(from, to, under)
        ..drawCircle(from, 4.5, under)
        ..drawLine(from, to, over)
        ..drawCircle(from, 3, over);
    }
  }

  @override
  bool shouldRepaint(TagLeaderPainter old) {
    if (old.lines.length != lines.length || old.halo != halo) return true;
    for (var i = 0; i < lines.length; i++) {
      if (old.lines[i] != lines[i]) return true;
    }
    return false;
  }
}

/// The joints, layers and sizes of a close-up.
class StudyStrokePainter extends CustomPainter {
  StudyStrokePainter(this.lines, this.ink);
  final List<(StudyLine, Offset, Offset)> lines;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final joint = Paint()
      ..color = const Color(0x5C2A2018)
      ..strokeWidth = 0.8;
    final edge = Paint()
      ..color = const Color(0xB32A2018)
      ..strokeWidth = 1.2;
    final steel = Paint()
      ..color = Mat.rebar
      ..strokeWidth = 1.4;
    final sizeLine = Paint()
      ..color = ink
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (final (kind, a, b) in lines) {
      switch (kind) {
        case StudyLine.joint:
          canvas.drawLine(a, b, joint);
        case StudyLine.edge:
          canvas.drawLine(a, b, edge);
        case StudyLine.bar:
          canvas.drawLine(a, b, steel);
        case StudyLine.dimension:
          canvas.drawLine(a, b, sizeLine);
          final d = b - a;
          if (d.distance < 1) continue;
          final n = Offset(-d.dy, d.dx) / d.distance * 5;
          canvas
            ..drawLine(a - n, a + n, sizeLine)
            ..drawLine(b - n, b + n, sizeLine);
      }
    }
  }

  @override
  bool shouldRepaint(StudyStrokePainter old) =>
      old.ink != ink || !listEquals(old.lines, lines);
}
