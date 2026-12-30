import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:motor/motor.dart' as motor;

import 'package:yusal/features/shared/brand/brand.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';
import 'package:yusal/service/haptics/haptic.dart';

export 'package:yusal/service/haptics/haptic.dart';

/// A count that rolls to its new value like a meter: the old figure leaves
/// upward when the number grows and downward when it shrinks, and the new
/// one follows it in. Under reduce motion the figure just changes.
class RollingNumber extends StatefulWidget {
  const RollingNumber(this.value, {super.key, this.style, this.format});
  final int value;
  final TextStyle? style;
  final String Function(int value)? format;
  @override
  State<RollingNumber> createState() => _RollingNumberState();
}

class _RollingNumberState extends State<RollingNumber> {
  bool _up = true;

  @override
  void didUpdateWidget(RollingNumber old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _up = widget.value > old.value;
  }

  @override
  Widget build(BuildContext context) {
    final text = Text(widget.format?.call(widget.value) ?? '${widget.value}',
        key: ValueKey(widget.value),
        maxLines: 1,
        softWrap: false,
        style: widget.style);
    if (Motion.reduced(context)) return text;
    return ClipRect(
        child: AnimatedSwitcher(
            duration: Motion.base,
            switchInCurve: Motion.settle,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (current, previous) => Stack(
                alignment: AlignmentDirectional.centerEnd,
                children: [...previous, if (current != null) current]),
            transitionBuilder: (child, animation) {
              // The incoming figure comes from where the count is heading;
              // the outgoing one (running in reverse) leaves the other way.
              final incoming = child.key == ValueKey(widget.value);
              final from = Offset(0, (_up ? 1 : -1) * (incoming ? 0.7 : -0.7));
              return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                      position: Tween(begin: from, end: Offset.zero)
                          .animate(animation),
                      child: child));
            },
            child: text));
  }
}

/// A few short rays that leave [child] when [active] turns true (a like
/// landing), in [color]: one brief burst, never on un-liking and never
/// under reduce motion.
class LikeBurst extends StatefulWidget {
  const LikeBurst(
      {super.key,
      required this.active,
      required this.color,
      required this.child});
  final bool active;
  final Color color;
  final Widget child;
  @override
  State<LikeBurst> createState() => _LikeBurstState();
}

class _LikeBurstState extends State<LikeBurst>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 560), value: 1);

  @override
  void didUpdateWidget(LikeBurst old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active && !Motion.reduced(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
      foregroundPainter: _BurstPainter(_c, widget.color), child: widget.child);
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.t, this.color) : super(repaint: t);
  final Animation<double> t;
  final Color color;
  static const _rays = 7;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    if (v <= 0 || v >= 1) return;
    final centre = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final out = Curves.easeOutCubic.transform(v);
    final paint = Paint()
      ..color = color.withValues(alpha: color.a * (1 - v) * (1 - v))
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < _rays; i++) {
      final a = -math.pi / 2 + i * 2 * math.pi / _rays;
      final dir = Offset(math.cos(a), math.sin(a));
      final from = r * (0.9 + 0.9 * out);
      final to = from + r * 0.45 * (1 - v);
      canvas.drawLine(centre + dir * from, centre + dir * to, paint);
      // A spark between each pair of rays, thrown further and falling.
      final b = a + math.pi / _rays;
      final far = r * (1.1 + 1.7 * out);
      canvas.drawCircle(
          centre +
              Offset(math.cos(b), math.sin(b)) * far +
              Offset(0, r * 0.5 * v * v),
          1.8 * (1 - v) + 0.6,
          paint);
    }
    // The impact ring: thick and bright on its first frames, then thin.
    canvas.drawCircle(
        centre,
        r * (0.7 + 1.5 * out),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5 * (1 - v) + 0.5
          ..color = color.withValues(alpha: color.a * (1 - v) * (1 - v)));
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.color != color;
}

