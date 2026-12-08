import 'package:flutter/material.dart';
import 'package:yusal/features/shared/brand/intro_palette.dart';

/// A surface of the intro, drawn the way the app draws its cards: a flat
/// fill with a hairline edge and, for things that sit above the stage,
/// the app's one resting shadow. No blur, no gloss.
class IntroCard extends StatelessWidget {
  const IntroCard({
    super.key,
    required this.radius,
    required this.child,
    this.elevation = 0,
    this.shape = BoxShape.rectangle,
    this.color,
    this.hairline = true,
  });

  final double radius;
  final Widget child;

  /// Above 0, the card rests on the stage with the app's shadow.
  final double elevation;
  final BoxShape shape;

  /// Fill; the theme's card colour when null.
  final Color? color;
  final bool hairline;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: color ?? IntroPalette.card,
          shape: shape,
          borderRadius: shape == BoxShape.circle
              ? null
              : BorderRadius.all(Radius.circular(radius)),
          border: hairline ? Border.all(color: IntroPalette.line) : null,
          boxShadow: elevation > 0 ? IntroPalette.rest : null,
        ),
        child: child,
      );
}
