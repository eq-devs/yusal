import 'package:flutter/widgets.dart';
import 'package:motor/motor.dart' as motor;

/// Motion tokens, after the ANT Community app's motion: short, light,
/// decelerating, and only where something just happened. ANT is a little
/// livelier than the restrained kit it replaces: cards give more under the
/// finger and settle back with a hint of spring, rows rise further, and
/// lists that load rise in the same way as a page's first rows.
///
/// Rules (keep them when adding motion):
/// 1. Animate opacity, scale ([pressScale]–1.0) and at most [rise] px of
///    movement. Nothing else.
/// 2. Durations and springs come from these tokens; the timed curve is
///    [settle].
/// 3. Rows rise in one after another when a page, tab or sheet shows and
///    when a list loads: at most [staggerCap] steps, [staggerStep] apart.
///    Rows built after the first [burst] of a scope (scrolled into view, a
///    tab coming back) just appear.
/// 4. One thing performs at a time. Four things may loop, and only while
///    they are on screen and reduce motion is off: a skeleton's breathing,
///    an aurora backdrop, the assistant's orb and a marquee.
/// 5. A bounce ([popSpring]) marks a choice landing: the saved heart, the
///    icon of the tab just opened, the star just given. A card let go
///    also comes back a little past its size ([cardRelease]) so a finger
///    feels it answer.
/// 6. With reduce motion on: no offsets, no scale, no shared-element
///    flights; only a short fade or a direct switch.
/// 7. Haptics confirm a choice (select, save, switch tab, open a sheet,
///    press a main button); they never decorate a scroll.
///    Each haptic has one meaning (see `Haptic` in
///    service/haptics/haptic.dart): a tick for a value changing, a tap
///    for a main press, a thud for something lifting, a snap for
///    something locking into place, and success, warning or error for
///    how a task ended. The settings page can turn them all off.
/// 8. Where several choices share one highlight (the tab bar, a segmented
///    control), the highlight slides to the new choice; it does not jump
///    and two fills do not cross-fade.
/// 9. Touch and hold lifts a card and opens its actions (`Peekable`).
///    Every action there is also reachable by a visible control.
/// 10. No Material ripples. A pressed control takes a warm tint
///    ([PressTint]) that blooms soft-edged from the finger and settles
///    into one even tint: up in [press], spread in [enter], down in
///    [fast]. A pressed card shrinks to [pressScale], leans toward the
///    finger and is lit where the finger is.
/// 11. Rows that scroll into view arrive the way the first rows did, one
///    at a time, from the side the scroll brings them from.
/// 12. A wait shorter than [patience] is not marked: a skeleton keeps its
///    place and stays clear, a button keeps its label. What marks a
///    longer wait comes up gradually, so an answer just after is no
///    flash either.
abstract final class Motion {
  /// A finger going down on a card; a quick tap's visible press.
  static const press = Duration(milliseconds: 100);

  /// Colour and small state changes.
  static const fast = Duration(milliseconds: 160);

  /// A wait this short goes unmarked: no skeleton, no spinner.
  static const patience = Duration(milliseconds: 150);

  /// How long a button that must be held takes to fill: longer than any
  /// tap or slip of the finger.
  static const hold = Duration(milliseconds: 1200);

  /// Half a skeleton's breath: full to faint.
  static const breath = Duration(milliseconds: 900);

  /// Skeleton → content.
  static const fadeIn = Duration(milliseconds: 200);

  /// A control changing state; a segment's thumb moving.
  static const base = Duration(milliseconds: 240);

  /// The save heart's bounce.
  static const pop = Duration(milliseconds: 280);

  /// Things arriving: sheets, rows, pages.
  static const enter = Duration(milliseconds: 320);

  /// Sheets leaving: faster than they came.
  static const exit = Duration(milliseconds: 220);

  /// Scrolling back to the top, the bar folding.
  static const slow = Duration(milliseconds: 420);

  /// Arrivals: quick start, long gentle settle (close to iOS's fluid
  /// curve).
  static const Curve settle = Cubic(0.22, 1.0, 0.36, 1.0);

  /// Springs. [quickSpring] for a press going down, [releaseSpring] for it
  /// coming back (snappy, with a hint of bounce), [spring] for things
  /// arriving, [rowSpring] for each staggered row.
  static const motor.Motion quickSpring =
      motor.CupertinoMotion.smooth(duration: Duration(milliseconds: 180));
  static const motor.Motion releaseSpring =
      motor.CupertinoMotion.snappy(duration: Duration(milliseconds: 380));

