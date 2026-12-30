import 'package:flutter/widgets.dart';

import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/path_ops.dart';

part 'brand_data.dart';

/// Brand colours from the Üisal "puzzle house" logo book.
abstract final class YusalBrand {
  /// The roof piece: design. Also the app's one accent.
  static const orange = Color(0xffF96A10);

  /// The left wall piece: community.
  static const sand = Color(0xffF2D2B2);

  /// The right wall piece: the builders.
  static const taupe = Color(0xff958276);

  static const cream = Color(0xffF7F3EE);
  static const ink = Color(0xff1E1C19);
}

enum _Piece { top, left, right, word }

/// Below this height the mark switches to the small-size cut, whose wider
/// gaps stay visible on screen.
const double _smallBelow = 32;

/// Three puzzle pieces that lock into a house: design is the roof,
/// the community the left wall and the builders the right wall.
///
/// [color] draws the whole mark in one colour (the logo book's mono
/// version), for places like an unselected tab.
class YusalMark extends StatelessWidget {
  const YusalMark(
      {super.key,
      this.height = 32,
      this.color,
      this.spread = 0,
      this.pulse,
      this.spreads});
  final double height;
  final Color? color;

  /// 0: the pieces locked into a house. 1: pulled apart, each along its
  /// own way out (pull to refresh brings them together).
  final double spread;

  /// 0 to 1 around a loop in which the pieces light up in turn (a reload
  /// running); null: all three at full strength.
  final double? pulse;

  /// The spread of each piece on its own: roof, left wall, right wall.
  /// Overrides [spread] when given.
  final (double, double, double)? spreads;

  @override
  Widget build(BuildContext context) {
    final small = height < _smallBelow;
    return _Brand(small ? _markSmall : _mark, _markSize, height,
        YTokens.of(context).dark, 'Üisal', color,
        spread: spread, pulse: pulse, spreads: spreads);
  }
}

/// The mark and the "Üisal" wordmark side by side (the horizontal lockup).
class YusalLogo extends StatelessWidget {
  const YusalLogo({super.key, this.height = 30});
  final double height;

  @override
  Widget build(BuildContext context) {
    final small = height < _smallBelow;
    return _Brand(small ? _lockupSmall : _lockup, _lockupSize, height,
        YTokens.of(context).dark, 'Üisal', null);
  }
}

/// The mark as a tab icon: sized by the surrounding [IconTheme], in the
/// icon colour when unselected and in its three colours when [selected].
class YusalMarkIcon extends StatelessWidget {
  const YusalMarkIcon({super.key, this.selected = false, this.size});
  final bool selected;
  final double? size;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final s = size ?? theme.size ?? 24;
    final ink = theme.color ?? YusalBrand.ink;
    return Semantics(
        excludeSemantics: true,
        child: SizedBox.square(
            dimension: s,
            child: Center(
                child: YusalMark(
                    height: s * 0.96,
                    color: selected
                        ? null
                        : ink.withValues(
                            alpha: ink.a * (theme.opacity ?? 1))))));
  }
}

class _Brand extends StatelessWidget {
  const _Brand(
      this.parts, this.box, this.height, this.dark, this.label, this.mono,
      {this.spread = 0, this.pulse, this.spreads});
  final double spread;
  final double? pulse;
  final (double, double, double)? spreads;
  final List<(_Piece, List<double>)> parts;
  final Size box;
  final double height;
  final bool dark;
  final String label;
  final Color? mono;

  @override
  Widget build(BuildContext context) => Semantics(
      label: label,
      image: true,
      child: SizedBox(
          width: height * box.width / box.height,
          height: height,
          child: CustomPaint(
              painter: _BrandPainter(parts, box, dark, mono,
                  spread: spread, pulse: pulse, spreads: spreads))));
}

final Map<List<(_Piece, List<double>)>, List<Path>> _paths = {};

class _BrandPainter extends CustomPainter {
  _BrandPainter(this.parts, this.box, this.dark, this.mono,
      {this.spread = 0, this.pulse, this.spreads});
  final double spread;
  final double? pulse;
  final (double, double, double)? spreads;

  double _spreadOf(_Piece p) => switch ((spreads, p)) {
        ((final t, _, _), _Piece.top) => t,
        ((_, final l, _), _Piece.left) => l,
        ((_, _, final r), _Piece.right) => r,
        (null, _) => spread,
        _ => 0,
      };

  /// Which way each piece leaves the house, in the drawing's own units.
  static Offset _way(_Piece p) => switch (p) {
        _Piece.top => const Offset(0, -34),
        _Piece.left => const Offset(-30, 20),
        _Piece.right => const Offset(30, 20),
        _Piece.word => Offset.zero,
      };

  /// A piece's strength at [pulse]: each of the three takes a third of
  /// the loop to swell to full and ease back to a rest of 0.35.
  double _strength(int i) {
    final at = pulse;
    if (at == null) return 1;
    final d = ((at - i / 3) % 1 + 1) % 1;
    final wave = d < 0.5 ? 1 - (d / 0.5) : 0.0;
    return 0.35 + 0.65 * Curves.easeInOut.transform(wave);
  }

  final List<(_Piece, List<double>)> parts;
  final Size box;
  final bool dark;
  final Color? mono;

  // The three pieces keep their colours on light and dark grounds; only
  // the wordmark flips between ink and cream.
  Color _color(_Piece p) =>
      mono ??
      switch (p) {
        _Piece.top => YusalBrand.orange,
        _Piece.left => YusalBrand.sand,
        _Piece.right => YusalBrand.taupe,
        _Piece.word => dark ? YusalBrand.cream : YusalBrand.ink,
      };

  @override
  void paint(Canvas canvas, Size size) {
    final paths =
        _paths[parts] ??= [for (final (_, ops) in parts) pathFromOps(ops)];
    canvas
      ..save()
      ..scale(size.height / box.height);
    for (var i = 0; i < parts.length; i++) {
      final color = _color(parts[i].$1);
      final paint = Paint()
        ..color = color.withValues(alpha: color.a * _strength(i))
        ..isAntiAlias = true;
      final sp = _spreadOf(parts[i].$1);
      if (sp == 0) {
        canvas.drawPath(paths[i], paint);
      } else {
        canvas.drawPath(paths[i].shift(_way(parts[i].$1) * sp), paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BrandPainter old) =>
      old.parts != parts ||
      old.dark != dark ||
      old.mono != mono ||
      old.spread != spread ||
      old.spreads != spreads ||
      old.pulse != pulse;
}
