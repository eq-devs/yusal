import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/render3d/scene_callouts.dart';
import 'package:yusal/features/editor/engine/render3d/scene_marks.dart';

/// The lines over the 3D view: label leaders and the strokes of a close-up.
void main() {
  const size = Size(200, 100);
  const a = Offset(20, 50);
  const b = Offset(120, 50);

  test('a size line has a tick across each end, a joint has none', () {
    expect(
        (Canvas c) => StudyStrokePainter(
                const [(StudyLine.dimension, a, b)], const Color(0xff112233))
            .paint(c, size),
        paints
          ..line(p1: a, p2: b, color: const Color(0xff112233))
          ..line(p1: const Offset(20, 45), p2: const Offset(20, 55))
          ..line(p1: const Offset(120, 45), p2: const Offset(120, 55)));
    expect(
        (Canvas c) =>
            StudyStrokePainter(const [(StudyLine.joint, a, b)], Colors.black)
                .paint(c, size),
        paintsExactlyCountTimes(#drawLine, 1));
  });

  test('a leader is drawn on its halo, in the colour of its part', () {
    expect(
        (Canvas c) =>
            TagLeaderPainter(const [(a, b, Color(0xffC2771A))], Colors.white)
                .paint(c, size),
        paints
          ..line(p1: a, p2: b, strokeWidth: 3.5)
          ..circle(radius: 4.5)
          ..line(p1: a, p2: b, color: const Color(0xffC2771A))
          ..circle(radius: 3, color: const Color(0xffC2771A)));
  });

  test('both repaint only when their lines or colours change', () {
    TagLeaderPainter leader(Color halo) =>
        TagLeaderPainter([(a, b, Colors.red)], halo);
    expect(leader(Colors.white).shouldRepaint(leader(Colors.white)), isFalse);
    expect(leader(Colors.white).shouldRepaint(leader(Colors.black)), isTrue);
    StudyStrokePainter stroke(StudyLine kind) =>
        StudyStrokePainter([(kind, a, b)], Colors.black);
    expect(stroke(StudyLine.bar).shouldRepaint(stroke(StudyLine.bar)), isFalse);
    expect(stroke(StudyLine.bar).shouldRepaint(stroke(StudyLine.edge)), isTrue);
  });
}
