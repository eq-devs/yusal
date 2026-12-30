import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/structure_gaps.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// The seven stages broken into the works that go into them: which lines of
/// the estimate each takes, and what has to stand before it. The order
/// follows what carries the house. Stages are how the money is grouped, not
/// a timetable: works of two stages may run side by side. Pure Dart.

enum WorkState {
  /// The house has it, and it is counted.
  needed,

  /// The project says it does without, or the design has none.
  notNeeded,

  /// It belongs here and cannot be counted from what is known.
  noData,
}

class WorkPackage {
  const WorkPackage(
      {required this.id,
      required this.stage,
      required this.state,
      required this.lines,
      required this.amount,
      required this.after,
      required this.elements,
      this.gap});
  final String id;

  /// A key of [stageCosts].
  final String stage;
  final WorkState state;

  /// The lines of the estimate in it, and what they come to with labour and
  /// their share of the reserve.
  final List<CostLine> lines;
  final double amount;

  /// Packages that come first.
  final List<String> after;

  /// What of the house it goes into, by the names of the take-off.
  final Set<String> elements;
  final StructureGap? gap;
}

typedef _Plan = (
  String id,
  String stage,
  Set<String> lines,
  List<String> after
);

List<_Plan> _plan(StructureSystem? system) {
  final frame = system == StructureSystem.frame;
  final confined = system == StructureSystem.confined;
  return [
    ('site', 'prep', const {'scaffold', 'delivery', 'connection'}, const []),
    ('dig', 'prep', const {'excavation'}, const ['site']),
    ('bed', 'found', const {'cushion'}, const ['dig']),
    (
      'footing',
      'found',
      const {'formwork', 'rebar', 'concrete', 'concrete_pump'},
      const ['bed']
    ),
    ('dampproof', 'found', const {'xps', 'dampproof'}, const ['footing']),
    ('backfill', 'found', const {}, const ['dampproof']),
    (
      'groundFloor',
      'found',
      const {'groundFloor'},
      const ['backfill', 'underfloor']
    ),
    ('blind', 'found', const {'blind'}, const ['backfill']),
    if (frame) ...[
      ('column', 'walls', const {'column'}, const ['footing']),
      ('beam', 'walls', const {'beam'}, const ['column']),
      ('masonry', 'walls', const {'masonryExt'}, const ['slab']),
    ] else ...[
      ('masonry', 'walls', const {'masonryExt'}, const ['dampproof']),
      ('column', 'walls', const {'column'}, const ['footing']),
      ('beam', 'walls', const {'beam'}, const ['column', 'masonry']),
    ],
    (
      'innerMasonry',
      'walls',
      const {'masonryInt'},
      frame ? const ['slab'] : const ['dampproof']
    ),
    ('lintel', 'walls', const {'lintel'}, const ['masonry']),
    ('tieColumn', 'walls', const {'tieColumn'}, const ['masonry']),
    (
      'ringBeam',
      'walls',
      const {'ringBeam'},
      [if (confined) 'tieColumn' else 'masonry', 'lintel']
    ),
    (
      'slab',
      'roof',
      const {'floorSlab', 'stair'},
      frame ? const ['beam'] : const ['ringBeam']
    ),
    (
      'roofFrame',
      'roof',
      const {'roofSlab', 'roofFrame', 'atticFloor'},
      frame ? const ['beam'] : const ['ringBeam']
    ),
    (
      'roofCover',
      'roof',
      const {
        'roofCover',
        'roofMembrane',
        'parapetWp',
        'gutter',
        'canopy',
        'roofIns',
        'atticIns',
        'atticLining'
      },
      const ['roofFrame']
    ),
    (
      'windows',
      'openings',
      const {'windows', 'doorEntry', 'doorOuter'},
      const ['masonry', 'lintel']
    ),
    (
      'facade',
      'openings',
      const {'wallIns', 'facade'},
      const ['windows', 'roofCover']
    ),
    ('underfloor', 'mep', const {}, const ['footing']),
    ('services', 'mep', const {}, const ['roofCover']),
    ('screed', 'mep', const {'floorScreed'}, const ['services']),
    ('finish', 'finish', const {}, const ['screed', 'windows']),
    ('doorsInt', 'finish', const {'doorsInt'}, const ['finish']),
  ];
}