/// One choice in a [Peekable]'s menu.
class PeekAction {
  const PeekAction(
      {required this.label,
      required this.icon,
      required this.onTap,
      this.danger = false});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  /// Removes something: drawn in the alarm colour, felt as a warning.
  final bool danger;
}

/// Touch and hold (or a secondary click) lifts [child] off the page and
/// opens its actions beside it, as a context menu does on iOS. The actions
/// are shortcuts: each one must also be reachable some other way (Apple,
/// Gestures: "Use shortcut gestures to supplement standard gestures, not
/// replace them").
class Peekable extends StatefulWidget {
  const Peekable(
      {super.key,
      required this.actions,
      required this.child,
      this.borderRadius = const BorderRadius.all(Radius.circular(20)),
      this.enabled = true});

  /// Built when the menu opens, so labels follow the current state.
  final List<PeekAction> Function() actions;
  final BorderRadius borderRadius;
  final bool enabled;
  final Widget child;
  @override
  State<Peekable> createState() => _PeekableState();
}

class _PeekableState extends State<Peekable> {
  void _open() {
    final actions = widget.actions();
    final box = context.findRenderObject();
    if (actions.isEmpty || box is! RenderBox || !box.hasSize) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final rootBox = navigator.context.findRenderObject();
    final origin = box.localToGlobal(Offset.zero, ancestor: rootBox) & box.size;
    Haptic.thud();
    navigator.push<void>(_PeekRoute(
        origin: origin,
        radius: widget.borderRadius,
        actions: actions,
        theme: Theme.of(context),
        dismissLabel:
            MaterialLocalizations.of(context).modalBarrierDismissLabel,
        // The lifted copy looks exactly like the card: same theme, same
        // text style, whatever the page set around it.
        preview: InheritedTheme.captureAll(context, widget.child,
            to: navigator.context)));
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPress: _open,
        onSecondaryTap: _open,
        child: widget.child);
  }
}

class _PeekRoute extends PopupRoute<void> {
  _PeekRoute(
      {required this.origin,
      required this.radius,
      required this.actions,
      required this.theme,
      required this.dismissLabel,
      required this.preview});
  final ThemeData theme;
  final String dismissLabel;
  final Rect origin;
  final BorderRadius radius;
  final List<PeekAction> actions;
  final Widget preview;

