import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/firebase_setup.dart';

/// The picture on an empty page: three of the app's own example plans,
/// printed as small sheets and fanned out like a hand of cards, so an
/// empty list still shows what will go in it.
///
/// [badge] puts a small round icon on the front sheet's corner (a bell
/// for notices, a heart for favourites) to say what kind of thing is
/// missing.
class PlanFan extends StatefulWidget {
  const PlanFan({super.key, this.badge, this.scale = 1});
  final IconData? badge;
  final double scale;

  @override
  State<PlanFan> createState() => _PlanFanState();
}

/// Sheet width and height at scale 1: portrait, as the village house is.
const _w = 78.0;
const _h = 96.0;

/// How far each back sheet turns, and how far it sits from the middle.
const _turn = 11 * math.pi / 180;
const _shift = 40.0;

class _PlanFanState extends State<PlanFan> with SingleTickerProviderStateMixin {
  late final AnimationController _open = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 560));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // The sheets arrive stacked and spread out once; with motion
    // reduced they are simply there.
    if (Motion.reduced(context)) {
      _open.value = 1;
    } else {
      _open.forward();
    }
  }

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.scale;
    final plans = _FanPlans.instance;
    final spread = CurvedAnimation(parent: _open, curve: Motion.settle);
    Widget sheet(_Plan? plan, int side) => AnimatedBuilder(
        animation: spread,
        child: _Sheet(plan: plan, width: _w * s, height: _h * s),
        builder: (context, child) => Transform.translate(
            offset: Offset(side * _shift * s * spread.value,
                side == 0 ? 0 : 6 * s * spread.value),
            child: Transform.rotate(
                angle: side * _turn * spread.value, child: child)));
    return ExcludeSemantics(
        child: SizedBox(
            width: (_w + 2 * _shift + 24) * s,
            height: (_h + 22) * s,
            child: Stack(alignment: Alignment.center, children: [
              sheet(plans?.left, -1),
              sheet(plans?.right, 1),
              sheet(plans?.front, 0),
              if (widget.badge != null)
                Positioned(
                    // The front sheet's lower right corner.
                    left: ((_w + 2 * _shift + 24) / 2 + _w / 2 - 18) * s,
                    top: ((_h + 22) / 2 + _h / 2 - 20) * s,
                    child: _Badge(icon: widget.badge!, size: 30 * s)),
            ])));
  }
}

/// One printed plan on a white-edged sheet.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.plan, required this.width, required this.height});
  final _Plan? plan;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final p = plan;
    return Container(
        width: width,
        height: height,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
            color: t.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: t.line, width: 0.5),
            boxShadow: t.restShadow),
        child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            // A drawing is a sheet of paper: light in both themes.
            child: ColoredBox(
                color: YTokens.paper,
                child: p == null
                    ? const SizedBox.expand()
                    // Drawn at three times the sheet and shrunk to it:
                    // the painter keeps a fixed margin round a plan,
                    // which at thumbnail size would leave a speck.
                    : FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                            width: width * 3,
                            height: height * 3,
                            child: CustomPaint(
                                painter: FloorPlanPainter(
                                    p.floor.base,
                                    {for (final r in p.rooms) r.id: ''},
                                    {
                                      for (final r in p.rooms)
                                        r.id: roomColors[r.type]!
                                    },
                                    openings: p.floor.openings,
                                    stairs: p.floor.stairs,
                                    furniture: p.furniture,
                                    showDimensions: false,
                                    showLabels: false,
                                    viewportInsets:
                                        const EdgeInsets.all(6))))))));
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.size});
  final IconData icon;
  final double size;
  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            color: t.ink,
            shape: BoxShape.circle,
            border: Border.all(color: t.bg, width: 2)),
        child: Icon(icon, size: size * 0.5, color: t.bg));
  }
}

/// The ground floor of a template, derived once and kept.
class _Plan {
  _Plan(HouseDocument doc)
      : rooms = doc.floors.first.rooms,
        furniture = doc.extras.furniture,
        floor = deriveHouse(doc).floors.first;
  final List<Room> rooms;
  final List<FurnitureItem> furniture;
  final DerivedFloor floor;
}

/// The three example houses the template picker offers, built once for
/// every empty page in the app.
class _FanPlans {
  _FanPlans(this.left, this.front, this.right);
  final _Plan left;
  final _Plan front;
  final _Plan right;

  static bool _tried = false;
  static _FanPlans? _instance;

  /// Null if a template could not be built: the sheets stay blank paper.
  static _FanPlans? get instance {
    if (_tried) return _instance;
    _tried = true;
    var n = 0;
    String id() => 'fan${n++}';
    const at = '2026-01-01T00:00:00Z';
    try {
      _instance = _FanPlans(
          _Plan(createTemplate('five', at, id)),
          _Plan(createKazakhTemplate(at, id)),
          _Plan(createTemplate('two', at, id)));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'plan_fan.templates');
      _instance = null;
    }
    return _instance;
  }
}
