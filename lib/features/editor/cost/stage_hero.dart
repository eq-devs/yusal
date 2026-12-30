import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/engine/render3d/scene_marks.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/service/haptics/haptic.dart';

/// What is said of a part of the house beside it, in a corner of the
/// picture, joined to the part by a line.
class HeroNote {
  const HeroNote(this.corner, this.text, {this.more = '', this.place, this.at});

  /// One of the four corners.
  final Alignment corner;
  final String text;
  final String more;

  /// The part, in the 3D view or, in a picture, where it is on it.
  final Offset? Function(SceneShot shot)? place;
  final Offset? at;
}

/// The notes over a picture of [size], in the room of [over] kept free above
/// and under it.
class HeroNotes extends StatelessWidget {
  const HeroNotes(
      {super.key, required this.notes, required this.points, this.over = 0});
  final List<HeroNote> notes;
  final List<Offset?> points;
  final double over;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    final base = DefaultTextStyle.of(context).style;
    return IgnorePointer(
        child: CustomPaint(
            size: Size.infinite,
            painter: _Notes(notes, points, k, scaler, base, over)));
  }
}

class _Notes extends CustomPainter {
  _Notes(this.notes, this.points, this.look, this.scaler, this.base, this.over);
  final List<HeroNote> notes;
  final List<Offset?> points;
  final StageLook look;
  final TextScaler scaler;
  final TextStyle base;
  final double over;

  @override
  void paint(Canvas canvas, Size size) {
    const side = 20.0;
    final line = Paint()
      ..color = look.ink
      ..strokeWidth = 1.2;
    for (final (i, n) in notes.indexed) {
      final right = n.corner.x > 0;
      final low = n.corner.y > 0;
      // Two beside each other share the width.
      final shared = notes.any((o) =>
          !identical(o, n) &&
          o.corner.y == n.corner.y &&
          o.corner.x != n.corner.x);
      final wide = math.max(40.0,
          shared ? size.width / 2 - side - 2 : size.width - 2 * side);
      final name = TextStyle(
          fontSize: 16,
          height: 1.2,
          fontWeight: FontWeight.w700,
          color: look.ink);
      final words = TextPainter(
          text: TextSpan(style: base, children: [
            TextSpan(
                text: n.text,
                style: name.copyWith(
                    fontSize:
                        16 * wordFit(n.text, base.merge(name), scaler, wide))),
            if (n.more.isNotEmpty)
              TextSpan(
                  text: '\n${n.more}',
                  style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      color: look.soft,
                      fontFeatures: stageFigures)),
          ]),
          textAlign: right ? TextAlign.right : TextAlign.left,
          textScaler: scaler,
          textDirection: TextDirection.ltr)
        ..layout(maxWidth: wide);
      final box = Offset(right ? size.width - side - words.width : side,
              low ? size.height + over - words.height : -over) &
          words.size;
      if (points[i] case final p?) {
        final to = Offset(
            p.dx.clamp(box.left + 6, math.max(box.left + 6, box.right - 6)),
            low ? box.top - 3 : box.bottom + 3);
        if (low ? p.dy < to.dy - 8 : p.dy > to.dy + 8) {
          canvas
            ..drawLine(p, to, line)
            ..drawCircle(p, 5, Paint()..color = look.bg)
            ..drawCircle(p, 3.5, Paint()..color = look.ink);
        }
      }
      words.paint(canvas, box.topLeft);
    }
  }

  @override
  bool shouldRepaint(_Notes old) => true;
}

/// The numbers of the stages, each on what it builds.
class StagePoints extends StatelessWidget {
  const StagePoints(
      {super.key,
      required this.stops,
      required this.points,
      required this.size,
      required this.onTap});
  final List<({int number, String name, String id})> stops;
  final List<Offset?> points;
  final Size size;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final seen = [
      for (final (i, p) in points.indexed)
        if (p != null) i
    ];
    final boxes = placeMarks([for (final i in seen) points[i]!],
        [for (final _ in seen) const Size(38, 38)], size,
        gap: 0);
    return Stack(children: [
      for (final (n, i) in seen.indexed)
        if (boxes[n] case final box?)
          Positioned.fromRect(
              rect: box.inflate(3),
              child: Semantics(
                  button: true,
                  label: '${stops[i].number}. ${stops[i].name}',
                  excludeSemantics: true,
                  child: GestureDetector(
                      key: ValueKey('house-stage-${stops[i].id}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        Haptic.tick();
                        onTap(stops[i].id);
                      },
                      child: Center(
                          child: Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                  color: StageLook.point,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                        color: StageLook.point
                                            .withValues(alpha: 0.28),
                                        spreadRadius: 4)
                                  ]),
                              child: Text('${stops[i].number}',
                                  textScaler: TextScaler.noScaling,
                                  style: const TextStyle(
                                      fontSize: 14,
                                      height: 1,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xff1b0e05)))))))),
    ]);
  }
}
