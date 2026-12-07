import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:yusal/features/shared/motion/motion_tokens.dart';

/// An answer that arrives a few letters at a time, as if being written,
/// so a reply reads as said rather than pasted. The whole text is there
/// for layout and for screen readers from the first frame (only the
/// unwritten letters are transparent), so the bubble never grows as it
/// types. It never takes longer than [cap], however long the text; a tap
/// on the text is not needed to skip it. Under reduce motion it is all
/// there at once. A new [text] writes again; the same text does not.
class Typewriter extends StatefulWidget {
  const Typewriter(this.text,
      {super.key,
      this.style,
      this.maxLines,
      this.overflow,
      this.perChar = const Duration(milliseconds: 18),
      this.cap = const Duration(milliseconds: 900)});
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final Duration perChar;
  final Duration cap;
  @override
  State<Typewriter> createState() => _TypewriterState();
}

class _TypewriterState extends State<Typewriter>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this);

  void _start() {
    final n = widget.text.characters.length;
    final ms = math.min(widget.cap.inMilliseconds, widget.perChar.inMilliseconds * n);
    _c.duration = Duration(milliseconds: math.max(1, ms));
    if (Motion.reduced(context) || n == 0) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status == AnimationStatus.dismissed) _start();
  }

  @override
  void didUpdateWidget(Typewriter old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _start();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style.merge(widget.style);
    final chars = widget.text.characters;
    return AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          if (_c.value >= 1) {
            return Text(widget.text,
                style: widget.style,
                maxLines: widget.maxLines,
                overflow: widget.overflow);
          }
          final shown = (chars.length * _c.value).floor();
          final hidden = base.copyWith(
              color: (base.color ?? Colors.black).withValues(alpha: 0));
          return Text.rich(
              TextSpan(children: [
                TextSpan(text: chars.take(shown).string),
                TextSpan(text: chars.skip(shown).string, style: hidden),
              ]),
              semanticsLabel: widget.text,
              style: widget.style,
              maxLines: widget.maxLines,
              overflow: widget.overflow);
        });
  }
}

/// A figure that counts up from zero the first time it is shown (an area,
/// a cost), easing out so it lands softly on the real value. Later changes
/// of [value] are shown at once: only the first sight counts. Screen
/// readers get the real value throughout. Under reduce motion it is the
/// value from the start.
class CountUp extends StatefulWidget {
  const CountUp(
      {super.key,
      required this.value,
      required this.format,
      this.style,
      this.duration = const Duration(milliseconds: 700)});
  final double value;
  final String Function(double value) format;
  final TextStyle? style;
  final Duration duration;
  @override
  State<CountUp> createState() => _CountUpState();
}

class _CountUpState extends State<CountUp> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duration);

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
    final curve = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return Semantics(
        label: widget.format(widget.value),
        excludeSemantics: true,
        child: AnimatedBuilder(
            animation: curve,
            builder: (context, _) => Text(
                widget.format(_c.isCompleted
                    ? widget.value
                    : widget.value * curve.value),
                style: widget.style)));
  }
}

/// The flash of a snap landing: a ring that leaves the point where a wall
/// joined another (or a piece clicked into place) and fades in a fifth of
/// a second, high contrast for its first frames: an impact frame for a
/// drawing tool. Paired with the snap's haptic. Key it by a counter so
/// each snap plays once; it paints nothing after. Under reduce motion it
/// is a single short dot.
class SnapPulse extends StatefulWidget {
  const SnapPulse({super.key, required this.color, this.size = 56});
  final Color color;
  final double size;
  @override
  State<SnapPulse> createState() => _SnapPulseState();
}

