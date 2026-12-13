import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// What the three marks inside the assistant's house say.
enum AssistantState { rest, listening, thinking }

/// The assistant's own mark: a speech bubble with a roof, drawn in the
/// same round 2-in-24 line as the app's icons. Three dots at rest; while
/// it listens they stand up into bars that follow the voice ([level], 0
/// to 1); while it thinks they light in turn ([phase], looping 0 to 1).
/// One shape through all three, so the button never changes place or
/// weight, only what is inside it.
class AssistantMark extends StatelessWidget {
  const AssistantMark(
      {super.key,
      required this.color,
      this.size = 24,
      this.state = AssistantState.rest,
      this.level,
      this.phase});
  final Color color;
  final double size;
  final AssistantState state;
  final Animation<double>? level;
  final Animation<double>? phase;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size),
      painter: _MarkPainter(color, state, level, phase));
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color, this.state, this.level, this.phase)
      : super(repaint: Listenable.merge([level, phase]));
  final Color color;
  final AssistantState state;
  final Animation<double>? level;
  final Animation<double>? phase;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a 28 grid.
    canvas.scale(size.width / 28);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // The roof, the walls, and the bubble's tail at the lower left.
    canvas.drawPath(
        Path()
          ..moveTo(5, 13)
          ..lineTo(14, 4.5)
          ..lineTo(23, 13)
          ..lineTo(23, 19.5)
          ..arcToPoint(const Offset(20, 22.5), radius: const Radius.circular(3))
          ..lineTo(13.5, 22.5)
          ..lineTo(9.5, 25.5)
          ..lineTo(9.5, 22.5)
          ..lineTo(8, 22.5)
          ..arcToPoint(const Offset(5, 19.5), radius: const Radius.circular(3))
          ..close(),
        line);
    const xs = [10.0, 14.0, 18.0];
    const y = 16.5;
    switch (state) {
      case AssistantState.rest:
        final dot = Paint()..color = color;
        for (final x in xs) {
          canvas.drawCircle(Offset(x, y), 1.3, dot);
        }
      case AssistantState.listening:
        final v = level?.value ?? 0;
        // The middle bar leads; the outer two follow at two thirds.
        const share = [0.66, 1.0, 0.66];
        for (final (i, x) in xs.indexed) {
          final h = 1.2 + 2.6 * share[i] * (0.35 + 0.65 * v);
          canvas.drawLine(Offset(x, y - h), Offset(x, y + h), line);
        }
      case AssistantState.thinking:
        final p = phase?.value ?? 0;
        for (final (i, x) in xs.indexed) {
          // One dot after another, round and round.
          final a = 0.5 + 0.5 * math.cos(2 * math.pi * (p * 3 - i / 3));
          canvas.drawCircle(
              Offset(x, y - 1.2 * a),
              1.3,
              Paint()..color = color.withValues(alpha: 0.3 + 0.7 * a));
        }
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.color != color || old.state != state;
}
