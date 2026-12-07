import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/cupertino.dart'
    show CupertinoPageTransition, CupertinoRouteTransitionMixin;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';

import 'package:cue/cue.dart' as cue;
import 'package:motor/motor.dart' as motor;

import 'package:yusal/features/shared/ui/voice_slot.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';
import 'package:yusal/features/shared/motion/pointer.dart';
import 'package:yusal/features/shared/motion/sheet_scroll.dart';

export 'motion_stack.dart';
export 'motion_tokens.dart';
export 'pointer.dart';
export 'reveal.dart';
export 'touch.dart';

/// Fades a row in and lifts it [Motion.rise] px into place, one step after
/// the row above: ANT's entrance, used by cards, list rows and sheets.
///
/// With [index] null the row takes its step from the nearest
/// [StaggerScope]: rows that arrive together (a page's first rows, a list
/// that just loaded, a sheet opening) rise in one after another; rows built
/// after the scope's first [Motion.burst] (scrolled into view, a kept tab
/// coming back) just appear. Without a scope a null-index row does not
/// move. A row inside another staggered row does not move either, so a
/// card's own rows do not rise twice. Rows past [Motion.staggerCap] and
/// anything under reduce motion appear at once.
class Stagger extends StatefulWidget {
  const Stagger({super.key, this.index, required this.child, this.rise = true});

  /// Position in the reveal; 0 starts right away. Null: from the scope.
  final int? index;
  final Widget child;

  /// False: fade only, for a block that already slides in with its sheet.
  final bool rise;

  @override
  State<Stagger> createState() => _StaggerState();
}

class _StaggerState extends State<Stagger> with SingleTickerProviderStateMixin {
  // A motor spring per row, so a row caught mid-entrance just retargets.
  late final motor.SingleMotionController _c;
  Timer? _delay;
  bool _decided = false;
  bool _nested = false;

  /// Which way the row travels in: 1 up from below, -1 down from above.
  double _from = 1;

  /// True for a row that scrolled into view: it travels further and grows
  /// a little, so a moving list still shows each row arriving.
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    _c = motor.SingleMotionController(
        motion: Motion.rowSpring, vsync: this, initialValue: 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_decided) return;
    _decided = true;
    _nested = context.getInheritedWidgetOfExactType<_InStagger>() != null;
    if (_nested || Motion.reduced(context)) return;
    final explicit = widget.index;
    final scope =
        context.getInheritedWidgetOfExactType<_StaggerScopeMarker>()?.state;
    final int? step;
    if (scope == null || !scope.widget.enabled) {
      step = explicit;
    } else {
      final joined = scope._join();
      if (joined == null) {
        // After the first burst: a row a scroll is bringing in arrives
        // from the side it comes from. Anything else just appears.
        final way = Scrollable.maybeOf(context)?.position.userScrollDirection;
        if (way == null || way == ScrollDirection.idle) {
          step = null;
        } else {
          _revealed = true;
          _from = way == ScrollDirection.reverse ? 1 : -1;
          step = 0;
        }
      } else {
        step = explicit ?? joined;
      }
    }
    if (step == null || step < 0 || step > Motion.staggerCap) return;
    _c.value = 0;
    final delay = Motion.staggerStep * step;
    if (delay == Duration.zero) {
      _c.animateTo(1);
    } else {
      _delay = Timer(delay, () {
        if (mounted) _c.animateTo(1);
      });
    }
  }

  @override
  void dispose() {
    _delay?.cancel();
    _c.dispose();
    super.dispose();
  }

  // Always the same wrappers, so the row's own subtree (and its state) is
  // never rebuilt when the entrance starts or ends. At rest they are a
  // full opacity and a zero offset, which paint as nothing.
  @override
  Widget build(BuildContext context) {
    if (_nested) return widget.child;
    return _InStagger(
        child: AnimatedBuilder(
            animation: _c,
            child: widget.child,
            builder: (context, child) {
              final v = _c.value.clamp(0.0, 1.0);
              final rest = v >= 0.999;
              final travel = _revealed ? Motion.reveal : Motion.rise;
              Widget row = Transform.translate(
                  offset: Offset(0,
                      widget.rise && !rest ? _from * travel * (1 - v) : 0),
                  child: child);
              if (_revealed && widget.rise && !rest) {
                row = Transform.scale(
                    scale: Motion.revealScale + (1 - Motion.revealScale) * v,
                    child: row);
              }
              return Opacity(
                  alwaysIncludeSemantics: true,
                  opacity: rest ? 1 : v,
                  child: row);
            }));
  }
}

class _InStagger extends InheritedWidget {
  const _InStagger({required super.child});
  @override
  bool updateShouldNotify(_InStagger oldWidget) => false;
}

/// Groups the rows of one page, tab or sheet for [Stagger]. Like
/// flutter_animate, an entrance plays once per mount: the scope's first
/// burst of rows rises in, and every row built after that just appears.
/// Every pushed page and every shell tab has one.
class StaggerScope extends StatefulWidget {
  const StaggerScope({super.key, this.enabled = true, required this.child});
  final bool enabled;
  final Widget child;