  /// A card let go: back past its size and home, so the release is felt.
  static const motor.Motion cardRelease =
      motor.CupertinoMotion.bouncy(duration: Duration(milliseconds: 460));
  static const motor.Motion spring =
      motor.CupertinoMotion.smooth(duration: Duration(milliseconds: 420));
  static const motor.Motion rowSpring =
      motor.CupertinoMotion.smooth(duration: Duration(milliseconds: 420));

  /// The saved heart: dips to [popFrom], then a bouncy spring carries it
  /// past 1 and home.
  static const motor.Motion popSpring =
      motor.CupertinoMotion.bouncy(duration: Duration(milliseconds: 450));
  static const double popFrom = 0.74;

  /// How long a landing choice is held at its dip before it bounces.
  static const hitstop = Duration(milliseconds: 45);

  /// Staggered reveal: step between rows, and how many steps there are.
  static const staggerStep = Duration(milliseconds: 30);
  static const staggerCap = 6;

  /// Rows built this close to a scope's first row rise in as one entrance.
  static const burst = Duration(milliseconds: 500);

  /// How far rows travel, in logical pixels.
  static const double rise = 10;

  /// Pressed cards shrink to this, after a short wait so a scroll that
  /// starts on a card does not squeeze it.
  static const double pressScale = 0.95;
  static const pressDelay = Duration(milliseconds: 60);

  /// Where a switching control starts.
  static const double switchScale = 0.94;

  /// A tab's page settles in from this and the one left settles to it:
  /// felt more than seen.
  static const double tabScale = 0.992;

  /// Bottom sheets: settle in, leave quicker.
  static const sheetStyle = AnimationStyle(
      duration: enter,
      reverseDuration: exit,
      curve: settle,
      reverseCurve: Curves.easeInCubic);

  /// The golden section, the smaller part of one: where a motion of two
  /// parts changes over.
  static const golden = 0.618;

  // ---- The accordion at the ends of a list (motion/accordion.dart), ANT's
  // default list effect. The three knobs: [accordionReach] (widest),
  // [accordionRange] (how many rows) and [accordionSpring] (how hard they
  // pull together).

  /// The rows pulling together after a release: critically damped, so
  /// they close quickly and stop softly, never bouncing or crossing. ANT's
  /// 400 at its tempo of 0.8.
  static final accordionSpring =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 625);

  /// Widest the folds open, as a share of the list's height (0.146 · 800
  /// ≈ 117 pt at the far rows, about 30–45 pt at the last seam).
  static const accordionReach = (1 - golden) * (1 - golden);

  /// How far into the list the seams open, as a share of its height: a
  /// seam this far from the end opens 1/e as wide as the last one.
  static const accordionRange = 1 - golden;

  /// How much of the finger's travel past the end the folds take at
  /// first: the list resists from the start, and more the farther it is
  /// pulled.
  static const accordionGive = golden;

  /// While a list moves, the seams on the side it comes from open by this
  /// much at most, as a share of its height, at [accordionFast] pixels a
  /// second, and close as it slows.
  static const accordionTrail = 0.09;
  static const accordionFast = 2600.0;

  /// Pages passed sideways: how wide the seam between two opens half way,
  /// and the spring that lands them, a hair past and back.
  static const pageSeam = 28.0;
  static final pageSpring = SpringDescription.withDampingRatio(
      mass: 0.5, stiffness: 130, ratio: 0.84);

  /// Whether the things allowed to loop (rule 4) run. Tests turn it off,
  /// so a page with an aurora on it still settles.
  static bool ambient = true;

  /// True when a loop may run here: [ambient] and not reduce motion.
  static bool loops(BuildContext context) => ambient && !reduced(context);

  /// True when the system asks for less motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// A motor spring as a plain [Curve], for Flutter widgets that only take a
/// curve (sheets, toasts, page routes). Always lands exactly on 1.
class SpringCurve extends Curve {
  SpringCurve(motor.Motion motion) : _curve = motor.MotionCurve(motion: motion);
  final motor.MotionCurve _curve;
  @override
  double transformInternal(double t) => _curve.transform(t).clamp(0.0, 1.0);
}
