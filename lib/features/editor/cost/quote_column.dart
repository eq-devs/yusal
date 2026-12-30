import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/engine/render3d/scene_column.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/shared/motion/motion.dart';

/// What a part of the house comes to, said beside it.
class HouseLabel {
  const HouseLabel(
      {required this.id,
      required this.name,
      required this.value,
      this.amount = 0,
      this.place,
      this.on = false,
      this.faint = false,
      this.less = false,
      this.warn = false,
      this.onTap});
  final String id;
  final String name;
  final String value;

  /// What it adds to the one that stands for the rest, when it is folded
  /// into it.
  final double amount;

  /// The place on the house it is of; without one it only counts to the rest.
  final Offset? Function(SceneShot shot)? place;
  final bool on;
  final bool faint;
  final bool less;
  final bool warn;
  final VoidCallback? onTap;
}

/// How wide the column beside a house in [width] is, and how large its words.
({double width, TextScaler scaler}) quoteColumn(
    BuildContext context, double width) {
  final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
  final wide = math.min(126 * scaler.scale(1), width * 0.4);
  return (width: wide, scaler: scaler);
}

/// The names and prices in a column at the end of the house, each joined to
/// its part by a line. What there is no room for is said in one sum.
class QuoteColumn extends StatelessWidget {
  const QuoteColumn(
      {super.key,
      required this.shot,
      required this.labels,
      required this.width,
      required this.scaler,
      this.restName,
      this.restValue,
      this.onRest,
      this.hidden = false});
  final SceneShot shot;

  /// The ones that matter most first.
  final List<HouseLabel> labels;
  final double width;
  final TextScaler scaler;

  /// How the rest is said; null when every label must stand.
  final String? restName;
  final String Function(double amount)? restValue;
  final VoidCallback? onRest;

  /// The house has been made small for the rows.
  final bool hidden;

  static const _tall = 44.0;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final base = DefaultTextStyle.of(context).style;
    final name = base.copyWith(
        fontSize: 13, height: 1.2, letterSpacing: 0, color: t.muted);
    final value = base.copyWith(
        fontSize: 16,
        height: 1.2,
        letterSpacing: 0,
        fontWeight: FontWeight.w600,
        color: t.ink,
        fontFeatures: quoteFigures);
    final wide = width - 22;
    // A long word is set smaller rather than broken.
    TextStyle named(String text) {
      var widest = 0.0;
      for (final word in text.split(RegExp(r'\s+'))) {
        final p = TextPainter(
            text: TextSpan(text: word, style: name),
            textDirection: Directionality.of(context),
            textScaler: scaler)
          ..layout();
        widest = math.max(widest, p.width);
        p.dispose();
      }
      return widest <= wide
          ? name
          : name.copyWith(fontSize: 13 * math.max(0.7, (wide - 1) / widest));
    }

    double high(HouseLabel l) {
      double of(String text, TextStyle s, int lines) {
        final p = TextPainter(
            text: TextSpan(text: text, style: s),
            textDirection: Directionality.of(context),
            textScaler: scaler,
            maxLines: lines)
          ..layout(maxWidth: wide);
        final h = p.height;
        p.dispose();
        return h;
      }

      return math.max(
          _tall, of(l.name, named(l.name), 2) + of(l.value, value, 1) + 4);
    }

    final placed = <(HouseLabel, Offset, double)>[];
    var rest = 0.0;
    for (final l in labels) {
      final at = l.place?.call(shot);
      if (at == null) {
        rest += l.amount;
      } else {
        placed.add((l, at, high(l)));
      }
    }
    final room = shot.size.height - 4;
    final needsRest = restName != null && rest >= 0.5;
    final folds = HouseLabel(id: 'rest', name: restName ?? '', value: '0');
    final restHigh = high(folds) + 6;
    final fits = columnFits([for (final p in placed) p.$3],
        room - (needsRest ? restHigh : 0), needsRest ? 0 : restHigh);
    // One alone is no rest: it would take the same room as itself.
    for (final p in placed.skip(fits)) {
      rest += p.$1.amount;
    }
    final shown = placed.take(fits).toList();
    final folded = restName != null && rest >= 0.5;
    final x = shot.size.width - width;
    final tops = seatColumn(
        [for (final (_, at, h) in shown) (anchor: at, height: h)],
        x,
        room - (folded ? restHigh : 0));