  static const _gap = 10.0;
  static const _row = 48.0;
  static const _menuWidth = 250.0;

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => dismissLabel;
  @override
  Duration get transitionDuration => Motion.enter;
  @override
  Duration get reverseTransitionDuration => Motion.exit;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation) {
    final reduced = Motion.reduced(context);
    final scheme = theme.colorScheme;
    final media = MediaQuery.of(context);
    final safe = Rect.fromLTRB(12, media.padding.top + 12,
        media.size.width - 12, media.size.height - media.padding.bottom - 12);
    final menuHeight = actions.length * _row + 12;
    // The card stays where it is when it and its menu fit; otherwise it
    // moves just far enough for both to be on screen.
    final below = origin.bottom + _gap + menuHeight <= safe.bottom;
    final above = origin.top - _gap - menuHeight >= safe.top;
    var shift = 0.0;
    var under = true;
    if (!below) {
      if (above) {
        under = false;
      } else {
        shift = safe.bottom - (origin.bottom + _gap + menuHeight);
        if (origin.top + shift < safe.top) shift = safe.top - origin.top;
      }
    }
    final card = origin.shift(Offset(0, shift));
    final menuTop = under
        ? math.min(card.bottom + _gap, safe.bottom - menuHeight)
        : card.top - _gap - menuHeight;
    final menuLeft = (card.center.dx < media.size.width / 2
            ? card.left
            : card.right - _menuWidth)
        .clamp(safe.left, math.max(safe.left, safe.right - _menuWidth));
    final curved = CurvedAnimation(
        parent: animation,
        curve: reduced ? Curves.easeOut : SpringCurve(Motion.releaseSpring),
        reverseCurve: Curves.easeInCubic);
    final fade = CurvedAnimation(parent: animation, curve: Curves.easeOut);
    final dark = theme.brightness == Brightness.dark;
    return Theme(
        data: theme,
        child: Stack(children: [
          // The page steps back: dimmed, and softened where blur is cheap.
          Positioned.fill(
              child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.of(context).pop(),
                  child: FadeTransition(
                      opacity: fade,
                      child: ColoredBox(
                          color: (dark ? Colors.black : const Color(0xff1E1C19))
                              .withValues(alpha: dark ? 0.55 : 0.28))))),
          AnimatedBuilder(
              animation: curved,
              child: IgnorePointer(
                  child: ExcludeSemantics(
                      child: HeroMode(
                          enabled: false,
                          child: Material(
                              type: MaterialType.transparency,
                              child: preview)))),
              builder: (context, child) {
                final v = curved.value;
                final lift = reduced ? 1.0 : ui.lerpDouble(1, 1.03, v)!;
                return Positioned.fromRect(
                    rect: origin.shift(Offset(0, shift * v)),
                    child: Transform.scale(
                        scale: lift,
                        child: DecoratedBox(
                            decoration: BoxDecoration(
                                color: theme.scaffoldBackgroundColor,
                                borderRadius: radius,
                                boxShadow: [
                                  BoxShadow(
                                      color: Colors.black.withValues(
                                          alpha: 0.18 * v.clamp(0, 1)),
                                      blurRadius: 32,
                                      offset: const Offset(0, 14)),
                                ]),
                            child: child)));
              }),
          Positioned(
              left: menuLeft.toDouble(),
              top: menuTop,
              width: math.min(_menuWidth, safe.width),
              child: AnimatedBuilder(
                  animation: curved,
                  builder: (context, child) => Opacity(
                      opacity: fade.value,
                      child: Transform.scale(
                          scale: reduced
                              ? 1
                              : ui.lerpDouble(0.86, 1, curved.value)!,
                          alignment: Alignment(
                              card.center.dx < media.size.width / 2 ? -1 : 1,
                              under ? -1 : 1),
                          child: child)),
                  child: Material(
                      color: theme.bottomSheetTheme.backgroundColor ??
                          theme.cardColor,
                      elevation: dark ? 0 : 6,
                      shadowColor: Colors.black.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            for (final a in actions)
                              InkWell(
                                  onTap: () {
                                    if (a.danger) {
                                      Haptic.warn();
                                    } else {
                                      Haptic.tick();
                                    }
                                    Navigator.of(context).pop();
                                    a.onTap();
                                  },
                                  child: SizedBox(
                                      height: _row,
                                      child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 16),
                                          child: Row(children: [
                                            Expanded(
                                                child: Text(a.label,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                        fontSize: 16,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                        color: a.danger
                                                            ? scheme.error
                                                            : scheme
                                                                .onSurface))),
                                            Icon(a.icon,
                                                size: 20,
                                                color: a.danger
                                                    ? scheme.error
                                                    : scheme.onSurface),
                                          ])))),
                          ]))))),
        ]));
  }
}

/// Pull to refresh in the brand's own hand: the three pieces of the Üisal
/// mark drift together as the page is pulled and lock into a house, with a
/// tap, at the point where letting go reloads. While the reload runs the
/// pieces light up in turn; when it is done the mark leaves.
///
/// Works with both scroll physics: on iOS the page stretches down under
/// the finger, on Android it holds still and the mark comes down over it.
class BrandRefresh extends StatefulWidget {
  const BrandRefresh(
      {super.key,
      required this.onRefresh,
      required this.child,
      this.edgeOffset = 0,
      this.semanticsLabel});
  final Future<void> Function() onRefresh;
  final double edgeOffset;
  final String? semanticsLabel;
  final Widget child;

  /// How far the page is pulled before letting go reloads it.
  static const trigger = 76.0;

  @override
  State<BrandRefresh> createState() => BrandRefreshState();
}

