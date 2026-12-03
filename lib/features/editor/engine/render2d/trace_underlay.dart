import 'dart:math' as math;
import 'package:meta/meta.dart';

/// Where a photo of a sketch or an old drawing lies under a floor plan, to
/// trace walls over: its centre on the plan (mm), how many millimetres one
/// pixel of it stands for, how many quarter turns clockwise it is turned,
/// and how strongly it shows. It is kept beside the design on this device,
/// never in the design itself, so a shared or published design carries no
/// private photo.
@immutable
class TraceSetup {
  const TraceSetup(
      {required this.cx,
      required this.cy,
      required this.mmPerPx,
      this.turns = 0,
      this.opacity = 0.55,
      this.visible = true});

  /// A photo [width] × [height] pixels laid over a [planWidth] × [planDepth]
  /// house so that it covers it, centred on it.
  factory TraceSetup.fit(
      int width, int height, double planWidth, double planDepth) {
    final s = math.max(
        planWidth / math.max(1, width), planDepth / math.max(1, height));
    return TraceSetup(cx: planWidth / 2, cy: planDepth / 2, mmPerPx: s);
  }

  final double cx;
  final double cy;
  final double mmPerPx;
  final int turns;
  final double opacity;
  final bool visible;

  /// Scaled about [a] so that the photo's distance from [a] to [b] (plan
  /// points as it now lies) becomes [length] mm; null when the two points
  /// are the same.
  TraceSetup? calibrated(
      ({double x, double y}) a, ({double x, double y}) b, double length) {
    final d = math.sqrt(math.pow(b.x - a.x, 2) + math.pow(b.y - a.y, 2));
    if (d < 1e-6 || length <= 0) return null;
    final k = length / d;
    return copyWith(
        cx: a.x + (cx - a.x) * k,
        cy: a.y + (cy - a.y) * k,
        mmPerPx: mmPerPx * k);
  }

  TraceSetup moved(double dx, double dy) => copyWith(cx: cx + dx, cy: cy + dy);

  /// A quarter turn clockwise about its centre.
  TraceSetup turned() => copyWith(turns: (turns + 1) % 4);

  /// The plan point under pixel ([u], [v]) of a [width] × [height] photo
  /// (v down the picture).
  ({double x, double y}) planPoint(double u, double v, int width, int height) {
    final dx = (u - width / 2) * mmPerPx;
    final dy = -(v - height / 2) * mmPerPx;
    // Clockwise on screen is clockwise on the plan, whose y points up.
    final a = -turns * math.pi / 2;
    return (
      x: cx + dx * math.cos(a) - dy * math.sin(a),
      y: cy + dx * math.sin(a) + dy * math.cos(a)
    );
  }

  TraceSetup copyWith(
          {double? cx,
          double? cy,
          double? mmPerPx,
          int? turns,
          double? opacity,
          bool? visible}) =>
      TraceSetup(
          cx: cx ?? this.cx,
          cy: cy ?? this.cy,
          mmPerPx: mmPerPx ?? this.mmPerPx,
          turns: turns ?? this.turns,
          opacity: opacity ?? this.opacity,
          visible: visible ?? this.visible);

  Map<String, Object> toJson() => {
        'cx': cx,
        'cy': cy,
        'mmPerPx': mmPerPx,
        'turns': turns,
        'opacity': opacity,
        'visible': visible,
      };

  /// Null for anything that is not a setup this wrote.
  static TraceSetup? fromJson(Object? v) {
    if (v is! Map) return null;
    double? n(String k) => v[k] is num ? (v[k] as num).toDouble() : null;
    final cx = n('cx');
    final cy = n('cy');
    final s = n('mmPerPx');
    if (cx == null || cy == null || s == null || s <= 0) return null;
    return TraceSetup(
        cx: cx,
        cy: cy,
        mmPerPx: s,
        turns: ((n('turns') ?? 0).round()) % 4,
        opacity: (n('opacity') ?? 0.55).clamp(0.1, 1.0),
        visible: v['visible'] != false);
  }

  @override
  bool operator ==(Object other) =>
      other is TraceSetup &&
      cx == other.cx &&
      cy == other.cy &&
      mmPerPx == other.mmPerPx &&
      turns == other.turns &&
      opacity == other.opacity &&
      visible == other.visible;
  @override
  int get hashCode => Object.hash(cx, cy, mmPerPx, turns, opacity, visible);
}
