import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

enum CostWorkspace { estimate, build, plans }

/// What the cost panel last worked out, kept while the design, the wall
/// and the price list stay the same: the swaps price the house three
/// times over.
class CostPanelCache {
  CostPanelCache(this.doc, this.ref, this.book, this.cost, this.swaps);
  final HouseDocument doc;
  final WallRef ref;
  final PriceBook? book;
  final WallCost? cost;
  final List<UnitSwap> swaps;
}

/// The house split by part, kept while the design and the price list
/// stay the same.
class CostPartsCache {
  CostPartsCache(this.doc, this.book, this.parts,
      {this.delta, this.changes = const []})
      : at = DateTime.now();

  /// The same change part by part, the biggest first.
  final List<CostChange> changes;
  final HouseDocument doc;
  final PriceBook? book;
  final CostBreakdown parts;

  /// What the change that led to this split did to the total, and when.
  final double? delta;
  final DateTime at;
}

/// The state of the cost view of the 3D page: going in and out of it, its
/// workspaces, the split of the house by part and the tapped wall kept
/// between frames, and how the house is coloured and labelled by them.
extension CostViewPart on HouseEditorState {
  Widget costToggle() => PillToggle(
      key: const ValueKey('scene-cost'),
      label: modelCostsLabel,
      selected: costView,
      onChanged: (v) {
        update(() {
          costView = v;
          costPreview = null;
          costMore = false;
          costHudExpanded = false;
          costRender = CostRender.hologram;
          costStage = null;
          costPlanMode = false;
          costSheet = 0;
          scenePicked = null;
        });
        if (v && costHidden == null) loadCostHidden();
        if (v && costPlans == null) loadCostPlans();
        if (v) loadPriceDraft();
      });

  /// The 3D view's look in the cost view: the part looked at, and the
  /// house taken apart.
  String? get costFocus => partOfSource(scenePicked);

  /// The part of the house a thing picked in it belongs to.
  String? partOfSource(SourceRef? source) => switch (source) {
        PartSource(:final part) => part,
        OpeningSource() => 'openings',
        WallSource(:final wall) => costFor(wall).cost?.wall.inner == true
            ? 'innerWalls'
            : costFor(wall).cost == null
                ? null
                : 'outerWalls',
        _ => null,
      };
  CostLook costLook(Map<String, double> differs) {
    final focus = costFocus;
    final picked = scenePicked;
    final stage = costStage;
    return CostLook(
        focus: stage == null ? focus : null,
        render: costRender,
        source: stage == null &&
                focus != null &&
                (picked is WallSource || picked is OpeningSource)
            ? picked
            : null,
        lift: costExplode ? costLift : 0,
        marked: differs.isEmpty ? null : differs.keys.toSet(),
        colors: differs.isNotEmpty
            ? {
                for (final entry in differs.entries)
                  entry.key: entry.value > 0
                      ? Tokens.of(context).warn
                      : Tokens.of(context).ok,
              }
            : costHeatOn
                ? costHeatColors()
                : null,
        built: stage == null
            ? null
            : buildSteps(estimate)[stage.clamp(0, stageCosts.length - 1)]
                .parts);
  }

  /// The colour a part is shown in, in the house and in the lists: its
  /// own, or, coloured by money, the deeper the more it takes.
  Color? costColor(String part) => costHeatOn
      ? costHeatColors()[part] ?? heatColor(0)
      : costPartColors[part];

  Map<String, Color> costHeatColors() =>
      {for (final h in heatParts()) h.part: heatColor(h.level)};

  /// Where the plan opened among those kept differs from the house now:
  /// what each part came to in it, less what it comes to now. Empty when
  /// no plan is open, it is in other money, or nothing differs.
  Map<String, double> costPlanDiff() {
    final name = costPlanOpen;
    if (name == null || costMode != CostWorkspace.plans) return const {};
    final plan =
        (costPlans ?? const <SavedPlan>[]).where((p) => p.name == name);
    if (plan.isEmpty) return const {};
    final split = costParts();
    if (!plan.first.comparable(split.estimate)) return const {};
    // At today's prices, as the list of plans shows it.
    final was = costPlanToday(plan.first).parts;
    double off(String part) => (was[part] ?? 0) - (split.of(part)?.budget ?? 0);
    return {
      for (final part in {...was.keys, for (final p in split.parts) p.part})
        if (off(part).abs() >= 0.5) part: off(part)
    };
  }

