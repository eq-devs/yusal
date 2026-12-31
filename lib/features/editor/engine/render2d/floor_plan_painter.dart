import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/perf/engine_perf.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/commands/drawn_wall_commands.dart'
    show RoomSideLine;
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/axis/axis_resolver.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:yusal/features/editor/engine/render2d/trace_underlay.dart';
import 'package:yusal/features/editor/engine/render2d/plan_dimensions.dart';
import 'package:yusal/features/editor/engine/render2d/plan_furniture.dart';
import 'package:yusal/features/editor/engine/render2d/plan_overlay.dart';

export 'package:yusal/features/editor/engine/render2d/plan_dimensions.dart';
export 'package:yusal/features/editor/engine/render2d/plan_furniture.dart';
export 'package:yusal/features/editor/engine/render2d/plan_overlay.dart';

/// Kept for previews and older callers; the drafting plan fills every room
/// with the sheet colour and marks the selected one.
const roomColors = {
  RoomType.living: Color(0xffe6cba4),
  RoomType.bedroom: Color(0xffb6cbb7),
  RoomType.kitchen: Color(0xfff2d499),
  RoomType.bathroom: Color(0xffaacae0),
  RoomType.dining: Color(0xffdbc3c7),
  RoomType.hall: Color(0xffd9d2bd),
  RoomType.corridor: Color(0xffd6d6cc),
  RoomType.storage: Color(0xffcfc4b4),
  RoomType.boiler: Color(0xffe3b7a0),
  RoomType.custom: Color(0xffc9c6dc)
};

/// Text the plan has laid out recently. A plan is repainted on every edit
/// and most of its labels (room names, areas, dimension figures) are the
/// same from one frame to the next; shaping them again was most of the cost
/// of a repaint. Keyed by everything that decides the layout, so a hit is
/// exactly what a fresh layout would give.
abstract final class _PlanText {
  static const _capacity = 1500;
  static final _cache =
      <(String, TextStyle, double?, int?, TextAlign), TextPainter>{};

  static var _listening = false;

  static void _clear() {
    for (final p in _cache.values) {
      p.dispose();
    }
    _cache.clear();
  }

  static TextPainter laidOut(
      String value, TextStyle style, double? maxWidth, int? maxLines,
      {TextAlign align = TextAlign.center}) {
    if (!_listening) {
      // A font that arrives later changes every measure taken before it.
      _listening = true;
      PaintingBinding.instance.systemFonts.addListener(_clear);
    }
    final key = (value, style, maxWidth, maxLines, align);
    final hit = _cache.remove(key);
    if (hit != null) return _cache[key] = hit;
    // Least recently used out first: a large floor's labels can outnumber
    // the cache, and clearing it all would lay every one out again.
    if (_cache.length >= _capacity) _cache.remove(_cache.keys.first)!.dispose();
    return _cache[key] = TextPainter(
        text: TextSpan(text: value, style: style),
        textDirection: TextDirection.ltr,
        maxLines: maxLines,
        ellipsis: maxWidth == null ? null : '…',
        textAlign: align)
      ..layout(maxWidth: maxWidth ?? double.infinity);
  }
}

class FloorPlanPainter extends CustomPainter {
  FloorPlanPainter(this.base, this.labels, this.colors,
      {this.preview = const [],
      this.openings = const [],
      this.stairs = const [],
      this.focus,
      this.draft,
      this.draftIsLine = false,
      this.draftInvalid = false,
      this.showGridDimensions = false,
      this.resizeHandles = false,
      this.wallHandle,
      this.wallSeed,
      this.wallAttachments = const [],
      this.handleScale = 1,
      this.editableWall,
      this.draftLabel,
      this.draftConnected = false,
      this.draftEnd,
      this.guides = const [],
      this.coach,
      this.viewport,
      this.viewportInsets = EdgeInsets.zero,
      this.northAngleDeg = 0,
      this.tokens = Tokens.light,
      this.bearingMin = 240,
      this.furniture = const [],
      this.selectedFurniture,
      this.selectedDimension,
      this.selectedRoom,
      this.roomGrips = const [],
      this.below,
      this.belowOpenings = const [],
      this.belowLabel,
      this.showFurniture = true,
      this.showDimensions = true,
      this.foundation,
      this.sleeves = const [],
      this.highlights = const [],
      this.lowCeiling = const [],
      this.basement,
      this.basementLabel,
      this.balconies = const [],
      this.chimneys = const [],
      this.stoves = false,
      this.underlay,
      this.underlaySetup,
      this.pulse,
      this.measure = const [],
      this.furnitureDraft,
      this.utilities = const [],
      this.selectedUtility,
      this.showLabels = true,
      this.furnitureLabels = true,
      this.showGaps = false,
      this.areaBasis = AreaBasis.clear,
      this.beforeDrag,
      this.selectedOpening,
      this.openingMarks = const {},
      this.layered = false})
      : super(repaint: layered ? null : pulse);

  /// Whether this painter draws only the plan, and a [PlanOverlayPainter]
  /// over it the drafts, handles, guides and highlights. The plan then
  /// repaints only when what it shows changes, not on every move of a
  /// finger; one painter draws both for pictures and exports.
  final bool layered;

  /// The door or window selected: the overlay shows how far it is from
  /// the walls at either side of it, as temporary dimensions do in CAD.
  final String? selectedOpening;

  /// The names of the openings by id. With them the plan is one to set
  /// openings out by: each is named and has its place in figures.
  final Map<String, String> openingMarks;

  /// The language the labels were laid out in: they read it globally.
  final AppLang _lang = appLang;
  final FloorBase base;
  final PlanRect? focus;
  final PlanRect? draft;
  final PlanRect? wallHandle;
  final PlanRect? editableWall;
  final Offset? wallSeed;
  final Offset? draftEnd;

  /// Alignment guides (world mm), drawn as dashed lines: pairs of points.
  final List<(Offset, Offset)> guides;
  final bool draftConnected;

