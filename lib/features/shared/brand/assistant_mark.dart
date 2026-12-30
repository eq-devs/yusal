import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/widgets.dart';

/// What the assistant's mark shows.
enum AssistantState { rest, listening, thinking, done, failed }

/// The assistant's mark: a microphone, drawn in the same round 2-in-24
/// line as the app's icons, so anyone sees it is spoken to. It never swaps
/// for another picture; it changes shape. Listening, the microphone's head
/// becomes the middle of five bars that follow the voice ([level], 0 to
/// 1); thinking, the bars sink into three dots that light in turn
/// ([phase], looping 0 to 1); done, a check draws itself; failed, a mark
/// of warning. Every change morphs from what was there.
class AssistantMark extends StatefulWidget {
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
  State<AssistantMark> createState() => _AssistantMarkState();
}

class _AssistantMarkState extends State<AssistantMark>
    with SingleTickerProviderStateMixin {
  late final morph = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 280))
    ..value = 1;
  late List<double> from = _weights(widget.state);
  late List<double> to = from;

  static List<double> _weights(AssistantState s) =>
      [for (final v in AssistantState.values) v == s ? 1.0 : 0.0];

  List<double> get now {
    final t = Curves.easeOutCubic.transform(morph.value);
    return [for (var i = 0; i < to.length; i++) lerpDouble(from[i], to[i], t)!];
  }

  @override
  void didUpdateWidget(AssistantMark old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      from = now;
      to = _weights(widget.state);
      morph.forward(from: 0);
    }
  }

  @override
  void dispose() {
    morph.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(widget.size),
      painter: _MarkPainter(widget.color, this, widget.level, widget.phase));
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color, this.mark, this.level, this.phase)
      : super(repaint: Listenable.merge([mark.morph, level, phase]));
  final Color color;
  final _AssistantMarkState mark;
  final Animation<double>? level;
  final Animation<double>? phase;

  // Five bars across the mark; the dots use the middle three.
  static const _xs = [6.0, 10.0, 14.0, 18.0, 22.0];
  static const _share = [0.42, 0.72, 1.0, 0.72, 0.42];
  static const _mid = 14.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = mark.now;
    final (rest, listen, think, done, failed) = (w[0], w[1], w[2], w[3], w[4]);
    // Drawn on a 28 grid.
    canvas.scale(size.width / 28);
    Paint line(double alpha) => Paint()
      ..color = color.withValues(alpha: color.a * alpha.clamp(0.0, 1.0))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final v = level?.value ?? 0;
    final p = phase?.value ?? 0;
    // How tall bar i stands while listening, as half its height.
    double bar(int i) {
      // A little movement of its own, so quiet speech still looks alive.
      final wobble = 0.5 + 0.5 * math.sin(2 * math.pi * (p * 4 + i * 0.37));
      return 0.6 + 6.6 * _share[i] * (0.12 + 0.88 * v) * (0.8 + 0.2 * wobble);
    }

    // How high dot i rises while thinking, and how bright it is.
    double lit(int i) =>
        0.5 + 0.5 * math.cos(2 * math.pi * (p * 3 - (i - 1) / 3));

    // The microphone's head becomes the middle bar, then the middle dot.
    final body = rest + listen + think;
    if (body > 0.001) {
      final r = rest / body;
      final l = listen / body;
      final k = think / body;
      const cx = _mid;
      final cy = 10.5 * r + _mid * l + (_mid - 1.2 * lit(1)) * k;
      final halfW = 3.5 * r;
      final halfH = 5.5 * r + bar(2) * l;
      final rect =
          Rect.fromLTRB(cx - halfW, cy - halfH, cx + halfW, cy + halfH);
      final paint = line(body * (1 - 0.7 * k * (1 - lit(1))));
      if (halfW < 0.05 && halfH < 0.05) {
        canvas.drawCircle(
            Offset(cx, cy), 1.4, paint..style = PaintingStyle.fill);
      } else if (halfW < 0.05) {
        canvas.drawLine(rect.topCenter, rect.bottomCenter,
            paint..strokeWidth = 2 + 0.8 * k);
      } else {
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                rect, Radius.circular(math.min(halfW, halfH))),
            paint);
      }
    }

    // The microphone's stand, which folds away.
    if (rest > 0.001) {
      final s = line(rest);
      final drop = 3 * (1 - rest);
      canvas
        ..drawArc(Rect.fromCircle(center: Offset(_mid, 12 + drop), radius: 7),
            0, math.pi, false, s)
        ..drawLine(Offset(_mid, 19 + drop), const Offset(_mid, 23.5), s);
    }

    // The bars around the middle one, and the two outer dots.
    for (final i in [0, 1, 3, 4]) {
      final x = _xs[i];
      if (listen > 0.001) {
        final h = bar(i) * listen;
        canvas.drawLine(Offset(x, _mid - h), Offset(x, _mid + h), line(listen));
      }
      if (think > 0.001 && (i == 1 || i == 3)) {
        final a = lit(i);
        final x = i == 1 ? 8.5 : 19.5;
        canvas.drawCircle(
            Offset(x, _mid - 1.2 * a),
            1.4,
            Paint()
              ..color =
                  color.withValues(alpha: color.a * think * (0.3 + 0.7 * a)));
      }
    }

    // A check that draws itself.
    if (done > 0.001) {
      final path = Path()
        ..moveTo(8, 14.5)
        ..lineTo(12.5, 19)
        ..lineTo(20.5, 9.5);
      _trace(canvas, path, done, line(done));
    }

    // A mark of warning.
    if (failed > 0.001) {
      final s = line(failed);
      canvas
        ..drawLine(const Offset(_mid, 7.5), Offset(_mid, 7.5 + 8 * failed), s)
        ..drawCircle(const Offset(_mid, 20.5), 1.4 * failed,
            Paint()..color = color.withValues(alpha: color.a * failed));
    }
  }

  static void _trace(Canvas canvas, Path path, double t, Paint paint) {
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), paint);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.color != color || old.level != level || old.phase != phase;
}
