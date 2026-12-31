import 'dart:convert';

import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/commands/command_catalog.dart';
import 'package:yusal/features/editor/engine/core/commands/command_contract.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';

/// The house tried another way before it is taken: changes kept beside the
/// design, none of them written into it, and what the house comes to with
/// all of them at once. Pure Dart.

/// One change: a command as the catalog takes it, written as plain JSON so
/// that it can be put away and read again. [slot] says what it changes; a
/// second change to the same thing takes the place of the first.
class DraftChange {
  const DraftChange(this.slot, this.kind, this.args);
  final String slot;
  final String kind;
  final Map<String, Object?> args;

  /// [group] of [choiceGroups] built as [value].
  factory DraftChange.choice(String group, Enum value) => DraftChange(
      group,
      group == 'outerUnit' || group == 'innerUnit' ? 'SetCost' : 'SetExterior',
      {group: value.name});

  /// A size of the footing, mm: its width or height.
  factory DraftChange.footing(String field, int value) => DraftChange(
      'footing.$field', 'SetFoundation', {'field': field, 'value': value});

  /// The insulation of the outside wall of [doc] made [mm] thick; null when
  /// the wall has none.
  static DraftChange? insulation(HouseDocument doc, int mm) {
    final layers = doc.extras.wallLayers;
    if (!layers.any((l) => l.material == LayerMaterial.ins)) return null;
    var done = false;
    return DraftChange(insulationSlot, 'SetLayers', {
      'group': 'wall',
      'layers': [
        for (final l in layers)
          if (l.material == LayerMaterial.ins && !done)
            () {
              done = true;
              return Layer(l.name, l.nameKk, mm, l.material, lambda: l.lambda)
                  .toJson();
            }()
          else
            l.toJson()
      ]
    });
  }

  static const insulationSlot = 'wall.insulation';

  Map<String, Object?> toJson() => {'slot': slot, 'kind': kind, 'args': args};

  static DraftChange? fromJson(Object? v) {
    if (v is! Map) return null;
    final slot = v['slot'];
    final kind = v['kind'];
    final args = v['args'];
    if (slot is! String || kind is! String || args is! Map) return null;
    return DraftChange(slot, kind, args.cast<String, Object?>());
  }
}

/// The changes tried, in the order they were made.
class CostDraft {
  const CostDraft([this.changes = const []]);
  final List<DraftChange> changes;

  bool get isEmpty => changes.isEmpty;
  bool get isNotEmpty => changes.isNotEmpty;
  bool has(String slot) => changes.any((c) => c.slot == slot);

  /// With [change], in the place of an earlier one to the same thing.
  CostDraft put(DraftChange change) => CostDraft(has(change.slot)
      ? [for (final c in changes) c.slot == change.slot ? change : c]
      : [...changes, change]);

  CostDraft without(String slot) => CostDraft([
        for (final c in changes)
          if (c.slot != slot) c
      ]);

  List<Object?> toJson() => [for (final c in changes) c.toJson()];

  /// What was put away; what cannot be read is left out.
  static CostDraft fromJson(Object? v) => CostDraft([
        if (v is List)
          for (final e in v)
            if (DraftChange.fromJson(e) case final c?) c
      ]);

  bool sameAs(CostDraft other) =>
      jsonEncode(toJson()) == jsonEncode(other.toJson());
}

/// [base] with the changes of a draft made, and those that could not be:
/// each by its slot with the reason the command gave.
class DraftHouse {
  const DraftHouse(this.doc, this.draft, this.refused);
  final HouseDocument doc;

  /// The changes that were made and changed something.
  final CostDraft draft;
  final Map<String, String> refused;
}

String _text(HouseDocument d) => encodeHouse(d, compact: true);

/// [base] with every change of [draft] made in turn. [base] itself is not
/// touched. A change the house refuses is left out and said; one that
/// leaves the house as it was is dropped.
DraftHouse draftHouse(
    HouseDocument base, CostDraft draft, CommandContext context) {
  var state = extractDesignState(base);
  var text = _text(base);
  final kept = <DraftChange>[];
  final refused = <String, String>{};
  for (final c in draft.changes) {
    final r = executeJsonCommand(state, c.kind, c.args, context);
    if (r is Applied) {
      final next = composeDocument(base.meta, r.newState);
      final now = _text(next);
      if (now == text) continue;
      // Choosing what the house is built from already is no change, though
      // the design then remembers that it was chosen.
      if (choiceGroups.containsKey(c.slot) &&
          choiceNow(next, c.slot) ==
              choiceNow(composeDocument(base.meta, state), c.slot)) {
        continue;
      }
      state = r.newState;
      text = now;
      kept.add(c);
    } else {
      refused[c.slot] = r is Rejected ? r.message : '';
    }
  }
  return DraftHouse(kept.isEmpty ? base : composeDocument(base.meta, state),
      CostDraft(kept), refused);
}