enum _Pull { idle, drag, armed, refresh, done }

class BrandRefreshState extends State<BrandRefresh>
    with TickerProviderStateMixin {
  /// 0 at rest, 1 at the trigger; follows the finger, then a spring.
  late final motor.SingleMotionController _pull =
      motor.SingleMotionController(motion: Motion.spring, vsync: this);

  /// The pieces lighting up in turn while a reload runs.
  late final _busy = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1200));
  var _mode = _Pull.idle;
  double _dragged = 0;

  bool get refreshing => _mode == _Pull.refresh;

  @override
  void dispose() {
    _pull.dispose();
    _busy.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    if (_mode == _Pull.refresh || _mode == _Pull.done) return false;
    if (n is ScrollStartNotification) {
      if (n.dragDetails != null && n.metrics.extentBefore == 0) {
        _dragged = 0;
        _set(_Pull.drag);
      }
    } else if (n is ScrollUpdateNotification) {
      if (_mode == _Pull.idle) return false;
      if (n.dragDetails == null) {
        // The finger lifted and the page is coasting.
        _release();
      } else if (n.metrics.pixels < 0) {
        // Bouncing physics: the page itself reports the stretch.
        _track(-n.metrics.pixels);
      } else if (_dragged > 0) {
        _track(_dragged - (n.scrollDelta ?? 0));
      }
    } else if (n is OverscrollNotification) {
      if (_mode == _Pull.idle || n.dragDetails == null) return false;
      // Clamping physics: add up the pull, with some resistance.
      if (n.overscroll < 0) _track(_dragged - n.overscroll * 0.55);
    } else if (n is ScrollEndNotification) {
      if (_mode != _Pull.idle) _release();
    }
    return false;
  }

  void _set(_Pull mode) {
    if (mode != _mode && mounted) setState(() => _mode = mode);
  }

  void _track(double dragged) {
    _dragged = math.max(0, dragged);
    final v = _dragged / BrandRefresh.trigger;
    // Past the trigger the mark gives a little more, then holds.
    _pull.value = v <= 1 ? v : 1 + (1 - 1 / (1 + (v - 1) * 0.6)) * 0.25;
    final armed = v >= 1;
    if (armed && _mode == _Pull.drag) {
      Haptic.thud();
      _set(_Pull.armed);
    } else if (!armed && _mode == _Pull.armed) {
      _set(_Pull.drag);
    }
  }

  void _release() {
    if (_mode == _Pull.armed) {
      unawaited(_run());
    } else {
      _dragged = 0;
      _set(_Pull.idle);
      _pull.animateTo(0);
    }
  }

  /// Reloads as if the page had been pulled.
  Future<void> refresh() => _run();

  Future<void> _run() async {
    if (_mode == _Pull.refresh) return;
    _dragged = 0;
    _set(_Pull.refresh);
    unawaited(_pull.animateTo(1));
    if (!Motion.reduced(context)) unawaited(_busy.repeat());
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) {
        _busy
          ..stop()
          ..value = 0;
        _set(_Pull.done);
        await _pull.animateTo(0);
        if (mounted) _set(_Pull.idle);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final top = MediaQuery.paddingOf(context).top + widget.edgeOffset;
    return Stack(children: [
      NotificationListener<ScrollNotification>(
          onNotification: _onScroll, child: widget.child),
      if (_mode != _Pull.idle)
        Positioned(
            top: top,
            left: 0,
            right: 0,
            child: IgnorePointer(
                child: AnimatedBuilder(
                    animation: Listenable.merge([_pull, _busy]),
                    builder: (context, _) {
                      final v = _pull.value.clamp(0.0, 1.3);
                      final shown = v.clamp(0.0, 1.0);
                      final busy = _mode == _Pull.refresh;
                      final locked =
                          busy || _mode == _Pull.armed || _mode == _Pull.done;
                      return Opacity(
                          opacity: Curves.easeOut.transform(shown),
                          child: Transform.translate(
                              offset: Offset(0, -44 + 60 * v),
                              child: Center(
                                  child: Semantics(
                                      label:
                                          busy ? widget.semanticsLabel : null,
                                      liveRegion: busy,
                                      child: Container(
                                          width: 44,
                                          height: 44,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: theme.bottomSheetTheme
                                                      .backgroundColor ??
                                                  theme.cardColor,
                                              border: dark
                                                  ? Border.all(
                                                      color: theme.dividerColor)
                                                  : null,
                                              boxShadow: dark
                                                  ? null
                                                  : [
                                                      BoxShadow(
                                                          color: Colors.black
                                                              .withValues(
                                                                  alpha: 0.10),
                                                          blurRadius: 12,
                                                          offset: const Offset(
                                                              0, 4)),
                                                    ]),
                                          child: Transform.scale(
                                              scale: locked
                                                  ? 1
                                                  : 0.86 + 0.14 * shown,
                                              child: YusalMark(
                                                  height: 24,
                                                  spread:
                                                      locked ? 0 : 1 - shown,
                                                  pulse:
                                                      busy && _busy.isAnimating
                                                          ? _busy.value
                                                          : null)))))));
                    }))),
    ]);
  }
}

