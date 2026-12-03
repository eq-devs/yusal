import 'package:flutter/gestures.dart' show Drag;
import 'package:flutter/widgets.dart';

/// The scrolling content of a sheet that can be dragged by any part of it,
/// as on iOS: a drag on the content moves the sheet first and scrolls the
/// content only once the sheet is as tall as it goes (pulling up) or the
/// content is back at its top (pushing down). So the sheet is never held
/// by its grip and header alone.
///
/// The sheet keeps its own height; this only reports the drags it should
/// follow: [onStart] once a drag begins to move it, [onMove] with each
/// movement of the finger (down is positive, as in [DragUpdateDetails]),
/// and [onEnd] with the speed it was let go at (up is positive, in logical
/// pixels a second) so it can settle on a stop.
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

  /// The sheet is at its lowest: pushing down scrolls nothing and moves
  /// nothing.
  final bool Function() atMin;

  /// The sheet is at its tallest: pulling up scrolls the content.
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
  late final _SheetScrollController _controller = _SheetScrollController(this);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
      controller: _controller,
      padding: widget.padding,
      // Short content still takes the drag, so it can move the sheet.
      physics: const AlwaysScrollableScrollPhysics(
          parent: ClampingScrollPhysics()),
      child: widget.child);
}

class _SheetScrollController extends ScrollController {
  _SheetScrollController(this.host);
  final _SheetScrollViewState host;

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics,
          ScrollContext context, ScrollPosition? oldPosition) =>
      _SheetScrollPosition(host,
          physics: physics, context: context, oldPosition: oldPosition);
}

/// Hands each movement of a drag to the sheet or to the content, the way
/// Flutter's own DraggableScrollableSheet does.
class _SheetScrollPosition extends ScrollPositionWithSingleContext {
  _SheetScrollPosition(this.host,
      {required super.physics, required super.context, super.oldPosition});
  final _SheetScrollViewState host;

  bool _dragging = false;
  bool _movedSheet = false;

  SheetScrollView get _sheet => host.widget;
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
    final atMin = _sheet.atMin();
    final atMax = _sheet.atMax();
    final sheetMoves = !_scrolled &&
        ((!atMin && !atMax) || (atMin && delta < 0) || (atMax && delta > 0));
    if (!sheetMoves) {
      super.applyUserOffset(delta);
      return;
    }
    if (!_movedSheet) {
      _movedSheet = true;
      _sheet.onStart();
    }
    _sheet.onMove(delta);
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
        if (_scrolled || (_sheet.atMax() && velocity > 0)) {
          _sheet.onEnd(0);
          super.goBallistic(velocity);
        } else {
          _sheet.onEnd(velocity);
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
      final end = _sheet.onEnd;
      WidgetsBinding.instance.addPostFrameCallback((_) => end(0));
    }
    _dragging = false;
    _movedSheet = false;
    super.dispose();
  }
}