  /// True under an enabled scope (sheets, pages, tabs).
  static bool of(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<_StaggerScopeMarker>()
          ?.state
          .widget
          .enabled ??
      false;

  @override
  State<StaggerScope> createState() => _StaggerScopeState();
}

class _StaggerScopeState extends State<StaggerScope> {
  DateTime? _burstStart;
  int _burstCount = 0;

  /// The step a newly built row plays at, or null to just appear.
  int? _join() {
    final now = DateTime.now();
    final start = _burstStart ??= now;
    if (now.difference(start) > Motion.burst) return null;
    return _burstCount++;
  }

  @override
  Widget build(BuildContext context) =>
      _StaggerScopeMarker(state: this, child: widget.child);
}

class _StaggerScopeMarker extends InheritedWidget {
  const _StaggerScopeMarker({required this.state, required super.child});
  final _StaggerScopeState state;
  @override
  bool updateShouldNotify(_StaggerScopeMarker oldWidget) => false;
}

/// The app's bottom sheet, with ANT's account-switcher feel: it settles up
/// on [Motion.settle], its content fades in behind it, list rows inside
/// rise in one by one, and opening it gives a light tap (pass
/// `haptic: false` for a sheet that opens on its own). It can be pulled
/// down by any part of it, its list included ([SheetDragToDismiss]).
Future<T?> showMotionSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  String? barrierLabel,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  Color? barrierColor,
  bool isScrollControlled = false,
  double scrollControlDisabledMaxHeightRatio = 9.0 / 16.0,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool useSafeArea = false,
  RouteSettings? routeSettings,
  AnimationController? transitionAnimationController,
  Offset? anchorPoint,
  AnimationStyle? sheetAnimationStyle,
  bool? requestFocus,
  bool haptic = true,
}) {
  final reduced = Motion.reduced(context);
  final style = sheetAnimationStyle ??
      (reduced ? AnimationStyle.noAnimation : Motion.sheetStyle);
  if (haptic) HapticFeedback.lightImpact();
  // The assistant's orb steps aside: a sheet's own buttons are under it.
  VoiceSlot.hidden.value++;
  return showModalBottomSheet<T>(
          context: context,
          builder: (context) {
            // No grabber: these sheets have one height, and a pull anywhere
            // on them closes them. The space it took stays as top margin.
            final content = Padding(
                padding: const EdgeInsets.only(top: 14),
                child: StaggerScope(
                    enabled: !reduced,
                    child: Stagger(
                        index: 0,
                        rise: false,
                        child: Builder(builder: builder))));
            // A drag on the sheet's list moves the sheet too, not just a
            // drag on its handle.
            return enableDrag
                ? SheetDragToDismiss(
                    // Material's own curve when the style names none.
                    curve: style.curve ?? Easing.legacyDecelerate,
                    child: content)
                : content;
          },
          backgroundColor: backgroundColor,
          barrierLabel: barrierLabel,
          elevation: elevation,
          shape: shape,
          clipBehavior: clipBehavior,
          constraints: constraints,
          barrierColor: barrierColor,
          isScrollControlled: isScrollControlled,
          scrollControlDisabledMaxHeightRatio:
              scrollControlDisabledMaxHeightRatio,
          useRootNavigator: useRootNavigator,
          isDismissible: isDismissible,
          enableDrag: enableDrag,
          showDragHandle: false,
          useSafeArea: useSafeArea,
          routeSettings: routeSettings,
          transitionAnimationController: transitionAnimationController,
          anchorPoint: anchorPoint,
          // Reduce motion: no slide, the sheet is simply there.
          sheetAnimationStyle: style,
          requestFocus: requestFocus)
      .whenComplete(() => VoiceSlot.hidden.value--);
}

/// Cards shrink a touch under the finger ([Motion.pressScale]) and settle
/// back on release with a hint of spring, instead of a ripple. A quick tap
/// still shows the press briefly, so it never reads as missed; a touch
/// that turns into a scroll lets go at once. Not for full-width list rows.
class Pressable extends StatefulWidget {
  const Pressable(
      {super.key,
      this.enabled = true,
      this.scale = Motion.pressScale,
      this.tilt = true,
      this.light = true,
      this.borderRadius = const BorderRadius.all(Radius.circular(20)),
      required this.child});
  final bool enabled;
  final double scale;

  /// A large card also leans a degree or two toward the finger, as a
  /// sheet of card gives where it is pressed.
  final bool tilt;

  /// A soft light under the finger while the card is held, the touch
  /// answer to a mouse's spotlight. Clipped to [borderRadius].
  final bool light;
  final BorderRadius borderRadius;
  final Widget child;

  /// How far a tilting card leans at its edge, in radians.
  static const double lean = 0.075;

