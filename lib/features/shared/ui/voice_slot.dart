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
        ? SizedBox.square(dimension: widget.size)
        : const SizedBox.shrink();
  }
}

class _DialogObserver extends NavigatorObserver {
  static bool _isDialog(Route<dynamic> r) =>
      r is RawDialogRoute;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isDialog(route)) VoiceSlot.hidden.value++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isDialog(route)) VoiceSlot.hidden.value--;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_isDialog(route)) VoiceSlot.hidden.value--;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null && _isDialog(oldRoute)) VoiceSlot.hidden.value--;
    if (newRoute != null && _isDialog(newRoute)) VoiceSlot.hidden.value++;
  }
}