/// Works no drawing measures: they are named, and never counted as nothing.
const _unmeasured = {'backfill', 'underfloor'};

/// Works a design may do without.
const _optional = {'column', 'beam', 'tieColumn'};

String? _packageOf(CostLine l, List<_Plan> plan, String stage) {
  final key = l.key.startsWith('facade')
      ? 'facade'
      : l.key.startsWith('roofCover')
          ? 'roofCover'
          : l.key;
  for (final (id, _, lines, _) in plan) {
    if (lines.contains(key)) return id;
  }
  return switch (stage) {
    'mep' => 'services',
    'finish' => 'finish',
    _ => null
  };
}

/// The works of every stage, in building order. Everything the estimate
/// spends in the seven stages is in exactly one of them.
List<WorkPackage> workPackages(HouseDocument doc, CostEstimate e) {
  final spec = doc.extras.structure;
  final plan = _plan(spec.system);
  final share = 1 + e.reserveShare;
  final of = <String, List<CostLine>>{};
  final rest = <String, List<CostLine>>{};
  for (final s in stageCosts.entries) {
    for (final l in e.lines) {
      if (!s.value.contains(l.stage)) continue;
      final id =
          l.custom || l.key == 'contract' ? null : _packageOf(l, plan, s.key);
      id == null
          ? (rest[s.key] ??= []).add(l)
          : (of['${s.key}/$id'] ??= []).add(l);
    }
  }
  WorkPackage make(String id, String stage, List<CostLine> lines,
      Set<String> covers, List<String> after) {
    final gap = covers.map((k) => e.gaps[k]).nonNulls.firstOrNull;
    final without = covers.isNotEmpty &&
        covers.every(
            (k) => spec.notNeeded.contains(k) || !bearingLines.contains(k)) &&
        covers.any(spec.notNeeded.contains);
    final keys = {for (final l in lines) l.key};
    bool into(MaterialLine l) => l.key == 'screed' && l.stage == 'mep'
        ? keys.contains('floorScreed')
        : l.lines.keys.any(keys.contains);
    return WorkPackage(
        id: id,
        stage: stage,
        state: gap != null
            ? WorkState.noData
            : lines.isNotEmpty
                ? WorkState.needed
                : without || !_unmeasured.contains(id)
                    ? WorkState.notNeeded
                    : WorkState.noData,
        gap: gap,
        lines: List.unmodifiable(lines),
        amount:
            lines.fold(0.0, (s, l) => s + l.total + e.lineLabour(l)) * share,
        after: after,
        elements: {
          for (final m in e.purchases)
            if (into(m.line)) ...m.line.elements.keys
        });
  }

  final out = <WorkPackage>[];
  for (final stage in stageCosts.keys) {
    final contracted = rest[stage]?.any((l) => l.key == 'contract') ?? false;
    for (final (id, at, covers, after) in plan) {
      // A design kept by the older grouping has some works elsewhere.
      final lines = of['$stage/$id'];
      if (lines == null && at != stage) continue;
      final p = make(id, stage, lines ?? const [], covers, after);
      if (p.lines.isEmpty &&
          (contracted ||
              plan.any((o) => o.$1 == id && o.$2 != stage) ||
              of.keys.any((k) => k.endsWith('/$id')) ||
              p.state == WorkState.notNeeded &&
                  _optional.contains(id) &&
                  !spec.notNeeded.contains(id))) {
        continue;
      }
      out.add(p);
    }
    if (rest[stage] case final lines?) {
      out.add(make('rest', stage, lines, const {}, const []));
    }
  }
  // Only what is there can come first.
  final ids = {for (final p in out) p.id};
  return [
    for (final p in out)
      WorkPackage(
          id: p.id,
          stage: p.stage,
          state: p.state,
          gap: p.gap,
          lines: p.lines,
          amount: p.amount,
          elements: p.elements,
          after: [
            for (final a in p.after)
              if (ids.contains(a)) a
          ])
  ];
}
