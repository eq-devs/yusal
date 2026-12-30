import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// Drawings on the price pages, each to scale from the design's own sizes.

const _steel = Color(0xffe98246);
const _steelDark = Color(0xffb95a29);

/// A strip of the foundation cut through: its concrete, the stirrup and the
/// bars, with its two sizes in millimetres.
class StripSection extends StatelessWidget {
  const StripSection(
      {super.key,
      required this.width,
      required this.height,
      required this.cushion,
      required this.cover,
      required this.top,
      required this.bottom,
      required this.dia,
      required this.tallest});
  final int width;
  final int height;
  final int cushion;
  final int cover;
  final int top;
  final int bottom;
  final int dia;

  /// The tallest of those drawn beside each other: one scale for all.
  final int tallest;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
      child: SizedBox(
          height: 226,
          width: double.infinity,
          child: CustomPaint(
              painter: _Strip(this, StageLook.of(context).ink,
                  MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3)))));
}

class _Strip extends CustomPainter {
  const _Strip(this.s, this.ink, this.scaler);
  final StripSection s;
  final Color ink;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    final bed = math.min(s.cushion, 400);
    final k = math.min((size.height - 30) / (s.tallest + bed),
        (size.width - 56) / (s.width + 200));
    final (w, h) = (s.width * k, s.height * k);
    final ground = size.height - bed * k;
    final x = (size.width - w) / 2 - 14;
    final y = ground - h;
    canvas
      ..drawRect(Rect.fromLTWH(x - 100 * k, ground, w + 200 * k, bed * k),
          Paint()..color = const Color(0xffc4a97e))
      ..drawRect(
          Rect.fromLTWH(x, y, w, h), Paint()..color = const Color(0xffa9aba6));
    final c = s.cover * k;
    final cage = Rect.fromLTWH(x + c, y + c, w - 2 * c, h - 2 * c);
    canvas.drawRRect(
        RRect.fromRectAndRadius(cage, const Radius.circular(3)),
        Paint()
          ..color = const Color(0xff8a3f1c)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    final r = math.max(2.5, s.dia * k * 0.75);
    void bars(int n, double at) {
      for (var i = 0; i < n; i++) {
        final from = cage.left + r + 1;
        final to = cage.right - r - 1;
        canvas.drawCircle(
            Offset(n == 1 ? cage.center.dx : from + (to - from) * i / (n - 1),
                at),
            r,
            Paint()..color = const Color(0xfff08a4b));
      }
    }

    bars(s.top, cage.top + r + 1);
    bars(s.bottom, cage.bottom - r - 1);
    final line = Paint()
      ..color = ink
      ..strokeWidth = 1;
    canvas
      ..drawLine(Offset(x, y - 9), Offset(x + w, y - 9), line)
      ..drawLine(Offset(x, y - 13), Offset(x, y - 5), line)
      ..drawLine(Offset(x + w, y - 13), Offset(x + w, y - 5), line)
      ..drawLine(Offset(x + w + 10, y), Offset(x + w + 10, y + h), line)
      ..drawLine(Offset(x + w + 6, y), Offset(x + w + 14, y), line)
      ..drawLine(Offset(x + w + 6, y + h), Offset(x + w + 14, y + h), line);
    TextPainter say(int v) => TextPainter(
        text: TextSpan(
            text: '$v',
            style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 14,
                color: ink,
                fontFeatures: stageFigures)),
        textScaler: scaler,
        textDirection: TextDirection.ltr)
      ..layout();
    final (a, b) = (say(s.width), say(s.height));
    a.paint(canvas, Offset(x + w / 2 - a.width / 2, y - 14 - a.height));
    b.paint(canvas, Offset(x + w + 17, y + h / 2 - b.height / 2));
  }

  @override
  bool shouldRepaint(_Strip old) =>
      old.ink != ink ||
      old.s.width != s.width ||
      old.s.height != s.height ||
      old.s.top != s.top ||
      old.s.bottom != s.bottom ||
      old.s.dia != s.dia ||
      old.s.tallest != s.tallest ||
      old.s.cushion != s.cushion;
}

/// The end of a bar, larger the thicker it is.
class BarEnd extends StatelessWidget {
  const BarEnd(this.dia, {super.key});
  final int dia;

  @override
  Widget build(BuildContext context) {
    final d = (dia * 2.9).clamp(12.0, 46.0);
    return SizedBox(
        height: 46,
        child: Center(
            child: Container(
                width: d,
                height: d,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _steelDark,
                    border: Border.all(color: _steel, width: 2.5)))));
  }
}

/// A piece of timber cut through, [across] pixels for a millimetre.
class TimberEnd extends StatelessWidget {
  const TimberEnd(this.width, this.height, {super.key, this.across = 0.32});
  final int width;
  final int height;
  final double across;

  @override
  Widget build(BuildContext context) => SizedBox(
      height: 92,
      child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
              width: width * across,
              height: height * across,
              decoration: BoxDecoration(
                  color: const Color(0xffd9a766),
                  border:
                      Border.all(color: const Color(0xff7a4a1a), width: 1.5)))));
}

/// A window with the light on behind it, [k] pixels for a millimetre.
class LitWindow extends StatelessWidget {
  const LitWindow(this.width, this.height, this.k, {super.key});
  final int width;
  final int height;
  final double k;

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size(width * k, height * k),
      painter: _Window(width < 800
          ? 1
          : width < 2000
              ? 2
              : 3));
}

