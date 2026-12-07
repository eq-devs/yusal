import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';

/// Surfaces with a little more depth than a flat card, for the few places
/// that are a screen's welcome or its main thing. The app's look stays
/// white sheets, ink and one orange: these add light and paper to it, not
/// new colours. Everything here is painted once and cached; nothing loops.

/// Ambient + key shadows in three layers: a wide faint ambient, a softer
/// mid layer and a short contact shadow. A card the mouse is over takes
/// it, together with a small scale (Apple, Pointing devices, Customizing
/// pointers: "it doesn't work well to use shadow without including
/// scale").
List<BoxShadow> liftedShadow(YTokens t) => [
      BoxShadow(
          color: t.shadow.withValues(alpha: t.shadow.a * 0.6),
          blurRadius: 32,
          spreadRadius: -6,
          offset: const Offset(0, 18)),
      BoxShadow(
          color: t.shadow.withValues(alpha: t.shadow.a * 1.2),
          blurRadius: 12,
          offset: const Offset(0, 6)),
      BoxShadow(
          color: t.shadow.withValues(alpha: t.shadow.a * 1.4),
          blurRadius: 2,
          offset: const Offset(0, 1)),
    ];

/// Behind a welcome or empty state: a few soft pools of the brand's warm
/// colours melting into the card (a mesh gradient), under a faint film
/// grain so the light reads as paper, not plastic. On first show the pools
/// drift a little way into place, like a slow aurora settling, and then
/// stay still; under reduce motion they start in place.
class MeshBackdrop extends StatefulWidget {
  const MeshBackdrop({super.key, required this.child, this.borderRadius});
  final Widget child;
  final BorderRadius? borderRadius;
  @override
  State<MeshBackdrop> createState() => _MeshBackdropState();
}

class _MeshBackdropState extends State<MeshBackdrop>
    with SingleTickerProviderStateMixin {
  late final _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status == AnimationStatus.dismissed) {
      if (Motion.reduced(context)) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final radius = widget.borderRadius ?? BorderRadius.circular(yRadius);
    return ClipRRect(
        borderRadius: radius,
        child: CustomPaint(
            painter: _MeshPainter(
                CurvedAnimation(parent: _c, curve: Motion.settle),
                base: t.card,
                pools: [
                  t.accent.withValues(alpha: dark ? 0.22 : 0.16),
                  YTokens.sand.withValues(alpha: dark ? 0.14 : 0.30),
                  t.info.withValues(alpha: dark ? 0.12 : 0.10),
                ]),
            foregroundPainter: FilmGrainPainter(),
            child: widget.child));
  }
}