class _SnapPulseState extends State<SnapPulse>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 220))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: RepaintBoundary(
          child: SizedBox.square(
              dimension: widget.size,
              child: CustomPaint(
                  painter: _PulsePainter(
                      _c, widget.color, Motion.reduced(context))))));
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.t, this.color, this.still) : super(repaint: t);
  final Animation<double> t;
  final Color color;
  final bool still;
  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    if (v >= 1) return;
    final c = size.center(Offset.zero);
    final max = size.shortestSide / 2;
    if (still) {
      canvas.drawCircle(c, 5, Paint()..color = color.withValues(alpha: 1 - v));
      return;
    }
    final e = Curves.easeOutCubic.transform(v);
    // The first frames: a solid core, then only the ring travels.
    if (v < 0.25) {
      canvas.drawCircle(c, 6, Paint()..color = color);
    }
    canvas.drawCircle(
        c,
        6 + (max - 6) * e,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5 * (1 - e) + 0.5
          ..color = color.withValues(alpha: 1 - e));
  }

  @override
  bool shouldRepaint(_PulsePainter old) =>
      old.color != color || old.still != still;
}

/// A headline uncovered once from its leading edge, rising a little as
/// the cover leaves: the words arrive rather than sit there. The text is
/// laid out and read by screen readers from the first frame. Under reduce
/// motion it is simply there.
class TextReveal extends StatefulWidget {
  const TextReveal(
      {super.key,
      required this.child,
      this.delay = Duration.zero,
      this.duration = const Duration(milliseconds: 720)});
  final Widget child;
  final Duration delay;
  final Duration duration;
  @override
  State<TextReveal> createState() => _TextRevealState();
}

class _TextRevealState extends State<TextReveal>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duration);
  Timer? _wait;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else if (widget.delay == Duration.zero) {
      _c.forward();
    } else {
      _wait = Timer(widget.delay, () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _wait?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) {
          final v = Motion.settle.transform(_c.value);
          if (v >= 1) return child!;
          return Transform.translate(
              offset: Offset(0, 12 * (1 - v)),
              child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => LinearGradient(
                          begin: rtl
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          end: rtl
                              ? Alignment.centerLeft
                              : Alignment.centerRight,
                          colors: const [
                            Color(0xFFFFFFFF),
                            Color(0xFFFFFFFF),
                            Color(0x00FFFFFF)
                          ],
                          stops: [0, (v * 1.25 - 0.25).clamp(0.0, 1.0), (v * 1.25).clamp(0.0, 1.0)])
                      .createShader(r),
                  child: child));
        });
  }
}

/// Moves [child] at a fraction of the scroll: [rate] 0.5 lets it fall
/// behind by half of what the page has scrolled, so a backdrop reads as
/// further away than the words over it. It also fades by [fade] of its
/// opacity per screen scrolled. Under reduce motion it scrolls with the
/// page like everything else.
class ScrollParallax extends StatelessWidget {
  const ScrollParallax(
      {super.key, required this.child, this.rate = 0.5, this.fade = 0});
  final Widget child;
  final double rate;
  final double fade;
  @override
  Widget build(BuildContext context) {
    final position = Scrollable.maybeOf(context)?.position;
    if (position == null || Motion.reduced(context)) return child;
    return AnimatedBuilder(
        animation: position,
        child: child,
        builder: (context, child) {
          final px = position.hasPixels ? position.pixels : 0.0;
          final moved = Transform.translate(
              offset: Offset(0, px > 0 ? px * rate : 0), child: child);
          if (fade <= 0 || !position.hasViewportDimension) return moved;
          final o = (1 - fade * px / position.viewportDimension)
              .clamp(0.0, 1.0);
          return Opacity(opacity: o, child: moved);
        });
  }
}

/// Text too long for its place slides past, pauses and starts again: a
/// marquee. One of the four things allowed to loop. Text that fits does
/// not move, and under reduce motion a long one is cut with an ellipsis.
class Marquee extends StatefulWidget {
  const Marquee(this.text,
      {super.key, this.style, this.speed = 36, this.gap = 48});
  final String text;
  final TextStyle? style;

