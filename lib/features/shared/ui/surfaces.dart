import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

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

/// A slow aurora: the mesh's warm pools drifting round each other without
/// end, under film grain. One of the four things allowed to loop (see
/// motion_tokens.dart): it runs only while it is on screen and tickers are
/// on, and under reduce motion it is a still mesh. Use for a screen's
/// welcome (the hero of Discover, sign-in), never behind body text that
/// has to be read at length.
class AuroraBackdrop extends StatefulWidget {
  const AuroraBackdrop(
      {super.key,
      required this.child,
      this.borderRadius,
      this.period = const Duration(seconds: 16),
      this.strength = 1});
  final Widget child;
  final BorderRadius? borderRadius;

  /// One full drift of the pools.
  final Duration period;

  /// Scales the pools' colour, 0 to about 1.5.
  final double strength;
  @override
  State<AuroraBackdrop> createState() => _AuroraBackdropState();
}

class _AuroraBackdropState extends State<AuroraBackdrop>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.period);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = !Motion.loops(context);
    if (still && _c.isAnimating) _c.stop();
    if (!still && !_c.isAnimating) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final dark = t.dark;
    final k = widget.strength;
    final radius = widget.borderRadius ?? BorderRadius.circular(yRadius);
    return ClipRRect(
        borderRadius: radius,
        child: RepaintBoundary(
            child: CustomPaint(
                painter: _AuroraPainter(_c, base: t.card, pools: [
                  t.accent.withValues(alpha: (dark ? 0.30 : 0.26) * k),
                  YTokens.sand.withValues(alpha: (dark ? 0.20 : 0.46) * k),
                  t.info.withValues(alpha: (dark ? 0.20 : 0.16) * k),
                  YTokens.ember.withValues(alpha: (dark ? 0.16 : 0.30) * k),
                ]),
                foregroundPainter: FilmGrainPainter(opacity: 0.06),
                child: widget.child)));
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.t, {required this.base, required this.pools})
      : super(repaint: t);
  final Animation<double> t;
  final Color base;
  final List<Color> pools;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    final a = t.value * 2 * math.pi;
    final r = size.longestSide * 0.62;
    for (var i = 0; i < pools.length; i++) {
      // Each pool rides its own slow ellipse, out of step with the rest.
      final ph = a * (i.isEven ? 1 : -1) + i * 1.7;
      final c = Offset(
          size.width * (0.5 + 0.42 * math.cos(ph + i)),
          size.height * (0.5 + 0.46 * math.sin(ph * (i < 2 ? 1 : 2) + i * 0.6)));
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
  bool shouldRepaint(_AuroraPainter old) =>
      old.base != base || old.pools.length != pools.length;
}

/// A soft halo of the accent round a screen's one main action, so the
/// thing to press glows a little off the page. [shape] follows the
/// button: a pill by default.
class Glow extends StatelessWidget {
  const Glow(
      {super.key,
      required this.child,
      this.color,
      this.radius = YRadius.pill,
      this.strength = 1});
  final Widget child;
  final Color? color;
  final double radius;
  final double strength;
  @override
  Widget build(BuildContext context) {
    final c = color ?? YTokens.of(context).accent;
    return DecoratedBox(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: [
              BoxShadow(
                  color: c.withValues(alpha: 0.42 * strength),
                  blurRadius: 26,
                  spreadRadius: -2,
                  offset: const Offset(0, 8)),
              BoxShadow(
                  color: c.withValues(alpha: 0.22 * strength), blurRadius: 8),
            ]),
        child: child);
  }
}

/// Letters drawn as an outline only: a large figure behind or beside a
/// headline, where a filled one would be too heavy.
class StrokeText extends StatelessWidget {
  const StrokeText(this.text, {super.key, this.style, this.width = 1.5, this.color});
  final String text;
  final TextStyle? style;
  final double width;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Text(text,
        style: (style ?? DefaultTextStyle.of(context).style).copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = width
              ..strokeJoin = StrokeJoin.round
              ..color = color ?? t.ink.withValues(alpha: 0.5)));
  }
}

