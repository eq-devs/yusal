import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';
import 'package:yusal/features/shared/motion/touch.dart';
import 'package:yusal/features/shared/ui/balanced.dart';
import 'package:yusal/service/settings/settings.dart';

/// Asks "are you sure?" out of the button that was pressed: the button
/// itself grows into a small card where it stands, on a spring, and its
/// words arrive out of a blur; cancelling folds the card back into the
/// button. For the few answers that end something (signing out, deleting
/// the account), so the question visibly belongs to what was touched.
/// [context] is the pressed button's. Under reduce motion the card fades.
///
/// With [hold] the yes is not a tap: for what can never be taken back,
/// the button is held until it has filled ([ok] says so), and Cancel
/// sits under it, where the finger that asked already is.
Future<bool> confirmFrom(BuildContext context, String title,
    {String? body,
    required String ok,
    required IconData icon,
    bool danger = false,
    bool hold = false}) async {
  final box = context.findRenderObject()! as RenderBox;
  final from = box.localToGlobal(Offset.zero) & box.size;
  Haptic.tap();
  final result = await Navigator.of(context, rootNavigator: true).push(
      _MorphRoute(
          from: from,
          title: title,
          body: body,
          ok: ok,
          icon: icon,
          danger: danger,
          hold: hold,
          theme: Theme.of(context),
          reduced: Motion.reduced(context)));
  return result == true;
}

class _MorphRoute extends PopupRoute<bool> {
  _MorphRoute(
      {required this.from,
      required this.title,
      required this.body,
      required this.ok,
      required this.icon,
      required this.danger,
      required this.hold,
      required this.theme,
      required this.reduced});
  final Rect from;
  final String title;
  final String? body;
  final String ok;
  final IconData icon;
  final bool danger;
  final bool hold;
  final ThemeData theme;
  final bool reduced;

  @override
  Color? get barrierColor => Colors.black.withValues(alpha: 0.18);
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel =>
      tr3('取消', 'Болдырмау', 'Отмена', 'Cancel', ky: 'Жокко чыгаруу', uz: 'Bekor qilish');
  @override
  Duration get transitionDuration => const Duration(milliseconds: 520);
  @override
  Duration get reverseTransitionDuration => Motion.base;

  // Lightly damped, so the card lands with one small overshoot.
  static final _spring = SpringDescription.withDampingRatio(
      mass: 1, stiffness: 180, ratio: 0.7);

  @override
  Simulation? createSimulation({required bool forward}) => forward && !reduced
      ? SpringSimulation(_spring, 0, 1, 0)
      : null;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation,
      Animation<double> secondaryAnimation) {
    final t = YTokens.of(context);
    final text = theme.textTheme;
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.viewPaddingOf(context);
    final width = (screen.width - 2 * YSpace.gutter).clamp(0.0, 340.0);
    final tone = danger ? t.crit : t.accent;
    final card = Padding(
        padding: const EdgeInsets.all(YSpace.md),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: tone, size: 28),
          const SizedBox(height: YSpace.sm),
          // A few centred lines: none ends in a word on its own.
          Balanced(
              child: Text(title,
                  textAlign: TextAlign.center,
                  style: text.titleMedium?.copyWith(color: t.ink))),
          if (body != null) ...[
            const SizedBox(height: YSpace.xs),
            Balanced(
                child: Text(body!,
                    textAlign: TextAlign.center,
                    style: text.bodyMedium?.copyWith(color: t.muted))),
          ],
          const SizedBox(height: YSpace.md),
          if (hold) ...[
            HoldButton(
                key: const Key('confirm-ok'),
                label: ok,
                color: tone,
                onHeld: () {
                  Haptic.thud();
                  Navigator.pop(context, true);
                }),
            const SizedBox(height: YSpace.xs),
            SizedBox(
                width: double.infinity,
                child: TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(barrierLabel!))),
          ] else
          Row(children: [
            Expanded(
                child: TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(barrierLabel!))),
            const SizedBox(width: YSpace.sm),
            Expanded(
                child: FilledButton(
                    key: const Key('confirm-ok'),
                    style: danger
                        ? FilledButton.styleFrom(
                            backgroundColor: t.crit,
                            foregroundColor: Colors.white)
                        : null,
                    onPressed: () {
                      Haptic.thud();
                      Navigator.pop(context, true);
                    },
                    child: Text(ok, maxLines: 1))),
          ]),
        ]));
    // The card's bottom edge stays where the button's was, lifted only as
    // far as the screen's edge asks.
    final bottom = from.bottom.clamp(0.0, screen.height - safe.bottom - YSpace.md);
    return Theme(
        data: theme,
        child: AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final v = animation.value;
              final shown = v.clamp(0.0, 1.0);
              if (reduced) {
                return Stack(children: [
                  Positioned(
                      left: (screen.width - width) / 2,
                      width: width,
                      bottom: screen.height - bottom,
                      child: Opacity(
                          opacity: shown,
                          child: Material(
                              color: t.card,
                              borderRadius: BorderRadius.circular(YRadius.sheet),
                              child: card))),
                ]);
              }
              final blur = 10 * (1 - shown);
              return Stack(children: [
                Positioned(
                    left: 0,
                    right: 0,
                    bottom: screen.height -
                        ui.lerpDouble(from.bottom, bottom, shown)!,
                    child: Transform.translate(
                        offset: Offset(
                            (from.center.dx - screen.width / 2) * (1 - shown),
                            0),
                        child: Center(
                            child: Material(
                                color: t.card,
                                clipBehavior: Clip.antiAlias,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                        ui.lerpDouble(from.height / 2,
                                            YRadius.sheet, shown)!),
                                    side: BorderSide(color: t.line)),
                                child: _Grow(
                                    from: from.size,
                                    t: v,
                                    child: SizedBox(
                                        width: width,
                                        child: Opacity(
                                            opacity: Curves.easeOut
                                                .transform(shown),
                                            child: Transform.scale(
                                                scale: 0.5 + 0.5 * v,
                                                child: blur < 0.5
                                                    ? card
                                                    : ImageFiltered(
                                                        imageFilter:
                                                            ui.ImageFilter.blur(
                                                                sigmaX: blur,
                                                                sigmaY: blur),
                                                        child: card))))))))),
              ]);
            }));
  }
}

