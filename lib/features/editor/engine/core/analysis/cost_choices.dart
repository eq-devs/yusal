import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/commands/cost_commands.dart';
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
          x.copyWith(cost: withUnit(x.cost, outer: value as MasonryUnit)),
        'innerUnit' =>
          x.copyWith(cost: withUnit(x.cost, inner: value as MasonryUnit)),
        'facade' => x.copyWith(
            exterior: x.exterior.copyWith(facade: value as FacadeFinish)),
        _ => x.copyWith(
            exterior: x.exterior.copyWith(roof: value as RoofCovering)),
      });
}

/// Units something is known to cost: what a house of any other would come to
/// cannot be said.
bool unitPriced(MasonryUnit u, Currency cur, CostSpec spec, PriceBook? book) =>
    productPrice(u.key, cur, spec, book: book) != null;

List<Enum> _values(String group, bool Function(MasonryUnit) priced) =>
    switch (group) {
      'outerUnit' || 'innerUnit' => [
          for (final u in MasonryUnit.values)
            if (priced(u)) u
        ],
      'facade' => FacadeFinish.values,
      _ => RoofCovering.values,
    };

/// Every choice of every group that changes the budget at all, the one in
/// use included. A group none of whose choices moves the total (the roof
/// covering of a flat roof) is left out.
List<CostChoice> costChoices(HouseDocument doc, DerivedHouse derived,
    {Currency currency = Currency.kzt,
    PriceBook? book,
    CostEstimate? estimate}) {
  final cur = doc.extras.cost.currency ?? currency;
  final e = estimate ?? estimateCost(doc, derived, currency: cur, book: book);
  final now = e.total;
  final out = <CostChoice>[];
  for (final group in choiceGroups.keys) {
    final current = choiceNow(doc, group);
    final spec = doc.extras.cost;
    final region = regionalBook(spec, cur, book);
    final list = [
      for (final v in _values(
          group, (u) => u == current || unitPriced(u, cur, spec, region)))
        () {
          final total = v == current
              ? now
              : estimateCost(withChoice(doc, group, v), derived,
                      currency: cur, book: book, keepQuotes: e.quotesInUse)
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

/// What can go wrong with building something another way.
enum ChoiceRisk {
  /// The outside wall keeps less heat in.
  colder,

  /// The block carries a house of this many storeys only if an engineer
  /// says so.
  storeys,

  /// Whether it may carry, and how much, only its papers and the project
  /// can say.
  papers,

  /// The roof is too shallow for the covering.
  roofPitch,

  /// The covering is far heavier than sheet metal.
  roofWeight,
}

/// One thing to know before making a choice. Rules of thumb from the
/// usual figures for each material, to send the family to their builder
/// with the right question; not a structural or thermal calculation.
class ChoiceCaution {
  const ChoiceCaution(this.risk, {this.from = 0, this.to = 0, this.extra = 0});
  final ChoiceRisk risk;

  /// [ChoiceRisk.colder]: the wall's U now and with the choice, W/(m²·K),
  /// and the insulation to add to stay as warm, mm ([extra]).
  /// [ChoiceRisk.roofPitch]: the roof's pitch and the least the covering
  /// takes, degrees. [ChoiceRisk.storeys]: [from] is the storeys.
  final double from;
  final double to;
  final int extra;
}

/// The least pitch each covering is laid at, degrees.
const coveringMinPitch = {
  RoofCovering.metalTile: 14,
  RoofCovering.profiled: 8,
  RoofCovering.shingle: 12,
  RoofCovering.clayTile: 22,
  RoofCovering.seam: 7,
};

/// What to know before building [group] of [doc] as [value]; empty when
/// nothing speaks against it, and for what the house is built from now.
List<ChoiceCaution> choiceCautions(
    HouseDocument doc, String group, Enum value) {
  if (value == choiceNow(doc, group)) return const [];
  final out = <ChoiceCaution>[];
  if (value is MasonryUnit) {
    if (group == 'outerUnit') {
      final now = outerWallU(doc);
      final then = outerWallU(doc, value);
      if (then > now + 0.02) {
        // The insulation that makes up the resistance lost, to the next
        // 10 mm.
        final mm = (1 / now - 1 / then) * materialLambda[LayerMaterial.ins]!;
        out.add(ChoiceCaution(ChoiceRisk.colder,
            from: now, to: then, extra: (mm / 10).ceil() * 10));
      }
    }
    final storeys = doc.floors.length;
    if (value == MasonryUnit.cinder && storeys >= 2 ||
        value == MasonryUnit.aerated && storeys >= 3) {
      out.add(ChoiceCaution(ChoiceRisk.storeys, from: storeys + 0.0));
    }
    if (!const {MasonryUnit.aerated, MasonryUnit.brick, MasonryUnit.cinder}
        .contains(value)) {
      out.add(const ChoiceCaution(ChoiceRisk.papers));
    }
  } else if (value is RoofCovering && doc.roof.pitched) {
    final pitch = doc.roof.pitchDeg ?? 0;
    final least = coveringMinPitch[value]!;
    if (pitch < least) {
      out.add(ChoiceCaution(ChoiceRisk.roofPitch,
          from: pitch + 0.0, to: least + 0.0));
    }
    if (value == RoofCovering.clayTile) {
      out.add(const ChoiceCaution(ChoiceRisk.roofWeight));
    }
  }
  return out;
}

/// The choices that would save money, the biggest saving first: one per
/// group, its cheapest. With [doc], a choice nothing speaks against comes
/// before a cheaper one that has a caution ([choiceCautions]).
List<CostChoice> savingIdeas(List<CostChoice> choices, {HouseDocument? doc}) {
  final best = <String, CostChoice>{};
  final safe = <String, bool>{};
  for (final c in choices) {
    if (c.current || c.delta >= -0.5) continue;
    final ok = doc == null || choiceCautions(doc, c.group, c.value).isEmpty;
    final b = best[c.group];
    final wasOk = safe[c.group] ?? false;
    if (b == null || ok && !wasOk || ok == wasOk && c.delta < b.delta) {
      best[c.group] = c;
      safe[c.group] = ok;
    }
  }
  return best.values.toList()..sort((a, b) => a.delta.compareTo(b.delta));
}

/// Several choices made together to bring the house under a target.
class Combination {
  const Combination(
      {required this.changes,
      required this.delta,
      required this.reaches,
      required this.cautioned});

  /// One choice from each group that changes, the biggest saving first.
  final List<CostChoice> changes;

  /// What they do to the budget together.
  final double delta;

  /// Whether that is enough to be inside the target.
  final bool reaches;

  /// Whether any of them has something against it ([choiceCautions]).
  final bool cautioned;
}

/// The choices that together save at least [over], or come nearest to it:
/// first a set with nothing against it, then the fewest changes, then the
/// most saved. Null when nothing saves anything. Choices share packs and
/// lorries, so what several do together is not the sum of what each does:
/// [together] says what a set really does, and the set offered is checked
/// with it.
Combination? bestCombination(List<CostChoice> choices, double over,
    {HouseDocument? doc, double Function(List<CostChoice>)? together}) {
  final groups = <String, List<CostChoice>>{};
  for (final c in choices) {
    if (!c.current && c.delta < -0.5) (groups[c.group] ??= []).add(c);
  }
  if (groups.isEmpty) return null;
  bool risky(CostChoice c) =>
      doc != null && choiceCautions(doc, c.group, c.value).isNotEmpty;
  // Every way of taking one saving, or none, from each group.
  var sets = <List<CostChoice>>[[]];
  for (final list in groups.values) {
    sets = [
      for (final s in sets) ...[
        s,
        for (final c in list) [...s, c]
      ]
    ];
  }
  Combination of(List<CostChoice> s, double delta) => Combination(
      changes: [...s]..sort((a, b) => a.delta.compareTo(b.delta)),
      delta: delta,
      reaches: delta <= -over + 0.5,
      cautioned: s.any(risky));

  // Reaching the target comes first; among those that do, nothing against
  // it, then the fewest changes, then the most saved. Among those that do
  // not, nothing against it, then the most saved.
  int rank(Combination x) => (x.reaches ? 0 : 2) + (x.cautioned ? 1 : 0);
  int order(Combination a, Combination b) {
    final r = rank(a).compareTo(rank(b));
    if (r != 0) return r;
    if (a.reaches && a.changes.length != b.changes.length) {
      return a.changes.length.compareTo(b.changes.length);
    }
    return a.delta.compareTo(b.delta);
  }

  final all = [
    for (final s in sets)
      if (s.isNotEmpty) of(s, s.fold(0.0, (v, c) => v + c.delta))
  ]..sort(order);
  if (together == null) return all.first;
  // The first few are worked out whole; the best of them as they really are.
  final tried = [
    for (final c in all.take(8))
      c.changes.length == 1 ? c : of(c.changes, together(c.changes))
  ]..sort(order);
  return tried.first;
}

/// How far the money in hand builds the house: the last of [steps] it
/// pays for in full (-1 when not even the first), and what the next one
/// still wants (0 when the house is paid for).
(int, double) fundedStep(List<BuildStep> steps, num funds) {
  var last = -1;
  for (var i = 0; i < steps.length; i++) {
    if (steps[i].due <= funds + 0.5) last = i;
  }
  final next = last + 1 < steps.length ? steps[last + 1].due - funds : 0.0;
  return (last, next < 0 ? 0 : next);
}

/// What has been paid against what the house is estimated to cost.
class Spent {
  const Spent({required this.paid, required this.left, required this.over});

  /// All that was written down as paid.
  final double paid;

  /// What the stages are still estimated to want: for each, its estimate
  /// less what was paid for it, never less than nothing.
  final double left;

  /// How far the stages that cost more than estimated ran over. A stage
  /// paid less than its estimate is not counted as a saving: the design
  /// does not know whether it is finished.
  final double over;
}

/// [paid], by stage, against [steps].
Spent spentSoFar(List<BuildStep> steps, Map<String, int> paid) {
  var sum = 0.0;
  var left = 0.0;
  var over = 0.0;
  for (final s in steps) {
    final p = (paid[s.stage] ?? 0) + 0.0;
    sum += p;
    if (p < s.amount) {
      left += s.amount - p;
    } else {
      over += p - s.amount;
    }
  }
  return Spent(paid: sum, left: left, over: over);
}

/// [steps] with what was paid taken off each: what is still to pay, so
/// the money in hand is set against the rest of the building and not
/// against stages already paid for ([fundedStep]).
List<BuildStep> stepsLeft(List<BuildStep> steps, Map<String, int> paid) {
  if (paid.isEmpty) return steps;
  final out = <BuildStep>[];
  var due = 0.0;
  for (final s in steps) {
    final rest = s.amount - (paid[s.stage] ?? 0);
    final amount = rest < 0 ? 0.0 : rest;
    due += amount;
    out.add(
        BuildStep(stage: s.stage, parts: s.parts, amount: amount, due: due));
  }
  return out;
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
  final builds = estimate.sevenStages
      ? {
          ..._stageBuilds,
          'walls': const ['outerWalls', 'innerWalls'],
          'roof': const ['floors', 'balcony', 'roof', 'attic', 'chimney'],
        }
      : _stageBuilds;
  final budgets = stageBudgets(estimate);
  final known = {for (final l in stageCosts.values) ...l};
  final share = 1 + estimate.reserveShare;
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
    standing.addAll(builds[stage] ?? const []);
    due += amount;
    out.add(BuildStep(
        stage: stage, parts: {...standing}, amount: amount, due: due));
  }
  return out;
}

/// The house at one moment and what it came to, kept to compare with
/// and to go back to. [design] is the whole house as saved text; a plan
/// kept before that was recorded has only the materials chosen, and going
/// back to it brings back the materials only. [area] and [currency] say
/// what its figures were of, so they are not set against a house that
/// has since changed size or is counted in other money.
class SavedPlan {
  const SavedPlan(
      {required this.name,
      required this.total,
      required this.parts,
      required this.choices,
      this.currency,
      this.area,
      this.design});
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

  /// The house as it was, in the text designs are saved as; null in
  /// plans kept before it was recorded.
  final String? design;

  static SavedPlan of(String name, HouseDocument doc, CostBreakdown b,
          {String? design}) =>
      SavedPlan(
          name: name,
          design: design,
          total: b.estimate.total,
          currency: b.estimate.currency,
          area: b.estimate.buildingArea,
          parts: {
            for (final p in b.parts) p.part: p.budget
          },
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
        if (design != null) 'design': design,
      };

  static SavedPlan? fromJson(Object? v) {
    if (v is! Map) return null;
    final parts = v['parts'];
    final choices = v['choices'];
    if (v['name'] is! String || v['total'] is! num) return null;
    return SavedPlan(
        name: v['name'] as String,
        total: (v['total'] as num) + 0.0,
        currency:
            Currency.values.where((c) => c.name == v['currency']).firstOrNull,
        area: v['area'] is num ? (v['area'] as num) + 0.0 : null,
        design: v['design'] is String ? v['design'] as String : null,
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

  /// [was], the house of a plan, as the house to go back to from [now]:
  /// the design of then with what is known today, the prices typed in,
  /// the materials the family has, the money and the target. Those are
  /// facts about the world, not about the plan.
  static HouseDocument restored(HouseDocument was, HouseDocument now) {
    final then = was.extras.cost;
    final live =
        withUnit(now.extras.cost, outer: then.outerUnit, inner: then.innerUnit)
            .copyWith(unitsBy: () => then.unitsBy);
    final design = then.details;
    final details = live.details.copyWith(
        sheet: () => design.sheet,
        timber: design.timber,
        floor: design.floor,
        blocks: design.blocks,
        warmFloors: design.warmFloors,
        services: design.services,
        formUses: design.formUses);
    return _with(
        was,
        was.extras.copyWith(
            cost: withDesignDetails(live, details),
            schedule: now.extras.schedule));
  }

  /// This plan as [was], its house, comes to with what is known in
  /// [now]: the figures kept are of the prices of the day, and set
  /// against the house now they would count a price that moved as a
  /// difference between the two houses.
  SavedPlan repriced(HouseDocument was, HouseDocument now,
      {Currency currency = Currency.kzt,
      PriceBook? book,
      Set<String> keepQuotes = const {}}) {
    final doc = restored(was, now);
    final derived = deriveHouse(doc);
    final b = costBreakdown(doc, derived,
        estimate: estimateCost(doc, derived,
            currency: currency, book: book, keepQuotes: keepQuotes));
    return SavedPlan.of(name, doc, b, design: design);
  }

  /// The commands that build the house this plan's way again, for the
  /// choices that differ from [doc].
  List<(String, Map<String, dynamic>)> commandsFor(HouseDocument doc) => [
        for (final g in choiceGroups.keys)
          if (choices[g] != null && choices[g] != choiceNow(doc, g).name)
            for (final v in _values(g, (_) => true))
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
