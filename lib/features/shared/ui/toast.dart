import 'dart:async';

import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';

/// How long a toast with a button stays: the time there is to press it.
const toastActionTime = Duration(milliseconds: 5000);

/// A short message as a small pill under the top bar: as wide as its
/// words, there for a couple of seconds, over nothing a thumb is working
/// with at the bottom of the screen. One at a time; a new one replaces
/// the last. With [action] it carries one button (undo, open) and stays a
/// little longer. A tap or a flick upward sends it away.
///
/// [onPassed] is called once when the toast is gone and its button was
/// not pressed, however it went (its time ran out, it was sent away,
/// another toast took its place, the app left the screen). What can only
/// be taken back while the toast is up is done for good there.
///
/// [below]: how much further down it goes, for a page with controls of its
/// own under the top bar that it must not cover.
void showToast(BuildContext context, String text,
    {String? actionLabel,
    VoidCallback? action,
    VoidCallback? onPassed,
    Duration? duration,
    double below = 0,
    Key? key}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true) ??
      // A navigator's own context is above its overlay.
      (context is StatefulElement && context.state is NavigatorState
          ? (context.state as NavigatorState).overlay
          : null);
  if (overlay == null) {
    onPassed?.call();
    return;
  }
  clearToasts();
  _watchApp();
  var over = false;
  void passed() {
    if (over) return;
    over = true;
    onPassed?.call();
  }

  late final OverlayEntry entry;
  entry = OverlayEntry(
      builder: (_) => ToastPill(
          key: key,
          text: text,
          below: below,
          actionLabel: action == null ? null : actionLabel,
          action: action == null
              ? null
              : () {
                  over = true;
                  action();
                },
          duration: duration ??
              (action == null
                  ? const Duration(milliseconds: 2400)
                  : toastActionTime),
          onPassed: passed,
          onGone: () {
            if (_shown == entry) {
              _shown = null;
              _passed = null;
            }
            entry.remove();
            passed();
          }));
  _shown = entry;
  _passed = passed;
  overlay.insert(entry);
}

OverlayEntry? _shown;
VoidCallback? _passed;

/// Takes away the toast on screen, at once.
void clearToasts() {
  final entry = _shown;
  final passed = _passed;
  _shown = null;
  _passed = null;
  if (entry != null && entry.mounted) entry.remove();
  passed?.call();
}

/// A toast does not wait for an app that has left the screen.
void _watchApp() {
  if (_away != null) return;
  WidgetsBinding.instance.addObserver(_away = _Away());
}

_Away? _away;

class _Away with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      clearToasts();
    }
  }
}

class ToastPill extends StatefulWidget {
  const ToastPill(
      {super.key,
      required this.text,
      required this.duration,
      required this.onGone,
      this.onPassed,
      this.actionLabel,
      this.below = 0,
      this.action});
  final String text;

  /// Extra room above it, past the top bar.
  final double below;
  final Duration duration;
  final VoidCallback onGone;

  /// Called if the pill is taken down with what it stands on, before it
  /// could leave by itself.
  final VoidCallback? onPassed;
  final String? actionLabel;
  final VoidCallback? action;
  @override
  State<ToastPill> createState() => _ToastPillState();
}

class _ToastPillState extends State<ToastPill>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: Motion.base, reverseDuration: Motion.fast);
  Timer? _timer;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _c.forward();
    _timer = Timer(widget.duration, _leave);
  }

  Future<void> _leave() async {
    if (_leaving || !mounted) return;
    _leaving = true;
    _timer?.cancel();
    await _c.reverse();
    if (mounted) widget.onGone();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    widget.onPassed?.call();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final reduced = Motion.reduced(context);
    final top = MediaQuery.viewPaddingOf(context).top +
        kToolbarHeight +
        widget.below +
        8;
    final shown = CurvedAnimation(parent: _c, curve: Motion.settle);
    final label = widget.actionLabel;
    Widget pill = Material(
        color: t.ink,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: _leave,
            child: Padding(
                padding: EdgeInsets.fromLTRB(
                    YSpace.lg, 0, label == null ? YSpace.lg : YSpace.xs, 0),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  vertical: YSpace.sm),
                              child: Text(widget.text,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: YText.label.copyWith(
                                      color: t.bg,
                                      fontWeight: FontWeight.w600)))),
                      if (label != null)
                        TextButton(
                            key: const Key('toast-action'),
                            style: TextButton.styleFrom(
                                foregroundColor: t.accent,
                                minimumSize: const Size(yTouch, yTouch)),
                            onPressed: () {
                              widget.action?.call();
                              _leave();
                            },
                            child: Text(label, maxLines: 1)),
                    ])))));
    pill = Dismissible(
        key: const ValueKey('toast'),
        direction: DismissDirection.up,
        onDismissed: (_) => widget.onGone(),
        child: pill);
    return Positioned(
        top: top,
        left: YSpace.gutter,
        right: YSpace.gutter,
        child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Semantics(
                    liveRegion: true,
                    container: true,
                    child: FadeTransition(
                        opacity: shown,
                        child: reduced
                            ? pill
                            : SlideTransition(
                                position: Tween(
                                        begin: const Offset(0, -0.6),
                                        end: Offset.zero)
                                    .animate(shown),
                                child: pill))))));
  }
}