/// A field of printed dots, large in the middle and fading to nothing at
/// the edge: the halftone of an old print, behind an empty state's
/// picture so it sits on something.
class HalftoneDots extends StatelessWidget {
  const HalftoneDots({super.key, required this.child, this.size = 176, this.color});
  final Widget child;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return SizedBox.square(
        dimension: size,
        child: CustomPaint(
            painter: _HalftonePainter(
                color ?? t.accent.withValues(alpha: t.dark ? 0.30 : 0.26)),
            child: Center(child: child)));
  }
}

class _HalftonePainter extends CustomPainter {
  const _HalftonePainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    const step = 11.0;
    final c = size.center(Offset.zero);
    final reach = size.shortestSide / 2;
    final paint = Paint()..color = color;
    var row = 0;
    for (var y = step / 2; y < size.height; y += step * 0.866, row++) {
      // Every other row is shifted half a step: a printer's screen.
      for (var x = (row.isOdd ? step : step / 2); x < size.width; x += step) {
        final d = (Offset(x, y) - c).distance / reach;
        if (d >= 1) continue;
        canvas.drawCircle(Offset(x, y), 3.6 * (1 - d) * (1 - d * 0.4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_HalftonePainter old) => old.color != color;
}

/// A soft, rounded lump the picture of an empty state sits on, as if
/// pressed from clay: a light from above on its upper edge, its own
/// shade under the lower one and a wide soft shadow beneath.
class ClayBadge extends StatelessWidget {
  const ClayBadge({super.key, required this.child, this.size = 84});
  final Widget child;
  final double size;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final radius = BorderRadius.circular(size * 0.36);
    return DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: [
          BoxShadow(
              color: t.accent.withValues(alpha: t.dark ? 0.22 : 0.28),
              blurRadius: 26,
              spreadRadius: -6,
              offset: const Offset(0, 16)),
          BoxShadow(
              color: t.shadow, blurRadius: 6, offset: const Offset(0, 3)),
        ]),
        child: CustomPaint(
            foregroundPainter: _ClayPainter(radius, dark: t.dark),
            child: Container(
                width: size,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    borderRadius: radius,
                    gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color.lerp(t.accentSoft, YTokens.glint, t.dark ? 0.06 : 0.5)!,
                          t.accentSoft,
                        ])),
                child: child)));
  }
}

class _ClayPainter extends CustomPainter {
  const _ClayPainter(this.radius, {required this.dark});
  final BorderRadius radius;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final shape = radius.toRRect(Offset.zero & size);
    void inset(Offset shift, Color color) {
      final frame = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect((Offset.zero & size).inflate(24))
        ..addRRect(shape.shift(shift));
      canvas.drawPath(
          frame,
          Paint()
            ..color = color
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    }

    canvas
      ..save()
      ..clipRRect(shape);
    // Light on the upper left edge, shade on the lower right.
    inset(const Offset(5, 6), YTokens.glint.withValues(alpha: dark ? 0.18 : 0.9));
    inset(const Offset(-5, -7), YTokens.ember.withValues(alpha: dark ? 0.30 : 0.45));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ClayPainter old) => old.radius != radius || old.dark != dark;
}

/// A tag cut from card: a thick ink outline and a hard shadow with no
/// blur, set off to one side. For the handful of words that label a
/// house, where a soft pill would vanish next to the pictures.
class BrutalTag extends StatelessWidget {
  const BrutalTag(this.text, {super.key, this.color});
  final String text;

  /// The fill; the card colour when null.
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Padding(
        // Room for the shadow, so a wrap of tags never clips it.
        padding: const EdgeInsetsDirectional.only(end: 3, bottom: 3),
        child: DecoratedBox(
            decoration: BoxDecoration(
                color: color ?? t.card,
                borderRadius: BorderRadius.circular(YRadius.row),
                border: Border.all(color: t.ink, width: 1.5),
                boxShadow: [
                  BoxShadow(color: t.ink, offset: const Offset(2.5, 2.5))
                ]),
            child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(text,
                    style: TextStyle(
                        color: t.ink,
                        fontSize: YFont.caption,
                        height: 1.3,
                        fontWeight: FontWeight.w700)))));
  }
}

