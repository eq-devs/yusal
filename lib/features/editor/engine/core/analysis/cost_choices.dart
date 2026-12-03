import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// What the house would cost built another way: each choice the estimate
/// prices as a material (what the walls are laid from, the facade finish,
/// the roof covering) with the total it would lead to. From these come the
/// "another material" chips, the ideas for staying inside a budget target
/// and the saved plans. The geometry does not change with any of them, so
/// the derived house is reused. Pure Dart.

/// The choices, with the part of the house each belongs to.
const choiceGroups = {
  'outerUnit': 'outerWalls',
  'innerUnit': 'innerWalls',
  'facade': 'outerWalls',
  'roof': 'roof',
};

/// One way of building one thing.
class CostChoice {
  const CostChoice(
      {required this.group,
      required this.value,
      required this.current,
      required this.houseTotal,
      required this.delta});

  /// A key of [choiceGroups].
  final String group;

  /// A [MasonryUnit], [FacadeFinish] or [RoofCovering].
  final Enum value;
  final bool current;

  /// The whole budget built this way, and how far that is from now.
  final double houseTotal;
  final double delta;

  String get part => choiceGroups[group]!;

  /// The command and arguments that make the choice.
  (String, Map<String, dynamic>) get command => switch (group) {
        'outerUnit' || 'innerUnit' => ('SetCost', {group: value}),
        _ => ('SetExterior', {group: value}),
      };
}

HouseDocument _with(HouseDocument doc, HouseExtras extras) => HouseDocument(
    meta: doc.meta,
    mainEntranceOpeningId: doc.mainEntranceOpeningId,
    defaults: doc.defaults,
    footprint: doc.footprint,
    axes: doc.axes,
    floors: doc.floors,
    roof: doc.roof,
    extras: extras);

/// What [group] is now.
Enum choiceNow(HouseDocument doc, String group) => switch (group) {
      'outerUnit' => doc.extras.cost.outerUnit,
      'innerUnit' => doc.extras.cost.innerUnit,
      'facade' => doc.extras.exterior.facade,
      _ => doc.extras.exterior.roof,
    };

/// [doc] with [group] built as [value].
HouseDocument withChoice(HouseDocument doc, String group, Enum value) {
  final x = doc.extras;
  return _with(
      doc,
      switch (group) {
        'outerUnit' =>
          x.copyWith(cost: x.cost.copyWith(outerUnit: value as MasonryUnit)),
        'innerUnit' =>
          x.copyWith(cost: x.cost.copyWith(innerUnit: value as MasonryUnit)),
        'facade' => x.copyWith(
            exterior: x.exterior.copyWith(facade: value as FacadeFinish)),
        _ => x.copyWith(
            exterior: x.exterior.copyWith(roof: value as RoofCovering)),
      });
}

List<Enum> _values(String group) => switch (group) {
      'outerUnit' || 'innerUnit' => MasonryUnit.values,
      'facade' => FacadeFinish.values,
      _ => RoofCovering.values,
    };

/// Every choice of every group that changes the budget at all, the one in
/// use included. A group none of whose choices moves the total (the roof
/// covering of a flat roof) is left out.
List<CostChoice> costChoices(HouseDocument doc, DerivedHouse derived,
    {Currency currency = Currency.kzt, PriceBook? book, CostEstimate? estimate}) {
  final cur = doc.extras.cost.currency ?? currency;
  final now =
      (estimate ?? estimateCost(doc, derived, currency: cur, book: book)).total;
  final out = <CostChoice>[];
  for (final group in choiceGroups.keys) {
    final current = choiceNow(doc, group);
    final list = [
      for (final v in _values(group))
        () {
          final total = v == current
              ? now
              : estimateCost(withChoice(doc, group, v), derived,
                      currency: cur, book: book)
                  .total;
          return CostChoice(
              group: group,
              value: v,
              current: v == current,
              houseTotal: total,
              delta: total - now);
        }()
    ];
    if (list.any((c) => c.delta.abs() > 0.5)) out.addAll(list);
  }
  return out;
}

/// The choices that would save money, the biggest saving first: one per
/// group, its cheapest.
List<CostChoice> savingIdeas(List<CostChoice> choices) {
  final best = <String, CostChoice>{};
  for (final c in choices) {
    if (c.current || c.delta >= -0.5) continue;
    final b = best[c.group];
    if (b == null || c.delta < b.delta) best[c.group] = c;
  }
  return best.values.toList()..sort((a, b) => a.delta.compareTo(b.delta));
}

/// The house as it is built, stage by stage.
class BuildStep {
  const BuildStep(
      {required this.stage,
      required this.parts,
      required this.amount,
      required this.due});

  /// A key of [stageNames].
  final String stage;

  /// The parts of the house standing once the stage is done.
  final Set<String> parts;