class _Window extends CustomPainter {
  const _Window(this.sashes);
  final int sashes;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final frame = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    canvas
      ..drawRect(r, Paint()..color = const Color(0xffffc873))
      ..drawRect(r.deflate(1.5), frame);
    for (var i = 1; i < sashes; i++) {
      final x = size.width * i / sashes;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), frame);
    }
  }

  @override
  bool shouldRepaint(_Window old) => old.sashes != sashes;
}

/// A storey from above with what lies on its floors: tiles where it is wet,
/// boards elsewhere, both at their own size.
class FloorSheet extends StatelessWidget {
  const FloorSheet(
      {super.key,
      required this.floor,
      required this.rooms,
      required this.wet,
      required this.name,
      required this.width,
      required this.depth});
  final DerivedFloor floor;
  final List<Room> rooms;
  final bool Function(Room room) wet;
  final String Function(Room room) name;

  /// Of the house, in millimetres.
  final double width;
  final double depth;

  @override
  Widget build(BuildContext context) => AspectRatio(
      aspectRatio: width / depth,
      child: CustomPaint(
          painter: _Sheet(this,
              MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3))));
}

class _Sheet extends CustomPainter {
  const _Sheet(this.s, this.scaler);
  final FloorSheet s;
  final TextScaler scaler;

  static const _wall = Color(0xff3b2418);
  static const _glass = Color(0xffcfe3ec);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / s.width;
    Rect at(PlanRect r) => Rect.fromLTRB(r.left * k, (s.depth - r.top) * k,
        r.right * k, (s.depth - r.bottom) * k);
    final base = s.floor.base;
    final byId = {for (final r in s.rooms) r.id: r};
    final under = Paint()..color = const Color(0xffd3a878);
    for (final g in base.roomGeometry) {
      final room = byId[g.id];
      final wet = room != null && s.wet(room);
      final seam = Paint()
        ..color = wet ? const Color(0xffc9d2d3) : const Color(0xffb98a58)
        ..strokeWidth = 0.7;
      for (final r in g.clearRects) {
        // A little under the walls, so no gap shows at their feet.
        final box = at(r).inflate(1.5);
        canvas
          ..save()
          ..clipRect(box)
          ..drawRect(
              box, wet ? (Paint()..color = const Color(0xfff4f3ef)) : under);
        if (wet) {
          const step = 600.0;
          for (var x = (r.left / step).floor() * step; x < r.right; x += step) {
            canvas.drawLine(Offset(x * k, box.top), Offset(x * k, box.bottom), seam);
          }
          for (var y = (r.bottom / step).floor() * step; y < r.top; y += step) {
            final v = (s.depth - y) * k;
            canvas.drawLine(Offset(box.left, v), Offset(box.right, v), seam);
          }
        } else {
          // Boards along the room, each row begun a third further on.
          const across = 192.0;
          const long = 1285.0;
          var row = (r.bottom / across).floor();
          for (var y = row * across; y < r.top; y += across, row++) {
            final v = (s.depth - y) * k;
            canvas.drawLine(Offset(box.left, v), Offset(box.right, v), seam);
            final off = (row % 3) * long / 3;
            for (var x = ((r.left - off) / long).floor() * long + off;
                x < r.right;
                x += long) {
              canvas.drawLine(
                  Offset(x * k, v), Offset(x * k, v - across * k), seam);
            }
          }
        }
        canvas.restore();
      }
    }
    final wall = Paint()..color = _wall;
    for (final r in base.wallRects) {
      canvas.drawRect(at(r).inflate(0.3), wall);
    }
    for (final w in base.lowWalls) {
      canvas.drawRect(at(w.rect), Paint()..color = _wall.withValues(alpha: 0.5));
    }
    for (final o in s.floor.openings) {
      final host = o.host;
      if (host == null) continue;
      final i = base.wallSegments.indexWhere((w) => w.ref == host.ref);
      if (i < 0) continue;
      final body = base.wallRects[i];
      final flat = o.axis.dir == AxisDir.H;
      final hole = flat
          ? PlanRect(o.start, body.bottom, o.end, body.top)
          : PlanRect(body.left, o.start, body.right, o.end);
      final window = o.opening.sill > 0;
      canvas.drawRect(at(hole).inflate(0.4),
          Paint()..color = window ? _glass : const Color(0xffd3a878));
    }
    for (final g in base.roomGeometry) {
      final room = byId[g.id];
      if (room == null || g.clearRects.isEmpty) continue;
      final big = g.clearRects.reduce((a, b) => b.area > a.area ? b : a);
      final box = at(big);
      final words = TextPainter(
          text: TextSpan(
              text: s.name(room),
              style: const TextStyle(
                  fontFamily: 'Inter',
                  fontFamilyFallback: ['PingFang SC', 'Noto Sans SC'],
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xff2e170d))),
          textAlign: TextAlign.center,
          textScaler: scaler,
          maxLines: 2,
          textDirection: TextDirection.ltr)
        ..layout(maxWidth: math.max(1, box.width - 6));
      // A name that does not fit its room whole is not written in it.
      if (words.didExceedMaxLines ||
          words.height > box.height - 6 ||
          words.minIntrinsicWidth > box.width - 6) {
        continue;
      }
      final to = box.center - Offset(words.width / 2, words.height / 2);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              (to & words.size).inflate(4), const Radius.circular(6)),
          Paint()
            ..color = (s.wet(room)
                    ? const Color(0xfff4f3ef)
                    : const Color(0xffd3a878))
                .withValues(alpha: 0.86));
      words.paint(canvas, to);
    }
  }

  @override
  bool shouldRepaint(_Sheet old) =>
      !identical(old.s.floor, s.floor) ||
      !identical(old.s.rooms, s.rooms) ||
      old.scaler != scaler;
}
