import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/material.dart';

/// A sheet is held by any part of it, as on iOS ("A resizable sheet
/// expands when people scroll its contents or drag the grabber", HIG,
/// Sheets): a drag on its scrolling content moves the sheet first and
/// scrolls the content only once the sheet is as tall as it goes (pulling
/// up) or the content is back at its top (pushing down).
///
/// The sheet keeps its own height; this controller only reports the drags
/// it should follow: [onStart] once a drag begins to move it, [onMove] with
/// each movement of the finger (down is positive, as in
/// [DragUpdateDetails]), and [onEnd] with the speed it was let go at (up is
/// positive, in logical pixels a second) so it can settle on a stop.
class SheetScrollController extends ScrollController {
  SheetScrollController({
    required this.atMin,
    required this.atMax,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
  });

  /// The sheet is at its lowest: pushing down scrolls nothing and moves
  /// nothing.
  bool Function() atMin;

  /// The sheet is at its tallest: pulling up scrolls the content.
  bool Function() atMax;
  VoidCallback onStart;
  ValueChanged<double> onMove;
  ValueChanged<double> onEnd;

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics,
          ScrollContext context, ScrollPosition? oldPosition) =>
      _SheetScrollPosition(this,
          physics: physics, context: context, oldPosition: oldPosition);
}

/// A [SingleChildScrollView] on a [SheetScrollController].
class SheetScrollView extends StatefulWidget {
  const SheetScrollView({
    super.key,
    required this.atMin,
    required this.atMax,
    required this.onStart,
    required this.onMove,
    required this.onEnd,
    required this.child,
    this.padding,
  });

  final bool Function() atMin;
  final bool Function() atMax;
  final VoidCallback onStart;
  final ValueChanged<double> onMove;
  final ValueChanged<double> onEnd;
  final EdgeInsetsGeometry? padding;
  final Widget child;

  @override
  State<SheetScrollView> createState() => _SheetScrollViewState();
}

class _SheetScrollViewState extends State<SheetScrollView> {
  late final _controller = SheetScrollController(
      atMin: widget.atMin,
      atMax: widget.atMax,
      onStart: widget.onStart,
      onMove: widget.onMove,
      onEnd: widget.onEnd);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _controller
      ..atMin = widget.atMin
      ..atMax = widget.atMax
      ..onStart = widget.onStart
      ..onMove = widget.onMove
      ..onEnd = widget.onEnd;
    // A pull past an end moves the sheet, so its rows do not fold (as in
    // ANT's sheets).
    return ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
        child: SingleChildScrollView(
            controller: _controller,
            padding: widget.padding,
            // Short content still takes the drag, so it can move the sheet.
            physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics()),
            child: widget.child));
  }
}

/// Hands each movement of a drag to the sheet or to the content, the way
/// Flutter's own DraggableScrollableSheet does.
class _SheetScrollPosition extends ScrollPositionWithSingleContext {
  _SheetScrollPosition(this.sheet,
      {required super.physics, required super.context, super.oldPosition});
  final SheetScrollController sheet;

  bool _dragging = false;
  bool _movedSheet = false;

  bool get _scrolled => pixels > minScrollExtent;

  @override
  Drag drag(DragStartDetails details, VoidCallback dragCancelCallback) {
    _dragging = true;
    _movedSheet = false;
    return super.drag(details, dragCancelCallback);
  }

  @override
  void applyUserOffset(double delta) {
    // [delta] is the finger's movement: positive is down.
    final atMin = sheet.atMin();
    final atMax = sheet.atMax();
    final sheetMoves = _dragging &&
        !_scrolled &&
        ((!atMin && !atMax) || (atMin && delta < 0) || (atMax && delta > 0));
    if (!sheetMoves) {
      super.applyUserOffset(delta);
      return;
    }
    if (!_movedSheet) {
      _movedSheet = true;
      sheet.onStart();
    }
    sheet.onMove(delta);
  }

  @override
  void goBallistic(double velocity) {
    // [velocity] is the content's: positive is the finger going up.
    if (_dragging) {
      _dragging = false;
      if (_movedSheet) {
        _movedSheet = false;
        // Let go with the content scrolled, or flung up at the top stop:
        // the sheet rests where it is and the content carries on.
        if (_scrolled || (sheet.atMax() && velocity > 0)) {
          sheet.onEnd(0);
          super.goBallistic(velocity);
        } else {
          sheet.onEnd(velocity);
          super.goBallistic(0);
        }
        return;
      }
    }
    super.goBallistic(velocity);
  }

  @override
  void dispose() {
    // Gone mid-drag (new content): the sheet must not be left hanging.
    // After the frame: the tree is being torn down now.
    if (_dragging && _movedSheet) {
      final end = sheet.onEnd;
      WidgetsBinding.instance.addPostFrameCallback((_) => end(0));
    }
    _dragging = false;
    _movedSheet = false;
    super.dispose();
  }
}

/// The content of a modal bottom sheet, made to follow a drag on its
/// scrolling list as well as on the rest of it: a list that is at its top
/// pulls the sheet down with the finger, and a quick flick or a pull past
/// halfway closes it, as the sheet's own drag does. Scroll views inside
/// that take the [PrimaryScrollController] (any vertical list without its
/// own controller) get this behaviour; the rest of the sheet already drags.
///
/// The sheet is drawn through [curve] of its route's animation, so the
/// drag sets the animation to where that curve puts the sheet under the
/// finger.
class SheetDragToDismiss extends StatefulWidget {
  const SheetDragToDismiss(
      {super.key, required this.curve, required this.child});
  final Curve curve;
  final Widget child;

  @override
  State<SheetDragToDismiss> createState() => _SheetDragToDismissState();
}

class _SheetDragToDismissState extends State<SheetDragToDismiss> {
  // The modal sheet's own fling numbers (Material's BottomSheet).
  static const _closeVelocity = 700.0;
  static const _closeAt = 0.5;

  late final _controller = SheetScrollController(
      atMin: () => false,
      atMax: () => (_route?.value ?? 1) >= 1,
      onStart: () {},
      onMove: _move,
      onEnd: _end);

  AnimationController? get _route {
    // The route's own controller: the one its drag handle moves too.
    // ignore: invalid_use_of_protected_member
    return ModalRoute.of(context)?.controller;
  }

  double get _height => context.size?.height ?? 1;

  /// How far open the sheet is drawn, 0 to 1.
  double _shown(double value) => widget.curve.transform(value.clamp(0, 1));

  /// The animation value that draws the sheet [shown] open.
  double _valueFor(double shown) {
    var lo = 0.0;
    var hi = 1.0;
    for (var i = 0; i < 24; i++) {
      final mid = (lo + hi) / 2;
      if (_shown(mid) < shown) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  void _move(double dy) {
    final c = _route;
    if (c == null || c.status == AnimationStatus.reverse) return;
    final shown = (_shown(c.value) - dy / _height).clamp(0.0, 1.0);
    c.value = shown >= 1 ? 1 : _valueFor(shown);
  }

  void _end(double upVelocity) {
    final c = _route;
    if (c == null || c.status == AnimationStatus.reverse) return;
    final route = ModalRoute.of(context);
    var close = false;
    if (-upVelocity > _closeVelocity) {
      final fling = upVelocity / _height;
      if (c.value > 0) c.fling(velocity: fling);
      close = fling < 0;
    } else if (_shown(c.value) < _closeAt) {
      if (c.value > 0) c.fling(velocity: -1);
      close = true;
    } else {
      c.forward();
    }
    if (close && route != null && route.isCurrent) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      PrimaryScrollController(controller: _controller, child: widget.child);
}