  /// Logical pixels a second.
  final double speed;

  /// Space between the end of the text and its next pass.
  final double gap;
  @override
  State<Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<Marquee>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = widget.style ?? DefaultTextStyle.of(context).style;
    return LayoutBuilder(builder: (context, c) {
      final tp = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context))
        ..layout();
      final w = tp.width;
      final h = tp.height;
      tp.dispose();
      if (w <= c.maxWidth || !Motion.loops(context)) {
        if (_c.isAnimating) _c.stop();
        return Text(widget.text,
            style: style, maxLines: 1, overflow: TextOverflow.ellipsis);
      }
      final run = w + widget.gap;
      final d = Duration(milliseconds: (run / widget.speed * 1000).round());
      if (_c.duration != d || !_c.isAnimating) {
        _c
          ..duration = d
          ..repeat();
      }
      return Semantics(
          label: widget.text,
          child: ExcludeSemantics(
              child: ClipRect(
                  child: SizedBox(
                      width: c.maxWidth,
                      height: h,
                      child: AnimatedBuilder(
                          animation: _c,
                          builder: (context, _) => Stack(children: [
                                for (final x in [0.0, run])
                                  Positioned(
                                      left: x - _c.value * run,
                                      top: 0,
                                      child: Text(widget.text,
                                          style: style,
                                          maxLines: 1,
                                          softWrap: false)),
                              ]))))));
    });
  }
}

/// Text that resolves out of noise: each letter flickers through random
/// glyphs and settles left to right into [text]. For a value being worked
/// out (a recognised phrase, a recalculated total); it runs once per new
/// text, under [duration]. Screen readers get the real text throughout.
/// Under reduce motion it is the text at once.
class ScrambleText extends StatefulWidget {
  const ScrambleText(this.text,
      {super.key,
      this.style,
      this.duration = const Duration(milliseconds: 600),
      this.maxLines,
      this.overflow});
  final String text;
  final TextStyle? style;
  final Duration duration;
  final int? maxLines;
  final TextOverflow? overflow;
  @override
  State<ScrambleText> createState() => _ScrambleTextState();
}

class _ScrambleTextState extends State<ScrambleText>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duration);
  final _rnd = math.Random(3);
  static const _glyphs = '▚▞▟▙▛▜░▒#%&0123456789';
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    Motion.reduced(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void didUpdateWidget(ScrambleText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) {
      Motion.reduced(context) ? _c.value = 1 : _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
      label: widget.text,
      child: ExcludeSemantics(
          child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final chars = widget.text.characters.toList();
                final done = (_c.value * (chars.length + 4)).floor() - 2;
                final b = StringBuffer();
                for (var i = 0; i < chars.length; i++) {
                  final ch = chars[i];
                  b.write(i <= done || ch.trim().isEmpty || _c.value >= 1
                      ? ch
                      : _glyphs[_rnd.nextInt(_glyphs.length)]);
                }
                return Text(b.toString(),
                    style: widget.style,
                    maxLines: widget.maxLines,
                    overflow: widget.overflow);
              })));
}

/// One short glitch: the child jumps sideways a few pixels and splits
/// into a red and a blue ghost for a quarter of a second, then is still.
/// For the moment something went wrong (a phrase not understood, the
/// network gone); it plays once when built and again when [trigger]
/// changes. Under reduce motion it does nothing.
class Glitch extends StatefulWidget {
  const Glitch({super.key, required this.child, this.trigger});
  final Widget child;
  final Object? trigger;
  @override
  State<Glitch> createState() => _GlitchState();
}

