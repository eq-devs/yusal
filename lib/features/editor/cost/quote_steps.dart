import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';

/// How a number came about, one step under another, each with a small
/// picture of what is done in it.
enum StepKind { drawn, spare, packs, price }

/// What a product looks like in the pictures.
enum GoodForm { bar, bag, roll, sheet, block, pour, piece }

GoodForm goodForm(String key, String unit, String pack) {
  if (key.startsWith('block') || key == 'brick' || key == 'fireBrick') {
    return GoodForm.block;
  }
  if (key.startsWith('rebar') || pack == 'bar') return GoodForm.bar;
  return switch (pack) {
    'bag' => GoodForm.bag,
    'roll' || 'coil' => GoodForm.roll,
    'sheet' => GoodForm.sheet,
    _ => switch (unit) {
        'm2' => GoodForm.sheet,
        'm3' => GoodForm.pour,
        'm' => GoodForm.bar,
        'kg' => GoodForm.bag,
        _ => GoodForm.piece,
      },
  };
}

class QuoteStep extends StatelessWidget {
  const QuoteStep(
      {super.key,
      required this.kind,
      required this.form,
      required this.name,
      required this.value,
      this.note = '',
      this.strong = false,
      this.warn = false,
      this.trailing,
      this.onTap});
  final StepKind kind;
  final GoodForm form;
  final String name;
  final String value;
  final String note;
  final bool strong;
  final bool warn;
  final IconData? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return MergeSemantics(
        child: Semantics(
            button: onTap != null,
            child: InkWell(
                onTap: onTap,
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      ExcludeSemantics(
                          child: CustomPaint(
                              size: const Size(56, 44),
                              painter: _StepPicture(
                                  kind, form, t.ink, quoteAccent(t), t.bg))),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 12,
                              children: [
                            Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(name,
                                      style: TextStyle(
                                          fontSize: 15,
                                          height: 1.25,
                                          color: t.ink)),
                                  if (note.isNotEmpty)
                                    Text(note,
                                        style: TextStyle(
                                            fontSize: 13,
                                            height: 1.3,
                                            color: t.muted,
                                            fontFeatures: quoteFigures)),
                                ]),
                            Text(value,
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: strong
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: warn ? t.warnText : t.ink,
                                    fontFeatures: quoteFigures)),
                          ])),
                      if (trailing != null) ...[
                        const SizedBox(width: 10),
                        Icon(trailing, size: 16, color: t.muted),
                      ],
                    ])))));
  }
}

class _StepPicture extends CustomPainter {
  _StepPicture(this.kind, this.form, this.ink, this.accent, this.page);
  final StepKind kind;
  final GoodForm form;
  final Color ink;
  final Color accent;
  final Color page;

  late final _line = Paint()
    ..color = ink.withValues(alpha: 0.7)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  late final _hot = Paint()
    ..color = accent
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.2
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  Paint _fill(Color c, double a) => Paint()..color = Color.lerp(page, c, a)!;

  /// One of it in [r].
  void _one(Canvas canvas, Rect r, Paint edge, Paint fill) {
    switch (form) {
      case GoodForm.bar:
        canvas.drawLine(r.centerLeft, r.centerRight, edge);
        for (var x = r.left + 4; x < r.right - 1; x += 5) {
          canvas.drawLine(
              Offset(x, r.center.dy - 2), Offset(x + 2, r.center.dy + 2), edge);
        }
      case GoodForm.bag:
        final b = RRect.fromRectAndRadius(r, const Radius.circular(5));
        canvas
          ..drawRRect(b, fill)
          ..drawRRect(b, edge)
          ..drawLine(Offset(r.left + 5, r.top + 4),
              Offset(r.right - 5, r.top + 4), edge);
      case GoodForm.roll:
        final c = r.center;
        final d = r.shortestSide / 2;
        canvas
          ..drawCircle(c, d, fill)
          ..drawCircle(c, d, edge)
          ..drawCircle(c, d * 0.4, edge);
      case GoodForm.sheet:
        final path = Path()
          ..moveTo(r.left + r.width * 0.25, r.top)
          ..lineTo(r.right, r.top)
          ..lineTo(r.right - r.width * 0.25, r.bottom)
          ..lineTo(r.left, r.bottom)
          ..close();
        canvas
          ..drawPath(path, fill)
          ..drawPath(path, edge);
      case GoodForm.block || GoodForm.piece:
        canvas
          ..drawRect(r, fill)
          ..drawRect(r, edge);
      case GoodForm.pour:
        final s = math.min(r.width, r.height) * 0.3;
        final front = Rect.fromLTRB(r.left, r.top + s, r.right - s, r.bottom);
        final top = Path()
          ..moveTo(front.left, front.top)
          ..lineTo(front.left + s, r.top)
          ..lineTo(r.right, r.top)
          ..lineTo(r.right, r.bottom - s)
          ..lineTo(front.right, r.bottom)
          ..lineTo(front.right, front.top);
        canvas
          ..drawPath(top, fill)
          ..drawRect(front, fill)
          ..drawRect(front, edge)
          ..drawPath(top, edge)
          ..drawLine(front.topRight, r.topRight, edge);
    }
  }

