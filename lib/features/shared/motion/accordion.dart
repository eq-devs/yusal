import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'package:yusal/features/shared/motion/motion_tokens.dart';

/// ANT's default list effect (its «accordion» overscroll), ported from
/// ant_app's widgets/ant_accordion.dart.
///
/// The ends of a list in the manner of HTC Sense 4: the list is at an end
/// and the finger keeps pulling, so the seams between the rows at that end
/// open, a little at first and less and less after; the finger going back
/// closes them, and when it lets go they pull together like magnets, from
/// the width and speed they had, and stop softly without bouncing. Both
/// ends of a list do it, up and down or left and right.
///
/// `AppScrollBehavior` puts one around every list when the person chose
/// the accordion and the platform does not ask for less motion. A list
/// with rows wrapped in [AccordionItem] then stops at its ends
/// ([AccordionPhysics]) and hands the rest of the pull to the folds; a
/// list without any keeps the rubber band. At the top the pull to refresh
/// reads the same pull, so the seams open while it arms. A drag that
/// reaches an end mid-way carries on into the folds without a new touch;
/// a touch while they close catches them where they are.
///
/// The row at the pulled end stays; the seams open most there and fade
/// farther in ([Motion.accordionRange]), and every row keeps its size.
///
/// On the way between its ends a list made only of rows breathes too
/// ([AccordionItem.trails]): those on the side it comes from trail a little, so their seams open with its speed and
/// close as it slows ([Motion.accordionTrail]).
///
/// A list that does not scroll on its own (a shrink-wrapped list inside a
/// page) hands its rows to the list around it, so they fold with the page.
///
/// Cost: nothing while the folds are closed. While they move, each row on
/// screen moves its own layer (the row is a repaint boundary): no row is
/// laid out or painted again, and nothing rebuilds.
class Accordion extends StatefulWidget {
  const Accordion({super.key, required this.direction, required this.child});

  /// The direction of the list.
  final AxisDirection direction;
  final Widget child;

  @override
  State<Accordion> createState() => _AccordionState();
}

/// The folds of one list, shared by [Accordion] and the list's physics
/// (found by its scroll position).
final _folds = Expando<_AccordionState>('accordion');

