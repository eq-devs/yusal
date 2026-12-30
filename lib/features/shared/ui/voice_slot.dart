import 'package:flutter/widgets.dart';

/// A place a page keeps free for the orb, so it floats over nothing the
/// page needs: the orb sits there while the page is on top, and what it
/// says opens beside it. Takes no room where there is no assistant.
class VoiceSlot extends StatefulWidget {
  const VoiceSlot(
      {super.key,
      this.size = 44,
      this.lift = 0,
      this.clearEnd = 0,
      this.beside = false});
  final double size;

  /// What the orb says takes the place of the bar beside it, on the orb's
  /// own line, instead of opening over the page above it.
  final bool beside;

  /// [beside] of the slot the orb is on now.
  static bool get speaksBeside {
    for (final slot in _mounted.reversed) {
      if (slot.onTop) return slot.widget.beside;
    }
    return false;
  }

  /// How far above the orb what it says opens, and how much it keeps free
  /// at the screen's end: a page whose own buttons stand over the slot
  /// (the editor's view switch, its undo and redo) is not covered by a
  /// sentence.
  final double lift;
  final double clearEnd;

  /// [lift] and [clearEnd] of the slot the orb is on now.
  static (double, double) get room {
    for (final slot in _mounted.reversed) {
      if (slot.onTop) return (slot.widget.lift, slot.widget.clearEnd);
    }
    return (0, 0);
  }

  static final _mounted = <_VoiceSlotState>[];

  /// Whether the orb can appear at all: built in and signed in. The voice
  /// feature sets it while its host is mounted.
  static bool Function() get wanted => _wanted;
  static set wanted(bool Function() f) {
    _wanted = f;
    // Bars built before the voice feature mounted lay out again.
    WidgetsBinding.instance.addPostFrameCallback((_) => revision.value++);
  }

  static bool Function() _wanted = never;
  static bool never() => false;

  /// Bumped when [wanted] changes, for bars that keep the orb's place.
  static final revision = ValueNotifier<int>(0);

  /// How many open pages want the orb out of the way (the sign-in page:
  /// its buttons reach the corner where the orb sits).
  static final hidden = ValueNotifier<int>(0);

  /// The orb at rest as the voice feature draws it, for a slot to hold.
  static Widget Function(double size)? still;

  /// True while the orb has nothing to say. The slot then holds [still],
  /// part of its page like any other button, so it comes and goes with
  /// the page; the live one over it only takes the touches. False from
  /// the moment it is pressed until the sentence is done with.
  static final holding = ValueNotifier<bool>(false);

  /// Whether a page is sliding in or out, or being swiped back.
  static bool get moving => _moving.isNotEmpty || _DialogObserver._dragged;
  static final _moving = <Animation<double>>{};

  static void _track(Route<dynamic> route) {
    if (route is! PageRoute) return;
    final a = route.animation;
    if (a == null || !a.isAnimating || !_moving.add(a)) return;
    void listen(AnimationStatus s) {
      if (s.isAnimating) return;
      a.removeStatusListener(listen);
      _moving.remove(a);
    }

    a.addStatusListener(listen);
  }

  /// Puts the orb aside while a dialog (any [RawDialogRoute]) is open: it is drawn above every
  /// route, so it would cover the dialog's buttons (the voice download).
  static final NavigatorObserver dialogs = _DialogObserver();

  /// Where the orb goes on screen now, if the page on top keeps a place.
  static Rect? get rect {
    for (final slot in _mounted.reversed) {
      final box = slot.context.findRenderObject();
      if (slot.onTop && box is RenderBox && box.attached && box.hasSize) {
        return box.localToGlobal(Offset.zero) & box.size;
      }
    }
    return null;
  }

  @override
  State<VoiceSlot> createState() => _VoiceSlotState();
}

class _VoiceSlotState extends State<VoiceSlot> {
  bool onTop = true;

  @override
  void initState() {
    super.initState();
    VoiceSlot._mounted.add(this);
  }

  @override
  void dispose() {
    VoiceSlot._mounted.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Off while another page covers this one.
    onTop = TickerMode.valuesOf(context).enabled;
    return VoiceSlot.wanted()
        ? SizedBox.square(
            dimension: widget.size,
            child: ValueListenableBuilder(
                valueListenable: VoiceSlot.holding,
                builder: (context, holding, _) => holding
                    ? VoiceSlot.still?.call(widget.size) ??
                        const SizedBox.shrink()
                    : const SizedBox.shrink()))
        : const SizedBox.shrink();
  }
}

class _DialogObserver extends NavigatorObserver {
  /// A page is being swiped back.
  static bool _dragged = false;

  static bool _isDialog(Route<dynamic> r) =>
      r is RawDialogRoute;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isDialog(route)) VoiceSlot.hidden.value++;
    VoiceSlot._track(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isDialog(route)) VoiceSlot.hidden.value--;
    VoiceSlot._track(route);
  }

  @override
  void didStartUserGesture(Route<dynamic> route, Route<dynamic>? previous) =>
      _dragged = true;

  @override
  void didStopUserGesture() => _dragged = false;

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isDialog(route)) VoiceSlot.hidden.value--;
    VoiceSlot._moving.remove(route is PageRoute ? route.animation : null);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null && _isDialog(oldRoute)) VoiceSlot.hidden.value--;
    if (newRoute != null && _isDialog(newRoute)) VoiceSlot.hidden.value++;
    if (newRoute != null) VoiceSlot._track(newRoute);
  }
}