/// A row of choices of any widths under one thumb: the raised pill slides
/// from the old choice to the new one and takes its width on the way,
/// where separate fills would only cross-fade. [selected] out of range
/// draws no thumb. Under reduce motion the thumb is simply at the choice.
class ThumbRow extends StatefulWidget {
  const ThumbRow(
      {super.key,
      required this.selected,
      required this.children,
      required this.color,
      required this.radius,
      this.shadow = const Color(0x14000000),
      this.inset = EdgeInsets.zero});
  final int selected;
  final List<Widget> children;
  final Color color;
  final double radius;
  final Color shadow;

  /// How far inside its choice the thumb is drawn: a choice can be as
  /// tall as a finger needs while the thumb keeps the size it is seen at.
  final EdgeInsets inset;
  @override
  State<ThumbRow> createState() => _ThumbRowState();
}

class _ThumbRowState extends State<ThumbRow>
    with SingleTickerProviderStateMixin {
  late final _c =
      AnimationController(vsync: this, duration: Motion.base, value: 1);
  final _paintKey = GlobalKey();
  var _keys = <GlobalKey>[];
  late int _from = widget.selected;

  @override
  void didUpdateWidget(ThumbRow old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected) return;
    final valid = old.selected >= 0 && old.selected < old.children.length;
    _from = valid ? old.selected : widget.selected;
    if (Motion.reduced(context) || !valid) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_keys.length != widget.children.length) {
      _keys = [for (final _ in widget.children) GlobalKey()];
    }
    return CustomPaint(
        key: _paintKey,
        painter: _ThumbPainter(
            keys: _keys,
            host: _paintKey,
            from: _from,
            to: widget.selected,
            t: CurvedAnimation(parent: _c, curve: Motion.settle),
            color: widget.color,
            radius: widget.radius,
            shadow: widget.shadow,
            inset: widget.inset),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (final (i, child) in widget.children.indexed)
            KeyedSubtree(key: _keys[i], child: child),
        ]));
  }
}

class _ThumbPainter extends CustomPainter {
  _ThumbPainter(
      {required this.keys,
      required this.host,
      required this.from,
      required this.to,
      required this.t,
      required this.color,
      required this.radius,
      required this.shadow,
      required this.inset})
      : super(repaint: t);
  final List<GlobalKey> keys;
  final GlobalKey host;
  final int from;
  final int to;
  final Animation<double> t;
  final Color color;
  final double radius;
  final Color shadow;
  final EdgeInsets inset;