class _AccordionState extends State<Accordion>
    with TickerProviderStateMixin {
  /// How far the folds are open, in pixels of the list's scroll: above zero
  /// past its end, below zero past its start. The rows far from the pulled
  /// end move by this much.
  late final _open = AnimationController.unbounded(vsync: this);

  late final _frame = _AccordionFrame(_open, _trail, widget.direction);

  /// How far the farthest row trails the finger, in pixels: above zero
  /// while the list runs toward its end.
  final _trail = ValueNotifier<double>(0);
  late final _breath = createTicker(_breathe);
  Duration _breathAt = Duration.zero;

  /// Scrolled since the last frame of [_breath].
  double _moved = 0;

  void _breathe(Duration now) {
    final dt = (now - _breathAt).inMicroseconds / 1e6;
    _breathAt = now;
    if (dt <= 0) return;
    final speed = _moved / dt;
    _moved = 0;
    final want = _isOpen || _open.isAnimating
        ? 0.0
        : (speed / Motion.accordionFast).clamp(-1.0, 1.0) *
            _extent *
            Motion.accordionTrail;
    // Follows in about a tenth of a second, so a finger's uneven pace
    // does not show in the rows.
    final next =
        _trail.value + (want - _trail.value) * (1 - math.exp(-dt / 0.09));
    if (want == 0 && next.abs() < 0.2) {
      _trail.value = 0;
      _breath.stop();
    } else {
      _trail.value = next;
    }
  }

  /// How far the finger has gone past the end in this pull, and which end:
  /// 1 the end, -1 the start.
  double _travel = 0;
  double _edge = 1;

  /// The length of the list on screen.
  double _extent = 0;

  /// Fingers on the list.
  int _touches = 0;

  ScrollPosition? _position;

  double get _reach => _extent * Motion.accordionReach;

  /// Whether the list has rows that move; without any it keeps the rubber
  /// band.
  bool get _hasRows => _frame.rows > 0;

  /// The finger's travel past an end → how far the folds open: they take
  /// [Motion.accordionGive] of it at first, then less and less, and
  /// never open past [_reach].
  double _opening(double travel) {
    final reach = _reach;
    if (reach <= 0 || travel <= 0) return 0;
    return reach * (1 - math.exp(-Motion.accordionGive * travel / reach));
  }

  /// How fast the folds open per pixel of travel, at [travel].
  double _give(double travel) {
    final reach = _reach;
    if (reach <= 0) return 0;
    return Motion.accordionGive *
        math.exp(-Motion.accordionGive * travel / reach);
  }

  /// The inverse of [_opening], so a touch that catches the folds while
  /// they close carries on from where they are.
  double _travelFor(double open) {
    final reach = _reach;
    if (reach <= 0 || open <= 0) return 0;
    final rest = (1 - open / reach).clamp(1e-6, 1.0);
    return -reach / Motion.accordionGive * math.log(rest);
  }

  bool get _isOpen => _travel > 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The list around this one, if any: its rows fold with that list too.
    _frame.parent = _AccordionScope.of(context);
  }

  @override
  void didUpdateWidget(Accordion oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.direction = widget.direction;
  }

  @override
  void dispose() {
    final p = _position;
    if (p != null && identical(_folds[p], this)) _folds[p] = null;
    _breath.dispose();
    _trail.dispose();
    _open.dispose();
    super.dispose();
  }

  /// Takes the folds from where they are drawn, so a pull or a release
  /// carries on from there.
  void _catch() {
    if (!_open.isAnimating) return;
    _open.stop();
    final v = _open.value;
    if (v != 0) _edge = v.sign;
    _travel = _travelFor(v.abs());
  }

  /// The finger went [delta] farther past the end [edge] (1 or -1); below
  /// zero is back.
  void _pull(double edge, double delta) {
    _catch();
    if (edge != _edge && _isOpen) {
      // The other end: what was open there is let go.
      _travel = 0;
    }
    _edge = edge;
    _travel = math.max(0, _travel + delta);
    _open.value = _edge * _opening(_travel);
  }

  /// The list was moved by [offset] by the finger (in scroll pixels, above
  /// zero toward the start). A move that closes the open folds goes to
  /// them first; returns what is left for the list.
  double _back(double offset) {
    // Past the end, closing is toward the start, and the other way round.
    if (offset * _edge <= 0) return offset;
    final used = math.min(offset.abs(), _travel);
    _pull(_edge, -used);
    return offset - offset.sign * used;
  }

  /// Lets the folds go at [velocity] (scroll pixels a second of opening).
  /// A critically damped spring brings them together; it never passes the
  /// rows through each other.
  void _release([double velocity = 0]) {
    _travel = 0;
    final x = _open.value;
    if (x == 0 && velocity == 0) return;
    final omega = math.sqrt(Motion.accordionSpring.stiffness);
    // From x the spring crosses zero when it starts back faster than ω·|x|.
    final v = x >= 0
        ? math.max(velocity, -omega * x)
        : math.min(velocity, -omega * x);
    _open.animateWith(SpringSimulation(Motion.accordionSpring, x, 0, v));
  }

  /// The list was let go at [velocity] (scroll pixels a second) while the
  /// folds were open: toward the open end opens them a little more, back
  /// closes them faster.
  void _letGo(double velocity) {
    _catch();
    _release(velocity * _give(_travel));
  }

  /// A fling hit an end at [velocity]: the folds open by a share of it, at
  /// most a golden part of [_reach], and close at once.
  void _impact(double velocity) {
    _catch();
    // A critically damped spring from rest with speed v peaks at v/(ω·e).
    final omega = math.sqrt(Motion.accordionSpring.stiffness);
    final most = _reach * (1 - Motion.golden) * omega * math.e;
    _release((velocity * Motion.accordionGive).clamp(-most, most));
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false;
    _extent = n.metrics.viewportDimension;
    final context = n.context;
    final position =
        context == null ? null : Scrollable.maybeOf(context)?.position;
    if (position != null && !identical(position, _position)) {
      final old = _position;
      if (old != null && identical(_folds[old], this)) _folds[old] = null;
      _folds[position] = this;
      _position = position;
    }
    if (!_hasRows) return false;
    if (n is OverscrollNotification) {
      if (n.overscroll == 0) return false;
      if (n.dragDetails != null) {
        _pull(n.overscroll.sign, n.overscroll.abs());
      } else if (n.velocity != 0 && n.velocity.sign == n.overscroll.sign) {
        _impact(n.velocity);
      }
    } else if (n is ScrollUpdateNotification) {
      _moved += n.scrollDelta ?? 0;
      if (!_breath.isActive) {
        _breathAt = Duration.zero;
        _breath.start();
      }
      // The end moved away (a page of the feed came in under the pull):
      // the folds are not at an end any more.
      final m = n.metrics;
      final away = _edge > 0 ? m.extentAfter : m.extentBefore;
      if (_isOpen && away > 0) _release();
    } else if (n is ScrollEndNotification) {
      if (_touches == 0 && _isOpen) _release();
    }
    return false;
  }

  void _down(PointerDownEvent e) {
    _frame.anchor = e.localPosition;
    _touches++;
    _catch();
  }

  void _up(PointerEvent _) {
    _touches = math.max(0, _touches - 1);
    // A touch that caught the folds and did not drag lets them go again.
    final p = _position;
    final dragging = p != null && p.isScrollingNotifier.value;
    if (_touches == 0 && !dragging && _open.value != 0) {
      if (!_open.isAnimating) _release();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: _down,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: _AccordionScope(
          frame: _frame,
          child: _AccordionBox(frame: _frame, child: widget.child),
        ),
      ),
    );
  }
}