  /// What the stage is estimated to cost, and what the house is
  /// estimated to have cost by its end; both with the contingency spread
  /// over the stages. Estimates of what will fall due, not a record of
  /// payments: the design keeps none.
  final double amount;
  final double due;
}

/// The parts each schedule stage adds to the house.
const _stageBuilds = {
  'found': ['foundation'],
  'walls': ['outerWalls', 'innerWalls', 'floors', 'balcony'],
  'roof': ['roof', 'attic', 'chimney'],
  'openings': ['openings'],
  'mep': ['mep'],
  'finish': ['finish'],
  'site': ['site'],
};

/// The stages in the order the house is built, each with what stands and
/// what it is estimated to have cost by then. The last step's
/// [BuildStep.due] is the estimate's total. The user's own lines are paid with the finishing.
List<BuildStep> buildSteps(CostEstimate estimate) {
  final budgets = stageBudgets(estimate);
  final known = {for (final l in stageCosts.values) ...l};
  final share = 1 + estimate.contingencyPct / 100;
  final rest = {
        for (final l in estimate.lines)
          if (!known.contains(l.stage)) l.stage
      }.fold(0.0, (s, k) => s + estimate.stageTotal(k)) *
      share;
  final out = <BuildStep>[];
  final standing = <String>{};
  var due = 0.0;
  for (final stage in stageCosts.keys) {
    final amount = (budgets[stage] ?? 0) + (stage == 'finish' ? rest : 0);
    standing.addAll(_stageBuilds[stage] ?? const []);
    due += amount;
    out.add(BuildStep(
        stage: stage, parts: {...standing}, amount: amount, due: due));
  }
  return out;
}

/// The materials chosen at one moment and what the house came to with
/// them, kept to compare with. It is not a copy of the house: its rooms
/// and sizes are not in it, so going back to a plan brings back the
/// materials only. [area] and [currency] say what its figures were of, so
/// they are not set against a house that has since changed size or is
/// counted in other money.
class SavedPlan {
  const SavedPlan(
      {required this.name,
      required this.total,
      required this.parts,
      required this.choices,
      this.currency,
      this.area});
  final String name;
  final double total;

  /// The budget of each part, by [costParts] key.
  final Map<String, double> parts;

  /// The name of the value chosen in each of [choiceGroups].
  final Map<String, String> choices;

  /// The money [total] and [parts] are in; null in plans kept before it
  /// was recorded.
  final Currency? currency;

  /// The floor area of the house the figures were of, m².
  final double? area;

  static SavedPlan of(String name, HouseDocument doc, CostBreakdown b) =>
      SavedPlan(
          name: name,
          total: b.estimate.total,
          currency: b.estimate.currency,
          area: b.estimate.buildingArea,
          parts: {for (final p in b.parts) p.part: p.budget},
          choices: {
            for (final g in choiceGroups.keys) g: choiceNow(doc, g).name
          });

  /// Whether the plan's figures can be set against [e]: the same money.
  bool comparable(CostEstimate e) => currency == null || currency == e.currency;

  /// Whether the house has changed size since the plan was kept.
  bool resized(CostEstimate e) =>
      area != null && (area! - e.buildingArea).abs() > 0.05;

  Map<String, Object?> toJson() => {
        'name': name,
        'total': total,
        'parts': parts,
        'choices': choices,
        if (currency != null) 'currency': currency!.name,
        if (area != null) 'area': area,
      };

  static SavedPlan? fromJson(Object? v) {
    if (v is! Map) return null;
    final parts = v['parts'];
    final choices = v['choices'];
    if (v['name'] is! String || v['total'] is! num) return null;
    return SavedPlan(
        name: v['name'] as String,
        total: (v['total'] as num) + 0.0,
        currency: Currency.values
            .where((c) => c.name == v['currency'])
            .firstOrNull,
        area: v['area'] is num ? (v['area'] as num) + 0.0 : null,
        parts: {
          if (parts is Map)
            for (final e in parts.entries)
              if (e.value is num) '${e.key}': (e.value as num) + 0.0
        },
        choices: {
          if (choices is Map)
            for (final e in choices.entries) '${e.key}': '${e.value}'
        });
  }

  /// The commands that build the house this plan's way again, for the
  /// choices that differ from [doc].
  List<(String, Map<String, dynamic>)> commandsFor(HouseDocument doc) => [
        for (final g in choiceGroups.keys)
          if (choices[g] != null && choices[g] != choiceNow(doc, g).name)
            for (final v in _values(g))
              if (v.name == choices[g])
                CostChoice(
                        group: g,
                        value: v,
                        current: false,
                        houseTotal: 0,
                        delta: 0)
                    .command
      ];
}

/// The parts of the house in [costParts] that a 3D face can belong to.
const drawnParts = materialParts;
