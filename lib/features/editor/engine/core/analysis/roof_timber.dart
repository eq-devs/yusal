import 'package:yusal/features/editor/engine/core/analysis/linear_cut.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_faces.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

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

  /// rafter, hip, batten, counter or plate.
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

final _timber = Expando<RoofTimber>('roofTimber');

/// Null for a flat roof.
RoofTimber? roofTimber(HouseDocument doc) {
  final shape = roofShape(doc);
  if (shape == null) return null;
  return _timber[doc] ??= _build(doc, shape);
}

RoofTimber _build(HouseDocument doc, RoofShape shape) {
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
  TimberGroup group(String key, int w, int d, List<CutNeed> needs) =>
      TimberGroup(
          key: key,
          width: w,
          depth: d,
          needs: List.unmodifiable(needs),
          plan: cutLengths(needs, [t.stock], kerf: t.kerf));
  return RoofTimber(List.unmodifiable([
    group('rafter', t.rafterWidth, t.rafterDepth, rafters),
    if (hips.isNotEmpty) group('hip', t.rafterWidth, t.rafterDepth, hips),
    group('plate', 150, 150, plates),
    group('counter', 50, 50, counters),
    group('batten', 25, 100, battens),
  ]));
}
