import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

typedef ColumnPlace = ({String place, double x, double y, bool corner});

/// Asks on the plan of a floor where columns stand; only where walls meet
/// can one be put. Null when it was put away.
Future<Set<String>?> askColumnPlaces(BuildContext context,
        {required String title,
        required List<PlanRect> walls,
        required List<ColumnPlace> places,
        required Set<String> now,
        required String ok}) =>
    showMotionSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => _ColumnPlaces(title, walls, places, now, ok));

class _ColumnPlaces extends StatefulWidget {
  const _ColumnPlaces(this.title, this.walls, this.places, this.now, this.ok);
  final String title;
  final List<PlanRect> walls;
  final List<ColumnPlace> places;
  final Set<String> now;
  final String ok;
  @override
  State<_ColumnPlaces> createState() => _ColumnPlacesState();
}

class _ColumnPlacesState extends State<_ColumnPlaces> {
  late Set<String> on = {
    for (final p in widget.places)
      if (widget.now.contains(p.place)) p.place
  };

  void put(Iterable<ColumnPlace> all) {
    Haptic.tick();
    setState(() => on = {for (final p in all) p.place});
  }

  void toggle(String place) {
    Haptic.tick();
    setState(() => on = on.contains(place)
        ? on.difference({place})
        : {...on, place});
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    double most(double Function(PlanRect r) f) =>
        widget.walls.map(f).reduce(math.max);
    double least(double Function(PlanRect r) f) =>
        widget.walls.map(f).reduce(math.min);
    final area = Rect.fromLTRB(least((r) => r.left), least((r) => r.bottom),
        most((r) => r.right), most((r) => r.top));
    return SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                      header: true,
                      child: Text(widget.title,
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: t.ink))),
                  const SizedBox(height: 12),
                  LayoutBuilder(builder: (context, box) {
                    const edge = 26.0;
                    final scale = math.min(
                        (box.maxWidth - edge * 2) / area.width,
                        360 / area.height);
                    final left =
                        (box.maxWidth - area.width * scale) / 2;
                    Offset at(double x, double y) => Offset(
                        left + (x - area.left) * scale,
                        edge + (area.bottom - y) * scale);
                    final spots = [
                      for (final p in widget.places) (p, at(p.x, p.y))
                    ];
                    return SizedBox(
                        height: area.height * scale + edge * 2,
                        // The place nearest the finger, however close two
                        // of them stand.
                        child: GestureDetector(
                            key: const Key('column-plan'),
                            behavior: HitTestBehavior.opaque,
                            onTapUp: (d) {
                              ColumnPlace? best;
                              var near = 32.0;
                              for (final (p, o) in spots) {
                                final far = (o - d.localPosition).distance;
                                if (far < near) (best, near) = (p, far);
                              }
                              if (best != null) toggle(best.place);
                            },
                            child: Stack(children: [
                              Positioned.fill(
                                  child: CustomPaint(
                                      painter: _WallsPainter([
                                for (final r in widget.walls)
                                  Rect.fromPoints(at(r.left, r.bottom),
                                      at(r.right, r.top))
                              ], Tokens.mix(t.ink, 0.22, t.bg)))),
                              for (final (i, (p, o)) in spots.indexed)
                                Positioned(
                                    left: o.dx - 11,
                                    top: o.dy - 11,
                                    child: Semantics(
                                        key: ValueKey('column-at-${p.place}'),
                                        button: true,
                                        selected: on.contains(p.place),
                                        label: '${i + 1}',
                                        onTap: () => toggle(p.place),
                                        child: AnimatedContainer(
                                            duration: Motion.reduced(context)
                                                ? Duration.zero
                                                : Durations.short3,
                                            width: 22,
                                            height: 22,
                                            decoration: BoxDecoration(
                                                color: on.contains(p.place)
                                                    ? quoteAccent(t)
                                                    : t.bg,
                                                border: Border.all(
                                                    width: 2,
                                                    color:
                                                        on.contains(p.place)
                                                            ? quoteAccent(t)
                                                            : t.muted),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                        5))))),
                            ])));
                  }),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    ActionChip(
                        key: const Key('columns-corners'),
                        label: Text(tr3('只要墙角', 'Тек бұрыштар', 'Только углы',
                            'Corners only',
                            ky: 'Бурчтар гана', uz: 'Faqat burchaklar')),
                        onPressed: () =>
                            put(widget.places.where((p) => p.corner))),
                    ActionChip(
                        key: const Key('columns-all'),
                        label: Text(tr3('全选', 'Барлығы', 'Все', 'All',
                            ky: 'Баары', uz: 'Hammasi')),
                        onPressed: () => put(widget.places)),
                    ActionChip(
                        key: const Key('columns-none'),
                        label: Text(tr3('清空', 'Тазалау', 'Очистить', 'Clear',
                            ky: 'Тазалоо', uz: 'Tozalash')),
                        onPressed: () => put(const [])),
                  ]),
                  const SizedBox(height: 16),
                  FilledButton(
                      key: const Key('columns-ok'),
                      onPressed: () => Navigator.pop(context, on),
                      child: Text('${widget.ok} (${on.length})')),
                ])));
  }
}

class _WallsPainter extends CustomPainter {
  const _WallsPainter(this.walls, this.color);
  final List<Rect> walls;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (final r in walls) {
      canvas.drawRect(r, paint);
    }
  }

  @override
  bool shouldRepaint(_WallsPainter old) =>
      old.color != color || old.walls.length != walls.length;
}