  /// A card under a mouse pointer comes up to this.
  static const double hoverScale = 1.012;
  /// Whether the [Pressable] around [context] has a mouse over it, so a
  /// card can deepen its shadow as it comes up. False on touch.
  static bool hovering(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PressHover>()?.hover ??
      false;

  @override
  State<Pressable> createState() => _PressableState();
}

/// The light a held card takes under the finger: a warm pool that fades
/// out toward the card's edges, strongest when the press is deepest.
class _TouchLight extends CustomPainter {
  // YTokens.glow and YTokens.ember; motion sits below the theme.
  static const _glow = Color(0xffFFE2C4);
  static const _ember = Color(0xffFFB877);

  const _TouchLight(this.at, this.strength, this.borderRadius);
  final Offset at;
  final double strength;
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (strength <= 0 || size.isEmpty) return;
    final r = math.max(96.0, size.longestSide * 0.7);
    canvas
      ..save()
      ..clipRRect(borderRadius.toRRect(Offset.zero & size))
      ..drawCircle(
          at,
          r,
          Paint()
            ..shader = ui.Gradient.radial(at, r, [
              _glow.withValues(alpha: 0.42 * strength),
              _ember.withValues(alpha: 0.16 * strength),
              _ember.withValues(alpha: 0),
            ], const [
              0,
              0.45,
              1
            ]))
      ..restore();
  }

  @override
  bool shouldRepaint(_TouchLight old) =>
      old.at != at ||
      old.strength != strength ||
      old.borderRadius != borderRadius;
}

class _PressHover extends InheritedWidget {
  const _PressHover({required this.hover, required super.child});
  final bool hover;
  @override
  bool updateShouldNotify(_PressHover old) => old.hover != hover;
}

class _PressableState extends State<Pressable> {
  bool _pressed = false;
  bool _hover = false;
  Timer? _wait;
  Timer? _release;
  Offset? _origin;

  /// Where the finger landed, from -1 to 1 across the card on each axis.
  Offset _at = Offset.zero;

  /// The same place in the card's own pixels, for the light.
  Offset _spot = Offset.zero;

  /// Where the mouse is over a tilting card, -1 to 1: it leans toward it.
  final _hoverAt = ValueNotifier(Offset.zero);

  void _hoverMove(PointerHoverEvent e) {
    if (!widget.tilt) return;
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      _hoverAt.value = leanAt(e.localPosition, box.size);
    }
  }

  void _set(bool down) {
    if (mounted && down != _pressed) setState(() => _pressed = down);
  }

  void _down(PointerDownEvent e) {
    if (!widget.enabled || Motion.reduced(context)) return;
    _release?.cancel();
    _origin = e.position;
    if (widget.tilt || widget.light) {
      final box = context.findRenderObject();
      if (box is RenderBox && box.hasSize && !box.size.isEmpty) {
        final local = box.globalToLocal(e.position);
        _spot = local;
        _at = Offset((local.dx / box.size.width * 2 - 1).clamp(-1.0, 1.0),
            (local.dy / box.size.height * 2 - 1).clamp(-1.0, 1.0));
      }
    }
    _wait?.cancel();
    // A short wait, so a finger that starts a scroll does not squeeze every
    // card it lands on.
    _wait = Timer(Motion.pressDelay, () => _set(true));
  }

  void _move(PointerMoveEvent e) {
    final o = _origin;
    if (o != null && (e.position - o).distance > kTouchSlop) _cancel();
  }

  void _up(PointerUpEvent e) {
    if (_origin == null) return;
    _origin = null;
    if (_wait?.isActive ?? false) {
      // A quick tap: still show the press, briefly.
      _wait!.cancel();
      _set(true);
      _release = Timer(Motion.press, () => _set(false));
    } else {
      _set(false);
    }
  }

  void _cancel([PointerEvent? _]) {
    _origin = null;
    _wait?.cancel();
    _set(false);
  }

  @override
  void dispose() {
    _wait?.cancel();
    _release?.cancel();
    _hoverAt.dispose();
    super.dispose();
  }

  // A spring, not a timed tween: quick down, a snappy settle back, and a
  // press-release-press picks up from wherever the card is.
  @override
  Widget build(BuildContext context) {
    final lift = _hover && widget.enabled && !Motion.reduced(context);
    final pressable = Listener(
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _cancel,
        child: motor.SingleMotionBuilder(
            motion: _pressed ? Motion.quickSpring : Motion.cardRelease,
            value: _pressed
                ? widget.scale
                : lift
                    ? Pressable.hoverScale
                    : 1.0,
            child: widget.child,
            builder: (context, scale, child) {
              var lit = child;
              if (widget.light && scale < 0.9995 && widget.scale < 1) {
                final p =
                    ((1 - scale) / (1 - widget.scale)).clamp(0.0, 1.0);
                lit = CustomPaint(
                    foregroundPainter:
                        _TouchLight(_spot, p, widget.borderRadius),
                    child: child);
              }
              if (widget.tilt && lift && scale >= 1) {
                // Under the mouse a large card comes up and leans a
                // little toward the pointer (Apple, Pointing devices:
                // "Use hover for large elements").
                return ValueListenableBuilder<Offset>(
                    valueListenable: _hoverAt,
                    child: lit,
                    builder: (context, at, child) => Transform(
                        alignment: Alignment.center,
                        transform: leanTransform(at, hoverLean, scale),
                        child: child));
              }
              if (!widget.tilt || scale >= 0.9995) {
                return Transform.scale(scale: scale, child: lit);
              }
              // How far into the press the card is, 0 to 1 (and a touch
              // past it while the spring settles).
              final p = (1 - scale) / (1 - widget.scale);
              return Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0009)
                    ..rotateX(-_at.dy * Pressable.lean * p)
                    ..rotateY(_at.dx * Pressable.lean * p)
                    ..scaleByDouble(scale, scale, 1, 1),
                  child: lit);
            }));
    // Only a mouse hovers; a finger never enters.
    return MouseRegion(
        opaque: false,
        cursor: widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
        onEnter: (_) => setState(() => _hover = true),
        onHover: widget.tilt ? _hoverMove : null,
        onExit: (_) => setState(() {
              _hover = false;
              _hoverAt.value = Offset.zero;
            }),
        child: _PressHover(hover: lift, child: pressable));
  }
}

