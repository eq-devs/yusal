import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerHoverEvent;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:motor/motor.dart' as motor;

import 'package:yusal/features/shared/motion/motion_tokens.dart';

/// Effects for a mouse or trackpad pointer (web, desktop, a tablet with a
/// trackpad). A finger never hovers, so on a phone every one of them is
/// inert: [MouseRegion] only reports hover for a mouse-like pointer.
///
/// Rules, on top of those in motion_tokens.dart:
/// 1. A hover effect only answers the pointer; it never carries meaning a
///    touch user would miss. What [HoverReveal] hides stays visible on
///    touch and to screen readers.
/// 2. Nothing follows the pointer further than a few pixels or a few
///    degrees, and nothing trails it.
/// 3. Under reduce motion: no movement, no tilt; a highlight may still
///    show.

/// A main call to action that leans toward a pointer coming near it, as if
/// drawn by a magnet, and springs home when the pointer leaves: at most
/// [reach] px. Use once per screen, on the action that screen is for.
class Magnetic extends StatefulWidget {
  const Magnetic({super.key, required this.child, this.reach = 6});
  final Widget child;
  final double reach;
  @override
  State<Magnetic> createState() => _MagneticState();
}

class _MagneticState extends State<Magnetic> {
  Offset _pull = Offset.zero;

  void _hover(PointerHoverEvent e) => _toward(e.localPosition, 1);

  // A finger on the button draws it too, further than a mouse does: the
  // button leans the way the thumb rests and comes home when it lifts.
  void _touch(PointerEvent e) => _toward(e.localPosition, 1.6);

  void _toward(Offset local, double gain) {
    if (Motion.reduced(context)) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
    final c = box.size.center(Offset.zero);
    // -1..1 across the button on each axis, eased so the edge pulls most.
    final d = Offset(((local.dx - c.dx) / c.dx).clamp(-1.0, 1.0),
        ((local.dy - c.dy) / c.dy).clamp(-1.0, 1.0));
    final next = d * widget.reach * gain;
    if ((next - _pull).distance > 0.5) setState(() => _pull = next);
  }

  void _home([PointerEvent? _]) {
    if (_pull != Offset.zero) setState(() => _pull = Offset.zero);
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
      opaque: false,
      onHover: _hover,
      onExit: (_) => _home(),
      child: Listener(
          onPointerDown: _touch,
          onPointerMove: _touch,
          onPointerUp: _home,
          onPointerCancel: _home,
          child: motor.MotionBuilder<Offset>(
          value: _pull,
          // Out quickly, home with a little overshoot.
          motion: _pull == Offset.zero ? Motion.releaseSpring : Motion.quickSpring,
          converter: const motor.OffsetMotionConverter(),
          child: widget.child,
          builder: (context, o, child) =>
              Transform.translate(offset: o, child: child))));
}

/// Shows [child] only while a mouse is over [area], for secondary controls
/// on a card (its "more" button) that would clutter a grid of cards. With
/// no mouse connected (a phone, a tablet without a trackpad) and to screen
/// readers the child is always there, so nothing is hidden from touch.
class HoverReveal extends StatefulWidget {
  const HoverReveal({super.key, required this.child, required this.area});

  /// The control that appears.
  final Widget child;

  /// What the pointer has to be over: the whole card, built with
  /// [child] placed somewhere inside it.
  final Widget Function(BuildContext context, Widget revealed) area;
  @override
  State<HoverReveal> createState() => _HoverRevealState();
}

class _HoverRevealState extends State<HoverReveal> {
  bool _hover = false;
  bool _focus = false;

  // A mouse plugged in or the first move of one on the web.
  void _devices() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    RendererBinding.instance.mouseTracker.addListener(_devices);
  }

  @override
  void dispose() {
    RendererBinding.instance.mouseTracker.removeListener(_devices);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mouse = RendererBinding.instance.mouseTracker.mouseIsConnected;
    final shown = !mouse || _hover || _focus;
    final revealed = Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (f) => setState(() => _focus = f),
        child: AnimatedOpacity(
            opacity: shown ? 1 : 0,
            duration: Motion.fast,
            curve: Motion.settle,
            // Hidden but still there for a screen reader and the keyboard.
            child: widget.child));
    return MouseRegion(
        opaque: false,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: widget.area(context, revealed));
  }
}

/// A soft light that follows the mouse across [child] (a picture or a
/// drawing), and a click pointer: the card under the pointer is lit where
/// the pointer is. Paints nothing on touch. Clip to the child's shape with
/// [borderRadius].
class Spotlight extends StatefulWidget {
  const Spotlight(
      {super.key,
      required this.child,
      this.borderRadius = BorderRadius.zero,
      this.radius = 220,
      this.strength = 0.22});
  final Widget child;
  final BorderRadius borderRadius;

  /// Radius of the light in logical px.
  final double radius;

  /// White at the light's centre, 0 to 1.
  final double strength;
  @override
  State<Spotlight> createState() => _SpotlightState();
}

class _SpotlightState extends State<Spotlight> {
  // Moves repaint only the light, never rebuild the child.
  final _at = ValueNotifier<Offset?>(null);

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
      opaque: false,
      onHover: (e) => _at.value = e.localPosition,
      onExit: (_) => _at.value = null,
      child: CustomPaint(
          foregroundPainter: _SpotPainter(_at, widget.borderRadius,
              widget.radius, widget.strength),
          child: widget.child));
}