class _GlitchState extends State<Glitch> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 280), value: 1);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!Motion.reduced(context)) _c.forward(from: 0);
  }

  @override
  void didUpdateWidget(Glitch old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger && !Motion.reduced(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  // Steps, not a curve: a glitch jumps.
  static const _steps = [5.0, -4.0, 2.5, -1.5, 3.0, -0.5, 0.0];

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final v = _c.value;
        if (v >= 1) return child!;
        final dx = _steps[(v * _steps.length).floor().clamp(0, _steps.length - 1)];
        Widget ghost(Color c, double shift) => Transform.translate(
            offset: Offset(shift, 0),
            child: Opacity(
                opacity: 0.55 * (1 - v),
                child: ColorFiltered(
                    colorFilter: ColorFilter.mode(c, BlendMode.srcIn),
                    child: child)));
        return Stack(children: [
          ExcludeSemantics(child: ghost(const Color(0xFFFF3B30), dx + 2.5)),
          ExcludeSemantics(child: ghost(const Color(0xFF00C2FF), dx - 2.5)),
          Transform.translate(offset: Offset(dx, 0), child: child),
        ]);
      });
}

/// A block of a long page that arrives when the reader gets to it: below
/// the fold it waits unseen, and as a scroll brings its top into the
/// lower part of the screen it fades in and rises [distance] px, once.
/// What is already in view when the page opens is simply there. Screen
/// readers and hit tests reach it throughout. Under reduce motion, or
/// outside a scrollable, it does nothing.
class ScrollReveal extends StatefulWidget {
  const ScrollReveal({super.key, required this.child, this.distance = 28});
  final Widget child;
  final double distance;
  @override
  State<ScrollReveal> createState() => _ScrollRevealState();
}

class _ScrollRevealState extends State<ScrollReveal>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 520), value: 1);
  ScrollPosition? _position;
  bool _decided = false;
  bool _waiting = false;
  double _screen = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _screen = MediaQuery.sizeOf(context).height;
    final next = Scrollable.maybeOf(context)?.position;
    if (next != _position) {
      _position?.removeListener(_check);
      _position = next?..addListener(_check);
    }
    if (_decided) return;
    _decided = true;
    if (next == null || Motion.reduced(context)) return;
    // After the first layout: is it below the fold?
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final top = _top();
      if (top != null && top > _screen * 0.96) {
        _waiting = true;
        _c.value = 0;
      }
    });
  }

  double? _top() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero).dy;
  }

  void _check() {
    if (!_waiting || !mounted) return;
    final top = _top();
    if (top == null || top > _screen * 0.9) return;
    _waiting = false;
    _c.forward();
  }

  @override
  void dispose() {
    _position?.removeListener(_check);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final v = Motion.settle.transform(_c.value);
        if (v >= 1) return child!;
        return Opacity(
            opacity: v,
            alwaysIncludeSemantics: true,
            child: Transform.translate(
                offset: Offset(0, widget.distance * (1 - v)), child: child));
      });
}

/// One struck frame: the picture flashes, lines of speed run out from the
/// point of impact and a ring leaves it, all inside a fifth of a second.
/// For the rare moment something is finished by a single stroke (a wall
/// that closes a room). Fills its parent; [origin] is in its coordinates.
/// Under reduce motion it paints nothing. [onDone] fires once at the end.
class ImpactFrame extends StatefulWidget {
  const ImpactFrame(
      {super.key, required this.origin, required this.color, this.onDone});
  final Offset origin;
  final Color color;
  final VoidCallback? onDone;
  @override
  State<ImpactFrame> createState() => _ImpactFrameState();
}

class _ImpactFrameState extends State<ImpactFrame>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 260))
    ..forward().whenComplete(() => widget.onDone?.call());

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Motion.reduced(context)
      ? const SizedBox.shrink()
      : IgnorePointer(
          child: RepaintBoundary(
              child: CustomPaint(
                  painter: _ImpactPainter(_c, widget.origin, widget.color),
                  child: const SizedBox.expand())));
}

