/// The assistant's button, live and at rest.
library;

import 'dart:math' as math;

import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/motion/motion_tokens.dart';
import 'package:yusal/features/shared/brand/assistant_mark.dart';
import 'package:flutter/material.dart';
import 'package:yusal/features/shared/motion/reveal.dart' show SnapPulse;

/// What the orb is doing; each has its own colours.
enum OrbMood { idle, listening, thinking, done, failed }

/// The assistant's button: a flat disc the height of the tab bar beside
/// it, holding a microphone. The disc says the state by its fill (the
/// page's surface at rest, the accent while it listens, the soft accent
/// while it thinks) and the microphone by changing shape; a halo follows
/// the voice, an arc runs round the rim while it works, and a done or
/// failed sentence answers once, then the microphone comes back. No glass
/// and no gradient.
class VoiceOrb extends StatefulWidget {
  const VoiceOrb(
      {super.key,
      required this.size,
      required this.glow,
      required this.mood,
      this.level,
      this.icon});
  final double size;
  final Animation<double> glow;
  final OrbMood mood;

  /// How loud the voice is, 0 to 1; the bars and the halo follow it.
  final Animation<double>? level;

  /// Shown in place of the mark (closing the typed bar).
  final IconData? icon;

  @override
  State<VoiceOrb> createState() => _VoiceOrbState();
}

class _VoiceOrbState extends State<VoiceOrb>
    with SingleTickerProviderStateMixin {
  // A short shake when a sentence fails: the button says no.
  late final shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void didUpdateWidget(VoiceOrb old) {
    super.didUpdateWidget(old);
    if (old.mood != widget.mood &&
        widget.mood == OrbMood.failed &&
        !Motion.reduced(context)) {
      shake.forward(from: 0);
    }
  }

  @override
  void dispose() {
    shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final size = widget.size;
    final mood = widget.mood;
    final (fill, ink) = switch (mood) {
      OrbMood.idle => (t.ink, t.card),
      OrbMood.listening => (t.accent, t.accentInk),
      OrbMood.thinking => (t.accentSoft, t.accent),
      OrbMood.done => (t.card, t.ok),
      OrbMood.failed => (t.card, t.crit),
    };
    final state = switch (mood) {
      OrbMood.idle => AssistantState.rest,
      OrbMood.listening => AssistantState.listening,
      OrbMood.thinking => AssistantState.thinking,
      OrbMood.done => AssistantState.done,
      OrbMood.failed => AssistantState.failed,
    };
    final level = widget.level;
    final still = Motion.reduced(context);
    final disc = AnimatedContainer(
        duration: still ? Duration.zero : Motion.base,
        curve: Motion.settle,
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: fill,
            border: Border.all(
                color: mood == OrbMood.listening ? t.accent : t.line),
            // Lifted like the tab bar beside it.
            boxShadow: t.softShadow),
        child: widget.icon != null
            ? Icon(widget.icon, color: ink, size: size * 0.46)
            : AssistantMark(
                key: const Key('voice-mark'),
                color: ink,
                size: size * 0.6,
                state: state,
                level: level,
                phase: widget.glow));
    return AnimatedBuilder(
        animation: shake,
        builder: (context, child) => Transform.translate(
            offset: Offset(
                5 * math.sin(shake.value * math.pi * 4) * (1 - shake.value), 0),
            child: child),
        child: Stack(
            key: Key('orb-${switch (mood) {
              OrbMood.idle || OrbMood.done || OrbMood.failed => 'rest',
              OrbMood.listening => 'listening',
              OrbMood.thinking => 'thinking',
            }}'),
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              // A soft halo that grows with the voice.
              if (level != null)
                FadeTransition(
                    opacity: level.drive(Tween(begin: 0, end: 0.24)),
                    child: ScaleTransition(
                        scale: level.drive(Tween(begin: 1, end: 1.55)),
                        child: SizedBox.square(
                            dimension: size,
                            child: DecoratedBox(
                                decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: t.accent))))),
              disc,
              // Working: one arc runs round the rim.
              IgnorePointer(
                  child: AnimatedOpacity(
                      opacity: mood == OrbMood.thinking ? 1 : 0,
                      duration: still ? Duration.zero : Motion.fast,
                      child: CustomPaint(
                          size: Size.square(size),
                          painter: _RimPainter(widget.glow, t.accent)))),
              // The sentence landed: one ring leaves the button.
              if (mood == OrbMood.done || mood == OrbMood.failed)
                IgnorePointer(
                    child: SizedBox.square(
                        dimension: size,
                        child: OverflowBox(
                            maxWidth: size * 2.2,
                            maxHeight: size * 2.2,
                            child: SnapPulse(
                                key: ValueKey(mood),
                                color: mood == OrbMood.done ? t.ok : t.crit,
                                size: size * 2.2)))),
            ]));
  }
}

/// [VoiceOrb] at rest, drawn by the page's own bar while the live one is away.
class StillVoiceOrb extends StatelessWidget {
  const StillVoiceOrb(this.size, {super.key});
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return ExcludeSemantics(
        child: DecoratedBox(
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: t.ink,
                border: Border.all(color: t.line),
                boxShadow: t.softShadow),
            child:
                Center(child: AssistantMark(color: t.card, size: size * 0.6))));
  }
}

/// A quarter of the rim, going round.
class _RimPainter extends CustomPainter {
  _RimPainter(this.turn, this.color) : super(repaint: turn);
  final Animation<double> turn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(1);
    final start = 2 * math.pi * turn.value * 2 - math.pi / 2;
    canvas.drawArc(
        rect,
        start,
        math.pi / 2,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.color != color;
}