/// A button whose yes is a press held until it has filled
/// ([Motion.hold]); let go early, or slid off, it empties and nothing
/// happens. [label] says to hold. What cannot hold a press (a screen
/// reader, a switch, a keyboard) activates it as any button.
class HoldButton extends StatefulWidget {
  const HoldButton(
      {super.key,
      required this.label,
      required this.color,
      required this.onHeld});
  final String label;
  final Color color;
  final VoidCallback onHeld;
  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton>
    with SingleTickerProviderStateMixin {
  late final _fill = AnimationController(
      vsync: this, duration: Motion.hold, reverseDuration: Motion.fast)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) _held();
    });
  bool _done = false;

  void _held() {
    if (_done) return;
    _done = true;
    widget.onHeld();
  }

  void _down(PointerDownEvent _) {
    if (_done) return;
    Haptic.tap();
    _fill.forward();
  }

  void _up([PointerEvent? _]) {
    if (!_done && _fill.status != AnimationStatus.dismissed) _fill.reverse();
  }

  /// A finger that leaves the button has let go.
  void _move(PointerMoveEvent e) {
    final box = context.findRenderObject()! as RenderBox;
    if (!(Offset.zero & box.size).inflate(12).contains(e.localPosition)) {
      _up();
    }
  }

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      label: widget.label,
      onTap: _held,
      excludeSemantics: true,
      child: FocusableActionDetector(
          actions: {
            ActivateIntent:
                CallbackAction<ActivateIntent>(onInvoke: (_) => _held()),
          },
          child: Listener(
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: Material(
                  color: widget.color,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(
                          minHeight: yButton, minWidth: double.infinity),
                      child: Stack(alignment: Alignment.center, children: [
                        // The press so far, from the leading edge.
                        Positioned.fill(
                            child: AnimatedBuilder(
                                animation: _fill,
                                builder: (context, _) => FractionallySizedBox(
                                    alignment:
                                        AlignmentDirectional.centerStart,
                                    widthFactor: _fill.value,
                                    child: const ColoredBox(
                                        color: Color(0x38000000))))),
                        Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: YSpace.lg, vertical: YSpace.sm),
                            child: Text(widget.label,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelLarge
                                    ?.copyWith(color: Colors.white))),
                      ]))))));
}

/// As large as [from] at 0 and as its child at 1 (a spring may pass 1),
/// showing the child's middle through that window.
class _Grow extends SingleChildRenderObjectWidget {
  const _Grow({required this.from, required this.t, super.child});
  final Size from;
  final double t;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGrow(from, t);
  @override
  void updateRenderObject(BuildContext context, _RenderGrow renderObject) =>
      renderObject
        ..from = from
        ..t = t;
}

class _RenderGrow extends RenderShiftedBox {
  _RenderGrow(this._from, this._t) : super(null);
  Size _from;
  double _t;
  Size get from => _from;
  set from(Size v) {
    if (v == _from) return;
    _from = v;
    markNeedsLayout();
  }

  double get t => _t;
  set t(double v) {
    if (v == _t) return;
    _t = v;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final c = child!..layout(constraints.loosen(), parentUsesSize: true);
    size = constraints.constrain(Size.lerp(_from, c.size, _t)!);
    (c.parentData! as BoxParentData).offset =
        (size - c.size as Offset) / 2;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    context.pushClipRect(needsCompositing, offset, Offset.zero & size,
        (context, offset) => super.paint(context, offset));
  }
}