class _MeshPainter extends CustomPainter {
  _MeshPainter(this.t, {required this.base, required this.pools})
      : super(repaint: t);
  final Animation<double> t;
  final Color base;
  final List<Color> pools;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    final v = t.value;
    // Where each pool ends, and where it drifts in from.
    const ends = [Offset(0.12, 0.08), Offset(0.92, 0.18), Offset(0.7, 1.0)];
    const starts = [Offset(-0.05, 0.25), Offset(1.05, -0.05), Offset(0.45, 1.15)];
    final r = size.longestSide * 0.75;
    for (var i = 0; i < pools.length && i < ends.length; i++) {
      final f = Offset.lerp(starts[i], ends[i], v)!;
      final c = Offset(f.dx * size.width, f.dy * size.height);
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..shader = RadialGradient(colors: [
              pools[i],
              pools[i].withValues(alpha: 0),
            ]).createShader(Rect.fromCircle(center: c, radius: r)));
    }
  }

  @override
  bool shouldRepaint(_MeshPainter old) =>
      old.base != base || !_same(old.pools, pools);

  static bool _same(List<Color> a, List<Color> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// A faint, fixed film grain: one 96 px tile of noise, made once for the
/// whole app and repeated, at a few per cent so it is felt, not seen.
class FilmGrainPainter extends CustomPainter {
  FilmGrainPainter({this.opacity = 0.05}) : super(repaint: _ready);
  final double opacity;

  static ui.Image? _tile;
  static bool _making = false;
  static final _ready = ValueNotifier<int>(0);

  static void _make() {
    if (_making) return;
    _making = true;
    const n = 96;
    final rnd = math.Random(7);
    final px = Uint8List(n * n * 4);
    for (var i = 0; i < n * n; i++) {
      final g = rnd.nextInt(256);
      px[i * 4] = g;
      px[i * 4 + 1] = g;
      px[i * 4 + 2] = g;
      px[i * 4 + 3] = 255;
    }
    ui.decodeImageFromPixels(px, n, n, ui.PixelFormat.rgba8888, (img) {
      _tile = img;
      _ready.value++;
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final tile = _tile;
    if (tile == null) {
      _make();
      return;
    }
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..blendMode = BlendMode.overlay
          // With a shader, the paint's alpha is the layer's opacity.
          ..color = YTokens.paper.withValues(alpha: opacity)
          ..shader = ImageShader(tile, TileMode.repeated, TileMode.repeated,
              Matrix4.identity().storage));
  }

  @override
  bool shouldRepaint(FilmGrainPainter old) => old.opacity != opacity;
}

/// A thin ring that runs from the accent into warm sand, for the one item
/// in a list that is singled out (an editor's pick).
class GradientBorder extends StatelessWidget {
  const GradientBorder(
      {super.key,
      required this.child,
      this.width = 2,
      this.borderRadius = const BorderRadius.all(Radius.circular(yRadius)),
      this.colors});
  final Widget child;
  final double width;
  final BorderRadius borderRadius;
  final List<Color>? colors;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return CustomPaint(
        foregroundPainter: _RingPainter(
            colors ?? [t.accent, YTokens.sand, t.accent],
            width,
            borderRadius),
        child: child);
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.colors, this.width, this.borderRadius);
  final List<Color> colors;
  final double width;
  final BorderRadius borderRadius;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRRect(
        borderRadius.toRRect(rect).deflate(width / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..shader = SweepGradient(colors: colors, transform: const GradientRotation(-math.pi / 4)).createShader(rect));
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.width != width || old.borderRadius != borderRadius || old.colors != colors;
}

/// A well pressed into the page: a soft shadow along the inside of the top
/// edge, as a segmented control's track has. The thumb that sits in it
/// keeps its drop shadow, so the choice reads as raised out of the well.
class InnerShadow extends StatelessWidget {
  const InnerShadow(
      {super.key,
      required this.child,
      required this.color,
      this.borderRadius = BorderRadius.zero,
      this.blur = 3,
      this.offset = const Offset(0, 1.5)});
  final Widget child;
  final Color color;
  final BorderRadius borderRadius;
  final double blur;
  final Offset offset;
  @override
  Widget build(BuildContext context) => CustomPaint(
      painter: _InsetPainter(color, borderRadius, blur, offset), child: child);
}

class _InsetPainter extends CustomPainter {
  const _InsetPainter(this.color, this.borderRadius, this.blur, this.offset);
  final Color color;
  final BorderRadius borderRadius;
  final double blur;
  final Offset offset;
  @override
  void paint(Canvas canvas, Size size) {
    final shape = borderRadius.toRRect(Offset.zero & size);
    // A frame around the shape, shifted and blurred, seen only inside it.
    final frame = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(blur * 4))
      ..addRRect(shape.shift(offset));
    canvas
      ..save()
      ..clipRRect(shape)
      ..drawPath(
          frame,
          Paint()
            ..color = color
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur))
      ..restore();
  }

  @override
  bool shouldRepaint(_InsetPainter old) =>
      old.color != color ||
      old.borderRadius != borderRadius ||
      old.blur != blur ||
      old.offset != offset;
}

/// A headline whose ink warms into the accent toward its end: for a
/// welcome headline, once per screen at most.
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
                colors: [t.ink, t.ink, t.accentText],
                stops: const [0, 0.45, 1])
            .createShader(r),
        child: Text(text, style: style));
  }
}