  /// First-use guide: a dashed arrow from a wall attachment into the house.
  final (Offset, Offset)? coach;
  final List<Offset> wallAttachments;

  /// The dimension figure being edited, drawn in the accent colour.
  final DimensionSpan? selectedDimension;
  final double handleScale;
  final String? draftLabel;
  final bool draftIsLine;
  final bool draftInvalid;
  final bool resizeHandles;
  final bool showGridDimensions;
  final ({double scale, Offset origin})? viewport;
  final EdgeInsets viewportInsets;
  final int northAngleDeg;
  final Map<String, String> labels;
  final Map<String, Color> colors;
  final List<Cell> preview;
  final List<OpeningPlacement> openings;
  final List<StairGeometry> stairs;

  final Tokens tokens;

  /// Inner walls at least this thick are drawn hatched as load-bearing.
  final int bearingMin;
  final List<FurnitureItem> furniture;
  final String? selectedFurniture;
  final String? selectedRoom;

  /// The sides of the selected room that can be pulled; [at] is where the
  /// wall is now for the one in hand.
  final List<({RoomSideLine line, int? at})> roomGrips;
  final bool showFurniture;
  final bool showDimensions;

  /// Foundation strips to overlay; null hides the layer.
  final FoundationTakeoff? foundation;
  final List<Sleeve> sleeves;

  /// Marks where a drawn wall stops short of the next one (the room is
  /// not enclosed): a dashed line across the gap with a warning sign.
  final bool showGaps;

  /// Where the area under a room's name is measured to.
  final AreaBasis areaBasis;
  final FloorBase? beforeDrag;

  /// Plan areas to flash (issue locations), with [pulse] 0–1 for the beat.
  final List<PlanRect> highlights;

  /// Strips of a lived-in attic where the roof comes down below a clear
  /// height people stand in: hatched, as such areas are on drawings.
  final List<PlanRect> lowCeiling;

  /// The basement under this floor (the ground floor), drawn as hidden
  /// lines along the inside of its walls, with [basementLabel].
  final PlanRect? basement;
  final String? basementLabel;

  /// Balconies of this floor, or the canopies over the ground floor, with
  /// where they lie on the plan.
  final List<(Balcony, PlanRect)> balconies;

  /// Chimneys that pass through this floor, and whether the stoves and
  /// fireplaces at their feet stand on it (the ground floor).
  final List<Chimney> chimneys;
  final bool stoves;

  /// A photo to trace over, laid under the walls as [underlaySetup] says.
  final ui.Image? underlay;
  final TraceSetup? underlaySetup;

  void drawUnderlay(Canvas canvas, Size size) {
    final image = underlay;
    final setup = underlaySetup;
    if (image == null || setup == null || !setup.visible) return;
    canvas
      ..save()
      ..translate(point(setup.cx, setup.cy, size).dx,
          point(setup.cx, setup.cy, size).dy)
      ..rotate(setup.turns * math.pi / 2)
      ..scale(setup.mmPerPx * scale(size))
      ..drawImage(
          image,
          Offset(-image.width / 2, -image.height / 2),
          Paint()
            ..color = Color.fromRGBO(0, 0, 0, setup.opacity)
            ..filterQuality = FilterQuality.medium)
      ..restore();
  }

  final Animation<double>? pulse;

  /// Measuring tape: zero, one or two plan points.
  final List<Offset> measure;

  /// Furniture being placed or dragged, drawn on top.
  final FurnitureItem? furnitureDraft;

  /// Electrical, water and heating points of this floor; empty hides them.
  final List<UtilityPoint> utilities;
  final String? selectedUtility;

  /// Room names, furniture names and the north arrow; off for thumbnails.
  final bool showLabels;

  /// Names on the furniture; off where the plan is so small that they run
  /// into the room's own name. The piece selected keeps its name.
  final bool furnitureLabels;

  /// Room left around the plan when the caller gives no insets. The
  /// overall dimension chains sit 42 px out with their figures beyond, so
  /// with dimensions shown each side needs about 60 px or the outer
  /// figures are cut off at the edge.
  double get _fitMargin => viewportInsets != EdgeInsets.zero
      ? 48
      : showDimensions && !showGridDimensions
          ? 128
          : 96;

  double scale(Size size) =>
      viewport?.scale ??
      math
          .min(
              (size.width - viewportInsets.horizontal - _fitMargin) /
                  base.axes.v.last.pos,
              (size.height - viewportInsets.vertical - _fitMargin) /
                  base.axes.h.last.pos)
          .clamp(0.001, 0.4);
  Offset origin(Size size) =>
      viewport?.origin ??
      Offset(
          viewportInsets.left +
              (size.width -
                      viewportInsets.horizontal -
                      base.axes.v.last.pos * scale(size)) /
                  2,
          viewportInsets.top +
              (size.height -
                      viewportInsets.vertical +
                      base.axes.h.last.pos * scale(size)) /
                  2);
  Offset point(double x, double y, Size size) =>
      origin(size) + Offset(x * scale(size), -y * scale(size));
  ({double x, double y}) worldPoint(Offset point, Size size) {
    final offset = point - origin(size);
    final factor = scale(size);
    return (x: offset.dx / factor, y: -offset.dy / factor);
  }

  Rect rectangle(PlanRect r, Size size) => Rect.fromPoints(
      point(r.left, r.top, size), point(r.right, r.bottom, size));

  /// Screen pixels at the current zoom, for strokes and text that keep
  /// their on-screen size.
  double px(double value) => value / handleScale;

  /// The floor underneath, drawn faintly so the walls of this one can be
  /// put over the walls that carry them, and the holes its stairs come up
  /// through, which must stay clear.
  final FloorBase? below;
  final List<PlanRect> belowOpenings;
  final String? belowLabel;