  // The choices are laid out by the time the row paints, so the thumb is
  // right on the first frame and after any change of label or text size.
  Rect? _rect(int i) {
    if (i < 0 || i >= keys.length) return null;
    final box = keys[i].currentContext?.findRenderObject();
    final own = host.currentContext?.findRenderObject();
    if (box is! RenderBox || own is! RenderBox || !box.hasSize) return null;
    return inset
        .deflateRect(box.localToGlobal(Offset.zero, ancestor: own) & box.size);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final end = _rect(to);
    if (end == null) return;
    final rect = Rect.lerp(_rect(from) ?? end, end, t.value)!;
    final shape = RRect.fromRectAndRadius(
        rect, Radius.circular(math.min(radius, rect.shortestSide / 2)));
    canvas
      ..drawRRect(
          shape.shift(const Offset(0, 1)),
          Paint()
            ..color = shadow
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5))
      ..drawRRect(shape, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ThumbPainter old) =>
      old.from != from ||
      old.to != to ||
      old.color != color ||
      old.radius != radius ||
      old.shadow != shadow ||
      old.inset != inset ||
      old.keys != keys;
}

/// Lets [child] reach [over] what is beside it: it is laid out and pressed
/// at its own size but takes that much less room, so nothing around it
/// moves. For a mark or a word that needs a finger's room (`yTouch`)
/// where the page has none to give: what is seen stays as it is, what is
/// pressed grows. The reach has to stay inside the parent's own box, as it
/// does over a neighbour in a row or a column: a press outside the parent
/// never arrives.
class Reach extends SingleChildRenderObjectWidget {
  const Reach({super.key, required this.over, required Widget super.child});
  final EdgeInsetsGeometry over;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderReach(over.resolve(Directionality.of(context)));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderReach).over =
          over.resolve(Directionality.of(context));
}

class _RenderReach extends RenderShiftedBox {
  _RenderReach(this._over) : super(null);

  EdgeInsets _over;
  EdgeInsets get over => _over;
  set over(EdgeInsets value) {
    if (_over == value) return;
    _over = value;
    markNeedsLayout();
  }

  /// What the child may be: bigger than this box by its reach.
  BoxConstraints _roomFor(BoxConstraints c) => BoxConstraints(
      minWidth: c.minWidth + _over.horizontal,
      maxWidth: c.maxWidth + _over.horizontal,
      minHeight: c.minHeight + _over.vertical,
      maxHeight: c.maxHeight + _over.vertical);

  Size _less(Size child) => Size(math.max(0, child.width - _over.horizontal),
      math.max(0, child.height - _over.vertical));

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
      0, (child?.getMinIntrinsicWidth(height) ?? 0) - _over.horizontal);

  @override
  double computeMaxIntrinsicWidth(double height) => math.max(
      0, (child?.getMaxIntrinsicWidth(height) ?? 0) - _over.horizontal);

  @override
  double computeMinIntrinsicHeight(double width) =>
      math.max(0, (child?.getMinIntrinsicHeight(width) ?? 0) - _over.vertical);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      math.max(0, (child?.getMaxIntrinsicHeight(width) ?? 0) - _over.vertical);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    return constraints
        .constrain(_less(child.getDryLayout(_roomFor(constraints))));
  }

  @override
  double? computeDryBaseline(
      BoxConstraints constraints, TextBaseline baseline) {
    final at = child?.getDryBaseline(_roomFor(constraints), baseline);
    return at == null ? null : at - _over.top;
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    child.layout(_roomFor(constraints), parentUsesSize: true);
    size = constraints.constrain(_less(child.size));
    (child.parentData! as BoxParentData).offset =
        Offset(-_over.left, -_over.top);
  }

  // The child is pressed over its whole size, past the edges of this box.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;
    return result.addWithPaintOffset(
        offset: (child.parentData! as BoxParentData).offset,
        position: position,
        hitTest: (result, at) => child.hitTest(result, position: at));
  }
}