/// What a row needs to place itself: how far the folds are open, which
/// way the list runs, and the box the list is drawn in.
class _AccordionFrame {
  _AccordionFrame(this.open, this.trail, this.direction);

  final Animation<double> open;
  final ValueListenable<double> trail;

  /// Where the finger holds the list; the rows away from it trail.
  Offset? anchor;
  AxisDirection direction;
  RenderBox? box;

  /// The folds of the list around this one; null at a row's edge.
  _AccordionFrame? parent;

  /// Rows of the list on screen (and in its cache), its inner lists' too.
  int rows = 0;

  /// This frame and the ones around it, nearest first.
  List<_AccordionFrame> get chain => [
        for (_AccordionFrame? f = this; f != null; f = f.parent) f,
      ];
}

class _AccordionScope extends InheritedWidget {
  const _AccordionScope({required this.frame, required super.child});

  /// Null below a row, so a row inside a row does not move twice.
  final _AccordionFrame? frame;

  static _AccordionFrame? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_AccordionScope>()?.frame;

  @override
  bool updateShouldNotify(_AccordionScope oldWidget) =>
      frame != oldWidget.frame;
}

/// Tells the frame which box the list is drawn in.
class _AccordionBox extends SingleChildRenderObjectWidget {
  const _AccordionBox({required this.frame, super.child});
  final _AccordionFrame frame;

  @override
  _RenderAccordionBox createRenderObject(BuildContext context) =>
      _RenderAccordionBox(frame);

  @override
  void updateRenderObject(BuildContext context, _RenderAccordionBox r) =>
      r.frame = frame;
}

class _RenderAccordionBox extends RenderProxyBox {
  _RenderAccordionBox(this._frame);

  _AccordionFrame _frame;
  _AccordionFrame get frame => _frame;
  set frame(_AccordionFrame value) {
    if (identical(value, _frame)) return;
    if (identical(_frame.box, this)) _frame.box = null;
    _frame = value..box = attached ? this : null;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _frame.box = this;
  }