class _ImpactPainter extends CustomPainter {
  _ImpactPainter(this.t, this.origin, this.color) : super(repaint: t);
  final Animation<double> t;
  final Offset origin;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    if (v >= 1) return;
    // The held frame: two frames of flat tone over everything.
    if (v < 0.22) {
      canvas.drawRect(
          Offset.zero & size, Paint()..color = color.withValues(alpha: 0.10));
    }
    final e = Curves.easeOutCubic.transform(v);
    final reach = size.longestSide;
    final fade = (1 - v) * (1 - v);
    final line = Paint()
      ..color = color.withValues(alpha: 0.55 * fade)
      ..style = PaintingStyle.fill;
    const rays = 18;
    for (var i = 0; i < rays; i++) {
      // Uneven on purpose: drawn by hand, not by a compass.
      final a = (i + 0.37 * math.sin(i * 12.9898)) * 2 * math.pi / rays;
      final near = 46 + 60 * e + 14 * math.sin(i * 78.233).abs();
      final half = 0.012 + 0.008 * math.cos(i * 3.1).abs();
      Offset at(double angle, double r) =>
          origin + Offset(math.cos(angle), math.sin(angle)) * r;
      canvas.drawPath(
          Path()
            ..moveTo(at(a, near).dx, at(a, near).dy)
            ..lineTo(at(a - half, reach).dx, at(a - half, reach).dy)
            ..lineTo(at(a + half, reach).dx, at(a + half, reach).dy)
            ..close(),
          line);
    }
    canvas.drawCircle(
        origin,
        18 + 44 * e,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - e) + 0.5
          ..color = color.withValues(alpha: 0.7 * fade));
  }

  @override
  bool shouldRepaint(_ImpactPainter old) =>
      old.origin != origin || old.color != color;
}

/// What a pen leaves while it draws: hairlines through its tip, so the
/// point stays readable under a finger, and a tail of ink behind it that
/// thins and dries in a third of a second. Fills its parent; [point] is in
/// its coordinates, null while nothing is being drawn. It ticks only while
/// there is ink to dry. Under reduce motion there are only the hairlines.
class InkTrail extends StatefulWidget {
  const InkTrail({super.key, required this.point, required this.color});
  final Offset? point;
  final Color color;
  @override
  State<InkTrail> createState() => _InkTrailState();
}

class _InkTrailState extends State<InkTrail>
    with SingleTickerProviderStateMixin {
  static const _life = 0.34;
  final _ink = <(Offset, double)>[];
  final _frame = ValueNotifier(0);
  late final _ticker = createTicker(_tick);
  double _now = 0;

  void _tick(Duration elapsed) {
    _now = elapsed.inMicroseconds / 1e6;
    _ink.removeWhere((p) => _now - p.$2 > _life);
    _frame.value++;
    if (_ink.isEmpty) _ticker.stop();
  }

  @override
  void didUpdateWidget(InkTrail old) {
    super.didUpdateWidget(old);
    final p = widget.point;
    if (p == null || p == old.point || Motion.reduced(context)) return;
    if (!_ticker.isActive) {
      _now = 0;
      _ink.clear();
      _ticker.start();
    }
    _ink.add((p, _now));
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
      child: RepaintBoundary(
          child: CustomPaint(
              painter: _InkPainter(
                  _frame, _ink, () => _now, widget.point, widget.color, _life),
              child: const SizedBox.expand())));
}