  void drawBelow(Canvas canvas, Size size) {
    final t = tokens;
    if (below != null) {
      final ghost = Paint()..color = Tokens.mix(t.ink, 0.22, t.panel);
      for (final w in wallsOf(below!, FoundationSpec(bearingMin: bearingMin))) {
        if (w.role == WallRole.temporary) continue;
        // Inner walls only: the outer ones lie under this floor's own.
        if (w.segment.axis.kind == 'boundary') continue;
        canvas.drawRect(rectangle(w.rect, size), ghost);
      }
    }
    for (final hole in belowOpenings) {
      final r = rectangle(hole, size);
      canvas.drawRect(r, Paint()..color = t.panel);
      final line = Paint()
        ..color = t.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = px(1.4);
      dashedRect(canvas, r, line, dash: 6);
      canvas
        ..drawLine(r.topLeft, r.bottomRight, line..strokeWidth = px(0.8))
        ..drawLine(r.topRight, r.bottomLeft, line);
    }
  }

  /// The holes named, low in each or high, wherever the names of the rooms
  /// [taken] leave room; the crossed lines say it where neither does.
  void nameBelow(Canvas canvas, Size size, List<Rect> taken) {
    final text = belowLabel;
    if (text == null) return;
    final width = textWidth(text, px(13), FontWeight.w600);
    for (final hole in belowOpenings) {
      final r = rectangle(hole, size);
      if (r.width <= 40) continue;
      // Smaller rather than out over the walls.
      final font = math.min(13.0, 13.0 * (r.width - px(8)) / width);
      if (font < 8) continue;
      final inset = math.min(14.0, r.height / 4);
      for (final y in [r.bottom - inset, r.top + inset]) {
        final box = Rect.fromCenter(
            center: Offset(r.center.dx, y),
            width: width * font / 13,
            height: px(18));
        if (taken.any((t) => t.overlaps(box))) continue;
        label(canvas, text, box.center, font: font);
        break;
      }
    }
  }

  void dashedLine(Canvas canvas, Offset a, Offset b, Paint paint,
      {double dash = 5, double gap = 4}) {
    final length = (b - a).distance;
    if (length == 0) return;
    final unit = (b - a) / length;
    for (var d = 0.0; d < length; d += px(dash + gap)) {
      canvas.drawLine(
          a + unit * d, a + unit * math.min(length, d + px(dash)), paint);
    }
  }

  void dashedRect(Canvas canvas, Rect r, Paint paint,
      {double dash = 5, double gap = 4}) {
    dashedLine(canvas, r.topLeft, r.topRight, paint, dash: dash, gap: gap);
    dashedLine(canvas, r.topRight, r.bottomRight, paint, dash: dash, gap: gap);
    dashedLine(canvas, r.bottomRight, r.bottomLeft, paint,
        dash: dash, gap: gap);
    dashedLine(canvas, r.bottomLeft, r.topLeft, paint, dash: dash, gap: gap);
  }