  /// The labels by the house: what each part comes to, dearest first.
  /// With a part looked at only its own stands, and none while the house
  /// is shown as it is built, when most of it is not there yet.
  List<SceneTag> costTags(CostLook look, Map<String, double> differs) {
    if (costStage != null || look.source != null) return const [];
    final split = costParts();
    final cur = split.estimate.currency;
    // A plan compared: the labels say how far it is from the house now,
    // at the parts where it is.
    if (differs.isNotEmpty) {
      final keys = differs.keys.toList()
        ..sort((a, b) => differs[b]!.abs().compareTo(differs[a]!.abs()));
      return [
        for (final k in keys)
          SceneTag(k, costPartName(k), costSigned(differs[k]!, cur),
              look.colors![k]!)
      ];
    }
    final focus = look.focus;
    final parts = [
      for (final p in split.parts)
        if (p.budget > 0 && (focus == null || focus == p.part)) p
    ]..sort((a, b) => b.budget.compareTo(a.budget));
    String? material(PartCost part) {
      final row = part.rows.where((row) => row.quantity > 0).firstOrNull;
      return row == null
          ? null
          : '${costMaterialName(row.key)} ${costQty(row.quantity, row.unit)}';
    }

    return [
      for (final p in parts)
        costHeatOn
            ? heatTag(p.part)
            : SceneTag(
                p.part,
                costPartName(p.part),
                costCash(p.budget.round(), cur),
                look.colors?[p.part] ?? costPartColors[p.part]!,
                material: material(p))
    ];
  }

  /// The house split by part, or the cached split.
  CostBreakdown costParts() {
    final doc = history.present;
    final e = estimate;
    final c = costPartsCache;
    if (c != null &&
        identical(c.doc, doc) &&
        identical(c.book, priceBook) &&
        identical(c.parts.estimate, e)) {
      return c.parts;
    }
    final parts = costBreakdown(doc, derived,
        currency: e.currency, book: priceBook, estimate: e);
    // What the change did to the total, kept with the split: the panel
    // shows it for a moment (see [costDeltaChip]). Nothing on screen is
    // changed from here; this only remembers.
    double? delta;
    if (c != null && c.parts.estimate.currency == e.currency) {
      final d = e.total - c.parts.estimate.total;
      if (d.abs() >= 0.5) delta = d;
    }
    costPartsCache = CostPartsCache(doc, priceBook, parts,
        delta: delta,
        changes: delta == null ? const [] : costChanges(c!.parts, parts));
    return parts;
  }

  /// Works out the tapped wall, or takes it from the cache.
  CostPanelCache costFor(WallRef ref) {
    final doc = history.present;
    final e = estimate;
    final c = costCache;
    if (c != null &&
        identical(c.doc, doc) &&
        c.ref == ref &&
        c.cost?.currency == e.currency &&
        identical(c.book, priceBook)) {
      return c;
    }
    return costCache = CostPanelCache(
        doc,
        ref,
        priceBook,
        wallCost(doc, derived, ref,
            currency: e.currency, book: priceBook, estimate: e),
        unitSwaps(doc, derived, ref, currency: e.currency, book: priceBook));
  }

  CostWorkspace get costMode => costStage != null
      ? CostWorkspace.build
      : costPlanMode
          ? CostWorkspace.plans
          : CostWorkspace.estimate;

  void setCostMode(CostWorkspace mode) => update(() {
        costStage = mode == CostWorkspace.build ? costStage ?? 0 : null;
        costPlanMode = mode == CostWorkspace.plans;
        if (mode != CostWorkspace.estimate) {
          scenePicked = null;
          costPreview = null;
          costMore = false;
          if (costSheet == 0) costSheet = 1;
        }
      });

  String get modelCostsLabel =>
      tr3('构件造价', 'Бөліктер құны', 'Стоимость элементов', 'Part costs',
          ky: 'Бөлүктөрдүн наркы', uz: 'Qismlar narxi');

  String get budgetDetailsLabel =>
      tr3('预算明细', 'Смета жолдары', 'Детали сметы', 'Estimate details',
          ky: 'Смета саптары', uz: 'Smeta tafsilotlari');

  void inspectBudgetPart(String? part) {
    if (budgetDetailsOpen) {
      update(() {
        budgetDetailsOpen = false;
        if (part != null) {
          scenePicked = PartSource(part);
          costStage = null;
          costPlanMode = false;
          costSheet = 1;
        }
      });
      return;
    }
    voiceCost(part);
    update(() {
      modelFromBudget = true;
      costSheet = part == null ? 0 : 1;
    });
  }

  void backFromCost() {
    if (budgetDetailsOpen) {
      update(() => budgetDetailsOpen = false);
      return;
    }
    final returnToBudget = modelFromBudget;
    leaveCostView();
    if (returnToBudget) showTab('cost');
  }

  Widget budgetDetailsButton() => Btn(
      key: const Key('open-budget-details'),
      label: budgetDetailsLabel,
      icon: YIcons.budget,
      onPressed: () => update(() => budgetDetailsOpen = true));

  void leaveCostView() => update(() {
        costView = false;
        costPreview = null;
        costMore = false;
        costHudExpanded = false;
        costRender = CostRender.hologram;
        costStage = null;
        costPlanMode = false;
        costSheet = 0;
        scenePicked = null;
      });
}