class _InkPainter extends CustomPainter {
  _InkPainter(Listenable frame, this.ink, this.now, this.point, this.color,
      this.life)
      : super(repaint: frame);
  final List<(Offset, double)> ink;
  final double Function() now;
  final Offset? point;
  final Color color;
  final double life;
  @override
  void paint(Canvas canvas, Size size) {
    final t = now();
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < ink.length; i++) {
      final fresh = (1 - (t - ink[i].$2) / life).clamp(0.0, 1.0);
      canvas.drawLine(
          ink[i - 1].$1,
          ink[i].$1,
          stroke
            ..strokeWidth = 0.6 + 5 * fresh
            ..color = color.withValues(alpha: 0.5 * fresh));
    }
    final p = point;
    if (p == null) return;
    const gap = 16.0;
    final hair = Paint()
      ..strokeWidth = 1
      ..color = color.withValues(alpha: 0.32);
    canvas
      ..drawLine(Offset(0, p.dy), Offset(p.dx - gap, p.dy), hair)
      ..drawLine(Offset(p.dx + gap, p.dy), Offset(size.width, p.dy), hair)
      ..drawLine(Offset(p.dx, 0), Offset(p.dx, p.dy - gap), hair)
      ..drawLine(Offset(p.dx, p.dy + gap), Offset(p.dx, size.height), hair);
  }

  @override
  bool shouldRepaint(_InkPainter old) =>
      old.point != point || old.color != color;
}

/// Words that land one after another, each a little oversized as it
/// arrives and settling to its place: speech set as type, for the line
/// that shows what was just heard. Text without spaces (Chinese) lands a
/// character at a time. Layout is final from the first frame, the whole
/// line is one label to a screen reader, and under reduce motion it is
/// simply there. A new [text] plays again.
class KineticText extends StatefulWidget {
  const KineticText(this.text,
      {super.key, this.style, this.maxLines, this.overflow});
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  @override
  State<KineticText> createState() => _KineticTextState();
}

class _KineticTextState extends State<KineticText>
    with SingleTickerProviderStateMixin {
  static const _step = 70.0;
  static const _land = 260.0;
  late final _c = AnimationController(vsync: this);
  late List<String> _units = _split(widget.text);

  /// Words with their trailing space; single characters when there are no
  /// spaces to split on. Past 40 pieces the tail arrives as one.
  static List<String> _split(String text) {
    final words = RegExp(r'\S+\s*').allMatches(text).map((m) => m[0]!).toList();
    var units = words.length > 1 || text.runes.length <= 1
        ? words
        : text.runes.map(String.fromCharCode).toList();
    if (units.length > 40) {
      units = [...units.take(39), units.skip(39).join()];
    }
    return units;
  }

  void _play() {
    _c
      ..duration = Duration(
          milliseconds: (_units.length * _step + _land).round())
      ..forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    _play();
  }

  @override
  void didUpdateWidget(KineticText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) {
      _units = _split(widget.text);
      _play();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plain = Text(widget.text,
        style: widget.style,
        maxLines: widget.maxLines,
        overflow: widget.overflow);
    if (Motion.reduced(context) || _units.length < 2) return plain;
    return AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          if (_c.isCompleted) return plain;
          final ms = _c.value * _c.duration!.inMilliseconds;
          return Semantics(
              label: widget.text,
              child: ExcludeSemantics(
                  child: Text.rich(
                      TextSpan(children: [
                        for (final (i, unit) in _units.indexed)
                          WidgetSpan(
                              alignment: PlaceholderAlignment.baseline,
                              baseline: TextBaseline.alphabetic,
                              child: _word(
                                  unit, ((ms - i * _step) / _land).clamp(0, 1))),
                      ]),
                      style: widget.style,
                      maxLines: widget.maxLines,
                      overflow: widget.overflow)));
        });
  }

  Widget _word(String unit, double p) {
    final e = Curves.easeOutBack.transform(p);
    return Opacity(
        opacity: Curves.easeOut.transform(p),
        child: Transform.translate(
            offset: Offset(0, 6 * (1 - e)),
            child: Transform.scale(
                scale: 1.5 - 0.5 * e,
                alignment: Alignment.bottomLeft,
                child: Text(unit, style: widget.style))));
  }
}

/// Remembers where each [Flip] last sat, for the list around it.
class FlipScope extends StatefulWidget {
  const FlipScope({super.key, required this.child});
  final Widget child;
  @override
  State<FlipScope> createState() => _FlipScopeState();
}