/// The app's press feedback in place of Material's ripple: a warm bloom,
/// like a drop of ink taken up by paper. It starts soft-edged under the
/// finger and soaks outward in [Motion.enter] along [Motion.settle] until
/// the whole control holds one even tint; there is no hard ring and
/// nothing bounces. The tint comes up in [Motion.press], holds while the
/// finger rests, and fades in [Motion.fast] once it lifts. A quick tap
/// still reaches the full tint before fading, so it never reads as
/// missed; a press that turns into a scroll just fades from wherever it
/// got to. With reduce motion on nothing spreads: the control takes the
/// even tint at once.
///
/// Set once as `ThemeData.splashFactory` (with a transparent
/// `highlightColor`, so the tint is not drawn twice); every [InkWell],
/// list tile and button then uses it. Cards keep [Pressable]'s scale and
/// no tint.
class PressTint extends InteractiveInkFeature {
  PressTint({
    required MaterialInkController controller,
    required super.referenceBox,
    required super.color,
    required TextDirection textDirection,
    Offset? position,
    bool containedInkWell = true,
    RectCallback? rectCallback,
    BorderRadius? borderRadius,
    super.customBorder,
    double? radius,
    super.onRemoved,
  })  : _textDirection = textDirection,
        _origin = position,
        _contained = containedInkWell,
        _rect = rectCallback,
        _borderRadius = borderRadius ?? BorderRadius.zero,
        _radius = radius ?? Material.defaultSplashRadius,
        super(controller: controller) {
    _t = AnimationController(
        vsync: controller.vsync,
        duration: Motion.press,
        reverseDuration: Motion.fast)
      ..addListener(controller.markNeedsPaint)
      ..addStatusListener(_onStatus)
      ..forward();
    final still = WidgetsBinding
        .instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    _spread = AnimationController(
        vsync: controller.vsync, duration: Motion.enter, value: still ? 1 : 0)
      ..addListener(controller.markNeedsPaint)
      ..forward();
    controller.addInkFeature(this);
  }

  static const InteractiveInkFeatureFactory splashFactory = _PressTintFactory();

  /// Where the bloom starts, as a share of the distance it has to cover.
  static const _start = 0.18;

  /// The bloom's soft edge, as a share of its radius.
  static const _feather = 0.45;

  final TextDirection _textDirection;
  final Offset? _origin;
  final bool _contained;
  final RectCallback? _rect;
  final BorderRadius _borderRadius;
  final double _radius;
  late final AnimationController _t;
  late final AnimationController _spread;
  bool _released = false;

  void _onStatus(AnimationStatus s) {
    if (s == AnimationStatus.completed && _released) _t.reverse();
    if (s == AnimationStatus.dismissed && _released) dispose();
  }

  /// The finger lifted on the control: finish coming up, then fade.
  @override
  void confirm() {
    if (_released) return;
    _released = true;
    if (_t.isCompleted) _t.reverse();
  }

  /// The press became a scroll or left the control: fade from here.
  @override
  void cancel() {
    if (_released) return;
    _released = true;
    _t.reverse();
  }

  @override
  void dispose() {
    _t.dispose();
    _spread.dispose();
    super.dispose();
  }

  /// A soft-edged disc of the tint: solid to `1 - _feather` of [radius],
  /// clear at its rim.
  Paint _bloom(Offset centre, double radius, Color tint) => Paint()
    ..shader = ui.Gradient.radial(centre, radius,
        [tint, tint, tint.withValues(alpha: 0)], const [0, 1 - _feather, 1]);