  Size get _size => switch (form) {
        GoodForm.bar => const Size(44, 6),
        GoodForm.bag => const Size(18, 24),
        GoodForm.roll => const Size(20, 20),
        GoodForm.sheet => const Size(34, 11),
        GoodForm.block => const Size(18, 10),
        GoodForm.pour => const Size(24, 24),
        GoodForm.piece => const Size(20, 24),
      };

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final soft = _fill(ink, 0.08);
    switch (kind) {
      case StepKind.drawn:
        // The plan of a house with its sizes.
        final plan =
            Rect.fromCenter(center: c.translate(3, -3), width: 38, height: 26);
        canvas
          ..drawRect(plan, soft)
          ..drawRect(plan, _hot)
          ..drawLine(plan.topCenter.translate(4, 0),
              plan.bottomCenter.translate(4, 0), _line)
          ..drawLine(plan.bottomLeft.translate(0, 8),
              plan.bottomRight.translate(0, 8), _line);
        for (final x in [plan.left, plan.right]) {
          canvas.drawLine(
              Offset(x, plan.bottom + 5), Offset(x, plan.bottom + 11), _line);
        }
      case StepKind.spare:
        // One whole, and the piece that is cut away.
        final s = _size;
        final whole = Rect.fromCenter(
            center: c.translate(-6, 0), width: s.width, height: s.height);
        if (form == GoodForm.bar) {
          final (a, b) = (whole.centerLeft, whole.centerRight);
          canvas
            ..drawLine(a.translate(4, 0), b.translate(-8, 0), _line)
            ..drawLine(b, b.translate(9, 0), _hot);
        } else {
          _one(canvas, whole, _line, soft);
          _one(
              canvas,
              Rect.fromLTWH(whole.right + 5, whole.bottom - s.height * 0.5,
                  s.width * 0.5, s.height * 0.5),
              _hot,
              soft);
        }
      case StepKind.packs:
        final s = _size;
        final flat = form == GoodForm.bar ||
            form == GoodForm.sheet ||
            form == GoodForm.block;
        for (var i = 0; i < 3; i++) {
          final o = flat
              ? Offset(form == GoodForm.block ? (i - 1) * 9 : 0, (1 - i) * 11)
              : Offset((i - 1) * (s.width * 0.8), 0);
          _one(
              canvas,
              Rect.fromCenter(center: c + o, width: s.width, height: s.height),
              _line,
              soft);
        }
      case StepKind.price:
        final tag = Path()
          ..moveTo(c.dx - 18, c.dy)
          ..lineTo(c.dx - 8, c.dy - 12)
          ..lineTo(c.dx + 18, c.dy - 12)
          ..lineTo(c.dx + 18, c.dy + 12)
          ..lineTo(c.dx - 8, c.dy + 12)
          ..close();
        canvas
          ..drawPath(tag, soft)
          ..drawPath(tag, _line)
          ..drawCircle(Offset(c.dx - 8, c.dy), 2.2, _hot)
          ..drawLine(Offset(c.dx, c.dy - 3), Offset(c.dx + 12, c.dy - 3), _line)
          ..drawLine(Offset(c.dx, c.dy + 3), Offset(c.dx + 8, c.dy + 3), _line);
    }
  }

  @override
  bool shouldRepaint(_StepPicture old) =>
      old.kind != kind ||
      old.form != form ||
      old.ink != ink ||
      old.page != page;
}