/// The insulation that makes a wall grown colder as warm as it was.
class KeepWarm {
  const KeepWarm(
      {required this.change,
      required this.from,
      required this.to,
      required this.together});
  final DraftChange change;

  /// The insulation in the draft and the one to have, mm.
  final int from;
  final int to;

  /// What the whole draft comes to more than the house with [change] in it.
  final double together;
}

/// What a draft comes to, worked out for the whole house at once.
class DraftSum {
  const DraftSum(
      {required this.doc,
      required this.draft,
      required this.before,
      required this.after,
      required this.alone,
      required this.refused,
      required this.stages,
      required this.cautions,
      required this.wallU,
      this.keepWarm});

  /// The house with the draft made.
  final HouseDocument doc;

  /// The changes that count.
  final CostDraft draft;
  final CostEstimate before;
  final CostEstimate after;

  /// Each change by its slot: what it alone adds to the house as it is.
  final Map<String, double> alone;
  final Map<String, String> refused;

  /// Where the difference went, stage by stage, labour and reserve
  /// included; stages that stay as they were are left out. Adds up to
  /// [together].
  final Map<String, double> stages;

  /// What to ask an engineer or a builder, by the slot that brings it up.
  /// None of it is priced.
  final List<(String, ChoiceCaution)> cautions;

  /// U of the outside wall before and after, W/(m²·K).
  final (double, double) wallU;
  final KeepWarm? keepWarm;

  /// All the changes at once.
  double get together => after.total - before.total;

  /// The changes one by one, added up: not always [together].
  double get apart => alone.values.fold(0.0, (s, v) => s + v);

  double get tripsBefore => before.trips.fold(0.0, (s, t) => s + t.trips);
  double get tripsAfter => after.trips.fold(0.0, (s, t) => s + t.trips);
  double get tonnesBefore => before.trips.fold(0.0, (s, t) => s + t.tonnes);
  double get tonnesAfter => after.trips.fold(0.0, (s, t) => s + t.tonnes);
}

/// How much colder a wall may get before it is said.
const _colder = 0.02;

/// What [base] comes to with [draft] made. [estimate] prices a house; every
/// figure here is one of its answers for a whole house, never a sum of
/// differences.
DraftSum draftSum(HouseDocument base, CostDraft draft,
    {required CommandContext context,
    required CostEstimate Function(HouseDocument) estimate}) {
  final house = draftHouse(base, draft, context);
  final before = estimate(base);
  final after = house.draft.isEmpty ? before : estimate(house.doc);
  final alone = <String, double>{};
  for (final c in house.draft.changes) {
    alone[c.slot] = house.draft.changes.length == 1
        ? after.total - before.total
        : estimate(draftHouse(base, CostDraft([c]), context).doc).total -
            before.total;
  }
  final was = {for (final s in buildSteps(before)) s.stage: s.amount};
  final stages = <String, double>{};
  for (final s in buildSteps(after)) {
    final d = s.amount - (was[s.stage] ?? 0);
    if (d.abs() >= 0.5) stages[s.stage] = d;
  }
  final cautions = <(String, ChoiceCaution)>[];
  for (final g in choiceGroups.keys) {
    if (!house.draft.has(g)) continue;
    for (final c in choiceCautions(base, g, choiceNow(house.doc, g))) {
      // Warmth is judged of the wall as a whole, below.
      if (c.risk != ChoiceRisk.colder) cautions.add((g, c));
    }
  }
  final u = (outerWallU(base), outerWallU(house.doc));
  KeepWarm? warm;
  if (u.$2 > u.$1 + _colder) {
    final ins = house.doc.extras.wallLayers
        .where((l) => l.material == LayerMaterial.ins)
        .firstOrNull;
    if (ins != null) {
      // The resistance lost, made up to the next 10 mm.
      final mm = (1 / u.$1 - 1 / u.$2) * ins.conductivity;
      final to = ins.thickness + (mm / 10).ceil() * 10;
      final change = DraftChange.insulation(house.doc, to)!;
      warm = KeepWarm(
          change: change,
          from: ins.thickness,
          to: to,
          together:
              estimate(draftHouse(base, house.draft.put(change), context).doc)
                      .total -
                  before.total);
    }
  }
  return DraftSum(
      doc: house.doc,
      draft: house.draft,
      before: before,
      after: after,
      alone: alone,
      refused: house.refused,
      stages: stages,
      cautions: cautions,
      wallU: u,
      keepWarm: warm);
}