  @override
  void paintFeature(Canvas canvas, Matrix4 transform) {
    final v = Curves.easeOut.transform(_t.value);
    if (v == 0) return;
    final tint = color.withValues(alpha: color.a * v);
    final spread = Motion.settle.transform(_spread.value);
    final grown = _start + (1 - _start) * spread;
    canvas
      ..save()
      ..transform(transform.storage);
    if (_contained) {
      final rect = _rect?.call() ?? Offset.zero & referenceBox.size;
      final border = customBorder;
      if (border != null) {
        canvas
            .clipPath(border.getOuterPath(rect, textDirection: _textDirection));
      } else if (_borderRadius != BorderRadius.zero) {
        canvas.clipRRect(_borderRadius.toRRect(rect));
      } else {
        canvas.clipRect(rect);
      }
      if (spread >= 1) {
        canvas.drawRect(rect, Paint()..color = tint);
      } else {
        final origin = _origin ?? rect.center;
        // Far enough that the solid part of the disc reaches the
        // farthest corner: the end state is the even tint.
        final reach = math.max(
                math.max((rect.topLeft - origin).distance,
                    (rect.topRight - origin).distance),
                math.max((rect.bottomLeft - origin).distance,
                    (rect.bottomRight - origin).distance)) /
            (1 - _feather);
        canvas.drawRect(rect, _bloom(origin, reach * grown, tint));
      }
    } else {
      // An unbounded response (a bare icon): a disc behind it, centred
      // on the control, not on the finger, firming up from its middle.
      final centre = referenceBox.size.center(Offset.zero);
      if (spread >= 1) {
        canvas.drawCircle(centre, _radius, Paint()..color = tint);
      } else {
        canvas
          ..clipPath(
              Path()..addOval(Rect.fromCircle(center: centre, radius: _radius)))
          ..drawCircle(centre, _radius,
              _bloom(centre, _radius / (1 - _feather) * grown, tint));
      }
    }
    canvas.restore();
  }
}

class _PressTintFactory extends InteractiveInkFeatureFactory {
  const _PressTintFactory();

  @override
  InteractiveInkFeature create({
    required MaterialInkController controller,
    required RenderBox referenceBox,
    required Offset position,
    required Color color,
    required TextDirection textDirection,
    bool containedInkWell = false,
    RectCallback? rectCallback,
    BorderRadius? borderRadius,
    ShapeBorder? customBorder,
    double? radius,
    VoidCallback? onRemoved,
  }) =>
      PressTint(
          controller: controller,
          referenceBox: referenceBox,
          color: color,
          textDirection: textDirection,
          containedInkWell: containedInkWell,
          rectCallback: rectCallback,
          borderRadius: borderRadius,
          position: position,
          customBorder: customBorder,
          radius: radius,
          onRemoved: onRemoved);
}

/// The app's one bounce: when [active] turns true (saved), the child dips
/// to [Motion.popFrom] and a bouncy spring carries it past 1 and home.
/// Un-saving stays still. The caller adds `HapticFeedback.lightImpact()`.
class PopOnActive extends StatefulWidget {
  const PopOnActive({super.key, required this.active, required this.child});
  final bool active;
  final Widget child;
  @override
  State<PopOnActive> createState() => _PopOnActiveState();
}

class _PopOnActiveState extends State<PopOnActive>
    with SingleTickerProviderStateMixin {
  late final motor.SingleMotionController _c = motor.SingleMotionController(
      motion: Motion.popSpring, vsync: this, initialValue: 1);

  @override
  void didUpdateWidget(PopOnActive old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active && !Motion.reduced(context)) {
      // Hitstop: the dip is held for a beat before the bounce, so the
      // choice lands with a little weight.
      _c.value = Motion.popFrom;
      _hold?.cancel();
      _hold = Timer(Motion.hitstop, () {
        if (mounted) _c.animateTo(1);
      });
    }
  }

  Timer? _hold;

  @override
  void dispose() {
    _hold?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) =>
          Transform.scale(scale: _c.value, child: child));
}

/// One control changing state (apply → applied): the new state fades in
/// from [Motion.switchScale] on cue's smooth spring, so it reads as an
/// answer. Key the child by its state:
/// `StateSwitcher(child: KeyedSubtree(key: ValueKey(state), child: ...))`.
class StateSwitcher extends StatelessWidget {
  const StateSwitcher({super.key, required this.child, this.alignment});
  final Widget child;
  final AlignmentGeometry? alignment;

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    return cue.Cue.onChange(
        value: child.key,
        motion: const cue.CueMotion.smooth(),
        acts: [
          const cue.OpacityAct.fadeIn(),
          cue.ScaleAct(
              from: Motion.switchScale,
              alignment: alignment ?? AlignmentDirectional.center),
        ],
        child: child);
  }
}

/// Skeleton → content: a [Motion.fadeIn] cross-fade, pinned to the top so
/// the page does not jump. Key both sides:
/// `FadeSwitcher(child: loading ? Skeleton(key: ValueKey('loading')) : ...)`.
class FadeSwitcher extends StatelessWidget {
  const FadeSwitcher({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
      duration: Motion.fadeIn,
      switchInCurve: Curves.easeOut,
      switchOutCurve: Curves.easeOut,
      // Pass the parent's constraints through, so content lays out exactly
      // as it would without the fade.
      layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          fit: StackFit.passthrough,
          children: [...previous, if (current != null) current]),
      child: child);
}