class _FlipScopeState extends State<FlipScope> {
  final _seats = <Object, Offset>{};
  @override
  Widget build(BuildContext context) =>
      _FlipSeats(seats: _seats, child: widget.child);
}

class _FlipSeats extends InheritedWidget {
  const _FlipSeats({required this.seats, required super.child});
  final Map<Object, Offset> seats;
  @override
  bool updateShouldNotify(_FlipSeats old) => false;
}

/// A list item that travels to its new place when the list is put in a
/// different order, instead of jumping there: it is laid out at the new
/// place at once and drawn from the old one, then let go (first, last,
/// invert, play). [id] names the thing shown, not the row. Needs a
/// [FlipScope] above the list; without one, or under reduce motion, it
/// does nothing. Something not seen before simply appears.
class Flip extends StatefulWidget {
  const Flip({super.key, required this.id, required this.child});
  final Object id;
  final Widget child;
  @override
  State<Flip> createState() => _FlipState();
}

class _FlipState extends State<Flip> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 440), value: 1);
  Offset _from = Offset.zero;

  void _measure() {
    if (!mounted) return;
    final seats =
        context.getInheritedWidgetOfExactType<_FlipSeats>()?.seats;
    final box = context.findRenderObject();
    if (seats == null || box is! RenderBox || !box.hasSize) return;
    // Where it sits in the scrolled content, so scrolling is not a move.
    final scroll = Scrollable.maybeOf(context);
    final frame = scroll?.context.findRenderObject();
    var seat = box.localToGlobal(Offset.zero,
        ancestor: frame is RenderObject && frame.attached ? frame : null);
    final position = scroll?.position;
    if (position != null && position.hasPixels) {
      seat += position.axis == Axis.vertical
          ? Offset(0, position.pixels)
          : Offset(position.pixels, 0);
    }
    final was = seats[widget.id];
    seats[widget.id] = seat;
    if (was == null || Motion.reduced(context)) return;
    final moved = was - seat;
    // A nudge is not a journey; a place too far off was never on screen.
    if (moved.distance < 4 || moved.distance > 1400) return;
    setState(() => _from = moved);
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => Transform.translate(
            offset: _from * (1 - Curves.easeOutCubic.transform(_c.value)),
            child: child));
  }
}

/// A row of small things that drifts slowly by itself, back and forth,
/// and stops for a finger: the row is an ordinary scrolling list the whole
/// time, so anything in it can be tapped or dragged. It drifts only where
/// loops are allowed ([Motion.loops]) and only if there is more than fits.
class DriftRow extends StatefulWidget {
  const DriftRow(
      {super.key,
      required this.children,
      this.height = 40,
      this.speed = 22,
      this.padding = EdgeInsets.zero});
  final List<Widget> children;
  final double height;

  /// Logical pixels a second.
  final double speed;
  final EdgeInsetsGeometry padding;
  @override
  State<DriftRow> createState() => _DriftRowState();
}

class _DriftRowState extends State<DriftRow>
    with SingleTickerProviderStateMixin {
  final _scroll = ScrollController();
  late final _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double _way = 1;
  DateTime _held = DateTime.fromMillisecondsSinceEpoch(0);

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (!_scroll.hasClients || dt <= 0 || dt > 0.1) return;
    if (DateTime.now().difference(_held) < const Duration(seconds: 3)) return;
    final p = _scroll.position;
    if (p.maxScrollExtent <= 0) return;
    final next = p.pixels + _way * widget.speed * dt;
    if (next >= p.maxScrollExtent || next <= 0) _way = -_way;
    _scroll.jumpTo(next.clamp(0.0, p.maxScrollExtent));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final drift = Motion.loops(context);
    if (drift && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    } else if (!drift && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
      height: widget.height,
      child: Listener(
          onPointerDown: (_) => _held = DateTime.now(),
          onPointerMove: (_) => _held = DateTime.now(),
          child: ListView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              padding: widget.padding,
              children: widget.children)));
}
