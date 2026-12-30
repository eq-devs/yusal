import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/shared/motion/sheet_scroll.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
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

/// How long the change in the total shows by it.
const costDeltaShown = Duration(seconds: 4);

/// How long things in the cost view take to move: a press answering, a
/// sheet coming to rest, a number settling.
abstract final class CostMotion {
  static const quick = Duration(milliseconds: 160);
  static const move = Duration(milliseconds: 260);
  static const settle = Duration(milliseconds: 420);
}

/// Where a sheet let go at [at] with [velocity] (down is positive) comes
/// to rest among [snaps], lowest first: the nearest, or with a flick the
/// next one that way.
int costSnap(List<double> snaps, double at, double velocity) {
  var near = 0;
  for (var i = 1; i < snaps.length; i++) {
    if ((snaps[i] - at).abs() < (snaps[near] - at).abs()) near = i;
  }
  if (velocity.abs() < 300) return near;
  if (velocity < 0) {
    final up = snaps.indexWhere((s) => s > at + 1);
    return up < 0 ? snaps.length - 1 : up;
  }
  final down = snaps.lastIndexWhere((s) => s < at - 1);
  return down < 0 ? 0 : down;
}

/// The cost view of the 3D page: the estimate's total, and for a tapped
/// outside wall how many blocks or bricks it needs, what its materials and
/// its part of the budget come to, and what another unit would do.
extension CostPanelPart on HouseEditorState {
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
      });

  /// Rows folded away on this device, by project: display only, so the
  /// budget and the design never change by it.
  String get costHiddenKey => 'cost_hidden_${widget.entry.id}';

  Future<void> loadCostHidden() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(costHiddenKey) ?? const <String>[];
    if (mounted) update(() => costHidden = {...list});
  }

  void setCostHidden(String key, bool hidden) {
    final next = {...?costHidden};
    hidden ? next.add(key) : next.remove(key);
    update(() => costHidden = next);
    SharedPreferences.getInstance()
        .then((p) => p.setStringList(costHiddenKey, next.toList()..sort()));
  }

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

  /// An amount to read at a glance: millions as millions.
  String costShort(num v, Currency c) =>
      '${currencySymbol(c)} ${v < 1e6 ? groupDigits(v) : isKk ? '${dec((v / 1e6).toStringAsFixed(1))} млн' : isUz ? '${dec((v / 1e6).toStringAsFixed(1))} mln' : isEn ? '${(v / 1e6).toStringAsFixed(1)}M' : wan(v)}';

  /// A sum in full, never broken over two lines inside its figures.
  String costCash(num v, Currency c) =>
      '${currencySymbol(c)} ${groupDigits(v)}'.replaceAll(' ', '\u00a0');

  String costSourceName(PriceSource s, {bool recipe = false}) => recipe
      ? tr3('按材料价推算', 'материал бағасынан', 'по ценам материалов',
          'worked out from material prices',
          ky: 'материал баасынан', uz: 'material narxidan')
      : switch (s) {
          PriceSource.own => tr3(
              '你的报价', 'сіздің бағаңыз', 'ваша цена', 'your price',
              ky: 'сиздин баа', uz: 'sizning narxingiz'),
          PriceSource.region => tr3(
              '地区价', 'аймақ бағасы', 'цена региона', 'regional price',
              ky: 'аймак баасы', uz: 'hudud narxi'),
          PriceSource.example => tr3(
              '示例价', 'үлгі баға', 'примерная цена', 'example price',
              ky: 'үлгү баа', uz: 'namuna narx'),
        };

  String costMaterialName(String key) => switch (key) {
        'mortar' => tr3('砂浆 (水泥和砂)', 'Ерітінді (цемент пен құм)',
            'Раствор (цемент и песок)', 'Mortar (cement and sand)',
            ky: 'Эритме (цемент жана кум)', uz: 'Qorishma (sement va qum)'),
        'other' => tr3(
            '其他材料', 'Басқа материалдар', 'Прочие материалы', 'Other materials',
            ky: 'Башка материалдар', uz: 'Boshqa materiallar'),
        _ => buyName(key),
      };

  String costQty(double v, String unit) {
    final text =
        v >= 100 ? groupDigits(v) : dec(v.toStringAsFixed(v >= 10 ? 1 : 2));
    return '$text ${unitName(unit)}';
  }

  String get awaitingQuoteLabel =>
      tr3('待报价', 'баға күтілуде', 'ждёт цены', 'awaiting quote',
          ky: 'баа күтүлүүдө', uz: 'narx kutilmoqda');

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

  /// Always in sight above the house: the total, what the last change
  /// did to it, the range it stands in, and the house as one bar split
  /// by part.
  Widget costHud() {
    final t = Tokens.of(context);
    final picked = scenePicked;
    final staged = costStage != null;
    final wall = picked is WallSource && !staged ? costFor(picked.wall) : null;
    final split = costParts();
    final e = split.estimate;
    final currency = e.currency;
    final total = wall?.cost?.houseTotal ?? e.total;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    // The last change shows by the total for a moment, then fades by
    // itself: no timer and no state to clear.
    final made = costPartsCache;
    final left = made == null
        ? Duration.zero
        : costDeltaShown - DateTime.now().difference(made.at);
    final delta = left > Duration.zero ? made?.delta : null;
    return Container(
        key: const ValueKey('cost-hud'),
        padding: const EdgeInsets.fromLTRB(14, 6, 6, 8),
        decoration: BoxDecoration(
            color: t.panel.withValues(alpha: 0.96),
            border: Border.all(color: t.line),
            borderRadius: BorderRadius.circular(14)),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                      Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                                tr3('预算总额', 'Смета барлығы', 'Итого по смете',
                                    'Budget total',
                                    ky: 'Сметанын жыйындысы', uz: 'Smeta jami'),
                                style: muted),
                            if (delta != null) ...[
                              const SizedBox(width: 8),
                              TweenAnimationBuilder<double>(
                                  key: ObjectKey(made),
                                  tween: Tween(begin: 1, end: 0),
                                  duration: left,
                                  // Plain until the last moments, then gone.
                                  curve: const Interval(0.85, 1),
                                  builder: (context, v, child) =>
                                      Opacity(opacity: v, child: child),
                                  child: Container(
                                      key: const ValueKey('cost-delta'),
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8),
                                      decoration: BoxDecoration(
                                          color: (delta < 0 ? t.ok : t.warn)
                                              .withValues(alpha: 0.16),
                                          borderRadius:
                                              BorderRadius.circular(10)),
                                      child: Text(costSigned(delta, currency),
                                          style: TextStyle(
                                              color: delta < 0 ? t.ok : t.warn,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600)))),
                            ],
                          ]),
                      FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: TweenAnimationBuilder<double>(
                              tween: Tween(end: total),
                              duration: CostMotion.settle,
                              curve: Curves.easeOutCubic,
                              builder: (context, v, _) => Text(
                                  costCash(v.round(), currency),
                                  key: const ValueKey('cost-total'),
                                  maxLines: 1,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 24,
                                      fontFeatures: [
                                        FontFeature.tabularFigures()
                                      ])))),
                    ])),
                IconButton(
                    key: const ValueKey('cost-hud-details'),
                    tooltip: costHudExpanded
                        ? MaterialLocalizations.of(context).expandedIconTapHint
                        : MaterialLocalizations.of(context)
                            .collapsedIconTapHint,
                    onPressed: () =>
                        update(() => costHudExpanded = !costHudExpanded),
                    icon: Icon(costHudExpanded
                        ? YIcons.chevronUp
                        : YIcons.chevronDown)),
                IconButton(
                    key: const ValueKey('cost-close'),
                    tooltip: tr3('离开成本视图', 'Құн көрінісінен шығу',
                        'Выйти из просмотра стоимости', 'Leave the cost view',
                        ky: 'Нарк көрүнүшүнөн чыгуу',
                        uz: 'Narx koʻrinishidan chiqish'),
                    onPressed: backFromCost,
                    icon: const Icon(YIcons.close, size: 22)),
              ]),
              if (costHudExpanded)
                Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(costRangeText(split),
                              key: const ValueKey('cost-range'), style: muted),
                          const SizedBox(height: 6),
                          costBar(split, staged ? null : costFocus, t),
                          if (split.owned.isNotEmpty ||
                              split.ownedShare.isNotEmpty)
                            Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                    key: const ValueKey('cost-owned-note'),
                                    tr3(
                                            '已有材料 {n} 项，少付 {x}',
                                            'Бар материал: {n}, {x} аз төлейсіз',
                                            'Уже есть материалов: {n}, платить меньше на {x}',
                                            'Materials you have: {n}, paying {x} less',
                                            ky:
                                                'Бар материал: {n}, {x} аз төлөйсүз',
                                            uz:
                                                'Bor material: {n}, {x} kam toʻlaysiz')
                                        .replaceAll(
                                            '{n}', '${split.ownedShare.length}')
                                        .replaceAll(
                                            '{x}',
                                            costCash(split.ownedAmount.round(),
                                                currency)),
                                    style:
                                        TextStyle(color: t.ok, fontSize: 13))),
                          ...costTargetRows(split, t),
                          Align(
                              alignment: Alignment.centerLeft,
                              child: budgetDetailsButton()),
                        ])),
            ]));
  }

  /// What the last change did, part by part, with the way back: the
  /// total says how much, this says where it came from.
  List<Widget> costChangeRows(Currency cur, Tokens t) {
    final made = costPartsCache;
    final delta = made?.delta;
    if (made == null || delta == null || made.changes.isEmpty) return const [];
    const figures = [FontFeature.tabularFigures()];
    const most = 4;
    final shown = made.changes.take(most).toList();
    final rest = made.changes.skip(most).fold(0.0, (s, c) => s + c.delta);
    Widget row(String name, double d, {Color? dot}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: dot ?? t.line,
                  borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13))),
          Text(costSigned(d, cur),
              style: TextStyle(
                  fontSize: 13,
                  color: d < 0 ? t.ok : t.warn,
                  fontFeatures: figures)),
        ]));
    return [
      Container(
          key: const ValueKey('cost-change'),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(10, 4, 4, 8),
          decoration: BoxDecoration(
              color: t.bg, borderRadius: BorderRadius.circular(10)),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Expanded(
                      child: Text(
                          '${tr3('上一次改动', 'Соңғы өзгеріс', 'Последнее изменение', 'The last change', ky: 'Акыркы өзгөртүү', uz: 'Oxirgi oʻzgarish')}  ${costSigned(delta, cur)}',
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: delta < 0 ? t.ok : t.warn,
                              fontFeatures: figures))),
                  if (history.canUndo)
                    TextButton(
                        key: const ValueKey('cost-change-undo'),
                        style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact),
                        onPressed: undo,
                        child: Text(tr3('撤销', 'Қайтару', 'Отменить', 'Undo',
                            ky: 'Артка кайтаруу', uz: 'Bekor qilish'))),
                ]),
                Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      for (final c in shown)
                        c.part == contingencyChange
                            ? row(
                                tr3('不可预见费', 'Күтпеген шығын', 'Непредвиденные',
                                    'Contingency',
                                    ky: 'Күтүлбөгөн чыгым',
                                    uz: 'Kutilmagan xarajat'),
                                c.delta)
                            : row(costPartName(c.part), c.delta,
                                dot: costColor(c.part)),
                      if (rest.abs() >= 0.5)
                        row(
                            tr3('其余', 'Қалғаны', 'Остальное', 'The rest',
                                ky: 'Калганы', uz: 'Qolgani'),
                            rest),
                    ])),
              ]))
    ];
  }

  /// The workspaces the sheet can be about, always in the same place.
  Widget costModeRow(Tokens t) {
    final mode = costMode;
    final names = [
      tr3('构件', 'Бөліктер', 'Элементы', 'Parts', ky: 'Бөлүктөр', uz: 'Qismlar'),
      tr3('施工', 'Құрылыс', 'Стройка', 'Build', ky: 'Курулуш', uz: 'Qurilish'),
      tr3('方案', 'Нұсқалар', 'Варианты', 'Plans',
          ky: 'Варианттар', uz: 'Variantlar'),
    ];
    const icons = [YIcons.flag, YIcons.progress, YIcons.save];
    final modes = Container(
        key: const ValueKey('cost-modes'),
        height: 40,
        padding: const EdgeInsets.all(3),
        decoration:
            BoxDecoration(color: t.bg, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          for (final workspace in CostWorkspace.values)
            Expanded(
                child: Semantics(
                    button: true,
                    selected: mode == workspace,
                    child: GestureDetector(
                        key: ValueKey('cost-mode-${workspace.name}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setCostMode(workspace),
                        child: AnimatedContainer(
                            duration: CostMotion.quick,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            decoration: BoxDecoration(
                                color: mode == workspace ? t.accent : null,
                                borderRadius: BorderRadius.circular(9)),
                            child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(icons[workspace.index],
                                          size: 15,
                                          color: mode == workspace
                                              ? t.accentInk
                                              : t.muted),
                                      const SizedBox(width: 5),
                                      Text(names[workspace.index],
                                          style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: mode == workspace
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                              color: mode == workspace
                                                  ? t.accentInk
                                                  : null)),
                                    ])))))),
        ]));
    return Row(children: [Expanded(child: modes), const VoiceSlot()]);
  }

  Widget costLiftSlider() => SizedBox(
      height: 36,
      child: Slider(
          key: const ValueKey('cost-lift'),
          value: costLift.clamp(0.15, 1.0),
          min: 0.15,
          onChanged: (v) => update(() => costLift = v)));

  /// The sheet lowered: one line about what is looked at, and no more.
  Widget costSummaryRow(CostBreakdown split, Tokens t) {
    final picked = scenePicked;
    final cur = split.estimate.currency;
    final mode = costMode;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    Widget line(String name, String amount, {Color? dot, String note = ''}) =>
        InkWell(
            key: const ValueKey('cost-summary'),
            onTap: () => update(() => costSheet = 1),
            // On a phone held sideways there is room for the name alone.
            child: LayoutBuilder(builder: (context, box) {
              final said = box.maxHeight < 40 ? '' : note;
              return Row(children: [
                if (dot != null) ...[
                  Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                          color: dot, borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 8),
                ],
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 16)),
                      if (said.isNotEmpty)
                        Text(said,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted),
                    ])),
                Text(amount,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                        fontFeatures: [FontFeature.tabularFigures()])),
                const SizedBox(width: 2),
                Icon(YIcons.chevronUp, size: 18, color: t.muted),
              ]);
            }));
    String share(double v) {
      final total = split.estimate.total;
      return tr3(
              '占总额 {p}%', 'жалпының {p}%', '{p}% от итога', '{p}% of the total',
              ky: 'жалпынын {p}%', uz: 'jamining {p}%')
          .replaceAll('{p}', '${total <= 0 ? 0 : (v / total * 100).round()}');
    }

    if (mode == CostWorkspace.build) {
      final steps = buildSteps(split.estimate);
      final i = (costStage ?? 0).clamp(0, steps.length - 1);
      return line('${i + 1}/${steps.length} · ${costStageName(steps[i].stage)}',
          costCash(steps[i].due.round(), cur),
          note: share(steps[i].due));
    }
    if (mode == CostWorkspace.plans) {
      final n = (costPlans ?? const <SavedPlan>[]).length;
      return line(
          tr3('存下的方案', 'Сақталған нұсқалар', 'Сохранённые варианты',
              'Plans kept',
              ky: 'Сакталган варианттар', uz: 'Saqlangan variantlar'),
          '$n');
    }
    if (picked is WallSource) {
      final c = costFor(picked.wall).cost;
      if (c != null) {
        final amount = c.budgetMaterials + c.budgetLabour;
        return line(wallCostName(c.wall), costCash(amount.round(), cur),
            dot: costColor(c.wall.inner ? 'innerWalls' : 'outerWalls'),
            note: share(amount));
      }
    }
    final part = switch (picked) {
      PartSource(:final part) => split.of(part),
      OpeningSource() => split.of('openings'),
      _ => null,
    };
    if (part != null) {
      return line(costPartName(part.part), costCash(part.budget.round(), cur),
          dot: costColor(part.part), note: share(part.budget));
    }
    if (costExplode) return costLiftSlider();
    return InkWell(
        key: const ValueKey('cost-hint'),
        onTap: () => update(() => costSheet = 1),
        child: Row(children: [
          Expanded(
              child: Text(
                  tr3(
                      '点房子的任何部分，看它要多少材料、多少钱',
                      'Үйдің кез келген бөлігін басыңыз: материалы мен құны шығады',
                      'Нажмите на любую часть дома: покажем материалы и цену',
                      'Tap any part of the house to see what it takes and costs',
                      ky: 'Үйдүн каалаган бөлүгүн басыңыз: материалы менен баасы чыгат',
                      uz: 'Uyning istalgan qismini bosing: materiali va narxi chiqadi'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: muted)),
          Icon(YIcons.chevronUp, size: 18, color: t.muted),
        ]));
  }

  /// The sheet under the house. It follows the finger and comes to rest
  /// at one of [snaps]: one line, half the stage, or all of it.
  Widget costPanel(List<double> snaps, {bool docked = false}) {
    final t = Tokens.of(context);
    final picked = scenePicked;
    final mode = costMode;
    final staged = mode == CostWorkspace.build;
    final wall = picked is WallSource && !staged ? costFor(picked.wall) : null;
    final cost = wall?.cost;
    final split = costParts();
    final part = staged
        ? null
        : switch (picked) {
            PartSource(:final part) => split.of(part),
            OpeningSource() => split.of('openings'),
            _ => null,
          };
    if (picked != null) costHintSeen = true;

    List<Widget> detailRows() {
      final body = <Widget>[];
      void put(Widget w) => body.add(w);
      void putAll(Iterable<Widget> w) => body.addAll(w);
      Widget chips(List<Widget> children) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Wrap(spacing: 6, runSpacing: 6, children: children));
      final save = ActionChip(
          key: const ValueKey('cost-plan-save'),
          avatar: const Icon(YIcons.save, size: 16),
          label: Text(tr3('存为方案', 'Нұсқа ретінде сақтау', 'Сохранить вариант',
              'Keep as a plan',
              ky: 'Вариант катары сактоо', uz: 'Variant sifatida saqlash')),
          onPressed: () => saveCostPlan(split));
      final share = ActionChip(
          key: const ValueKey('cost-share'),
          avatar: const Icon(YIcons.share, size: 16),
          label: Text(tr3('分享', 'Бөлісу', 'Поделиться', 'Share',
              ky: 'Бөлүшүү', uz: 'Ulashish')),
          onPressed: () => shareCostSummary(split));
      // Where the cost is read, not over the build order or the plans.
      if (mode == CostWorkspace.estimate)
        putAll(costChangeRows(split.estimate.currency, t));
      if (staged) {
        putAll(costStageRows(split, t));
      } else if (cost != null) {
        put(costBack(t));
        put(Align(
            alignment: Alignment.centerLeft, child: budgetDetailsButton()));
        putAll(wallCostRows(cost, wall!.swaps, t));
      } else if (part != null) {
        put(costBack(t));
        put(Align(
            alignment: Alignment.centerLeft, child: budgetDetailsButton()));
        putAll(partCostRows(split, part, t));
      } else if (mode == CostWorkspace.plans) {
        if ((costPlans ?? const <SavedPlan>[]).isEmpty) {
          put(Text(
              tr3(
                  '把现在的房子存成一个方案，换了材料或改了设计后可以和它比，也可以回到它。',
                  'Қазіргі үйді нұсқа ретінде сақтаңыз: кейін салыстыруға не оған қайтуға болады.',
                  'Сохраните дом как вариант: потом можно сравнить с ним или вернуться к нему.',
                  'Keep the house as it is now as a plan: later you can compare with it or come back to it.',
                  ky: 'Азыркы үйдү вариант катары сактаңыз: кийин салыштырууга же ага кайтууга болот.',
                  uz: 'Hozirgi uyni variant sifatida saqlang: keyin solishtirish yoki unga qaytish mumkin.'),
              key: const ValueKey('cost-plans-empty'),
              style: TextStyle(color: t.muted, fontSize: 13)));
        }
        putAll(costPlanRows(split, t));
        put(chips([save, share]));
      } else {
        putAll(costIdeaRows(split, t));
        putAll(housePartRows(split, t));
        put(chips([
          if (history.present.extras.cost.target == null)
            ActionChip(
                key: const ValueKey('cost-target'),
                avatar: const Icon(YIcons.flag, size: 16),
                label: Text(tr3('定个预算目标', 'Бюджет мақсаты', 'Задать бюджет',
                    'Set a budget target',
                    ky: 'Бюджет максаты', uz: 'Byudjet maqsadi')),
                onPressed: editCostTarget),
          share,
        ]));
      }

      return body;
    }

    // Beside the house there is nothing to pull: the modes and what
    // they list, as long as it is, in the column's own scroll.
    if (docked) {
      return Padding(
          key: const ValueKey('cost-panel'),
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                costModeRow(t),
                if (costExplode) costLiftSlider(),
                const SizedBox(height: 6),
                ...detailRows(),
              ]));
    }
    final low = snaps.first;
    final summary = Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 6, 0),
        child: costSummaryRow(split, t));
    double sheetAt() => costDrag.value ?? snaps[costSheet.clamp(0, 2)];
    void sheetRest(double upVelocity) {
      final rest = costSnap(snaps, sheetAt(), -upVelocity);
      costDrag.value = null;
      update(() => costSheet = rest);
    }

    // Each thing looked at starts from its top. A drag on the list moves
    // the sheet first, as on any iOS sheet, and scrolls once the sheet is
    // all the way up or the list is back at its top.
    late final list = SheetScrollView(
        key: ValueKey('cost-body-$mode-${cost?.wall.ref}-${part?.part}'),
        atMin: () => sheetAt() <= low + 0.5,
        atMax: () => sheetAt() >= snaps.last - 0.5,
        onStart: () => costDrag.value = sheetAt(),
        onMove: (dy) =>
            costDrag.value = (sheetAt() - dy).clamp(low, snaps.last),
        onEnd: sheetRest,
        padding: const EdgeInsets.only(right: 6, top: 6),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: detailRows()));
    // The handle and the row of modes always move the sheet.
    final grip = GestureDetector(
        key: const ValueKey('cost-handle'),
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) =>
            costDrag.value = snaps[costSheet.clamp(0, 2)],
        onVerticalDragUpdate: (d) => costDrag.value =
            ((costDrag.value ?? snaps[costSheet.clamp(0, 2)]) - d.delta.dy)
                .clamp(low, snaps.last),
        onVerticalDragEnd: (d) {
          final at = costDrag.value ?? snaps[costSheet.clamp(0, 2)];
          final rest = costSnap(snaps, at, d.primaryVelocity ?? 0);
          costDrag.value = null;
          update(() => costSheet = rest);
        },
        onVerticalDragCancel: () => costDrag.value = null,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Semantics(
              button: true,
              label: tr3('拉高或放低面板', 'Панельді көтеру не түсіру',
                  'Поднять или опустить панель', 'Raise or lower the sheet',
                  ky: 'Панелди көтөрүү же түшүрүү',
                  uz: 'Panelni koʻtarish yoki tushirish'),
              child: InkWell(
                  onTap: () => update(() => costSheet = (costSheet + 1) % 3),
                  child: SizedBox(
                      height: 20,
                      child: Center(
                          child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                  color: t.line,
                                  borderRadius: BorderRadius.circular(2))))))),
          Padding(
              padding: const EdgeInsets.only(right: 6), child: costModeRow(t)),
        ]));
    return ValueListenableBuilder<double?>(
        valueListenable: costDrag,
        builder: (context, drag, _) {
          final height = drag ?? snaps[costSheet.clamp(0, 2)];
          return AnimatedContainer(
              key: const ValueKey('cost-panel'),
              duration: drag != null ? Duration.zero : CostMotion.move,
              curve: Curves.easeOutCubic,
              height: height,
              padding: const EdgeInsets.fromLTRB(14, 0, 8, 8),
              clipBehavior: Clip.hardEdge,
              decoration: BoxDecoration(
                  color: t.panel,
                  border: Border.all(color: t.line),
                  borderRadius: BorderRadius.circular(14)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    grip,
                    // How far apart stays at hand whatever is listed.
                    if (costExplode && height > low + 28)
                      Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: costLiftSlider()),
                    // Kept while a drag lowers the sheet, so the drag holds.
                    Expanded(
                        child:
                            height > low + 28 || drag != null ? list : summary),
                  ]));
        });
  }

  /// The house as one bar, each part as wide as its share of the budget;
  /// a tap on a piece looks at that part.
  Widget costBar(CostBreakdown split, String? focus, Tokens t) {
    final parts = [
      for (final p in split.parts)
        if (p.budget > 0) p
    ];
    final sum = parts.fold(0.0, (s, p) => s + p.budget);
    if (sum <= 0) return const SizedBox.shrink();
    return SizedBox(
        key: const ValueKey('cost-bar'),
        height: 22,
        child: LayoutBuilder(builder: (context, box) {
          // The widths are the true shares; only a piece too thin to be
          // seen is widened, to [least], and the rest give up that little.
          const least = 4.0;
          bool thin(PartCost p) => box.maxWidth * p.budget / sum < least;
          final thinCount = parts.where(thin).length;
          final wide =
              parts.where((p) => !thin(p)).fold(0.0, (s, p) => s + p.budget);
          final free = math.max(0.0, box.maxWidth - least * thinCount);
          double widthOf(PartCost p) =>
              thin(p) || wide <= 0 ? least : free * p.budget / wide;
          return Row(children: [
            for (final p in parts)
              GestureDetector(
                  key: ValueKey('cost-bar-${p.part}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => update(() {
                        costStage = null;
                        costPlanMode = false;
                        scenePicked =
                            focus == p.part ? null : PartSource(p.part);
                        costMore = false;
                      }),
                  child: Semantics(
                      label: costPartName(p.part),
                      button: true,
                      child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          width: widthOf(p),
                          height: focus == p.part ? 22 : 12,
                          decoration: BoxDecoration(
                              color: focus == null || focus == p.part
                                  ? costColor(p.part)
                                  : costColor(p.part)!.withValues(alpha: 0.35),
                              border:
                                  Border(right: BorderSide(color: t.panel)))))),
          ]);
        }));
  }

  /// Blocks or bricks taken off the pallet for one wall of [doc], the cut
  /// ones among them: what the shopping list counts too.
  int laidBlocks(WallRef ref, HouseDocument doc) =>
      wallLayout(doc, derived, ref)!.mothers;

  List<Widget> wallCostRows(WallCost c, List<UnitSwap> swaps, Tokens t) {
    final doc = history.present;
    final w = c.wall;
    final cur = c.currency;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    const figures = [FontFeature.tabularFigures()];
    final floor = w.floor < doc.floors.length
        ? displayFloorName(doc.floors[w.floor].name)
        : '';
    final title = w.inner
        ? tr3('内墙', 'Ішкі қабырға', 'Внутренняя стена', 'Inner wall',
            ky: 'Ички дубал', uz: 'Ichki devor')
        : tr3('外墙', 'Сыртқы қабырға', 'Наружная стена', 'Outside wall',
            ky: 'Сырткы дубал', uz: 'Tashqi devor');
    final size =
        '${m2dp(w.length)} × ${m2dp(w.height)} m · ${tr3('扣掉门窗后', 'есік-терезесіз', 'без проёмов', 'net of openings', ky: 'эшик-терезесиз', uz: 'eshik-derazasiz')} ${dec(w.net.toStringAsFixed(1))} ${unitName('m2')}';
    String amountOf(WallMaterial m) => m.awaitingQuote && m.amount <= 0
        ? awaitingQuoteLabel
        : costCash(m.amount, cur);
    // Three columns are too narrow for large text.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    Widget row(String name, String qty, String amount,
            {bool strong = false, Key? key, VoidCallback? onTap}) =>
        InkWell(
            key: key,
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: large
                    ? Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                            Text(name,
                                style: TextStyle(
                                    fontWeight: strong
                                        ? FontWeight.w600
                                        : FontWeight.w400)),
                            if (qty.isNotEmpty) Text(qty),
                            Text(amount,
                                style: const TextStyle(fontFeatures: figures)),
                          ])
                    : Row(children: [
                        Expanded(
                            flex: 5,
                            child: Text(name,
                                style: TextStyle(
                                    fontWeight: strong
                                        ? FontWeight.w600
                                        : FontWeight.w400))),
                        Expanded(
                            flex: 4,
                            child: Text(qty,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                    fontWeight: strong
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    fontFeatures: figures))),
                        Expanded(
                            flex: 4,
                            child: Text(amount,
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontFeatures: figures))),
                      ])));
    final main = c.materials.first;
    final about = tr3('约', 'шамамен', 'около', 'about',
        ky: 'болжол менен', uz: 'taxminan');
    final rows = <Widget>[
      Text('$title · $floor',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
      Text(size, style: muted),
      const SizedBox(height: 6),
      // The blocks or bricks always come first and are never folded away.
      row(
          '${masonryUnitName(c.unit)}${main.detail.isEmpty ? '' : ' ${main.detail}'}',
          '${groupDigits(laidBlocks(c.wall.ref, history.present))} ${unitName('pcs')}',
          amountOf(main),
          strong: true,
          key: const ValueKey('cost-main')),
    ];
    void add(Widget w) => rows.add(w);
    for (final m in c.materials.skip(1)) {
      final open = m.key == 'other' && costMore;
      add(row(
          m.key == 'other'
              ? '${costMaterialName(m.key)} ${open ? '▾' : '▸'}'
              : costMaterialName(m.key),
          m.parts.isNotEmpty ? '' : '$about ${costQty(m.quantity, m.unit)}',
          amountOf(m),
          key: ValueKey('cost-${m.key}'),
          onTap: m.key == 'other'
              ? () => update(() => costMore = !costMore)
              : null));
      if (m.key == 'mortar' || open) {
        for (final p in m.parts) {
          add(Padding(
              padding: const EdgeInsets.only(left: 14),
              child: DefaultTextStyle.merge(
                  style: muted,
                  child: row(costMaterialName(p.key),
                      '$about ${costQty(p.quantity, p.unit)}', amountOf(p)))));
        }
      }
    }
    // Two different sums, named apart: the shopping list's priced products
    // and the estimate's line for laying this wall.
    final awaiting = c.awaitingQuote;
    add(Divider(height: 14, color: t.line));
    add(row(
        awaiting > 0
            ? tr3(
                '预计材料采购费 (已报价部分)',
                'Материал сатып алу (бағасы барлары)',
                'Закупка материалов (с ценой)',
                'Expected material spend (priced part)',
                ky: 'Материал сатып алуу (баасы барлары)',
                uz: 'Material xaridi (narxi borlari)')
            : tr3('预计材料采购费', 'Материал сатып алу', 'Закупка материалов',
                'Expected material spend',
                ky: 'Материал сатып алуу', uz: 'Material xaridi'),
        '',
        costCash(c.purchase, cur),
        key: const ValueKey('cost-purchase')));
    if (awaiting > 0) {
      add(Text(
          '$awaiting ${tr3('项待报价', 'бағасы жоқ', 'без цены', 'awaiting a quote', ky: 'баасы жок', uz: 'narxsiz')}',
          style: TextStyle(color: t.warn, fontSize: 13)));
    }
    final masonry = c.masonryBudget;
    if (masonry != null) {
      add(row(
          tr3('砌筑预算', 'Қалау сметасы', 'Кладка по смете', 'Masonry budget',
              ky: 'Тургузуу сметасы', uz: 'Terish smetasi'),
          '',
          costCash(masonry.amount, cur),
          key: const ValueKey('cost-masonry-budget')));
      add(Text(
          '${tr3('单价来源', 'Баға көзі', 'Источник цены', 'Price', ky: 'Баа булагы', uz: 'Narx manbai')}: ${costSourceName(masonry.source, recipe: masonry.recipe)}',
          style: muted));
    }
    if (c.budgetLabour > 0) {
      add(row(
          tr3('人工 (这面墙)', 'Жұмыс (осы қабырға)', 'Работа (эта стена)',
              'Labour (this wall)',
              ky: 'Иш (бул дубал)', uz: 'Ish haqi (shu devor)'),
          '',
          costCash(c.budgetLabour, cur)));
    }

    // Another unit for the outside walls: how many this wall would take
    // and what the whole budget would become. The unit is one setting for
    // every outside wall, so applying it says so.
    final now = swaps.where((s) => s.unit == c.unit).firstOrNull;
    final preview = costPreview == null || costPreview == c.unit
        ? null
        : swaps.where((s) => s.unit == costPreview).firstOrNull;
    add(const SizedBox(height: 8));
    add(Text(
        tr3('换一种墙体材料', 'Басқа материал', 'Другой материал стен',
            'Another wall material',
            ky: 'Башка материал', uz: 'Boshqa devor materiali'),
        style: muted));
    add(Wrap(spacing: 6, runSpacing: 6, children: [
      for (final s in swaps)
        ChoiceChip(
            key: ValueKey('cost-unit-${s.unit.name}'),
            label: Text(masonryUnitName(s.unit)),
            selected: (costPreview ?? c.unit) == s.unit,
            onSelected: (_) => update(() => costPreview = s.unit)),
    ]));
    if (preview != null && now != null) {
      final delta = preview.houseTotal - now.houseTotal;
      add(const SizedBox(height: 6));
      add(row(
          tr3('这面墙', 'Осы қабырға', 'Эта стена', 'This wall',
              ky: 'Бул дубал', uz: 'Shu devor'),
          '${groupDigits(laidBlocks(c.wall.ref, withChoice(history.present, w.inner ? 'innerUnit' : 'outerUnit', preview.unit)))} ${unitName('pcs')}',
          '',
          key: const ValueKey('cost-preview-pieces')));
      add(row(
          tr3('整栋预算变化', 'Бүкіл смета өзгерісі', 'Изменение всей сметы',
              'Whole budget change',
              ky: 'Бүт сметанын өзгөрүшү', uz: 'Butun smeta farqi'),
          '',
          '${delta > 0 ? '+' : delta < 0 ? '−' : ''}${costCash(delta.abs(), c.currency)}',
          key: const ValueKey('cost-preview-delta')));
      add(Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
              key: const ValueKey('cost-apply'),
              onPressed: () {
                final u = preview.unit;
                update(() => costPreview = null);
                action('SetCost', {w.inner ? 'innerUnit' : 'outerUnit': u});
              },
              child: Text(w.inner
                  ? tr3(
                      '应用到全部内墙',
                      'Барлық ішкі қабырғаға',
                      'Применить ко всем внутренним стенам',
                      'Apply to all inner walls',
                      ky: 'Бардык ички дубалдарга',
                      uz: 'Barcha ichki devorlarga')
                  : tr3(
                      '应用到全部外墙',
                      'Барлық сыртқы қабырғаға',
                      'Применить ко всем наружным стенам',
                      'Apply to all outside walls',
                      ky: 'Бардык сырткы дубалдарга',
                      uz: 'Barcha tashqi devorlarga')))));
    }
    return rows;
  }

  /// Back from a wall or a part to the whole house.
  Widget costBack(Tokens t) => Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
          key: const ValueKey('cost-back'),
          style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
          onPressed: () => update(() {
                scenePicked = null;
                costPreview = null;
                costMore = false;
              }),
          icon: const Icon(YIcons.chevronLeft, size: 16),
          label: Text(tr3('整栋房子', 'Бүкіл үй', 'Весь дом', 'Whole house',
              ky: 'Бүт үй', uz: 'Butun uy'))));

  String get costHideLabel => tr3('收起此项', 'Жасыру', 'Свернуть', 'Fold away',
      ky: 'Жашыруу', uz: 'Yigʻish');

  String get costShowLabel =>
      tr3('重新显示', 'Қайта көрсету', 'Показать снова', 'Show again',
          ky: 'Кайра көрсөтүү', uz: 'Qayta koʻrsatish');

  /// One line of the cost panel: name, quantity, amount, and its "⋯".
  Widget costLine(Tokens t,
      {required String name,
      String qty = '',
      String note = '',
      bool below = false,
      required String amount,
      Color? dot,
      bool strong = false,
      bool struck = false,
      Key? key,
      VoidCallback? onTap,
      VoidCallback? onAmount,
      List<(String, VoidCallback)> menu = const []}) {
    const figures = [FontFeature.tabularFigures()];
    final weight = strong ? FontWeight.w600 : FontWeight.w400;
    return InkWell(
        key: key,
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(children: [
              if (dot != null)
                Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                        color: dot, borderRadius: BorderRadius.circular(3))),
              Expanded(
                  flex: 5,
                  child: note.isEmpty
                      ? Text(name, style: TextStyle(fontWeight: weight))
                      : below
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  Text(name,
                                      style: TextStyle(fontWeight: weight)),
                                  Text(note,
                                      style: TextStyle(
                                          color: t.muted,
                                          fontSize: 13,
                                          fontFeatures: figures)),
                                ])
                          : Text.rich(TextSpan(children: [
                              TextSpan(
                                  text: name,
                                  style: TextStyle(fontWeight: weight)),
                              TextSpan(
                                  text: '  $note',
                                  style: TextStyle(
                                      color: t.muted,
                                      fontSize: 13,
                                      fontFeatures: figures)),
                            ]))),
              if (qty.isNotEmpty)
                Expanded(
                    flex: 4,
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(qty,
                            maxLines: 1,
                            style: TextStyle(
                                fontWeight: weight, fontFeatures: figures)))),
              Expanded(
                  flex: 4,
                  child: InkWell(
                      key: onAmount != null && key is ValueKey<String>
                          ? ValueKey('${key.value}-price')
                          : null,
                      onTap: onAmount,
                      child: Padding(
                          padding: EdgeInsets.symmetric(
                              vertical: onAmount == null ? 0 : 8),
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(amount,
                                  maxLines: 1,
                                  style: TextStyle(
                                      fontWeight: weight,
                                      fontFeatures: figures,
                                      color: struck ? t.muted : null,
                                      decoration: onAmount != null && !struck
                                          ? TextDecoration.underline
                                          : struck
                                              ? TextDecoration.lineThrough
                                              : null,
                                      decorationStyle:
                                          TextDecorationStyle.dotted)))))),
              SizedBox(
                  width: 44,
                  height: 36,
                  child: menu.isEmpty
                      ? null
                      : costRowMenu(
                          t, key is ValueKey<String> ? key.value : '', menu)),
            ])));
  }

  /// What else can be said of a line: have it already, hide it.
  Widget costRowMenu(Tokens t, String key, List<(String, VoidCallback)> menu) =>
      PopupMenuButton<int>(
          key: ValueKey('$key-menu'),
          padding: EdgeInsets.zero,
          style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(44, 36))),
          iconSize: 18,
          icon: Icon(YIcons.more, size: 18, color: t.muted),
          onSelected: (i) => menu[i].$2(),
          itemBuilder: (context) => [
                for (var i = 0; i < menu.length; i++)
                  PopupMenuItem(value: i, child: Text(menu[i].$1)),
              ]);

  /// The whole house, part by part, with the contingency apart: the lines
  /// add up to the total.
  List<Widget> housePartRows(CostBreakdown split, Tokens t) {
    final cur = split.estimate.currency;
    final hidden = costHidden ?? const <String>{};
    final rows = <Widget>[];
    final folded = <PartCost>[];
    for (final p in split.parts) {
      if (hidden.contains('p:${p.part}')) {
        folded.add(p);
        continue;
      }
      rows.add(costLine(t,
          key: ValueKey('cost-part-${p.part}'),
          dot: costColor(p.part),
          name: costPartName(p.part),
          note: split.estimate.total <= 0
              ? ''
              : '${(p.budget / split.estimate.total * 100).round()}%',
          amount: costCash(p.budget.round(), cur),
          onTap: () => update(() {
                scenePicked = PartSource(p.part);
                costMore = false;
              }),
          menu: [(costHideLabel, () => setCostHidden('p:${p.part}', true))]));
    }
    final contingency = split.estimate.contingency;
    if (contingency > 0) {
      rows.add(costLine(t,
          key: const ValueKey('cost-contingency'),
          name:
              '${tr3('不可预见费', 'Күтпеген шығын', 'Непредвиденные', 'Contingency', ky: 'Күтүлбөгөн чыгым', uz: 'Kutilmagan xarajat')} ${split.estimate.contingencyPct}%',
          amount: costCash(contingency, cur)));
    }
    rows.addAll(foldedRows(t, [
      for (final p in folded)
        (
          'p:${p.part}',
          costPartName(p.part),
          costCash(p.budget, cur),
          costColor(p.part)
        )
    ]));
    return rows;
  }

  /// Lines folded away on this device: still in the total, listed under
  /// one line that opens them.
  List<Widget> foldedRows(
      Tokens t, List<(String, String, String, Color?)> folded) {
    if (folded.isEmpty) return const [];
    final open = costShowHidden;
    return [
      InkWell(
          key: const ValueKey('cost-folded'),
          onTap: () => update(() => costShowHidden = !costShowHidden),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                  '${tr3('已收起', 'Жасырылған', 'Свёрнуто', 'Folded away', ky: 'Жашырылган', uz: 'Yigʻilgan')} ${folded.length} ${tr3('项 (仍计入总额)', '(жиынтықта бар)', '(в итоге учтены)', '(still in the total)', ky: '(жыйынтыкта бар)', uz: '(jamida bor)')} ${open ? '▾' : '▸'}',
                  style: TextStyle(color: t.muted, fontSize: 13)))),
      if (open)
        for (final (key, name, amount, dot) in folded)
          DefaultTextStyle.merge(
              style: TextStyle(color: t.muted),
              child: costLine(t,
                  key: ValueKey('cost-folded-$key'),
                  dot: dot,
                  name: name,
                  amount: amount,
                  menu: [(costShowLabel, () => setCostHidden(key, false))])),
    ];
  }

  /// Where in the design a part that is a choice can be taken out.
  VoidCallback? costDesignLink(String part) => switch (part) {
        'chimney' => chooseChimneys,
        'balcony' => () {
            final doc = history.present;
            final i =
                doc.floors.indexWhere((f) => balconiesOn(doc, f.id).isNotEmpty);
            chooseBalconies(math.max(0, i));
          },
        'roof' || 'attic' => chooseRoof,
        'site' => () => showTab('site'),
        _ => null,
      };

  /// One part of the house: what it comes to as one figure, its materials
  /// with the main one first, the next three and the rest folded, other
  /// ways of building it, and the sums behind the figure for whoever asks.
  /// Without the [head] where the page already says the name and figure.
  List<Widget> partCostRows(CostBreakdown split, PartCost p, Tokens t,
      {bool head = true}) {
    final cur = split.estimate.currency;
    final total = split.estimate.total;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    final hidden = costHidden ?? const <String>{};
    final about = tr3('约', 'шамамен', 'около', 'about',
        ky: 'болжол менен', uz: 'taxminan');
    final have = tr3('已有', 'бар', 'есть', 'have', ky: 'бар', uz: 'bor');
    final spec = history.present.extras.cost;
    bool all(WallMaterial m) => split.owned.contains(m.key);
    bool some(WallMaterial m) => (split.ownedShare[m.key] ?? 0) > 0;
    String amountOf(WallMaterial m) => all(m)
        ? costCash(m.amount.round(), cur)
        : m.awaitingQuote && m.amount <= 0
            ? awaitingQuoteLabel
            : costCash((m.amount * split.buyShare(m.key)).round(), cur);
    String nameOf(WallMaterial m) =>
        '${costMaterialName(m.key)}${m.detail.isEmpty ? '' : ' ${m.detail}'}';
    String markOf(WallMaterial m) {
      final qty = spec.ownedQty[m.key];
      return all(m)
          ? have
          : some(m) && qty != null
              ? '$have ${costQty(qty / 100, m.unit)}'
              : '';
    }

    // What the whole house needs of a product: what "have some" is of.
    double needOf(WallMaterial m) => split.parts
        .expand((x) => x.rows)
        .where((r) => r.key == m.key)
        .fold(0.0, (s, r) => s + r.quantity);
    List<(String, VoidCallback)> menuOf(WallMaterial m, {bool main = false}) {
      return [
        if (!main)
          (costHideLabel, () => setCostHidden('m:${p.part}:${m.key}', true)),
        if (some(m))
          (
            tr3('取消“材料已有”', '«Бар» белгісін алу', 'Снять «уже есть»',
                'Not had after all',
                ky: '«Бар» белгисин алуу', uz: '«Bor» belgisini olib tashlash'),
            () => action('SetCost', {'ownedKey': m.key, 'owned': false})
          )
        else
          (
            tr3('材料已有 (全部)', 'Материал бар (түгел)', 'Материал уже есть (весь)',
                'Already have it (all)',
                ky: 'Материал бар (баары)', uz: 'Material bor (hammasi)'),
            () => action('SetCost', {'ownedKey': m.key, 'owned': true})
          ),
        (
          tr3('已有一部分…', 'Бір бөлігі бар…', 'Есть часть…', 'Have some of it…',
              ky: 'Бир бөлүгү бар…', uz: 'Bir qismi bor…'),
          () => editOwned(m, needOf(m))
        ),
        (
          tr3('改单价…', 'Бағасын өзгерту…', 'Изменить цену…', 'Change the price…',
              ky: 'Баасын өзгөртүү…', uz: 'Narxini oʻzgartirish…'),
          () => editRowPrice(m, cur)
        ),
      ];
    }

    Widget line(WallMaterial m, String key, {bool main = false}) => !head
        ? moneyRow(
            key: ValueKey(key),
            name: nameOf(m),
            about: [
              '$about ${costQty(m.quantity, m.unit)}',
              if (markOf(m).isNotEmpty) markOf(m),
            ].join(' · '),
            amount: amountOf(m),
            source: m.price == null || all(m) ? null : m.source,
            onTap: all(m) ? null : () => editRowPrice(m, cur),
            trailing: costRowMenu(t, key, menuOf(m, main: main)))
        : costLine(t,
            key: ValueKey(key),
            name: nameOf(m),
            note: [
              '$about ${costQty(m.quantity, m.unit)}',
              if (markOf(m).isNotEmpty) markOf(m),
            ].join(' · '),
            below: true,
            amount: amountOf(m),
            strong: main,
            struck: all(m),
            onAmount: all(m) ? null : () => editRowPrice(m, cur),
            menu: menuOf(m, main: main));

    final rows = <Widget>[
      if (head) ...[
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
              width: 12,
              height: 12,
              margin: const EdgeInsets.only(right: 8, bottom: 6),
              decoration: BoxDecoration(
                  color: costColor(p.part),
                  borderRadius: BorderRadius.circular(3))),
          Expanded(
              child: Text(costPartName(p.part),
                  key: const ValueKey('cost-part-title'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 16))),
          Text(costCash(p.budget.round(), cur),
              key: const ValueKey('cost-part-amount'),
              style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 20,
                  fontFeatures: [FontFeature.tabularFigures()])),
          const SizedBox(width: 6),
        ]),
        Text(
            '${tr3('占全屋 {p}%', 'бүкіл үйдің {p}%', '{p}% от всего дома', '{p}% of the whole house', ky: 'бүт үйдүн {p}%', uz: 'butun uyning {p}%').replaceAll('{p}', '${total <= 0 ? 0 : (p.budget / total * 100).round()}')} · ${tr3('材料和人工都算在内', 'материал мен жұмыс кіреді', 'материалы и работа', 'materials and labour', ky: 'материал жана иш кирет', uz: 'material va ish haqi')}',
            style: muted),
        const SizedBox(height: 4),
      ],
    ];
    // Other ways of building this part, each with what it does to the
    // whole budget; a tap stages the change until confirmation.
    final choiceRows = <Widget>[];
    final choices = [
      for (final c in costChoiceList())
        if (c.part == p.part) c
    ];
    for (final g in {for (final c in choices) c.group}) {
      choiceRows
        ..add(const SizedBox(height: 8))
        ..add(Text(
            '${tr3('换一种', 'Басқасы', 'Другой вариант', 'Another', ky: 'Башкасы', uz: 'Boshqasi')} · ${costGroupName(g)}',
            style: muted))
        ..add(const SizedBox(height: 4))
        ..add(Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in choices)
            if (c.group == g)
              GestureDetector(
                onLongPressStart: c.current
                    ? null
                    : (_) {
                        update(() => heldCostChoice = c);
                      },
                onLongPressEnd: (_) {
                  if (identical(heldCostChoice, c))
                    update(() => heldCostChoice = null);
                },
                onLongPressCancel: () {
                  if (identical(heldCostChoice, c))
                    update(() => heldCostChoice = null);
                },
                child: ChoiceChip(
                  key: ValueKey('cost-choice-$g-${c.value.name}'),
                  selected:
                      choices.contains(heldCostChoice ?? pendingCostChoice) &&
                              (heldCostChoice ?? pendingCostChoice)?.group == g
                          ? identical(heldCostChoice ?? pendingCostChoice, c)
                          : c.current,
                  label: Text(c.current
                      ? costChoiceName(c)
                      : '${costChoiceName(c)} ${costSigned(c.delta, cur)}'),
                  onSelected: (value) => update(() {
                    pendingCostChoice = value && !c.current ? c : null;
                  }),
                ),
              ),
        ]))
        ..add(Text(
            tr3(
                '长按预览全屋总价，轻点后确认更换',
                'Үй бағасын көру үшін басып тұрыңыз. Ауыстыру үшін түртіп, растаңыз.',
                'Удерживайте для просмотра суммы. Нажмите и подтвердите замену.',
                'Hold for the house total. Tap and confirm to change.',
                ky: 'Жалпы бааны көрүү үчүн басып туруңуз. Өзгөртүү үчүн тийип, ырастаңыз.',
                uz: 'Jami narx uchun bosib turing. Almashtirish uchun bosing va tasdiqlang.'),
            style: muted))
        ..addAll([
          for (final c in choices)
            if (c.group == g && !c.current)
              ...costCautionRows(g, c.value, t, name: costChoiceName(c)),
          for (final c in choices)
            if (c.group == g && identical(pendingCostChoice, c)) ...[
              trialTotal(c, cur, preview: false),
              FilledButton(
                key: ValueKey('cost-confirm-$g'),
                onPressed: () {
                  if (!costChoiceList().contains(c)) return;
                  clearCostTrial();
                  applyChoice(c);
                },
                child: Text(
                    '${tr3('确认更换', 'Ауыстыру', 'Заменить', 'Apply', ky: 'Алмаштыруу', uz: 'Almashtirish')} · ${costGroupName(g)}'),
              ),
            ],
        ]);
    }

    // On a phone the ways to build the part come before what it takes.
    if (!head) rows.addAll(choiceRows);
    final visible = [
      for (final m in p.rows)
        if (!hidden.contains('m:${p.part}:${m.key}')) m
    ];
    final folded = [
      for (final m in p.rows)
        if (hidden.contains('m:${p.part}:${m.key}')) m
    ];
    // The main material stays first and is never folded away.
    if (p.rows.isNotEmpty && !identical(visible.firstOrNull, p.rows.first)) {
      visible.insert(0, p.rows.first);
      folded.remove(p.rows.first);
    }
    if (visible.isEmpty) {
      rows.add(Text(
          tr3(
              '这部分没有要买的材料。',
              'Бұл бөлікте сатып алатын материал жоқ.',
              'Здесь нет материалов к покупке: считается по расценке.',
              'Nothing to buy here: it is priced as a whole.',
              ky: 'Бул бөлүктө сатып ала турган материал жок.',
              uz: 'Bu qismda xarid qilinadigan material yoʻq.'),
          style: muted));
    }
    for (var i = 0; i < visible.length && i < 4; i++) {
      final m = visible[i];
      rows.add(line(m, i == 0 ? 'cost-main' : 'cost-${m.key}', main: i == 0));
    }
    final rest = visible.skip(4).toList();
    if (rest.isNotEmpty) {
      final open = costMore;
      final sum =
          rest.fold(0.0, (s, m) => s + m.amount * split.buyShare(m.key));
      rows.add(costLine(t,
          key: const ValueKey('cost-other'),
          name:
              '${costMaterialName('other')} (${rest.length}) ${open ? '▾' : '▸'}',
          amount: costCash(sum.round(), cur),
          onTap: () => update(() => costMore = !costMore)));
      if (open) {
        for (final m in rest) {
          rows.add(Padding(
              padding: const EdgeInsets.only(left: 14),
              child: DefaultTextStyle.merge(
                  style: muted, child: line(m, 'cost-${m.key}'))));
        }
      }
    }
    rows.addAll(foldedRows(t, [
      for (final m in folded)
        ('m:${p.part}:${m.key}', nameOf(m), amountOf(m), null)
    ]));

    if (head) rows.addAll(choiceRows);
    // The sums behind the figure: the shopping list's priced products,
    // less what the family has, and the estimate's lines for this part.
    final awaiting = split.awaiting(p);
    rows
      ..add(const SizedBox(height: 4))
      ..add(InkWell(
          key: const ValueKey('cost-how'),
          onTap: () => update(() => costHow = !costHow),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                  '${tr3('这个数怎么算的', 'Бұл сан қалай шықты', 'Как получена сумма', 'How this figure is worked out', ky: 'Бул сан кантип чыкты', uz: 'Bu son qanday chiqdi')} ${costHow ? '▾' : '▸'}',
                  style: muted))));
    if (costHow) {
      rows.add(costLine(t,
          key: const ValueKey('cost-part-budget'),
          name: tr3(
              '预算里的材料和工程',
              'Сметадағы материал мен жұмыс',
              'Материалы и работы по смете',
              'Materials and works in the budget',
              ky: 'Сметадагы материал жана иш',
              uz: 'Smetadagi material va ishlar'),
          amount: costCash(p.materials.round(), cur)));
      if (p.labour > 0) {
        rows.add(costLine(t,
            key: const ValueKey('cost-part-labour'),
            name: tr3('人工', 'Жұмыс ақысы', 'Работа', 'Labour',
                ky: 'Иш акысы', uz: 'Ish haqi'),
            amount: costCash(p.labour.round(), cur)));
      }
      rows.add(costLine(t,
          key: const ValueKey('cost-purchase'),
          name: awaiting > 0
              ? tr3(
                  '其中要买的材料 (已报价部分)',
                  'Оның ішінде сатып алатын материал (бағасы барлары)',
                  'Из них закупка материалов (с ценой)',
                  'Of which materials to buy (priced part)',
                  ky: 'Анын ичинде сатып алуучу материал (баасы барлары)',
                  uz: 'Shundan xarid qilinadigan material (narxi borlari)')
              : tr3('其中要买的材料', 'Оның ішінде сатып алатын материал',
                  'Из них закупка материалов', 'Of which materials to buy',
                  ky: 'Анын ичинде сатып алуучу материал',
                  uz: 'Shundan xarid qilinadigan material'),
          amount: costCash(split.toBuy(p).round(), cur)));
    }
    if (awaiting > 0) {
      rows.add(Text(
          '$awaiting ${tr3('项待报价', 'бағасы жоқ', 'без цены', 'awaiting a quote', ky: 'баасы жок', uz: 'narxsiz')}',
          style: TextStyle(color: t.warn, fontSize: 13)));
    }
    final link = costDesignLink(p.part);
    rows.add(Wrap(spacing: 4, children: [
      if (p.rows.any((m) => m.quantity > 0))
        TextButton.icon(
            key: const ValueKey('cost-quote'),
            onPressed: () => shareCostQuote(split, p),
            icon: const Icon(YIcons.send, size: 16),
            label: Text(tr3(
                '找人报价', 'Баға сұрау', 'Запросить цену', 'Ask for a quote',
                ky: 'Баа суроо', uz: 'Narx soʻrash'))),
      if (link != null)
        TextButton(
            key: const ValueKey('cost-design-link'),
            onPressed: link,
            child: Text(tr3(
                '真的不做这一项？到设计里改',
                'Мүлде салмайсыз ба? Жобада өзгертіңіз',
                'Совсем не делать? Измените в проекте',
                'Not building it at all? Change the design',
                ky: 'Таптакыр курбайсызбы? Долбоордо өзгөртүңүз',
                uz: 'Umuman qurmaysizmi? Loyihada oʻzgartiring'))),
    ]));
    return rows;
  }
}