/// Pending shared-element hand-offs: a source reserves its tag on touch,
/// the next detail page claims it. Unclaimed reservations go stale.
abstract final class _HeroBook {
  static const _ttl = Duration(seconds: 3);
  static final _pending = <String, (Object, DateTime)>{};

  static void reserve(String key, Object tag) =>
      _pending[key] = (tag, DateTime.now());

  /// Tags already claimed by a page, so a target that is rebuilt (a
  /// skeleton giving way to content) keeps the same tag for the flight back.
  static final _claimed = Expando<Map<String, Object>>();

  static Object? claim(String key, ModalRoute<Object?>? route) {
    final owned = route == null ? null : _claimed[route];
    if (owned != null && owned.containsKey(key)) return owned[key];
    final e = _pending.remove(key);
    if (e == null || DateTime.now().difference(e.$2) > _ttl) return null;
    if (route != null) (_claimed[route] ??= {})[key] = e.$1;
    return e.$1;
  }
}

/// A unique hero tag; identity is the point.
class _HeroTag {
  _HeroTag(this.key);
  final String key;
  @override
  String toString() => 'HeroTag($key)#${identityHashCode(this)}';
}

/// A list photo or avatar that can fly into a detail page's [HeroTarget]
/// with the same [heroKey]. Each source has its own tag, so the same item
/// twice on one screen (carousel and list) never collides.
class HeroSource extends StatefulWidget {
  const HeroSource(
      {super.key,
      required this.heroKey,
      required this.child,
      this.borderRadius = BorderRadius.zero});
  final String heroKey;
  final BorderRadius borderRadius;
  final Widget child;
  @override
  State<HeroSource> createState() => _HeroSourceState();
}

class _HeroSourceState extends State<HeroSource> {
  late final _tag = _HeroTag(widget.heroKey);
  _HeroTapAreaState? _area;

  void _reserve() => _HeroBook.reserve(widget.heroKey, _tag);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final area =
        context.dependOnInheritedWidgetOfExactType<_HeroTapAreaScope>()?.state;
    if (area != _area) {
      _area?._sources.remove(this);
      _area = area?.._sources.add(this);
    }
  }

  @override
  void dispose() {
    _area?._sources.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frame = _HeroFrame(radius: widget.borderRadius, child: widget.child);
    if (Motion.reduced(context)) return frame;
    return Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _reserve(),
        child: Hero(tag: _tag, flightShuttleBuilder: _shuttle, child: frame));
  }
}

/// A whole card that opens a detail page: a touch anywhere on it, not only
/// on the picture, readies its [HeroSource]s to fly.
class HeroTapArea extends StatefulWidget {
  const HeroTapArea({super.key, required this.child});
  final Widget child;
  @override
  State<HeroTapArea> createState() => _HeroTapAreaState();
}

class _HeroTapAreaState extends State<HeroTapArea> {
  final _sources = <_HeroSourceState>{};

  @override
  Widget build(BuildContext context) => Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) {
        if (Motion.reduced(context)) return;
        for (final s in _sources) {
          s._reserve();
        }
      },
      child: _HeroTapAreaScope(state: this, child: widget.child));
}

class _HeroTapAreaScope extends InheritedWidget {
  const _HeroTapAreaScope({required this.state, required super.child});
  final _HeroTapAreaState state;
  @override
  bool updateShouldNotify(_HeroTapAreaScope old) => state != old.state;
}

/// The detail page's end of a shared-element flight. Only flies when the
/// page was opened from a touched [HeroSource]; from a notification or a
/// deep link it simply appears.
class HeroTarget extends StatefulWidget {
  const HeroTarget(
      {super.key,
      required this.heroKey,
      required this.child,
      this.borderRadius = BorderRadius.zero,
      this.cropInFlight = true});
  final String heroKey;
  final BorderRadius borderRadius;
  final Widget child;

  /// True (photos): the flight shows this page's picture at its own size,
  /// cropped like `BoxFit.cover`. False (a drawing contained on its sheet):
  /// the picture is laid out at each frame's size, so it morphs exactly.
  final bool cropInFlight;
  @override
  State<HeroTarget> createState() => _HeroTargetState();
}

class _HeroTargetState extends State<HeroTarget> {
  Object? _tag;
  bool _claimed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_claimed) return;
    _claimed = true;
    final tag = _HeroBook.claim(widget.heroKey, ModalRoute.of(context));
    if (!Motion.reduced(context)) _tag = tag;
  }

  @override
  Widget build(BuildContext context) {
    final frame = _HeroFrame(
        radius: widget.borderRadius,
        crop: widget.cropInFlight,
        child: widget.child);
    final tag = _tag;
    return tag == null
        ? frame
        : Hero(tag: tag, flightShuttleBuilder: _shuttle, child: frame);
  }
}

class _HeroFrame extends StatelessWidget {
  const _HeroFrame(
      {required this.radius, required this.child, this.crop = true});
  final BorderRadius radius;
  final bool crop;
  final Widget child;
  @override
  Widget build(BuildContext context) => radius == BorderRadius.zero
      ? child
      : ClipRRect(borderRadius: radius, child: child);
}

