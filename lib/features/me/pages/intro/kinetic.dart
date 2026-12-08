import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';

/// How one glyph of a headline's key word sits at a moment.
@immutable
class GlyphPose {
  const GlyphPose({
    this.dx = 0,
    this.dy = 0,
    this.rotate = 0,
    this.rotateX = 0,
    this.weight = 700,
    this.opacity = 1,
    this.scale = 1,
    this.spacing = 0,
    this.bar,
    this.strike,
  });

  /// Offset in points.
  final double dx;
  final double dy;

  /// Degrees: in the plane, and tipped back about the baseline.
  final double rotate;
  final double rotateX;

  /// Inter's weight axis, 100 to 900.
  final double weight;
  final double opacity;
  final double scale;

  /// Extra room after the glyph, in points.
  final double spacing;

  /// A coloured bar under the glyph, with its opacity (the logo pieces).
  final (Color, double)? bar;

  /// A line struck through the glyph, with how much of it is drawn, from
  /// the left (a word crossed out).
  final (Color, double)? strike;

  static const rest = GlyphPose();
}

TextStyle introHeadlineStyle(double weight) => displayVariable(
        size: IntroDims.headline,
        weight: weight,
        color: IntroPalette.ink,
        height: 1.08)
    .copyWith(letterSpacing: IntroDims.headlineTracking);

/// A headline in three parts, `before`, `key` and `after`, whose key word
/// moves glyph by glyph: the words act out what they say. Each glyph
/// sits in a slot measured at weight 800, so a change of weight never
/// moves the line. Screen readers hear the plain sentence.
///
/// Chinese has no weight axis in Inter: there a weight change becomes a
/// small change of scale and strength instead.
class KineticHeadline extends StatelessWidget {
  const KineticHeadline({
    super.key,
    required this.before,
    required this.word,
    required this.after,
    required this.pose,
    this.cjk = false,
    this.next,
    this.nextPose,
    this.swap = 0,
  });

  final String before;
  final String word;
  final String after;
  final GlyphPose Function(int i, int n) pose;
  final bool cjk;

  /// A word that takes [word]'s place, glyph by glyph: both are laid
  /// over each other while [swap] runs 0 to 1, and the room between
  /// [before] and [after] changes from one width to the other.
  final String? next;
  final GlyphPose Function(int i, int n)? nextPose;
  final double swap;

  static List<String> glyphs(String s) =>
      [for (final r in s.runes) String.fromCharCode(r)];

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final slot = introHeadlineStyle(800);
    List<double> widths(List<String> parts) => [
          for (final g in parts)
            (TextPainter(
                    text: TextSpan(text: g, style: slot),
                    textDirection: TextDirection.ltr,
                    textScaler: scaler)
                  ..layout())
                .width
        ];
    Widget row(String w, GlyphPose Function(int, int) pose) {
      final parts = glyphs(w);
      final n = parts.length;
      final ws = widths(parts);
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          for (var i = 0; i < n; i++)
            _Glyph(text: parts[i], width: ws[i], pose: pose(i, n), cjk: cjk),
        ],
      );
    }

    final other = next;
    final k = swap.clamp(0.0, 1.0);
    late final Widget inner;
    if (other == null || k <= 0) {
      inner = row(word, pose);
    } else if (k >= 1) {
      inner = row(other, nextPose ?? pose);
    } else {
      // Both words over each other, in a slot whose width eases from the
      // old word's to the new one's.
      double sum(String w) => widths(glyphs(w)).fold(0, (a, b) => a + b);
      final probe = TextPainter(
          text: TextSpan(text: '$word$other', style: slot),
          textDirection: TextDirection.ltr,
          textScaler: scaler)
        ..layout();
      final width = sum(word) + (sum(other) - sum(word)) * k;
      inner = SizedBox(
        width: width,
        height: probe.height,
        child: Stack(clipBehavior: Clip.none, children: [
          for (final (w, p) in [(word, pose), (other, nextPose ?? pose)])
            Positioned.fill(
              child: OverflowBox(
                minWidth: 0,
                maxWidth: double.infinity,
                child: row(w, p),
              ),
            ),
        ]),
      );
    }
    final shown = other != null && k >= .5 ? other : word;
    final base = introHeadlineStyle(700);
    return Semantics(
      header: true,
      label: '$before$shown$after',
      child: ExcludeSemantics(
        child: Text.rich(
          key: const Key('intro-headline'),
          TextSpan(style: base, children: [
            TextSpan(text: before),
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: FittedBox(fit: BoxFit.scaleDown, child: inner),
            ),
            TextSpan(text: after),
          ]),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _Glyph extends StatelessWidget {
  const _Glyph(
      {required this.text,
      required this.width,
      required this.pose,
      required this.cjk});
  final String text;
  final double width;
  final GlyphPose pose;
  final bool cjk;

  @override
  Widget build(BuildContext context) {
    final p = pose;
    var weight = p.weight;
    var scale = p.scale;
    var opacity = p.opacity;
    if (cjk) {
      final k = ((weight - 200) / 600).clamp(0.0, 1.0);
      scale *= .94 + .06 * k;
      opacity *= .55 + .45 * k;
      weight = 700;
    }
    final m = Matrix4.identity()
      ..setEntry(3, 2, .002)
      ..translateByDouble(p.dx, p.dy, 0, 1)
      ..rotateZ(p.rotate * math.pi / 180)
      ..rotateX(p.rotateX * math.pi / 180)
      ..scaleByDouble(scale, scale, 1, 1);
    Widget glyph = Text(text,
        textAlign: TextAlign.center,
        softWrap: false,
        overflow: TextOverflow.visible,
        style: introHeadlineStyle(weight));
    if (p.strike case (final color, final a) when a > 0) {
      glyph = Stack(clipBehavior: Clip.none, children: [
        glyph,
        Positioned(
          left: -1.5,
          right: -1.5,
          top: 0,
          bottom: 0,
          child: Align(
            alignment: Alignment(-1, cjk ? 0 : .12),
            child: FractionallySizedBox(
              widthFactor: a.clamp(0.0, 1.0),
              child: SizedBox(
                height: 3,
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: color,
                        borderRadius: const BorderRadius.all(
                            Radius.circular(IntroDims.rBar)))),
              ),
            ),
          ),
        ),
      ]);
    }
    if (p.bar case (final color, final a) when a > 0) {
      glyph = Stack(clipBehavior: Clip.none, children: [
        glyph,
        Positioned(
          left: 1,
          right: 1,
          bottom: -2,
          height: 3,
          child: DecoratedBox(
              decoration: BoxDecoration(
                  color: color.withValues(alpha: a),
                  borderRadius:
                      const BorderRadius.all(Radius.circular(IntroDims.rBar)))),
        ),
      ]);
    }
    return SizedBox(
      width: width + p.spacing,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform(
          transform: m,
          alignment: Alignment.bottomCenter,
          child: glyph,
        ),
      ),
    );
  }
}