/// A printer's two inks: a flat ground with a screen of dots in the second
/// colour that swell toward one corner. The stand-in for a picture that
/// does not exist yet.
class DuotoneField extends StatelessWidget {
  const DuotoneField({super.key, required this.ground, required this.ink});
  final Color ground;
  final Color ink;
  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: CustomPaint(
          painter: _DuotonePainter(ground, ink), child: const SizedBox.expand()));
}

class _DuotonePainter extends CustomPainter {
  const _DuotonePainter(this.ground, this.ink);
  final Color ground;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    const step = 9.0;
    final paint = Paint()..color = ink;
    final reach = size.width + size.height;
    var row = 0;
    for (var y = step / 2; y < size.height; y += step * 0.866, row++) {
      for (var x = (row.isOdd ? step : step / 2); x < size.width; x += step) {
        // Nothing in the top left, full dots in the bottom right.
        final d = ((x + y) / reach - 0.18).clamp(0.0, 1.0);
        if (d <= 0) continue;
        canvas.drawCircle(Offset(x, y), 4.4 * d, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DuotonePainter old) =>
      old.ground != ground || old.ink != ink;
}

/// Changes the theme as light spreading from the finger: the old look is
/// kept as a picture on top and a growing circle is cut out of it, so the
/// new one shows through from where the choice was made. Wraps the app
/// once; [run] is called in place of a plain theme change.
class ThemeReveal extends StatefulWidget {
  const ThemeReveal({super.key, required this.child});
  final Widget child;

  /// Runs [change] under the reveal, from the last place touched. Without
  /// a [ThemeReveal] above, or with reduce motion on, it only runs it.
  static void run(BuildContext context, VoidCallback change) {
    final state = context.findAncestorStateOfType<_ThemeRevealState>();
    if (state == null || Motion.reduced(context)) return change();
    state._run(change);
  }

  @override
  State<ThemeReveal> createState() => _ThemeRevealState();
}

class _ThemeRevealState extends State<ThemeReveal>
    with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 560));
  ui.Image? _old;
  Offset? _touch;
  Offset _origin = Offset.zero;

  void _run(VoidCallback change) {
    ui.Image? shot;
    try {
      final box = _boundary.currentContext!.findRenderObject()!
          as RenderRepaintBoundary;
      shot = box.toImageSync(
          pixelRatio: View.of(context).devicePixelRatio.clamp(1.0, 2.0));
      _origin = _touch ?? box.size.center(Offset.zero);
    } catch (_) {
      // No frame to keep (not painted yet): change without the effect.
    }
    change();
    if (shot == null) return;
    _old?.dispose();
    setState(() => _old = shot);
    _c.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() {
        _old?.dispose();
        _old = null;
      });
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _old?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) => _touch = e.position,
      child: Stack(fit: StackFit.passthrough, children: [
        RepaintBoundary(key: _boundary, child: widget.child),
        if (_old != null)
          Positioned.fill(
              child: IgnorePointer(
                  child: CustomPaint(
                      painter: _RevealPainter(
                          _old!,
                          _origin,
                          CurvedAnimation(
                              parent: _c, curve: Curves.easeInOutCubic))))),
      ]));
}

class _RevealPainter extends CustomPainter {
  _RevealPainter(this.image, this.origin, this.t) : super(repaint: t);
  final ui.Image image;
  final Offset origin;
  final Animation<double> t;
  @override
  void paint(Canvas canvas, Size size) {
    final far = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height)
    ].map((c) => (c - origin).distance).reduce(math.max);
    final hole = Rect.fromCircle(center: origin, radius: far * t.value);
    canvas
      ..save()
      ..clipPath(Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addOval(hole))
      ..drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Offset.zero & size,
          Paint()..filterQuality = FilterQuality.low)
      ..restore()
      // The rim of the light, fading as it reaches the corners.
      ..drawOval(
          hole,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 10
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8)
            ..color = YTokens.glow.withValues(alpha: 0.5 * (1 - t.value)));
  }

  @override
  bool shouldRepaint(_RevealPainter old) =>
      old.image != image || old.origin != origin;
}