  @override
  void detach() {
    if (identical(_frame.box, this)) _frame.box = null;
    super.detach();
  }
}

/// A row of a list that moves with the folds of [Accordion]. Outside
/// one, or with the folds closed, it is just its [child].
///
/// Wrap the rows a list is made of (a post, a card, a section), not the
/// list. A row inside a row does not move on its own.
class AccordionItem extends StatelessWidget {
  const AccordionItem({super.key, required this.child, this.trails = false});
  final Widget child;

  /// The row also trails while the list runs. Only where everything around
  /// it in the list does: a trailing row would slide under a still one.
  final bool trails;

  @override
  Widget build(BuildContext context) {
    return _AccordionItem(
      frame: _AccordionScope.of(context),
      trails: trails,
      // Its own layer, so moving the row does not paint it again.
      child: _AccordionScope(frame: null, child: RepaintBoundary(child: child)),
    );
  }
}

/// How far the folds draw [box] away from its place, counting the rows
/// between it and [ancestor]. Whatever measures a row's place leaves this
/// out: the folds only draw the row moved, it has not moved.
Offset accordionShift(RenderObject box, {RenderObject? ancestor}) {
  var s = Offset.zero;
  for (var r = box.parent; r != null && !identical(r, ancestor); r = r.parent) {
    if (r is _RenderAccordionItem) s += r.shift;
  }
  return s;
}

/// [rows] each wrapped in [AccordionItem], for a list made of children.
/// A row's local key moves to its wrapper, so the list still matches rows
/// by key. An empty gap is left as it is: it draws nothing to move.
List<Widget> accordionRows(List<Widget> rows) => [
      for (final r in rows)
        if (r is SizedBox && r.child == null)
          r
        else
          AccordionItem(key: r.key is GlobalKey ? null : r.key, child: r),
    ];

class _AccordionItem extends SingleChildRenderObjectWidget {
  const _AccordionItem(
      {required this.frame, required this.trails, super.child});
  final _AccordionFrame? frame;
  final bool trails;

  @override
  _RenderAccordionItem createRenderObject(BuildContext context) =>
      _RenderAccordionItem(frame, trails);

  @override
  void updateRenderObject(BuildContext context, _RenderAccordionItem r) => r
    ..frame = frame
    ..trails = trails;
}

/// The render object of [AccordionItem]: paints its child moved by the
/// folds, and takes touches where it is drawn.
class _RenderAccordionItem extends RenderProxyBox {
  _RenderAccordionItem(this._frame, this.trails);

  bool trails;

  _AccordionFrame? _frame;
  _AccordionFrame? get frame => _frame;
  set frame(_AccordionFrame? value) {
    if (identical(value, _frame)) return;
    if (attached) _leave();
    _frame = value;
    if (attached) _join();
    markNeedsPaint();
  }

  /// The frames this row joined, kept so it leaves exactly those.
  List<_AccordionFrame> _joined = const [];

  void _join() {
    _joined = _frame?.chain ?? const [];
    for (final f in _joined) {
      f.rows++;
      f.open.addListener(markNeedsPaint);
      if (trails) f.trail.addListener(markNeedsPaint);
    }
  }

  void _leave() {
    for (final f in _joined) {
      f.rows--;
      f.open.removeListener(markNeedsPaint);
      f.trail.removeListener(markNeedsPaint);
    }
    _joined = const [];
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _join();
  }

  @override
  void detach() {
    _leave();
    super.detach();
  }

  /// How far the row is moved now, on the screen: by the folds of its
  /// list and of the lists around it.
  Offset get shift {
    var s = Offset.zero;
    for (final f in _joined) {
      s += _shiftIn(f);
    }
    return s;
  }

