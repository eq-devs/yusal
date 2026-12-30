import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/linear_cut.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_faces.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// The timber of a pitched roof piece by piece, and how to cut it from the
/// lengths the yard sells. Rafters, battens and plates are measured from
/// the slopes; struts, ties and purlins are the roof designer's to name, so
/// they stay an allowance and are never drawn as if they were known. Pure
/// Dart; millimetres.

/// Pieces of one section, cut together and never mixed with another.
class TimberGroup {
  const TimberGroup(
      {required this.key,
      required this.width,
      required this.depth,
      required this.needs,
      required this.plan});

  /// rafter, hip, batten, counter, plate or ceiling.
  final String key;
  final int width;
  final int depth;
  final List<CutNeed> needs;
  final CutPlan plan;
  String get section => '$width×$depth';

  double _m3(int mm) => mm / 1000 * width / 1000 * depth / 1000;

  /// In the roof, and as bought in whole lengths, m³. A piece no stock
  /// length gives is counted as ordered to its own length.
  double get net => _m3(needs.fold(0, (s, n) => s + n.length));
  int get _special =>
      plan.impossible.fold(0, (s, n) => s + (n.length / 500).ceil() * 500);
  double get bought => _m3(plan.bought + _special);
}

/// Timber in struts, ties and purlins against that in the rafters, until a
/// design of the roof says.
const otherFraming = 0.4;

class RoofTimber {
  const RoofTimber(this.groups);
  final List<TimberGroup> groups;
  TimberGroup? of(String key) => groups.where((g) => g.key == key).firstOrNull;

  /// Allowance for what is not measured, m³.
  double get other => (of('rafter')?.net ?? 0) * otherFraming;

  /// Pieces that need a longer length or a designer's word on a joint.
  int get impossible => groups.fold(0, (s, g) => s + g.plan.impossible.length);
}

/// The ceiling under a cold attic, mm: beams this wide and no further apart
/// than the step, resting this far on the walls that carry, a span no more
/// than so many depths; boards this thick under them. A rule of thumb to
/// count with; the designer of the roof has the last word.
const ceilingBeamWidth = 50;
const ceilingBeamStep = 600;
const ceilingBearing = 100;
const ceilingSpanDepths = 24;
const ceilingDepths = [150, 200, 250];
const ceilingBoard = 25;

/// The beams over [cells], the plan of the floor, between the walls that
/// carry: the way across that leaves the shorter longest span.
List<CutNeed> ceilingBeams(List<PlanRect> cells, List<PlanRect> walls) {
  if (cells.isEmpty || walls.isEmpty) return const [];
  List<CutNeed> run(bool upright) {
    // Along the beam and across it, whichever way it lies.
    (double, double) along(PlanRect r) =>
        upright ? (r.bottom, r.top) : (r.left, r.right);
    (double, double) across(PlanRect r) =>
        upright ? (r.left, r.right) : (r.bottom, r.top);
    final from = cells.map((r) => across(r).$1).reduce(math.min);
    final to = cells.map((r) => across(r).$2).reduce(math.max);
    final n = membersAlong(to - from, ceilingBeamStep);
    final out = <CutNeed>[];
    for (var i = 0; i < n; i++) {
      final u = from + (to - from) * i / (n - 1);
      bool on(PlanRect r) => across(r).$1 < u && u < across(r).$2;
      final rests = [
        for (final w in walls)
          if (on(w)) along(w)
      ]..sort((a, b) => a.$1.compareTo(b.$1));
      if (rests.isEmpty) continue;
      var end = rests.first.$2;
      for (final (a, b) in rests.skip(1)) {
        final mid = (end + a) / 2;
        // A gap of the outline has no ceiling to carry.
        final inside = cells.any((c) =>
            across(c).$1 <= u &&
            u <= across(c).$2 &&
            along(c).$1 < mid &&
            mid < along(c).$2);
        if (a - end >= 200 && inside) {
          out.add(CutNeed('k/${i + 1}/${out.length}',
              (a - end).ceil() + 2 * ceilingBearing));
        }
        end = math.max(end, b);
      }
    }
    return out;
  }

  int longest(List<CutNeed> l) => l.fold(0, (m, n) => math.max(m, n.length));
  final a = run(false);
  final b = run(true);
  if (a.isEmpty || b.isEmpty) return a.isEmpty ? b : a;
  return longest(b) < longest(a) ? b : a;
}

/// How deep a beam [length] long is counted, its bearings aside.
int ceilingDepth(int length) => ceilingDepths.firstWhere(
    (d) => length - 2 * ceilingBearing <= d * ceilingSpanDepths,
    orElse: () => ceilingDepths.last);