/// Flies the detail page's picture, cropped like `BoxFit.cover`, so a 7:5
/// list cover and a wide detail photo morph without stretching; or, for a
/// target that asks not to be cropped, laid out at the flight's size.
Widget _shuttle(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromContext,
    BuildContext toContext) {
  final from = (fromContext.widget as Hero).child as _HeroFrame;
  final to = (toContext.widget as Hero).child as _HeroFrame;
  final push = direction == HeroFlightDirection.push;
  final (src, dst) = push ? (from, to) : (to, from);
  final box = (push ? toContext : fromContext).findRenderObject();
  final size = box is RenderBox && box.hasSize ? box.size : null;
  final picture = size == null || !dst.crop
      ? dst.child
      : FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox.fromSize(size: size, child: dst.child));
  return AnimatedBuilder(
      animation: animation,
      child: picture,
      builder: (context, child) => ClipRRect(
          borderRadius:
              BorderRadius.lerp(src.radius, dst.radius, animation.value)!,
          child: child));
}

/// One way into a page on every platform, as in ANT: the iOS slide with
/// its swipe back (Android's default zoom read as a different app). Each
/// page gets its own [StaggerScope], so its first rows rise in. Under
/// reduce motion the slide becomes a plain fade.
// Built on CupertinoRouteTransitionMixin rather than
// CupertinoPageTransitionsBuilder, which moved from material to cupertino
// between Flutter releases; the mixin's transition is the same one.
class MotionPageTransitionsBuilder extends PageTransitionsBuilder {
  const MotionPageTransitionsBuilder();

  @override
  Duration get transitionDuration =>
      CupertinoRouteTransitionMixin.kTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      CupertinoPageTransition.delegatedTransition;

  @override
  Widget buildTransitions<T>(
      PageRoute<T> route,
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child) {
    final page = StaggerScope(child: child);
    if (Motion.reduced(context)) {
      return FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: page);
    }
    return CupertinoRouteTransitionMixin.buildPageTransitions<T>(
        route, context, animation, secondaryAnimation, page);
  }
}

/// The page transitions to put in `ThemeData.pageTransitionsTheme`.
const motionPageTransitions = PageTransitionsTheme(builders: {
  TargetPlatform.android: MotionPageTransitionsBuilder(),
  TargetPlatform.iOS: MotionPageTransitionsBuilder(),
  TargetPlatform.macOS: MotionPageTransitionsBuilder(),
  TargetPlatform.linux: MotionPageTransitionsBuilder(),
  TargetPlatform.windows: MotionPageTransitionsBuilder(),
  TargetPlatform.fuchsia: MotionPageTransitionsBuilder(),
});

/// Content that replaces other content in place (an editor tab's page):
/// when [value] changes the child fades in over [Motion.fadeIn]. Nothing of
/// the old content is kept, so a page that owns global keys can use it.
class FadeOnChange extends StatefulWidget {
  const FadeOnChange(
      {super.key,
      required this.value,
      required this.child,
      this.lift = const {}});
  final Object? value;
  final Widget child;

  /// Values that are views of one thing (a plan and its 3D model): a
  /// change between two of them also tips the new view up into place, as
  /// if the drawing stood up or lay back down, instead of only fading.
  final Set<Object?> lift;
  @override
  State<FadeOnChange> createState() => _FadeOnChangeState();
}

class _FadeOnChangeState extends State<FadeOnChange>
    with SingleTickerProviderStateMixin {
  late final _c =
      AnimationController(vsync: this, duration: Motion.fadeIn, value: 1);
  late final _fade = CurvedAnimation(parent: _c, curve: Curves.easeOut);
  late final _settle = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  /// Which way the new view tips in; 0 when it only fades.
  double _tip = 0;

  @override
  void didUpdateWidget(FadeOnChange old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !Motion.reduced(context)) {
      final lifted = widget.lift.contains(old.value) &&
          widget.lift.contains(widget.value);
      // The first of the set is the flat one: leaving it stands up,
      // coming back to it lies down.
      _tip = !lifted
          ? 0
          : widget.value == widget.lift.first
              ? -1
              : 1;
      _c
        ..duration =
            lifted ? const Duration(milliseconds: 420) : Motion.fadeIn
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _settle.dispose();
    _fade.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
      opacity: _fade,
      child: AnimatedBuilder(
          animation: _settle,
          child: widget.child,
          builder: (context, child) {
            final left = 1 - _settle.value;
            if (_tip == 0 || left == 0) return child!;
            return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0011)
                  ..rotateX(_tip * 0.42 * left)
                  ..scaleByDouble(1 - 0.06 * left, 1 - 0.06 * left, 1, 1),
                child: child);
          }));
}