    Widget label(HouseLabel l, double h) {
      final ink = l.on
          ? quoteAccent(t)
          : l.warn
              ? t.warnText
              : l.less
                  ? t.ok
                  : l.faint
                      ? t.muted
                      : t.ink;
      return Semantics(
          button: l.onTap != null,
          selected: l.on ? true : null,
          label: '${l.name}: ${l.value}',
          excludeSemantics: true,
          child: GestureDetector(
              key: ValueKey('house-label-${l.id}'),
              behavior: HitTestBehavior.opaque,
              onTap: l.onTap == null
                  ? null
                  : () {
                      Haptic.tick();
                      l.onTap!();
                    },
              child: SizedBox(
                  height: h,
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textScaler: scaler,
                            style: named(l.name)
                                .copyWith(color: l.on ? quoteAccent(t) : null)),
                        FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(l.value,
                                maxLines: 1,
                                textScaler: scaler,
                                style: value.copyWith(color: ink))),
                      ]))));
    }

    return IgnorePointer(
        ignoring: hidden,
        child: ExcludeSemantics(
            excluding: hidden,
            child: AnimatedOpacity(
                opacity: hidden ? 0 : 1,
                duration: Motion.reduced(context) ? Duration.zero : Motion.fast,
                child: Stack(children: [
                  Positioned.fill(
                      child: IgnorePointer(
                          child: CustomPaint(
                              painter: _Leaders([
                    for (final (i, (l, at, h)) in shown.indexed)
                      (
                        at,
                        Offset(x + 6, tops[i] + h / 2),
                        l.on
                            ? quoteAccent(t)
                            : t.ink.withValues(alpha: l.faint ? 0.25 : 0.6)
                      )
                  ], t.bg)))),
                  for (final (i, (l, _, h)) in shown.indexed)
                    Positioned(
                        left: x + 10,
                        top: tops[i],
                        width: wide,
                        height: h,
                        child: label(l, h)),
                  if (folded)
                    Positioned(
                        left: x + 10,
                        bottom: 4,
                        width: wide,
                        height: restHigh - 6,
                        child: label(
                            HouseLabel(
                                id: 'rest',
                                name: restName!,
                                value: restValue!(rest),
                                faint: true,
                                onTap: onRest),
                            restHigh - 6)),
                ]))));
  }
}

class _Leaders extends CustomPainter {
  _Leaders(this.lines, this.halo);
  final List<(Offset, Offset, Color)> lines;
  final Color halo;

  @override
  void paint(Canvas canvas, Size size) {
    final under = Paint()
      ..color = halo.withValues(alpha: 0.7)
      ..strokeWidth = 3;
    final over = Paint()..strokeWidth = 1.2;
    for (final (from, to, color) in lines) {
      over.color = color;
      canvas
        ..drawLine(from, to, under)
        ..drawCircle(from, 4, under)
        ..drawLine(from, to, over)
        ..drawCircle(from, 2.5, over);
    }
  }

  @override
  bool shouldRepaint(_Leaders old) => true;
}

/// The handle that takes the house apart: up and it opens, down and it
/// closes. A tap goes all the way.
class QuotePull extends StatelessWidget {
  const QuotePull(
      {super.key,
      required this.open,
      required this.label,
      required this.onPull,
      required this.onEnd,
      required this.onTap});
  final double open;
  final String label;
  final ValueChanged<double> onPull;
  final VoidCallback onEnd;
  final VoidCallback onTap;
  static const size = Size(44, 148);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    const run = 104.0;
    return Semantics(
        slider: true,
        label: label,
        value: '${(open * 100).round()}%',
        increasedValue: '100%',
        decreasedValue: '0%',
        onIncrease: () {
          onPull(1);
          onEnd();
        },
        onDecrease: () {
          onPull(0);
          onEnd();
        },
        onTap: onTap,
        child: ExcludeSemantics(
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  Haptic.tick();
                  onTap();
                },
                onVerticalDragUpdate: (d) =>
                    onPull((open - d.delta.dy / run).clamp(0.0, 1.0)),
                onVerticalDragEnd: (_) => onEnd(),
                onVerticalDragCancel: onEnd,
                child: SizedBox.fromSize(
                    size: size,
                    child: Stack(alignment: Alignment.center, children: [
                      Container(
                          width: 4,
                          height: run + 24,
                          decoration: BoxDecoration(
                              color: Tokens.mix(t.ink, 0.16, t.bg),
                              borderRadius: BorderRadius.circular(2))),
                      Align(
                          alignment: Alignment(0, 1 - 2 * open),
                          child: Container(
                              width: 28,
                              height: 36,
                              decoration: BoxDecoration(
                                  color: t.panel,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: t.line),
                                  boxShadow: const [
                                    BoxShadow(
                                        color: Color(0x29000000),
                                        blurRadius: 6,
                                        offset: Offset(0, 2))
                                  ]),
                              child: CustomPaint(painter: _Grip(t.ink)))),
                    ])))));
  }
}

/// An arrow each way.
class _Grip extends CustomPainter {
  _Grip(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = ink
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final c = size.center(Offset.zero);
    for (final way in [-1.0, 1.0]) {
      canvas.drawPath(
          Path()
            ..moveTo(c.dx - 4, c.dy + way * 4)
            ..lineTo(c.dx, c.dy + way * 8)
            ..lineTo(c.dx + 4, c.dy + way * 4),
          p);
    }
  }

  @override
  bool shouldRepaint(_Grip old) => old.ink != ink;
}