List<CutNeed> _ceiling(HouseDocument doc) {
  final base = deriveFloorBase(doc, doc.floors.last.id);
  return ceilingBeams([
    for (final c in base.owners.keys)
      if (!base.outside.contains(c))
        PlanRect(
            base.axes.v[c.i].pos.toDouble(),
            base.axes.h[c.j].pos.toDouble(),
            base.axes.v[c.i + 1].pos.toDouble(),
            base.axes.h[c.j + 1].pos.toDouble())
  ], [
    for (final w in wallsOf(base, doc.extras.foundation))
      if (w.carriesLoad) w.rect
  ]);
}

final _timber = Expando<RoofTimber>('roofTimber');

/// The timber last cut for each roof, the ceiling apart: that one lies on
/// the walls, and moves with them.
typedef _Kept = ({TimberSpec spec, Roof roof, List<TimberGroup> groups});
final _lately = Expando<_Kept>('timberOfShape');

/// Null for a flat roof.
RoofTimber? roofTimber(HouseDocument doc) {
  final shape = roofShape(doc);
  if (shape == null) return null;
  return _timber[doc] ??= _build(doc, shape);
}

RoofTimber _build(HouseDocument doc, RoofShape shape) {
  final t = doc.extras.cost.details.timber;
  var kept = _lately[shape];
  if (kept == null ||
      !identical(kept.spec, t) ||
      !identical(kept.roof, doc.roof)) {
    kept = (spec: t, roof: doc.roof, groups: _slopes(doc, shape));
    _lately[shape] = kept;
  }
  final beams = doc.roof.attic ? const <CutNeed>[] : _ceiling(doc);
  return RoofTimber(List.unmodifiable([
    ...kept.groups,
    // One depth for the whole ceiling, so it is level.
    if (beams.isNotEmpty)
      _group(t, 'ceiling', ceilingBeamWidth,
          ceilingDepth(beams.map((n) => n.length).reduce(math.max)), beams),
  ]));
}

TimberGroup _group(
        TimberSpec t, String key, int w, int d, List<CutNeed> needs) =>
    TimberGroup(
        key: key,
        width: w,
        depth: d,
        needs: List.unmodifiable(needs),
        plan: cutLengths(needs, [t.stock], kerf: t.kerf));

/// Rafters, hips, plates and battens: what lies along the slopes.
List<TimberGroup> _slopes(HouseDocument doc, RoofShape shape) {
  final t = doc.extras.cost.details.timber;
  final rafters = <CutNeed>[];
  final counters = <CutNeed>[];
  final battens = <CutNeed>[];
  for (final f in shape.faces) {
    // One at each end of the slope and none further apart than allowed.
    final n = membersAlong(f.width, t.rafterStep);
    for (var i = 0; i < n; i++) {
      final u = f.width * i / (n - 1);
      for (final (k, (a, b)) in f.at(u).indexed) {
        final l = (b - a).ceil();
        // The point of a hip slope carries nothing of its own.
        if (l < 200) continue;
        final id = '${f.id}/${i + 1}${k == 0 ? '' : '-$k'}';
        rafters.add(CutNeed('r/$id', l, splice: t.joinRafters, from: f.id));
        counters.add(CutNeed('c/$id', l, splice: true, from: f.id));
      }
    }
    final m = membersAlong(f.rise, t.battenStep);
    for (var i = 0; i < m; i++) {
      final v = f.rise * i / (m - 1);
      for (final (k, (a, b)) in f.across(v).indexed) {
        if (b - a < 200) continue;
        battens.add(CutNeed(
            'b/${f.id}/${i + 1}${k == 0 ? '' : '-$k'}', (b - a).ceil(),
            splice: true, from: f.id));
      }
    }
  }
  final hips = [
    for (final kind in [RoofLine.hip, RoofLine.valley, RoofLine.ridge])
      for (final (i, l) in (shape.lines[kind] ?? const <double>[]).indexed)
        if (l >= 200)
          CutNeed('${kind.name}/${i + 1}', l.ceil(),
              splice: kind == RoofLine.ridge || t.joinRafters)
  ];
  // Plates lie on the wall, in from the eaves by the overhang.
  final o = doc.roof.overhang!;
  final plates = [
    for (final f in shape.faces)
      if (f.width - 2 * o > 200)
        CutNeed('p/${f.id}', (f.width - 2 * o).ceil(), splice: true, from: f.id)
  ];
  return [
    _group(t, 'rafter', t.rafterWidth, t.rafterDepth, rafters),
    if (hips.isNotEmpty) _group(t, 'hip', t.rafterWidth, t.rafterDepth, hips),
    _group(t, 'plate', 150, 150, plates),
    _group(t, 'counter', 50, 50, counters),
    _group(t, 'batten', 25, 100, battens),
  ];
}