/// Something that arrives over the page from below (the card of a selected
/// room): it fades in and settles up [distance] px on [Motion.spring]. Key
/// it by what it shows, so the next selection rises in again. [haptic]
/// gives the light click of a choice as it appears.
class RiseIn extends StatefulWidget {
  const RiseIn(
      {super.key,
      required this.child,
      this.distance = 16,
      this.haptic = false});
  final Widget child;
  final double distance;
  final bool haptic;
  @override
  State<RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<RiseIn> with SingleTickerProviderStateMixin {
  late final motor.SingleMotionController _c = motor.SingleMotionController(
      motion: Motion.spring, vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.haptic) HapticFeedback.selectionClick();
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      _c.animateTo(1);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        // A spring rests a hair short of 1; an opacity of exactly 1 costs
        // no layer, so the settled card is drawn as if it were plain.
        final done = _c.value > 0.999;
        final v = done ? 1.0 : _c.value.clamp(0.0, 1.0);
        return Opacity(
            opacity: v,
            child: Transform.translate(
                offset: Offset(
                    0, done ? 0 : widget.distance * (1 - _c.value)),
                child: child));
      });
}

/// Where the next [ZoomPageRoute] grows from: the card or picture that was
/// just touched. A mark goes stale after a few seconds, so a page opened
/// some other way (by voice, from a link) slides in as usual.
abstract final class ZoomOrigin {
  static const _ttl = Duration(seconds: 3);
  static Rect? _rect;
  static DateTime? _at;

  /// Marks the box of [context] as the place the next page comes out of.
  static void mark(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    _rect = box.localToGlobal(Offset.zero) & box.size;
    _at = DateTime.now();
  }

  static Rect? _take() {
    final rect = _rect;
    final at = _at;
    _rect = null;
    _at = null;
    if (rect == null || at == null) return null;
    return DateTime.now().difference(at) > _ttl ? null : rect;
  }
}

/// A card that opens a full page of the same thing (a design opening in
/// the editor): touching it marks it as the [ZoomOrigin].
class ZoomSource extends StatelessWidget {
  const ZoomSource({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => ZoomOrigin.mark(context),
      child: child);
}

/// A page that grows out of the card that opened it and shrinks back into
/// it, as iOS opens a photo or an app: the page is the card, larger. With
/// no fresh [ZoomOrigin], or under reduce motion, it is the usual slide.
class ZoomPageRoute<T> extends MaterialPageRoute<T> {
  ZoomPageRoute({required super.builder, super.settings})
      : _origin = ZoomOrigin._take();
  final Rect? _origin;

  bool _zooms(BuildContext context) =>
      _origin != null && !Motion.reduced(context);

  @override
  Duration get transitionDuration =>
      _origin == null ? super.transitionDuration : Motion.slow;

  @override
  Duration get reverseTransitionDuration =>
      _origin == null ? super.reverseTransitionDuration : Motion.enter;

  // The page underneath stays where it is: the card grows out of it.
  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      _origin == null ? super.delegatedTransition : null;

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    if (!_zooms(context)) {
      return super
          .buildTransitions(context, animation, secondaryAnimation, child);
    }
    final origin = _origin!;
    final curved = CurvedAnimation(
        parent: animation,
        curve: Motion.settle,
        reverseCurve: Curves.easeInCubic);
    return LayoutBuilder(builder: (context, constraints) {
      final full = Offset.zero & constraints.biggest;
      return AnimatedBuilder(
          animation: curved,
          child: child,
          builder: (context, child) {
            final v = curved.value;
            if (v >= 1) return child!;
            final rect = Rect.lerp(origin, full, v)!;
            return Stack(children: [
              Positioned.fromRect(
                  rect: rect,
                  child: Opacity(
                      // Solid early, so the card is seen growing rather
                      // than a page fading in.
                      opacity: (v / 0.3).clamp(0.0, 1.0),
                      child: ClipRRect(
                          borderRadius:
                              BorderRadius.circular(ui.lerpDouble(20, 0, v)!),
                          child: FittedBox(
                              fit: BoxFit.cover,
                              alignment: Alignment.topCenter,
                              child: SizedBox.fromSize(
                                  size: full.size, child: child)))))
            ]);
          });
    });
  }
}

/// Opens a picture or a drawing as a lightbox: the page behind dims and
/// stays in sight, and the picture comes up out of it, growing a little
/// as it arrives. Going back, it sinks away faster than it came. Under
/// reduce motion it only fades.
class LightboxRoute<T> extends PageRoute<T> {
  LightboxRoute({required this.builder, super.settings})
      : super(fullscreenDialog: true);
  final WidgetBuilder builder;

  @override
  bool get opaque => false;
  @override
  bool get barrierDismissible => false;
  @override
  Color get barrierColor => const Color(0xB8000000);
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => Motion.enter;
  @override
  Duration get reverseTransitionDuration => Motion.exit;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation) =>
      builder(context);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation, Widget child) {
    final a = CurvedAnimation(
        parent: animation,
        curve: Motion.settle,
        reverseCurve: Curves.easeInCubic);
    final fade = FadeTransition(opacity: a, child: child);
    if (Motion.reduced(context)) return fade;
    return ScaleTransition(
        scale: a.drive(Tween(begin: 0.9, end: 1.0)), child: fade);
  }
}