class _SpotPainter extends CustomPainter {
  _SpotPainter(this.at, this.borderRadius, this.radius, this.strength)
      : super(repaint: at);
  final ValueNotifier<Offset?> at;
  final BorderRadius borderRadius;
  final double radius;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final p = at.value;
    if (p == null) return;
    canvas
      ..save()
      ..clipRRect(borderRadius.toRRect(Offset.zero & size))
      ..drawCircle(
          p,
          radius,
          Paint()
            ..blendMode = BlendMode.softLight
            ..shader = RadialGradient(colors: [
              Colors.white.withValues(alpha: strength),
              Colors.white.withValues(alpha: 0),
            ]).createShader(Rect.fromCircle(center: p, radius: radius)))
      ..restore();
  }

  @override
  bool shouldRepaint(_SpotPainter old) =>
      old.borderRadius != borderRadius ||
      old.radius != radius ||
      old.strength != strength;
}

/// A loupe that follows the mouse over a drawing and shows it [zoom] times
/// larger under the pointer, so the sizes on a plan can be read without
/// opening it. The child is painted a second time inside the loupe, so
/// keep it to pictures and plans, not whole pages. On touch it comes up
/// on touch and hold and follows the finger, drawn above it so the finger
/// does not cover what it shows.
class HoverMagnifier extends StatefulWidget {
  const HoverMagnifier(
      {super.key, required this.child, this.zoom = 2.2, this.radius = 72});
  final Widget child;
  final double zoom;
  final double radius;
  @override
  State<HoverMagnifier> createState() => _HoverMagnifierState();
}

class _HoverMagnifierState extends State<HoverMagnifier> {
  Offset? _at;

  /// True while a finger holds the loupe: it is drawn above the finger.
  bool _touch = false;

  @override
  Widget build(BuildContext context) {
    final at = _at;
    return MouseRegion(
        opaque: false,
        cursor: at == null ? MouseCursor.defer : SystemMouseCursors.zoomIn,
        onHover: (e) => setState(() => _at = e.localPosition),
        onExit: (_) => setState(() => _at = null),
        child: GestureDetector(
            onLongPressStart: (d) {
              HapticFeedback.mediumImpact();
              setState(() {
                _touch = true;
                _at = d.localPosition;
              });
            },
            onLongPressMoveUpdate: (d) =>
                setState(() => _at = d.localPosition),
            onLongPressEnd: (_) => setState(() {
                  _touch = false;
                  _at = null;
                }),
            onLongPressCancel: () => setState(() {
                  _touch = false;
                  _at = null;
                }),
            child: LayoutBuilder(builder: (context, c) {
          final r = widget.radius;
          return Stack(clipBehavior: Clip.none, children: [
            widget.child,
            if (at != null)
              Positioned(
                  left: at.dx - r,
                  top: at.dy - r - (_touch ? r * 1.5 : 0),
                  width: r * 2,
                  height: r * 2,
                  child: IgnorePointer(
                      child: _Loupe(
                          at: at,
                          size: c.biggest,
                          zoom: widget.zoom,
                          radius: r,
                          child: widget.child))),
          ]);
        })));
  }
}

class _Loupe extends StatelessWidget {
  const _Loupe(
      {required this.at,
      required this.size,
      required this.zoom,
      required this.radius,
      required this.child});
  final Offset at;
  final Size size;
  final double zoom;
  final double radius;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: scheme.surface, width: 3),
            boxShadow: const [
              BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6)),
            ]),
        child: ClipOval(
            child: ColoredBox(
                color: scheme.surface,
                child: OverflowBox(
                    alignment: Alignment.topLeft,
                    minWidth: size.width,
                    maxWidth: size.width,
                    minHeight: size.height,
                    maxHeight: size.height,
                    child: Transform(
                        // The point under the pointer lands at the loupe's
                        // centre, [zoom] times larger.
                        transform: Matrix4.identity()
                          ..translateByDouble(radius - at.dx * zoom,
                              radius - at.dy * zoom, 0, 1)
                          ..scaleByDouble(zoom, zoom, 1, 1),
                        child: SizedBox.fromSize(size: size, child: child))))));
  }
}

/// How far a card under the mouse leans toward it at its edge, in radians:
/// a hint of depth, half the lean of a press.
const double hoverLean = 0.02;

/// The pointer's place over [size], from -1 to 1 on each axis.
Offset leanAt(Offset local, Size size) => size.isEmpty
    ? Offset.zero
    : Offset((local.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
        (local.dy / size.height * 2 - 1).clamp(-1.0, 1.0));

/// A 3D lean toward [at] (-1..1) by [amount] radians at the edge.
Matrix4 leanTransform(Offset at, double amount, double scale) =>
    Matrix4.identity()
      ..setEntry(3, 2, 0.0009)
      ..rotateX(-at.dy * amount)
      ..rotateY(at.dx * amount)
      ..scaleByDouble(scale, scale, 1, 1);

/// Clamp helper kept here so pointer maths reads the same everywhere.
double unitClamp(double v) => math.max(-1, math.min(1, v));