  void label(Canvas canvas, String value, Offset at,
      {double font = 13,
      Color? color,
      FontWeight weight = FontWeight.w600,
      double? maxWidth,
      double angle = 0,
      int? maxLines,
      bool monospace = false,
      Color? halo}) {
    // Laid out at its size on screen and drawn scaled back, so zooming
    // reuses the same layout instead of making one for every scale.
    final style = monospace
        ? mono(size: font, weight: weight, color: color ?? tokens.ink)
        : TextStyle(
            fontFamily: fontBody,
            fontFamilyFallback: bodyFallback,
            color: color ?? tokens.ink,
            fontSize: font,
            height: 1.25,
            fontWeight: weight);
    final width = maxWidth == null
        ? null
        // In steps of 4 screen pixels: a wrap point moves by less than that.
        : math.max(4.0, (maxWidth * handleScale / 4).floorToDouble() * 4);
    final t = _PlanText.laidOut(
        value, style, width, maxWidth == null ? null : maxLines ?? 3);
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(angle)
      ..scale(1 / handleScale);
    if (halo != null) {
      final box = Rect.fromCenter(
          center: Offset.zero, width: t.width + 6, height: t.height + 2);
      canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(3)),
          Paint()..color = halo);
    }
    t.paint(canvas, Offset(-t.width / 2, -t.height / 2));
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) =>
      timed('paint.plan2d', () => _paint(canvas, size));

  void _paint(Canvas canvas, Size size) {
    final t = tokens;
    final paint = Paint();
    final width = base.axes.v.last.pos.toDouble();
    final depth = base.axes.h.last.pos.toDouble();
    final s = scale(size);

    // Site pieces (terrace, porch) sit under the house.
    if (showFurniture) {
      for (final f in furniture.where((f) =>
          f.kind == FurnitureKind.terrace || f.kind == FurnitureKind.porch)) {
        drawFurniture(canvas, size, f);
      }
    }

    // One path per space so adjacent cells do not show anti-aliased seams.
    final fills = <String?, Path>{};
    for (final entry in base.owners.entries) {
      final c = entry.key;
      // Cut-out corners are outdoors: the sheet shows through.
      if (base.outside.contains(c)) continue;
      final r = PlanRect(
          base.axes.v[c.i].pos.toDouble(),
          base.axes.h[c.j].pos.toDouble(),
          base.axes.v[c.i + 1].pos.toDouble(),
          base.axes.h[c.j + 1].pos.toDouble());
      (fills[entry.value] ??= Path()).addRect(rectangle(r, size));
    }
    for (final entry in fills.entries) {
      paint.color = entry.key != null && entry.key == selectedRoom
          ? t.roomHi
          : colors[entry.key] ??
              (entry.key == null ? Tokens.mix(t.line, 0.35, t.panel) : t.room);
      canvas.drawPath(entry.value, paint);
    }
    drawBelow(canvas, size);
    drawUnderlay(canvas, size);
    if (lowCeiling.isNotEmpty) {
      final zone = Path();
      for (final r in lowCeiling) {
        zone.addRect(rectangle(r, size));
      }
      canvas
        ..save()
        ..clipPath(zone)
        ..drawPath(zone, Paint()..color = t.ink.withValues(alpha: 0.05));
      final hatch = Paint()
        ..color = t.muted.withValues(alpha: 0.45)
        ..strokeWidth = 0.8;
      final b = zone.getBounds();
      for (var x = b.left - b.height; x < b.right; x += 9) {
        canvas.drawLine(
            Offset(x, b.bottom), Offset(x + b.height, b.top), hatch);
      }
      canvas.restore();
    }
    if (showGridDimensions) {
      for (final entry in base.owners.entries) {
        final c = entry.key;
        final r = PlanRect(
            base.axes.v[c.i].pos.toDouble(),
            base.axes.h[c.j].pos.toDouble(),
            base.axes.v[c.i + 1].pos.toDouble(),
            base.axes.h[c.j + 1].pos.toDouble());
        canvas.drawRect(
            rectangle(r, size),
            Paint()
              ..color = t.line
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.8);
      }
    }

    if (showFurniture) {
      final flat = furniture
          .where((f) =>
              f.kind != FurnitureKind.terrace && f.kind != FurnitureKind.porch)
          .toList()
        ..sort((a, b) => (isFlatFurniture(a.kind) ? 0 : 1)
            .compareTo(isFlatFurniture(b.kind) ? 0 : 1));
      for (final f in flat) {
        drawFurniture(canvas, size, f);
      }
    }

    // Walls in plan cut: load-bearing hatched, partitions solid.
    final walls = wallsOf(base, FoundationSpec(bearingMin: bearingMin));
    final hatched = Path();
    final solid = Path();
    final temporary = Path();
    for (final w in walls) {
      final r = rectangle(w.rect, size);
      switch (w.role) {
        case WallRole.exterior || WallRole.bearing:
          hatched.addRect(r);
        case WallRole.partition:
          solid.addRect(r);
        case WallRole.temporary:
          temporary.addRect(r);
      }
    }
    canvas
      ..drawPath(temporary, Paint()..color = Tokens.mix(t.wall, 0.3, t.panel))
      ..drawPath(solid, Paint()..color = t.wall)
      ..drawPath(hatched, Paint()..color = t.wall)
      ..save()
      ..clipPath(hatched);
    final bounds = hatched.getBounds();
    final hatch = Paint()
      ..color = t.bg
      ..strokeWidth = math.max(0.6, px(1.1));
    final step = px(6);
    for (var d = -bounds.height; d < bounds.width; d += step) {
      canvas.drawLine(Offset(bounds.left + d, bounds.bottom),
          Offset(bounds.left + d + bounds.height, bounds.top), hatch);
    }
    canvas.restore();

    // Low walls: seen from above rather than cut, so an outline with a
    // light fill instead of the solid of a wall to the ceiling.
    if (base.lowWalls.isNotEmpty) {
      final fill = Paint()..color = Tokens.mix(t.wall, 0.16, t.panel);
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, px(1.2))
        ..color = t.wall;
      for (final w in base.lowWalls) {
        final r = rectangle(w.rect, size);
        canvas
          ..drawRect(r, fill)
          ..drawRect(r, line);
      }
    }

    // Open (wall-less) edges between rooms: dashed arch lines.
    final arch = Paint()
      ..color = t.accent
      ..strokeWidth = px(1.5);
    for (final e in base.edges.where((e) => e.kind == 'open')) {
      final a = e.axis.dir == AxisDir.H
          ? point(e.start.pos.toDouble(), e.axis.pos.toDouble(), size)
          : point(e.axis.pos.toDouble(), e.start.pos.toDouble(), size);
      final b = e.axis.dir == AxisDir.H
          ? point(e.end.pos.toDouble(), e.axis.pos.toDouble(), size)
          : point(e.axis.pos.toDouble(), e.end.pos.toDouble(), size);
      dashedLine(canvas, a, b, arch, dash: 6);
    }

    for (final placement in openings) {
      final horizontal = placement.axis.dir == AxisDir.H;
      final axis = placement.axis.pos.toDouble();
      Offset at(double u, double cross) =>
          horizontal ? point(u, cross, size) : point(cross, u, size);
      final start = at(placement.start, axis);
      final end = at(placement.end, axis);
      if (placement.status != 'ok') {
        canvas.drawLine(
            start,
            end,
            Paint()
              ..color = t.crit
              ..strokeWidth = px(4));
        continue;
      }
      final wallIndex =
          base.wallSegments.indexWhere((s) => s.ref == placement.host!.ref);
      final wall = base.wallRects[wallIndex];
      final cutRect = horizontal
          ? PlanRect(placement.start, wall.bottom, placement.end, wall.top)
          : PlanRect(wall.left, placement.start, wall.right, placement.end);
      final cut = rectangle(cutRect, size);
      final opening = placement.opening;
      if (opening is DoorOpening) {
        canvas.drawRect(cut, Paint()..color = t.room);
        final hinge = opening.hinge == Hinge.start ? start : end;
        final sign = opening.opensTo == OpeningSide.positiveSide ? 1.0 : -1.0;
        final span = (placement.end - placement.start) * s;
        final leaf = horizontal
            ? hinge + Offset(0, -sign * span)
            : hinge + Offset(sign * span, 0);
        canvas.drawLine(
            hinge,
            leaf,
            Paint()
              ..color = t.ink
              ..strokeWidth = px(1.8));
        final angle0 = horizontal
            ? (opening.hinge == Hinge.start ? 0.0 : math.pi)
            : (opening.hinge == Hinge.start ? -math.pi / 2 : math.pi / 2);
        final angle1 = horizontal
            ? (sign > 0 ? -math.pi / 2 : math.pi / 2)
            : (sign > 0 ? 0.0 : math.pi);
        var sweep = angle1 - angle0;
        while (sweep > math.pi) {
          sweep -= 2 * math.pi;
        }
        while (sweep < -math.pi) {
          sweep += 2 * math.pi;
        }
        // Dashed swing arc.
        final arc = Paint()
          ..color = t.muted
          ..style = PaintingStyle.stroke
          ..strokeWidth = px(1);
        const pieces = 14;
        for (var k = 0; k < pieces; k += 2) {
          canvas.drawArc(Rect.fromCircle(center: hinge, radius: span),
              angle0 + sweep * k / pieces, sweep / pieces, false, arc);
        }
      } else {
        canvas
          ..drawRect(cut, Paint()..color = t.panel)
          ..drawRect(
              cut,
              Paint()
                ..color = t.wall
                ..style = PaintingStyle.stroke
                ..strokeWidth = px(0.8));
        final glass = Paint()
          ..color = t.chk
          ..strokeWidth = px(1.2);
        final normal = horizontal ? Offset(0, px(2.2)) : Offset(px(2.2), 0);
        canvas
          ..drawLine(start - normal, end - normal, glass)
          ..drawLine(start + normal, end + normal, glass);
        if (opening is SlidingOpening) {
          final mid = (start + end) / 2;
          final along = (end - start) / (end - start).distance;
          final leafPaint = Paint()
            ..color = t.ink
            ..strokeWidth = px(1.8);
          canvas
            ..drawLine(start - normal * 1.4, mid + along * px(4) - normal * 1.4,
                leafPaint)
            ..drawLine(mid - along * px(4) + normal * 1.4, end + normal * 1.4,
                leafPaint);
        }
      }
    }
    for (final stair in stairs) {
      for (final step in [...stair.steps, ...stair.landings]) {
        canvas.drawRect(
            rectangle(step.rect, size),
            Paint()
              ..color = t.furnLine
              ..style = PaintingStyle.stroke
              ..strokeWidth = px(1));
      }
    }

    for (final (b, area) in balconies) {
      final r = rectangle(area, size);
      final canopy = b.kind == BalconyKind.canopy;
      final ink = Paint()
        ..color = t.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = px(1.2);
      if (canopy) {
        // Overhead: dashed outline and its two posts.
        dashedRect(
            canvas,
            r,
            Paint()
              ..color = t.muted
              ..strokeWidth = px(1.2),
            dash: 8);
        final (x0, y0, x1, y1) = balconyEdges(b, area).first;
        final dx = (x1 - x0).sign * 100;
        final dy = (y1 - y0).sign * 100;
        final inward = switch (b.side) {
          HouseSide.front => (0.0, 100.0),
          HouseSide.back => (0.0, -100.0),
          HouseSide.left => (100.0, 0.0),
          HouseSide.right => (-100.0, 0.0),
        };
        for (final (x, y) in [(x0 + dx, y0 + dy), (x1 - dx, y1 - dy)]) {
          final c = point(x + inward.$1, y + inward.$2, size);
          final half = math.max(px(2.5), 50 * s);
          canvas.drawRect(
              Rect.fromCenter(center: c, width: 2 * half, height: 2 * half),
              Paint()..color = t.ink);
        }
      } else {
        canvas
          ..drawRect(r, Paint()..color = t.room)
          ..drawRect(r, ink);
        // The railing: a double line along the open sides.
        for (final (x0, y0, x1, y1) in balconyEdges(b, area)) {
          final a = point(x0, y0, size);
          final c = point(x1, y1, size);
          final dir = c - a;
          final n = dir.distance == 0
              ? Offset.zero
              : Offset(-dir.dy, dir.dx) / dir.distance * px(2.5);
          final into = r.center - (a + c) / 2;
          final side = (n.dx * into.dx + n.dy * into.dy) >= 0 ? n : -n;
          canvas
            ..drawLine(a, c, ink..strokeWidth = px(1.6))
            ..drawLine(a + side, c + side, ink..strokeWidth = px(0.8));
        }
      }
      if (r.width > 40 && r.height > 14) {
        label(canvas, balconyKindName(b.kind), r.center,
            font: 11, color: t.muted, weight: FontWeight.w500);
      }
    }

    for (final c in chimneys) {
      final stove = Chimney.stoveSize[c.stove];
      if (stoves && stove != null) {
        final (sw, sd, _) = stove;
        final r = rectangle(
            PlanRect(c.x - sw / 2, c.y - sd / 2, c.x + sw / 2, c.y + sd / 2),
            size);
        canvas
          ..drawRect(r, Paint()..color = t.panel)
          ..drawRect(
              r,
              Paint()
                ..color = t.ink
                ..style = PaintingStyle.stroke
                ..strokeWidth = px(1.4));
        if (r.width > 36) {
          label(canvas, stoveKindName(c.stove),
              Offset(r.center.dx, r.bottom - math.min(10, r.height / 5)),
              font: 10, color: t.muted, weight: FontWeight.w500);
        }
      }
      // The stack: solid, with a cross through its flue.
      final half = c.size / 2;
      final r = rectangle(
          PlanRect(c.x - half, c.y - half, c.x + half, c.y + half), size);
      final flue = r.deflate(math.min(r.width / 4, px(6)));
      canvas
        ..drawRect(r, Paint()..color = t.wall)
        ..drawRect(flue, Paint()..color = t.panel);
      final cross = Paint()
        ..color = t.wall
        ..strokeWidth = px(1);
      canvas
        ..drawLine(flue.topLeft, flue.bottomRight, cross)
        ..drawLine(flue.topRight, flue.bottomLeft, cross);
    }

    if (basement != null) {
      const t0 = BasementSpec.wall * 1.0;
      final b = basement!;
      final r = rectangle(
          PlanRect(b.left + t0, b.bottom + t0, b.right - t0, b.top - t0), size);
      dashedRect(
          canvas,
          r,
          Paint()
            ..color = t.ink.withValues(alpha: 0.6)
            ..strokeWidth = px(1.4),
          dash: 9,
          gap: 5);
      if (basementLabel != null && r.width > 60) {
        label(canvas, basementLabel!,
            Offset(r.center.dx, r.bottom - math.min(12, r.height / 6)),
            font: 11, color: t.muted, weight: FontWeight.w500, halo: t.room);
      }
    }

    if (foundation != null) {
      for (final slab in foundation!.slabRects) {
        dashedRect(
            canvas,
            rectangle(slab, size),
            Paint()
              ..color = t.ok
              ..strokeWidth = px(1.6),
            dash: 6);
      }
      for (final pile in foundation!.piles) {
        canvas.drawCircle(
            point(pile.x, pile.y, size),
            math.max(px(3), foundation!.pileDia / 2 * s),
            Paint()
              ..color = t.ok
              ..style = PaintingStyle.stroke
              ..strokeWidth = px(1.6));
      }
      for (final strip in foundation!.strips) {
        final r = rectangle(strip.rect, size);
        final color = strip.exists ? t.ok : t.crit;
        if (!strip.exists) {
          canvas.drawRect(r, Paint()..color = color.withValues(alpha: 0.22));
        }
        dashedRect(
            canvas,
            r,
            Paint()
              ..color = color
              ..strokeWidth = px(1.6),
            dash: 6);
      }
      for (final sl in sleeves) {
        final c = point(sl.x.toDouble(), sl.y.toDouble(), size);
        canvas
          ..drawCircle(c, math.max(px(4), sl.diameter / 2 * s * 1.6),
              Paint()..color = t.chk)
          ..drawCircle(
              c,
              math.max(px(4), sl.diameter / 2 * s * 1.6),
              Paint()
                ..color = t.panel
                ..style = PaintingStyle.stroke
                ..strokeWidth = px(1));
        label(canvas, '${sleeveName(sl.kind)} Ø${sl.diameter}',
            c + Offset(0, px(14)),
            font: 10, color: t.chk, monospace: true, halo: t.panel);
      }
    }

    final named = <Rect>[];
    for (final room in showLabels ? base.roomGeometry : <SpaceGeometry>[]) {
      final largest = room.clearRects.isEmpty
          ? null
          : room.clearRects.reduce((a, b) => a.area >= b.area ? a : b);
      final available =
          largest == null ? 80.0 : (largest.right - largest.left) * s;
      // Fit the label to the room as seen on screen: drop the dimensions,
      // then the area, then the name, rather than spill over walls.
      final screenWidth = available * handleScale;
      final screenHeight = largest == null
          ? 60.0
          : (largest.top - largest.bottom) * s * handleScale;
      if (screenWidth < 28 || screenHeight < 18) continue;
      final name = labels[room.id] ?? '';
      final showArea = screenHeight >= 36 && screenWidth >= 44;
      final old = beforeDrag?.roomsById[room.id];
      final delta = old == null
          ? 0.0
          : (room.area(areaBasis) - old.area(areaBasis)) / 1e6;
      final changing = delta.abs() >= 0.005;
      final showSize = changing
          ? screenWidth >= 68 && screenHeight >= 56
          : room.clearRects.length == 1 &&
              screenWidth >= 110 &&
              screenHeight >= 64;
      final area =
          '${dec((room.area(areaBasis) / 1e6).toStringAsFixed(1))} $unitM2';
      final net = changing
          ? '${delta > 0 ? '+' : '−'}${dec(delta.abs().toStringAsFixed(2))} $unitM2'
          : largest == null
              ? ''
              : '${tr3('净', 'таза', 'в свету', 'clear', ky: 'таза', uz: 'sof')} ${m2dp(largest.right - largest.left)} × ${m2dp(largest.top - largest.bottom)} $unitM';
      // Long names shrink to one line before they would break mid-word.
      // Rounded down to the 4-pixel steps [label] lays text out in, so a
      // name sized to fit is not then cut by that rounding.
      final room_ = math.max(px(24),
          ((available - px(8)) * handleScale / 4).floor() * 4 / handleScale);
      final nameWidth = textWidth(name, px(14), FontWeight.w700);
      final nameFont = nameWidth <= room_ - px(1)
          ? 14.0
          : math.max(8.0, 14 * (room_ - px(1)) / nameWidth);
      final tall = largest == null ? 0.0 : (largest.top - largest.bottom) * s;
      if (textWidth(name, px(10), FontWeight.w700) > room_ &&
          tall > textWidth(name, px(12), FontWeight.w700) + px(12)) {
        // Too narrow for the name (a corridor): run it along the room.
        final at = point(room.labelAnchor.x, room.labelAnchor.y, size);
        label(canvas, name, at,
            font: 12, weight: FontWeight.w700, angle: -math.pi / 2);
        named.add(Rect.fromCenter(
            center: at,
            width: px(16),
            height: textWidth(name, px(12), FontWeight.w700)));
        continue;
      }
      final lineGap = px(9);
      final lines = 1 + (showArea ? 1 : 0) + (showSize ? 1 : 0);
      final boxWidth = math.min(
              room_,
              [
                textWidth(name, px(nameFont), FontWeight.w700),
                if (showArea)
                  textWidth(area, px(12), FontWeight.w400, monospace: true),
                if (showSize) textWidth(net, px(11), FontWeight.w400),
              ].reduce(math.max)) +
          px(6);
      final anchor =
          labelSpot(room, largest, size, Size(boxWidth, lineGap * 2 * lines));
      named.add(Rect.fromCenter(
          center: anchor, width: boxWidth, height: lineGap * 2 * lines));
      var y = anchor.dy - lineGap * (lines - 1);
      // One alphabetic word that still does not fit is cut with an ellipsis
      // on one line ("Спаль…"); wrapping it would break it mid-word. Names
      // of several words, and Chinese, may take two lines.
      final oneWord =
          !name.contains(' ') && !RegExp(r'[\u4e00-\u9fff]').hasMatch(name);
      label(canvas, name, Offset(anchor.dx, y),
          font: nameFont,
          weight: FontWeight.w700,
          maxWidth: room_,
          maxLines: oneWord ? 1 : 2);
      if (showArea) {
        y += lineGap * 2;
        label(canvas, area, Offset(anchor.dx, y),
            font: 12, color: t.muted, weight: FontWeight.w400, monospace: true);
      }
      if (showSize) {
        y += lineGap * 2;
        label(canvas, net, Offset(anchor.dx, y),
            font: 11,
            color: changing ? t.accent : t.muted,
            weight: FontWeight.w400);
      }
    }
    nameBelow(canvas, size, named);

    for (final u in utilities) {
      drawUtility(canvas, size, u, selected: u.id == selectedUtility);
    }

    if (showGridDimensions) {
      final grid = Paint()
        ..color = t.chk.withValues(alpha: 0.35)
        ..strokeWidth = 1;
      for (final axis in base.axes.all.where((a) => a.kind != 'boundary')) {
        final first = axis.dir == AxisDir.V
            ? point(axis.pos.toDouble(), 0, size)
            : point(0, axis.pos.toDouble(), size);
        final last = axis.dir == AxisDir.V
            ? point(axis.pos.toDouble(), depth, size)
            : point(width, axis.pos.toDouble(), size);
        canvas.drawLine(first, last, grid);
      }
      for (var i = 0; i < base.axes.nx; i++) {
        final a = base.axes.v[i];
        final b = base.axes.v[i + 1];
        label(canvas, '${m2dp(b.pos - a.pos)} $unitM',
            point((a.pos + b.pos) / 2, 0, size) + Offset(0, px(30)),
            font: 11, color: t.dim, monospace: true);
      }
    } else if (showDimensions) {
      drawDimensions(canvas, size, walls, width, depth);
    }
    if (openingMarks.isNotEmpty) drawOpeningPlaces(canvas, size);

    // North arrow beside the top-right corner.
    if (showLabels) drawNorth(canvas, size, width, depth);
    if (!layered) drawOverlays(canvas, size, width, depth);
  }

  /// Plan symbol of a utility point, a fixed size on screen.
  void drawUtility(Canvas canvas, Size size, UtilityPoint u,
      {bool selected = false}) {
    final t = tokens;
    final c = point(u.x.toDouble(), u.y.toDouble(), size);
    final color = switch (u.kind) {
      UtilityKind.water || UtilityKind.drain => t.chk,
      UtilityKind.radiator => t.rug,
      _ => t.accent,
    };
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = px(1.6);
    final fill = Paint()..color = color;
    final back = Paint()..color = t.panel;
    if (selected) {
      canvas.drawCircle(
          c,
          px(13),
          Paint()
            ..color = t.accent.withValues(alpha: 0.25)
            ..style = PaintingStyle.fill);
    }
    switch (u.kind) {
      case UtilityKind.light:
        canvas
          ..drawCircle(c, px(7), back)
          ..drawCircle(c, px(7), stroke);
        final d = px(4.9);
        canvas
          ..drawLine(c + Offset(-d, -d), c + Offset(d, d), stroke)
          ..drawLine(c + Offset(-d, d), c + Offset(d, -d), stroke);
      case UtilityKind.lightSwitch:
        canvas
          ..drawLine(c, c + Offset(px(7), -px(7)), stroke)
          ..drawCircle(c, px(3.5), fill);
      case UtilityKind.socket:
        final r = Rect.fromCircle(center: c, radius: px(6));
        canvas
          ..drawArc(r, math.pi, math.pi, true, back)
          ..drawArc(r, math.pi, math.pi, false, stroke)
          ..drawLine(c + Offset(-px(7), 0), c + Offset(px(7), 0), stroke)
          ..drawLine(c + Offset(0, -px(6)), c + Offset(0, -px(10)), stroke);
      case UtilityKind.vent:
        final r = Rect.fromCenter(center: c, width: px(14), height: px(14));
        canvas
          ..drawRect(r, back)
          ..drawRect(r, stroke)
          ..drawCircle(c, px(4.5), stroke);
      case UtilityKind.panel:
        final r = Rect.fromCenter(center: c, width: px(18), height: px(9));
        canvas
          ..drawRect(r, fill)
          ..drawLine(
              r.topLeft,
              r.bottomRight,
              Paint()
                ..color = t.panel
                ..strokeWidth = px(1.2));
      case UtilityKind.water:
        canvas
          ..drawCircle(c, px(5.5), fill)
          ..drawCircle(
              c,
              px(5.5),
              Paint()
                ..color = t.panel
                ..style = PaintingStyle.stroke
                ..strokeWidth = px(1));
      case UtilityKind.drain:
        canvas
          ..drawCircle(c, px(5.5), back)
          ..drawCircle(c, px(5.5), stroke)
          ..drawLine(c + Offset(-px(5.5), 0), c + Offset(px(5.5), 0), stroke)
          ..drawLine(c + Offset(0, -px(5.5)), c + Offset(0, px(5.5)), stroke);
      case UtilityKind.radiator:
        final r = Rect.fromCenter(center: c, width: px(22), height: px(8));
        canvas
          ..drawRect(r, back)
          ..drawRect(r, stroke);
        for (var k = 1; k < 5; k++) {
          final x = r.left + r.width * k / 5;
          canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), stroke);
        }
    }
    if (u.label != null && showLabels) {
      label(canvas, u.label!, c + Offset(0, px(15)),
          font: 10, color: t.dim, weight: FontWeight.w500, halo: t.panel);
    }
  }

  void drawNorth(Canvas canvas, Size size, double width, double depth) {
    final t = tokens;
    final angle = northAngleDeg * math.pi / 180;
    final center = point(width, depth, size) + Offset(px(30), -px(30));
    final vector = Offset(math.sin(angle), -math.cos(angle));
    final normal = Offset(-vector.dy, vector.dx);
    final arrow = Path()
      ..moveTo(center.dx + vector.dx * px(11), center.dy + vector.dy * px(11))
      ..lineTo(center.dx - vector.dx * px(7) + normal.dx * px(5),
          center.dy - vector.dy * px(7) + normal.dy * px(5))
      ..lineTo(center.dx - vector.dx * px(3), center.dy - vector.dy * px(3))
      ..lineTo(center.dx - vector.dx * px(7) - normal.dx * px(5),
          center.dy - vector.dy * px(7) - normal.dy * px(5))
      ..close();
    canvas.drawPath(arrow, Paint()..color = t.wall);
    label(canvas, tr3('北', 'С', 'С', 'N', ky: 'Т', uz: 'Sh'),
        center + vector * px(20),
        font: 11, weight: FontWeight.w700);
  }

  /// How wide [text] is drawn at [fontSize] in plan pixels (a size given
  /// through [px]); measured at its size on screen, like [label] lays it
  /// out, so zooming reuses the measure.
  double textWidth(String text, double fontSize, FontWeight weight,
      {bool monospace = false}) {
    final screen = fontSize * handleScale;
    return _PlanText.laidOut(
                text,
                monospace
                    ? mono(size: screen, weight: weight)
                    : TextStyle(
                        fontFamily: fontBody,
                        fontFamilyFallback: bodyFallback,
                        fontSize: screen,
                        fontWeight: weight),
                null,
                null,
                align: TextAlign.start)
            .width /
        handleScale;
  }

  /// Rugs big enough to carry their name along the lower edge (like the
  /// drafting page, above 12 m²).
  static bool captionedRug(FurnitureItem f) =>
      f.kind == FurnitureKind.rug && f.width * f.depth > 12e6;

  /// Where a room's label of [box] size goes: inside its largest clear
  /// rectangle, clear of raised furniture and rug captions, preferring the
  /// middle.
  Offset labelSpot(SpaceGeometry room, PlanRect? largest, Size size, Size box) {
    final centre = point(room.labelAnchor.x, room.labelAnchor.y, size);
    if (largest == null || !showFurniture) return centre;
    final obstacles = <Rect>[];
    for (final f in furniture) {
      if (f.right <= largest.left ||
          f.x >= largest.right ||
          f.top <= largest.bottom ||
          f.y >= largest.top ||
          f.kind == FurnitureKind.wallRug ||
          f.kind == FurnitureKind.alasha) {
        continue;
      }
      final r = rectangle(
          PlanRect(f.x.toDouble(), f.y.toDouble(), f.right.toDouble(),
              f.top.toDouble()),
          size);
      if (f.kind == FurnitureKind.rug) {
        if (captionedRug(f)) {
          obstacles
              .add(Rect.fromLTRB(r.left, r.bottom - px(20), r.right, r.bottom));
        }
        continue;
      }
      obstacles.add(r);
    }
    if (obstacles.isEmpty) return centre;
    final bounds = rectangle(largest, size).deflate(px(3));
    final halfW = math.min(box.width / 2, bounds.width / 2);
    final halfH = math.min(box.height / 2, bounds.height / 2);
    final inner = Rect.fromLTRB(bounds.left + halfW, bounds.top + halfH,
        bounds.right - halfW, bounds.bottom - halfH);
    if (inner.width < 0 || inner.height < 0) return centre;
    var best = centre;
    var bestScore = -double.infinity;
    const steps = 10;
    for (var i = 0; i <= steps; i++) {
      for (var j = 0; j <= steps; j++) {
        final p = Offset(inner.left + inner.width * i / steps,
            inner.top + inner.height * j / steps);
        final label =
            Rect.fromCenter(center: p, width: halfW * 2, height: halfH * 2);
        var overlap = 0.0;
        var clearance = double.infinity;
        for (final r in obstacles) {
          final o = label.intersect(r);
          if (o.width > 0 && o.height > 0) overlap += o.width * o.height;
          final dx = math.max(
              0.0, math.max(r.left - label.right, label.left - r.right));
          final dy = math.max(
              0.0, math.max(r.top - label.bottom, label.top - r.bottom));
          clearance = math.min(clearance, math.sqrt(dx * dx + dy * dy));
        }
        final score = -overlap * 4 / (handleScale * handleScale) +
            math.min(clearance, px(14)) * 2 -
            (p - centre).distance * 0.15;
        if (score > bestScore) {
          bestScore = score;
          best = p;
        }
      }
    }
    return best;
  }

  /// A [layered] plan repaints when something it draws changed; the
  /// overlay fields are [PlanOverlayPainter]'s. Lists and maps are rebuilt
  /// on every build of the editor, so they compare by content.
  @override
  bool shouldRepaint(covariant FloorPlanPainter o) =>
      !layered ||
      !o.layered ||
      !identical(base, o.base) ||
      _lang != o._lang ||
      !identical(tokens, o.tokens) ||
      !mapEquals(labels, o.labels) ||
      !mapEquals(colors, o.colors) ||
      !listEquals(openings, o.openings) ||
      !listEquals(stairs, o.stairs) ||
      !listEquals(furniture, o.furniture) ||
      !listEquals(utilities, o.utilities) ||
      !listEquals(sleeves, o.sleeves) ||
      !listEquals(belowOpenings, o.belowOpenings) ||
      !identical(below, o.below) ||
      belowLabel != o.belowLabel ||
      foundation != o.foundation ||
      selectedFurniture != o.selectedFurniture ||
      selectedRoom != o.selectedRoom ||
      selectedUtility != o.selectedUtility ||
      selectedDimension != o.selectedDimension ||
      showFurniture != o.showFurniture ||
      furnitureLabels != o.furnitureLabels ||
      showDimensions != o.showDimensions ||
      showLabels != o.showLabels ||
      showGaps != o.showGaps ||
      showGridDimensions != o.showGridDimensions ||
      beforeDrag != o.beforeDrag ||
      areaBasis != o.areaBasis ||
      handleScale != o.handleScale ||
      viewport != o.viewport ||
      viewportInsets != o.viewportInsets ||
      northAngleDeg != o.northAngleDeg ||
      bearingMin != o.bearingMin ||
      !listEquals(lowCeiling, o.lowCeiling) ||
      basement?.left != o.basement?.left ||
      basement?.bottom != o.basement?.bottom ||
      basement?.right != o.basement?.right ||
      basement?.top != o.basement?.top ||
      basementLabel != o.basementLabel ||
      !listEquals([for (final (b, _) in balconies) b],
          [for (final (b, _) in o.balconies) b]) ||
      !listEquals(chimneys, o.chimneys) ||
      stoves != o.stoves ||
      underlay != o.underlay ||
      underlaySetup != o.underlaySetup;
}