  Offset _shiftIn(_AccordionFrame f) {
    final open = f.open.value;
    final box = f.box;
    final trail = trails ? f.trail.value : 0.0;
    if ((open == 0 && trail == 0) || box == null || !box.attached || !box.hasSize) {
      return Offset.zero;
    }
    final down = axisDirectionToAxis(f.direction) == Axis.vertical;
    final length = down ? box.size.height : box.size.width;
    if (length <= 0) return Offset.zero;
    final middle = MatrixUtils.transformPoint(
      getTransformTo(box),
      size.center(Offset.zero),
    );
    final at = down ? middle.dy : middle.dx;
    // Where the list's end is on the screen: 1 when it runs down or right.
    final forward = axisDirectionIsReversed(f.direction) ? -1.0 : 1.0;
    final endAt = forward > 0 ? length : 0.0;
    final startAt = length - endAt;
    if (open == 0) {
      // Only the side the list comes from trails, so seams open and no row
      // is ever pushed onto the next.
      final held = f.anchor == null
          ? length / 2
          : (down ? f.anchor!.dy : f.anchor!.dx);
      final behind = (at - held) * forward * trail.sign;
      if (behind <= 0) return Offset.zero;
      final move = forward * trail * math.min(behind / length, 1);
      return down ? Offset(0, move) : Offset(move, 0);
    }
    // How far the row is from the pulled end.
    final away = ((open > 0 ? endAt : startAt) - at).abs().clamp(0.0, length);
    // The pulled end stays; the seams open most there and fade farther in,
    // so the rows far from it move together by [open], away from the end.
    final range = length * Motion.accordionRange;
    final move = -forward * open * (1 - math.exp(-away / range));
    return down ? Offset(0, move) : Offset(move, 0);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    context.paintChild(c, offset + shift);
  }

  /// A moved row is touched where it is drawn, also outside its own place
  /// when its parent asks it.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final s = shift;
    if (s == Offset.zero) return super.hitTest(result, position: position);
    final c = child;
    if (c == null || !size.contains(position - s)) return false;
    final hit = result.addWithPaintOffset(
      offset: s,
      position: position,
      hitTest: (result, p) => c.hitTest(result, position: p),
    );
    if (hit) result.add(BoxHitTestEntry(this, position));
    return hit;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final c = child;
    if (c == null) return false;
    return result.addWithPaintOffset(
      offset: shift,
      position: position,
      hitTest: (result, p) => c.hitTest(result, position: p),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final s = shift;
    transform.translateByDouble(s.dx, s.dy, 0, 1);
  }
}

/// The physics of a list with the accordion ends: a list with rows that
/// move stops at both its ends and hands the rest of the pull to
/// [Accordion] (the pull to refresh reads it at the top); a list
/// without any keeps the rubber band. While the folds are open a finger
/// going back closes them before the list moves, and a release hands its
/// speed to them instead of flinging the list. The glide of a fling is the
/// rubber band's.
class AccordionPhysics extends BouncingScrollPhysics {
  const AccordionPhysics({super.parent});

  @override
  AccordionPhysics applyTo(ScrollPhysics? ancestor) =>
      AccordionPhysics(parent: buildParent(ancestor));

  static _AccordionState? _of(ScrollMetrics position) {
    final folds = _folds[position];
    return folds != null && folds._hasRows ? folds : null;
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    var rest = offset;
    final folds = _of(position);
    if (folds != null && folds._isOpen) {
      rest = folds._back(rest);
      if (rest == 0) return 0;
    }
    return super.applyPhysicsToUserOffset(position, rest);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final folds = _of(position);
    if (folds != null && folds._isOpen) {
      folds._letGo(velocity);
      return null;
    }
    return super.createBallisticSimulation(position, velocity);
  }

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    if (_of(position) == null) {
      return super.applyBoundaryConditions(position, value);
    }
    // A stop at both ends, as ClampingScrollPhysics; the rest is reported.
    final min = position.minScrollExtent;
    final max = position.maxScrollExtent;
    final at = position.pixels;
    if (value < at && at <= min) return value - at;
    if (max <= at && at < value) return value - at;
    if (value < min && min < at) return value - min;
    if (at < max && max < value) return value - max;
    return 0;
  }
}