/// Swipe a row sideways to uncover its quick actions behind it, as Mail
/// does: the row follows the finger, stretches like rubber past the last
/// action and settles open or shut on a spring. A tap on the open row
/// shuts it. The actions are shortcuts: each is also reachable by a
/// visible control or the hold menu (Apple, Gestures). Pulled far past
/// the actions and let go, the row runs the first one ([actions] first
/// entry) outright.
class SwipeActions extends StatefulWidget {
  const SwipeActions(
      {super.key,
      required this.actions,
      required this.child,
      this.enabled = true});
  final List<PeekAction> Function() actions;
  final Widget child;
  final bool enabled;

  /// The room each action takes behind the row.
  static const double slot = 60;
  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions>
    with SingleTickerProviderStateMixin {
  late final motor.SingleMotionController _c =
      motor.SingleMotionController(motion: Motion.releaseSpring, vsync: this);
  List<PeekAction> _actions = const [];
  double _drag = 0;
  bool _armed = false;

  double get _open => _actions.length * SwipeActions.slot + 8;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _start(DragStartDetails d) {
    _actions = widget.actions().take(3).toList();
    _drag = _c.value;
    _armed = false;
  }

  void _update(DragUpdateDetails d, bool rtl) {
    if (_actions.isEmpty) return;
    _drag += rtl ? -d.primaryDelta! : d.primaryDelta!;
    var x = _drag.clamp(-double.infinity, 0.0);
    // Past the last action the row resists, like a rubber band.
    if (-x > _open) x = -(_open + (-x - _open) * 0.35);
    _c.value = x;
    final armed = -x > _open + 56;
    if (armed != _armed) {
      _armed = armed;
      if (armed) Haptic.thud();
    }
    setState(() {});
  }

  void _end(DragEndDetails d, bool rtl) {
    if (_actions.isEmpty) return;
    final v = (rtl ? -1 : 1) * (d.primaryVelocity ?? 0);
    if (_armed) {
      _armed = false;
      _c.animateTo(0);
      _actions.first.onTap();
      return;
    }
    final open = v < -300 || (v < 300 && -_c.value > _open / 2);
    if (open && _c.value > -_open / 2) Haptic.tick();
    _c.animateTo(open ? -_open : 0);
  }

  void _shut() => _c.animateTo(0);

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) {
          final x = _c.value;
          final shown = x < -0.5;
          final f = (_open <= 0 ? 0.0 : (-x / _open)).clamp(0.0, 1.0);
          return Stack(children: [
            if (shown)
              Positioned.fill(
                  child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        for (final (i, a) in _actions.reversed.indexed)
                          SizedBox(
                              width: SwipeActions.slot,
                              child: Center(
                                  // Each button grows in as its slot is
                                  // uncovered, the nearest one first.
                                  child: Transform.scale(
                                      scale: Curves.easeOutBack.transform(((f *
                                                  _actions.length) -
                                              (_actions.length - 1 - i) * 0.6)
                                          .clamp(0.0, 1.0)),
                                      child: Tooltip(
                                          message: a.label,
                                          child: Material(
                                              color: a.danger
                                                  ? scheme.error
                                                  : scheme
                                                      .surfaceContainerHighest,
                                              shape: const CircleBorder(),
                                              clipBehavior: Clip.antiAlias,
                                              child: InkWell(
                                                  onTap: () {
                                                    _shut();
                                                    a.onTap();
                                                  },
                                                  child: SizedBox(
                                                      width: 44,
                                                      height: 44,
                                                      child: Icon(a.icon,
                                                          size: 22,
                                                          semanticLabel:
                                                              a.label,
                                                          color: a.danger
                                                              ? scheme.onError
                                                              : scheme
                                                                  .onSurface)))))))),
                        const SizedBox(width: 4),
                      ]))),
            Transform.translate(
                offset: Offset(rtl ? -x : x, 0),
                child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onHorizontalDragStart: _start,
                    onHorizontalDragUpdate: (d) => _update(d, rtl),
                    onHorizontalDragEnd: (d) => _end(d, rtl),
                    onTap: shown ? _shut : null,
                    child: AbsorbPointer(absorbing: shown, child: child))),
          ]);
        });
  }
}
