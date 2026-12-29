import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The phone's cost page. The house and what it comes to stay at the top;
/// under them the same money split one of two ways, by part or by stage. A
/// line opens its own workings in place: the house above shows that part
/// and the figure becomes its own. What to buy, and where the prices come
/// from, are pages of their own.
extension PhoneCostPart on HouseEditorState {
  static const _figures = [FontFeature.tabularFigures()];

  void openCost(String? what) {
    update(() {
      clearCostTrial();
      costOpen = what;
      costTrail = const [];
      costMore = false;
      costHow = false;
      scenePicked = null;
      if (what != null && what.startsWith('part:')) costLens = 'parts';
    });
    if (costHidden == null) loadCostHidden();
    if (costPlans == null) loadCostPlans();
  }

  String get shoppingTitle =>
      tr3('采购清单', 'Сатып алу тізімі', 'Список покупок', 'Shopping list',
          ky: 'Сатып алуу тизмеси', uz: 'Xarid roʻyxati');

  String get costBasisTitle =>
      tr3('单价和算法', 'Бағалар мен есеп', 'Цены и расчёт', 'Prices and method',
          ky: 'Баалар жана эсеп', uz: 'Narxlar va hisob');

  /// The page opened over the cost page, by name; null on the cost itself.
  String? get costPageTitle =>
      costPageName(costOpen);

  Widget phoneCost() => Stack(children: [
        costSlide(
            page: costPageTitle == null ? 'main' : costOpen!,
            deep: costPageTitle != null,
            child: costPageTitle == null ? costMain() : costPageBody()),
        // Where there is no house to stand on, the change is said over the
        // page's foot.
        if (changeNote != null && (costPageTitle != null || costLens == 'list'))
          PositionedDirectional(
              start: PhoneLayoutPart.sideGap,
              end: PhoneLayoutPart.sideGap,
              bottom: costPageTitle != null
                  ? 16 + safeInsets.bottom
                  : PhoneLayoutPart.dockGap + 56 + 12,
              child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: undoRedo())),
      ]);

  /// What is opened comes in from the right and leaves that way; what it
  /// was opened from gives way to the left and comes back from there.
  Widget costSlide(
          {required String page, required bool deep, required Widget child}) =>
      ClipRect(
          child: AnimatedSwitcher(
              duration: Motion.reduced(context) ? Duration.zero : Motion.enter,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, a) => FadeTransition(
                  opacity: a,
                  child: SlideTransition(
                      position: a.drive(Tween(
                          begin: Offset(
                              child.key == const ValueKey('cost-page-deep')
                                  ? 0.6
                                  : -0.2,
                              0),
                          end: Offset.zero)),
                      child: child)),
              child: KeyedSubtree(
                  key: ValueKey(deep ? 'cost-page-deep' : 'cost-page-top'),
                  child: KeyedSubtree(key: ValueKey(page), child: child))));

  /// The parts that stand in the model; the rest of the money (finishing,
  /// services, papers) is in no one place of the house.
  static const _unseen = {'finish', 'mep', 'general', 'site', 'other'};

  /// The house is the page: it stands taken apart on a dark table, each
  /// part with its name and what it comes to, and a tap on a part or its
  /// label opens that part in the sheet under it. The bar at the bottom
  /// asks the page one of three things: where the money goes, when it is
  /// paid, what to buy.
  Widget costMain() {
    final t = Tokens.of(context);
    final split = this.costParts();
    final e = split.estimate;
    final steps = [
      for (final s in buildSteps(e))
        if (s.amount > 0) s
    ];
    final open = costOpen ?? '';
    final list = costLens == 'list';
    final part = costLens == 'parts' && open.startsWith('part:')
        ? split.of(open.substring(5))
        : null;
    final step = costLens != 'stage' || steps.isEmpty
        ? null
        : steps.where((s) => s.stage == costStep).firstOrNull ?? steps.first;
    final trial = part != null &&
            heldCostChoice?.part == part.part &&
            costChoiceList().contains(heldCostChoice)
        ? heldCostChoice
        : null;
    final whole = costLens == 'parts' && part == null;
    final up = whole && costUp;
    final apart = whole && costApart && !costUp;
    final still = Motion.reduced(context);
    // The house is seen whole for a moment, then comes apart by itself.
    if (!costEntered && !list) {
      if (still) {
        costEntered = true;
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !costEntered) update(() => costEntered = true);
        });
      }
    }
    return LayoutBuilder(builder: (context, box) {
      final h = box.maxHeight;
      final down = safeInsets.bottom;
      final scale = MediaQuery.textScalerOf(context).scale(1);
      // The bar stands where the plan's and the 3D view's do.
      const rest = PhoneLayoutPart.dockGap;
      const dock = 12 + 56 + rest;
      final sheet = list
          ? h
          : math.min(
              h - 112,
              part != null
                  ? h * 0.64
                  : step != null
                      ? h * 0.56
                      : up
                          ? h * 0.61
                          : 48 +
                              // The figure, what it is for, the four it
                              // is made of and what it leaves out.
                              176 * scale +
                              (houseRoom == null ? 0 : 26 * scale) +
                              // Prices of several sources are each named.
                              (pricesMixed(e) ? 22 * scale : 0) +
                              // Narrow, or the text large: every line of
                              // the head takes two.
                              (box.maxWidth < 380 * scale ? 20 * scale : 0) +
                              (box.maxWidth < 330 * scale ? 84 * scale : 0) +
                              8 +
                              dock);
      final time = still ? Duration.zero : Motion.enter;
      final Widget body = list
          ? shoppingPage()
          : part != null
              ? costHeaded(PageStorageKey('cost-$open'), 16, [
                  Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 16, 6),
                      child: costInsideHead(split, part, null)),
                ], [
                  costMadeOf(part, e.currency),
                  partCalculation(split, part),
                  ...partCostRows(split, part, t, head: false),
                  ...partPlaceRows(part.part),
                ])
              : step != null
                  ? costStepBody(steps, step, split)
                  : costWholeBody(split, up);
      return Stack(clipBehavior: Clip.none, children: [
        if (!list)
          AnimatedPositioned(
              duration: time,
              curve: Curves.easeOutCubic,
              left: 8,
              right: 8,
              top: 0,
              // Tucked under the sheet's round corners.
              height: h - sheet + 28,
              child: ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(28)),
                  child: ColoredBox(
                      color: ScenePainter.skyHologram,
                      child: Stack(children: [
                        Positioned.fill(
                            bottom: 28, child: costModel(split, part, step)),
                        if (trial != null)
                          PositionedDirectional(
                            start: 12, end: 12, bottom: 40,
                            child: IgnorePointer(child: Material(
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                child: trialTotal(trial, e.currency),
                              ),
                            )),
                          ),
                        // What the last change came to, and the way back.
                        if (changeNote != null && trial == null)
                          PositionedDirectional(
                              bottom: 28 + 12,
                              start: 12,
                              end: whole ? 124 : 12,
                              child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: undoRedo())),
                        // By the sheet, where the thumb is.
                        if (whole)
                          PositionedDirectional(
                              bottom: 28 + 12,
                              end: 12,
                              child: costApartButton(apart)),
                        if (whole && !up)
                          PositionedDirectional(
                              top: 12, end: 12, child: heatButton()),
                        if (whole && !up && costHeatOn)
                          PositionedDirectional(
                              top: 12,
                              start: 12,
                              end: 68,
                              child: Align(
                                  alignment: AlignmentDirectional.topStart,
                                  child: heatLegend())),
                      ])))),
        AnimatedPositioned(
            duration: time,
            curve: Curves.easeOutCubic,
            left: 0,
            right: 0,
            top: h - sheet,
            bottom: -down,
            child: Material(
                color: t.panel,
                elevation: list ? 0 : 12,
                shadowColor: Colors.black.withValues(alpha: 0.5),
                borderRadius:
                    BorderRadius.vertical(top: Radius.circular(list ? 0 : 28)),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                    padding: EdgeInsets.only(
                        top: list || whole ? 0 : 16, bottom: dock + down),
                    child: costSlide(
                        page: list
                            ? 'list'
                            : part != null
                                ? open
                                : step != null
                                    ? 'stage'
                                    : 'whole',
                        deep: part != null,
                        child: body)))),
        Positioned(
            left: PhoneLayoutPart.sideGap,
            right: PhoneLayoutPart.sideGap,
            bottom: rest,
            height: 56,
            child: costDock()),
      ]);
    });
  }

  /// The house on its table. Whole, each part in its colour; taken apart,
  /// each with its label; with a part open, that part and the rest faint;
  /// by stage, what stands by the end of it.
  Widget costModel(CostBreakdown split, PartCost? part, BuildStep? step) {
    final trial = heldCostChoice;
    final modelDoc = trial != null &&
            part?.part == trial.part &&
            costChoiceList().contains(trial)
        ? withChoice(history.present, trial.group, trial.value)
        : history.present;
    final apart = costLens == 'parts' && part == null && costApart && !costUp;
    final parts = [
      for (final p in split.parts)
        if (p.budget > 0 && costPartColors.containsKey(p.part)) p
    ]..sort((a, b) => b.budget.compareTo(a.budget));
    // Coloured by money only as a whole: a part open or a stage has its own.
    final heat = costHeatOn && part == null && step == null;
    final label = TextPainter(
        text: TextSpan(text: _apartLabel(costApart), style: _apartStyle),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: TextDirection.ltr,
        maxLines: 1)
      ..layout();
    // As wide as its padding, its icon and its word.
    final apartWidth = math.max(112.0, label.width + 54);
    label.dispose();
    return LayoutBuilder(
        builder: (context, box) => SceneView(
            key: const Key('cost-model'),
            doc: modelDoc,
            derived: derived,
            roomName: displayRoomName,
            settings: const SceneSettings(
                hour: 11,
                site: false,
                furniture: false,
                foundation: true,
                hologram: true),
            walk: false,
            // What the assistant just changed, while no part is open.
            selected: part == null && step == null ? scenePicked : null,
            cost: CostLook(
                render: apart ? CostRender.exploded : CostRender.solid,
                lift: apart && costEntered ? 1 : 0,
                opaque: true,
                colors: heat ? costHeatColors() : null,
                focus: part != null && !_unseen.contains(part.part)
                    ? part.part
                    : null,
                built: step?.parts),
            tags: [
              if (apart && costEntered)
                for (final p in parts)
                  heat ? heatTag(p.part) :
                  SceneTag(p.part, costPartName(p.part), shortCash(p.budget),
                      costPartColors[p.part]!)
            ],
            tagStyle: const SceneTagStyle(
                panel: Color(0xff151B26),
                ink: Color(0xffFFFFFF),
                muted: Color(0xffB8C0CC),
                line: Color(0xff3A4352)),
            // The corner the button stands in.
            tagObstacles: [
              Rect.fromLTWH(box.maxWidth - apartWidth - 12, box.maxHeight - 64,
                  apartWidth + 12, 64),
              Rect.fromLTWH(box.maxWidth - 60, 8, 60, 52),
              if (heat) const Rect.fromLTWH(0, 0, 210, 128),
            ],
            tagEvery: true,
            onPick: costLens == 'parts' ? pickCostPart : null));
  }

  /// A tap on the house: the part under the finger opens, and a tap on
  /// nothing goes back to the whole house.
  void pickCostPart(SourceRef? source) {
    scenePicked = source;
    final part = costFocus;
    final has = part != null && (this.costParts().of(part)?.budget ?? 0) > 0;
    if (!has && costOpen == null) {
      scenePicked = null;
      return;
    }
    Haptic.tick();
    if (has && openTappedWall(source, part)) return;
    openCost(has ? 'part:$part' : null);
  }

  String _apartLabel(bool apart) => apart
      ? tr3('合上', 'Жинау', 'Собрать', 'Put back', ky: 'Жыйноо', uz: 'Yigʻish')
      : tr3('拆开', 'Бөлшектеу', 'Разобрать', 'Take apart',
          ky: 'Ажыратуу', uz: 'Ajratish');

  static const _apartStyle = TextStyle(
      fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white);

  /// Takes the house apart and puts it back. Apart, it needs the room the
  /// pulled-up sheet takes, so the sheet goes down for it.
  Widget costApartButton(bool apart) => Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
          key: const Key('cost-apart'),
          onTap: () {
            Haptic.tick();
            update(() {
              costApart = !apart;
              costUp = false;
            });
          },
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12, end: 16),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(YIcons.layers, size: 18, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(_apartLabel(apart), style: _apartStyle),
                  ])))));

  /// The whole house: its figure, and, with the sheet pulled up, its
  /// parts. A pull or a tap on the handle moves the sheet between the two.
  Widget costWholeBody(CostBreakdown split, bool up) {
    final t = Tokens.of(context);
    final parts = [
      for (final p in split.parts)
        if (p.budget > 0) p
    ]..sort((a, b) => b.budget.compareTo(a.budget));
    void pull(bool to) {
      if (costUp == to) return;
      Haptic.tick();
      update(() => costUp = to);
    }

    // Where the head has to scroll with the rows, a pull on it scrolls;
    // the handle alone moves the sheet.
    Widget head(bool tight) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragUpdate: tight
            ? null
            : (d) {
                if (d.delta.dy.abs() > 1) pull(d.delta.dy < 0);
              },
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
              button: true,
              label: up
                  ? tr3('收起', 'Жию', 'Свернуть', 'Lower',
                      ky: 'Жыйноо', uz: 'Yigʻish')
                  : tr3('每一块多少钱', 'Әр бөлік қанша',
                      'Сколько стоит каждая часть', 'What each part costs',
                      ky: 'Ар бир бөлүк канча', uz: 'Har bir qism qancha'),
              excludeSemantics: true,
              child: GestureDetector(
                  key: const Key('cost-grab'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => pull(!up),
                  child: SizedBox(
                      height: 44,
                      child: Center(
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(up ? YIcons.chevronDown : YIcons.chevronUp,
                            color: t.muted),
                        Flexible(
                            child: Text(
                                up
                                    ? tr3('收起明细', 'Жинау', 'Свернуть', 'Hide breakdown',
                                        ky: 'Жыйноо', uz: 'Yigʻish')
                                    : tr3('查看构件明细', 'Бөліктерді көру',
                                        'По конструкциям', 'See cost by part',
                                        ky: 'Бөлүктөрдү көрүү', uz: 'Qismlar narxi'),
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: t.ink, fontSize: 14))),
                      ]))))),
          Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: costHead(split.estimate,
                  chosen: !up, choose: () => pull(true))),
        ]));
    // Down, the sheet is as tall as its head; where the screen is too
    // short for that it scrolls, and nothing is cut.
    if (!up) {
      return SingleChildScrollView(
          key: const Key('cost-overview'),
          physics: const ClampingScrollPhysics(),
          child: head(false));
    }
    return LayoutBuilder(
        key: const Key('cost-overview'),
        builder: (context, c) => costHeaded(
            const PageStorageKey('cost-whole'),
            16,
            [head(_tight(context, c)), const SizedBox(height: 4)],
            [
              costScopeRows(split.estimate),
              // Then the parts, so pulling the sheet up shows them; how
              // the total is made up follows.
              Column(children: splitRows([
              for (final p in parts)
                (
                  'part:${p.part}',
                  costPartName(p.part),
                  p.budget,
                  costPartColors[p.part] ?? costShell
                ),
              // The reserve on top, so the rows add up to the total.
              if (split.estimate.contingency > 0)
                (
                  'basis:reserve',
                  '${tr3('预备费', 'Күтпеген шығын резерві', 'Резерв на непредвиденное', 'Contingency', ky: 'Күтүлбөгөн чыгымдар', uz: 'Kutilmagan xarajatlar')} ${split.estimate.contingencyPct}%',
                  split.estimate.contingency,
                  Tokens.of(context).line
                ),
              ])),
              costSummary(split.estimate, toBuy: split.purchase),
            ]));
  }

  /// How far the house is built for this sum, and who does the work.
  Widget costScopeRows(CostEstimate e, {bool fill = true}) {
    final rows = [
      Seg<CostScope>(
          key: const Key('cost-scope'),
          fill: fill,
          label: tr3('造到哪一步', 'Қай кезеңге дейін', 'До какой готовности',
              'How far to build',
              ky: 'Кайсы баскычка чейин', uz: 'Qaysi bosqichgacha'),
          value: history.present.extras.cost.details.scope,
          notes: fill ? scopeTotals(e) : null,
          items: [
            (
              CostScope.shell,
              tr3('主体', 'Қорап', 'Коробка', 'Shell',
                  ky: 'Коробка', uz: 'Korobka')
            ),
            (
              CostScope.rough,
              tr3('毛坯', 'Әрлеусіз', 'Без отделки', 'Unfinished',
                  ky: 'Жасалгасыз', uz: 'Pardozsiz')
            ),
            (
              CostScope.simple,
              tr3('简装', 'Әрленген', 'С отделкой', 'Finished',
                  ky: 'Жасалгаланган', uz: 'Pardozlangan')
            ),
          ],
          onChanged: (v) {
            if (v != history.present.extras.cost.details.scope) {
              patchCost({'scope': v.name});
            }
          }),
      Seg<bool?>(
          key: const Key('cost-who'),
          fill: fill,
          label: tr3('谁来干', 'Кім салады', 'Кто строит', 'Who builds',
              ky: 'Ким курат', uz: 'Kim quradi'),
          value: e.allSelf,
          notes: fill ? whoTotals(e) : null,
          items: [
            (
              false,
              tr3('请人', 'Жалдаймыз', 'Нанимаем', 'Hired',
                  ky: 'Жалдайбыз', uz: 'Yollaymiz')
            ),
            (
              true,
              tr3('自家干', 'Өзіміз', 'Сами', 'Ourselves',
                  ky: 'Өзүбүз', uz: 'Oʻzimiz')
            ),
          ],
          onChanged: (v) {
            if (v != e.allSelf) action('SetCost', {'selfAll': v});
          }),
    ];
    return fill
        ? Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(spacing: 8, children: rows))
        : Wrap(spacing: 12, runSpacing: 8, children: rows);
  }

  /// Whether a sheet this tall is too short for its head to stay put.
  static bool _tight(BuildContext context, BoxConstraints c) =>
      c.maxHeight < 300 * MediaQuery.textScalerOf(context).scale(1);

  /// A head that stays and rows that scroll under it; on a screen too
  /// short for the head to stay, it scrolls with them.
  Widget costHeaded(
      Key rowsKey, double inset, List<Widget> head, List<Widget> rows,
      {Key? key}) {
    return LayoutBuilder(
        key: key,
        builder: (context, c) {
          final short = _tight(context, c);
          final list = ListView(
              key: rowsKey,
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                if (short) ...head,
                for (final r in rows)
                  Padding(
                      padding: EdgeInsets.symmetric(horizontal: inset),
                      child: r),
              ]);
          return short
              ? list
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [...head, Expanded(child: list)]);
        });
  }

  Widget costSummary(CostEstimate e, {required double toBuy}) {
    final t = Tokens.of(context);
    final allowance = e.lines.where((l) => l.estimated)
        .fold(0.0, (sum, l) => sum + l.total + e.lineLabour(l));
    Widget entry(String label, double amount) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(color: t.muted))),
          Text(costCash(amount.round(), e.currency),
              style: TextStyle(color: t.ink, fontFeatures: _figures)),
        ]));
    // The four things the total is made of stand in the head. Here is only
    // what they do not say: what the family already has, and what was not
    // measured from the plan.
    final list = costMakeup(e).materials;
    return Column(key: const Key('cost-reconciliation'), children: [
      if (toBuy > 0 && (toBuy - list).abs() >= 1)
        entry(tr3('其中要买的材料', 'Соның ішінде сатып алатын материал',
            'Из них закупка материалов', 'Of which materials to buy',
            ky: 'Анын ичинде сатып алуучу материал',
            uz: 'Shundan xarid qilinadigan material'), toBuy),
      if (allowance > 0)
        entry(tr3('其中用量暂估', 'Соның ішінде болжамды көлем',
            'Из них по оценке объёма', 'Of which estimated quantities',
            ky: 'Анын ичинде болжолдуу көлөм', uz: 'Shundan taxminiy hajm'), allowance),
      factRow(heatTitle, '',
          key: const Key('cost-open-heat'),
          onTap: () => openCostPage('heat')),
      factRow(gapsTitle, '',
          key: const Key('cost-check-prices'),
          onTap: () => openCostPage('gaps')),
      ...budgetRows(),
      factRow(siteTitle, '',
          key: const Key('cost-open-site'), onTap: () => openCostPage('site')),
      const SizedBox(height: 12),
    ]);
  }

  Widget trialTotal(CostChoice choice, Currency currency, {bool preview = true}) => Semantics(
      liveRegion: true,
      child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
              '${costChoiceName(choice)} · ${tr3('全屋', 'Үй', 'Весь дом', 'House', ky: 'Үй', uz: 'Uy')} '
              '${costCash(choice.houseTotal.round(), currency)}'
              '  (${costSigned(choice.delta, currency)})',
              key: Key(preview ? 'cost-preview-house' : 'cost-pending-house'),
              style: TextStyle(
                  color: Tokens.of(context).ink,
                  fontWeight: FontWeight.w600,
                  fontFeatures: _figures))));

  Widget partCalculation(CostBreakdown split, PartCost part) {
    final e = split.estimate;
    final cur = e.currency;
    final spec = history.present.extras.cost;
    final lines = [...part.lines]
      ..sort((a, b) => (b.total + e.lineLabour(b))
          .compareTo(a.total + e.lineLabour(a)));
    final t = Tokens.of(context);
    String cash(num value) => costCash(value.round(), cur);
    final labourName = tr3('人工', 'Еңбек', 'Работа', 'Labour',
        ky: 'Эмгек', uz: 'Mehnat');
    final included = tr3('单价已含人工', 'Жұмыс бағаға кіреді',
        'Работа включена', 'Labour included',
        ky: 'Иш баага кирет', uz: 'Ish narxga kiradi');
    final approx = tr3('暂估用量', 'Шамамен', 'Объём оценён',
        'Estimated quantity', ky: 'Болжолдуу', uz: 'Taxminiy');
    Widget calculation(CostLine l) {
      final work = e.lineLabour(l);
      final own = !l.custom && spec.prices.containsKey(l.key);
      final date = l.quote?.date ?? '';
      final source = l.quote?.source ?? '';
      final chargeable = l.labourBase ?? l.total;
      final count = l.labourQuantity ?? l.quantity;
      final details = [
        if (l.estimated) approx,
        if (l.labourQuantity != null)
          tr3('部分含人工', 'Жұмыс ішінара кіреді', 'Часть работ включена',
              'Some labour included', ky: 'Иш жарым-жартылай кирет', uz: 'Ish qisman kiritilgan'),
        costSourceName(l.source),
        if (l.recipe) costSourceName(l.source, recipe: true),
        if (source.isNotEmpty && source != 'snapshot' && !l.recipe) source,
        if (date.isNotEmpty) date,
        if (l.service && !serviceLines.contains(l.key)) included,
      ];
      final sum = [
        if ((l.quantity * 1000).round() / 1000 * l.price != l.total)
          '≈',
        '${dec(l.quantity.toStringAsFixed(3))} ${unitName(l.unit)} × ${cash(l.price)}',
        '→ ${cash(l.total)}',
      ].join(' ');
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        moneyRow(
            key: ValueKey('part-line-${l.key}'),
            name: l.name ?? costLineName(l.key),
            about: details.join(' · '),
            amount: cash(l.total + work),
            sum: sum,
            source: l.source,
            onTap: l.custom || l.key == 'contract'
                ? null
                : () => editPrice(l, cur)),
        if (work > 0)
          Text(l.labourByShare
              ? '$labourName  ${cash(chargeable)} × ${e.labourPct}% → ${cash(work)}'
              : '$labourName  ${_quantity(count)} × ${cash(l.labourRate)} → ${cash(work)}',
              style: TextStyle(color: t.muted, fontSize: 13)),
        if (own && !serviceLines.contains(l.key))
          SwitchListTile.adaptive(
              key: ValueKey('installed-${l.key}'),
              contentPadding: EdgeInsets.zero,
              title: Text(included),
              value: spec.installedPrices.contains(l.key),
              onChanged: (v) => action('SetCost', {
                    'priceKey': l.key,
                    'price': l.price,
                    'includesLabour': v,
                  })),
        if (!l.custom && l.key != 'contract')
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                  key: ValueKey('skip-${l.key}'),
                  style:
                      TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: () => patchCost({
                        'skipped': [...spec.details.skipped, l.key]
                      }),
                  child: Text(tr3('这栋房子不需要', 'Бұл үйге керек емес',
                      'Этому дому не нужно', 'This house does not need it',
                      ky: 'Бул үйгө керек эмес', uz: 'Bu uyga kerak emas')))),
      ]);
    }

    return ExpansionTile(
        key: PageStorageKey('part-calculation-${part.part}'),
        tilePadding: EdgeInsets.zero,
        title: Text(tr3('怎么算的？', 'Қалай есептелді?', 'Как рассчитано?',
            'How is this calculated?', ky: 'Кантип эсептелди?', uz: 'Qanday hisoblandi?')),
        subtitle: Text(cash(part.budget), style: TextStyle(color: t.ink)),
        children: [
          ..._divided([for (final l in lines) calculation(l)]),
        ]);
  }

  /// What a part's money is made of: its materials and the hands.
  Widget costMadeOf(PartCost p, Currency cur) {
    final t = Tokens.of(context);
    final small =
        TextStyle(fontSize: 13, color: t.muted, fontFeatures: _figures);
    final colour = costPartColors[p.part] ?? costShell;
    if (p.budget <= 0) return const SizedBox.shrink();
    return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                  height: 6,
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                            flex: math.max(
                                1, (p.materials / p.budget * 1000).round()),
                            child: ColoredBox(color: colour)),
                        if (p.labour > 0) ...[
                          const SizedBox(width: 2),
                          Expanded(
                              flex: math.max(
                                  1, (p.labour / p.budget * 1000).round()),
                              child: ColoredBox(color: t.ink)),
                        ],
                      ]))),
          const SizedBox(height: 6),
          // Two short lines side by side, one under the other where the
          // words or the text are too large for that.
          Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
            Text(
                '${tr3('材料与服务', 'Материалдар мен қызметтер', 'Материалы и услуги', 'Materials and services', ky: 'Материал жана кызмат', uz: 'Material va xizmat')} ${costCash(p.materials.round(), cur)}',
                key: const Key('cost-part-materials'),
                style: small),
            if (p.labour > 0)
              Text(
                  '${tr3('另计人工', 'Қосымша еңбек', 'Работа отдельно', 'Additional labour', ky: 'Кошумча эмгек', uz: 'Qoʻshimcha ish')} ${costCash(p.labour.round(), cur)}',
                  key: const Key('cost-part-labour'),
                  style: small),
          ]),
        ]));
  }

  /// The building, a step at a time: the steps to tap through, the one
  /// looked at with what it comes to and what the house has cost by then,
  /// and its works under them.
  Widget costStepBody(
      List<BuildStep> steps, BuildStep step, CostBreakdown split) {
    final t = Tokens.of(context);
    final at = steps.indexOf(step);
    final buy = [
      for (final s in stageCosts[step.stage] ?? const <String>[])
        if ((split.stages[s] ?? const []).isNotEmpty) s
    ];
    void to(int i) {
      costPlay?.cancel();
      if (i < 0 || i >= steps.length || i == at) return;
      Haptic.tick();
      update(() => costStep = steps[i].stage);
    }

    Widget turn(String key, String tip, IconData icon, int i) => IconButton(
        key: Key(key),
        tooltip: tip,
        onPressed: i < 0 || i >= steps.length ? null : () => to(i),
        icon: Icon(icon, size: 22));
    return costHeaded(PageStorageKey('cost-stage-rows-${step.stage}'), 20, [
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: costStepper(steps, at, to)),
      Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 2),
          child: Row(children: [
            turn(
                'cost-stage-prev',
                tr3('上一步', 'Алдыңғы кезең', 'Предыдущий этап', 'Step before',
                    ky: 'Мурунку этап', uz: 'Oldingi bosqich'),
                YIcons.chevronLeft,
                at - 1),
            Expanded(child: costInsideHead(split, null, step, back: false)),
            turn(
                'cost-stage-next',
                tr3('下一步', 'Келесі кезең', 'Следующий этап', 'Next step',
                    ky: 'Кийинки этап', uz: 'Keyingi bosqich'),
                YIcons.chevronRight,
                at + 1),
          ])),
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
              tr3(
                  '盖到这一步累计 ${shortCash(step.due)}',
                  'Осы кезеңге дейін барлығы ${shortCash(step.due)}',
                  'К концу этапа всего ${shortCash(step.due)}',
                  '${shortCash(step.due)} spent by the end of it',
                  ky: 'Ушул этапка чейин баары ${shortCash(step.due)}',
                  uz: 'Shu bosqichgacha jami ${shortCash(step.due)}'),
              key: const Key('cost-stage-due'),
              style: TextStyle(
                  fontSize: 14, color: t.muted, fontFeatures: _figures))),
    ], [
      // What the stage is made of; its materials are the list narrowed
      // to it, a tap away.
      costMadeUp(costMakeup(split.estimate, stageCosts[step.stage] ?? const []),
          split.estimate,
          key: const Key('cost-stage-buy'),
          small: true,
          onTap: buy.isEmpty
              ? null
              : () => update(() {
                    shoppingStage = buy.first;
                    costLens = 'list';
                  })),
      ...stageRows(steps, step),
    ]);
  }

  /// The steps as one slider: a knob on the step looked at, to drag or to
  /// put down anywhere, and under each step its name, or its number where
  /// the names are too long to stand side by side.
  Widget costStepper(List<BuildStep> steps, int at, void Function(int) to) {
    final t = Tokens.of(context);
    final n = steps.length;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3);
    return LayoutBuilder(builder: (context, c) {
      final col = c.maxWidth / n;
      final rtl = Directionality.of(context) == TextDirection.rtl;
      int under(double x) {
        final i = (x / col).floor().clamp(0, n - 1);
        return rtl ? n - 1 - i : i;
      }

      TextStyle style(bool on) => TextStyle(
          fontSize: 12,
          height: 1.2,
          color: on ? t.ink : t.muted,
          fontWeight: on ? FontWeight.w700 : FontWeight.w400,
          fontFeatures: _figures);
      final names = [for (final s in steps) costStageShort(s.stage)];
      // Measured in the font the names are drawn in.
      final drawn = DefaultTextStyle.of(context).style.merge(style(true));
      final widest = names.fold(0.0, (most, name) {
        final p = TextPainter(
            text: TextSpan(text: name, style: drawn),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1)
          ..layout();
        final w = p.width;
        p.dispose();
        return math.max(most, w);
      });
      // Side by side where they fit; else every other name a row lower,
      // each with the room of two steps; numbers only where even that is
      // too narrow.
      final fits = widest <= col - 4;
      final stepped = !fits && widest <= 2 * col - 10;
      final line = scaler.scale(12) * 1.2 + 4;
      return Column(mainAxisSize: MainAxisSize.min, children: [
        Semantics(
            slider: true,
            value: this.costStageName(steps[at].stage),
            increasedValue:
                at + 1 < n ? this.costStageName(steps[at + 1].stage) : null,
            decreasedValue:
                at > 0 ? this.costStageName(steps[at - 1].stage) : null,
            onIncrease: at + 1 < n ? () => to(at + 1) : null,
            onDecrease: at > 0 ? () => to(at - 1) : null,
            child: GestureDetector(
                key: const Key('cost-stage-track'),
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => to(under(d.localPosition.dx)),
                onHorizontalDragStart: (d) => to(under(d.localPosition.dx)),
                onHorizontalDragUpdate: (d) => to(under(d.localPosition.dx)),
                child: SizedBox(
                    height: 44,
                    child: Stack(children: [
                      Positioned.fill(
                          child: Row(children: [
                        for (var i = 0; i < n; i++)
                          Expanded(
                              child: AnimatedContainer(
                                  duration: Motion.fast,
                                  height: 8,
                                  margin:
                                      const EdgeInsets.symmetric(horizontal: 1),
                                  decoration: BoxDecoration(
                                      color: i <= at ? t.accent : t.line,
                                      borderRadius: BorderRadius.circular(4)))),
                      ])),
                      AnimatedPositionedDirectional(
                          duration: Motion.reduced(context)
                              ? Duration.zero
                              : Motion.fast,
                          curve: Curves.easeOutCubic,
                          start: col * (at + 0.5) - 14,
                          top: 8,
                          width: 28,
                          height: 28,
                          child: const DecoratedBox(
                              key: Key('cost-stage-knob'),
                              decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                        color: Color(0x59000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 1)),
                                    BoxShadow(
                                        color: Color(0x14000000),
                                        spreadRadius: 1),
                                  ]))),
                    ])))),
        Row(children: [
          for (final (i, s) in steps.indexed)
            Expanded(
                child: Semantics(
                    button: true,
                    selected: i == at,
                    label: this.costStageName(s.stage),
                    excludeSemantics: true,
                    child: GestureDetector(
                        key: ValueKey('cost-stage-${s.stage}'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => to(i),
                        child: stepped
                            ? SizedBox(
                                height: math.max(40, 2 * line),
                                child: Align(
                                    alignment: i.isEven
                                        ? Alignment.topCenter
                                        : Alignment.bottomCenter,
                                    child: SizedBox(
                                        height: line,
                                        child: OverflowBox(
                                            minWidth: 0,
                                            maxWidth: 2 * col - 10,
                                            // The first and the last keep
                                            // to the track's ends.
                                            alignment: i == 0
                                                ? AlignmentDirectional
                                                    .centerStart
                                                : i == n - 1
                                                    ? AlignmentDirectional
                                                        .centerEnd
                                                    : Alignment.center,
                                            child: Text(names[i],
                                                maxLines: 1,
                                                softWrap: false,
                                                textScaler: scaler,
                                                style: style(i == at))))))
                            : ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 28),
                                child: Center(
                                    child: Text(fits ? names[i] : '${i + 1}',
                                        maxLines: 1,
                                        softWrap: false,
                                        textScaler: scaler,
                                        style: style(i == at))))))),
        ]),
      ]);
    });
  }

  /// The first time the stages are asked for, the house is built once
  /// before the eyes, the knob going with it; then it rests on the first
  /// step that leaves something standing.
  void playCostSteps() {
    if (costPlayed) return;
    costPlayed = true;
    final steps = [
      for (final s in buildSteps(this.costParts().estimate))
        if (s.amount > 0) s
    ];
    if (steps.length < 3 || Motion.reduced(context)) return;
    var i = 0;
    costStep = steps.first.stage;
    costPlay?.cancel();
    costPlay = Timer.periodic(const Duration(milliseconds: 420), (timer) {
      if (!mounted || costLens != 'stage') return timer.cancel();
      i++;
      if (i == steps.length) timer.cancel();
      update(() => costStep = steps[i == steps.length ? 1 : i].stage);
    });
  }

  /// The three things the page is asked, and the assistant beside them.
  Widget costDock() {
    final t = Tokens.of(context);
    const lenses = ['parts', 'stage', 'list'];
    final names = [
      tr3('构件', 'Бөліктер', 'Части', 'Parts', ky: 'Бөлүктөр', uz: 'Qismlar'),
      tr3('施工', 'Құрылыс', 'Стройка', 'Build', ky: 'Курулуш', uz: 'Qurilish'),
      tr3('清单', 'Тізім', 'Список', 'List', ky: 'Тизме', uz: 'Roʻyxat'),
    ];
    const icons = [YIcons.cube, YIcons.tools, YIcons.list];
    return Row(children: [
      Expanded(
          child: Material(
              color: softFill(t),
              shape: const StadiumBorder(),
              child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: LayoutBuilder(builder: (context, c) {
                    final w = c.maxWidth / lenses.length;
                    return ThumbRow(
                        selected: lenses.indexOf(costLens),
                        color: t.panel,
                        radius: 999,
                        shadow:
                            Colors.black.withValues(alpha: t.dark ? 0.3 : 0.08),
                        children: [
                          for (final (i, lens) in lenses.indexed)
                            Semantics(
                                button: true,
                                selected: costLens == lens,
                                label: names[i],
                                excludeSemantics: true,
                                child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                        key: ValueKey('cost-lens-$lens'),
                                        customBorder: const StadiumBorder(),
                                        // A tap on the one already
                                        // open is back at its start.
                                        onTap: () {
                                          final again = costLens == lens;
                                          Haptic.tick();
                                          costPlay?.cancel();
                                          update(() {
                                            clearCostTrial();
                                            costLens = lens;
                                            costOpen = null;
                                            scenePicked = null;
                                            if (!again) return;
                                            costUp = false;
                                            if (lens == 'stage') {
                                              costStep = null;
                                            }
                                            if (lens == 'list') {
                                              shoppingStage = null;
                                            }
                                          });
                                          if (lens == 'stage' && !again) {
                                            playCostSteps();
                                          }
                                        },
                                        child: SizedBox(
                                            width: w,
                                            height: 48,
                                            child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(icons[i],
                                                      size: 18,
                                                      color: costLens == lens
                                                          ? t.ink
                                                          : t.muted),
                                                  const SizedBox(width: 6),
                                                  Flexible(
                                                      child: Text(names[i],
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          textScaler: MediaQuery
                                                                  .textScalerOf(
                                                                      context)
                                                              .clamp(
                                                                  maxScaleFactor:
                                                                      1.2),
                                                          style: TextStyle(
                                                              fontSize: 15,
                                                              height: 1.2,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                              color: costLens ==
                                                                      lens
                                                                  ? t.ink
                                                                  : t.muted))),
                                                ]))))),
                        ]);
                  })))),
      // A gap away when the assistant shows, as beside every bar.
      ValueListenableBuilder<int>(
          valueListenable: VoiceSlot.revision,
          builder: (context, _, slot) => Padding(
              padding: EdgeInsetsDirectional.only(
                  start: VoiceSlot.wanted() ? 12 : 0),
              child: slot),
          child: const VoiceSlot(size: 52, beside: true)),
    ]);
  }

  /// The whole house: what the figure is for, the figure, the four things
  /// it is made of, what it leaves out, and whose prices it stands on.
  /// [chosen] is false while the choices themselves are in sight under it.
  Widget costHead(CostEstimate e, {bool chosen = true, VoidCallback? choose}) {
    final t = Tokens.of(context);
    final small = TextStyle(fontSize: 13, color: t.muted, fontFeatures: _figures);
    // One thing to do at a time, so the sheet at rest is not cut: prices
    // that did not load, then materials without a price, then whose
    // prices these are.
    final Widget status = priceBookOld
        ? InkWell(
            key: const Key('cost-prices-old'),
            onTap: retryPrices,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: Align(
                    widthFactor: 1,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                        priceBook == null
                            ? tr3('没连上地区价格，点此重试', 'Аймақ бағасы жүктелмеді, қайталау', 'Цены региона не загрузились, повторить', 'Regional prices did not load. Try again', ky: 'Аймак баасы жүктөлгөн жок, кайталоо', uz: 'Hudud narxi yuklanmadi, qaytarish')
                            : tr3('地区价格是上次存的，点此更新', 'Аймақ бағасы бұрынғы, жаңарту', 'Цены региона с прошлого раза, обновить', 'Regional prices are from last time. Update', ky: 'Аймак баасы мурунку, жаңыртуу', uz: 'Hudud narxi avvalgi, yangilash'),
                        style: TextStyle(fontSize: 13, color: t.warnText)))))
        : e.missing.isNotEmpty
            ? InkWell(
                key: const Key('cost-gaps'),
                onTap: () => openCostPage('gaps'),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 32),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(
                          child: Text(
                              tr3('另有 ${e.missing.length} 种材料没有价格', 'Бағасы жоқ материалдар — ${e.missing.length}', 'Материалов без цены — ${e.missing.length}', 'Materials without a price · ${e.missing.length}', ky: 'Баасы жок материалдар — ${e.missing.length}', uz: 'Narxsiz materiallar · ${e.missing.length}'),
                              style: TextStyle(
                                  fontSize: 13, color: t.warnText))),
                      Icon(YIcons.chevronRight, size: 16, color: t.warnText),
                    ])))
            : sourceLine(e);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
        // Smaller rather than broken between the figure and its millions.
        FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(costChipText,
                key: const Key('cost-total'),
                style: TextStyle(
                    fontSize: 32,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    color: t.ink,
                    fontFeatures: _figures))),
        Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
                // With something unpriced it is only part of the house.
                e.missing.isEmpty
                    ? '${shortCash(e.perArea)} / $unitM2'
                    : tr3('已计价部分', 'Бағаланған бөлігі', 'Посчитанная часть',
                        'Priced so far',
                        ky: 'Бааланган бөлүгү', uz: 'Narxlangan qismi'),
                key: const Key('cost-total-is'),
                style: TextStyle(
                    fontSize: 14, color: t.muted, fontFeatures: _figures))),
        // How far the figure may be off, said with it.
        if (e.missing.isEmpty && e.high > e.low)
          Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                  '${tr3('建成', 'Құрылысы', 'Стройка', 'To build', ky: 'Куруу', uz: 'Qurish')} ${shortCash(e.low)} – ${shortCash(e.high)}',
                  key: const Key('cost-range'),
                  style: small)),
      ]),
      Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            if (chosen)
              // What the figure is for; a tap shows the other choices,
              // each with what it comes to.
              Semantics(
                  button: true,
                  child: InkWell(
                      key: const Key('cost-for'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: choose,
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 36),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Flexible(
                                child: Text(costForText(e),
                                    style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: t.ink))),
                            Icon(YIcons.chevronDown, size: 18, color: t.muted),
                          ])))),
            status,
          ]),
      if (houseRoom case final room?)
        Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(roomText(room),
                key: const Key('cost-room'),
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: room.over ? t.warnText : t.ok,
                    fontFeatures: _figures))),
      // Pulled up, the sheet is the parts and the choices; what the figure
      // is made of stays with the sheet at rest.
      if (chosen) ...[
        costMadeUp(costMakeup(e), e,
            key: const Key('cost-basis'), onTap: () => openCost('basis')),
        Text(costLeftOutText(), key: const Key('cost-left-out'), style: small),
      ],
    ]);
  }

  /// A part or a stage: back to the whole, its name and its figure.
  Widget costInsideHead(CostBreakdown split, PartCost? part, BuildStep? step,
      {bool back = true}) {
    final t = Tokens.of(context);
    final e = split.estimate;
    final amount = part?.budget ?? step!.amount;
    return Row(children: [
      if (back)
        IconButton(
            key: const Key('cost-inside-back'),
            tooltip: tr3('整栋房子', 'Бүкіл үй', 'Весь дом', 'Whole house',
                ky: 'Бүт үй', uz: 'Butun uy'),
            onPressed: () => openCost(null),
            icon: const Icon(YIcons.chevronLeft, size: 22)),
      if (part != null)
        Container(
            width: 12,
            height: 12,
            margin: const EdgeInsetsDirectional.only(end: 8),
            decoration: BoxDecoration(
                color: costPartColors[part.part] ?? costShell,
                borderRadius: BorderRadius.circular(4))),
      Expanded(
          child: Text(
              part != null
                  ? costPartName(part.part)
                  : this.costStageName(step!.stage),
              key: const Key('cost-inside-name'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w700, color: t.ink))),
      const SizedBox(width: 8),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('≈ ${costShort(amount.round(), e.currency)}',
                    key: const Key('cost-inside-amount'),
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: t.ink,
                        fontFeatures: _figures)))),
        if (e.total > 0)
          Text('${(amount / e.total * 100).round()}%',
              style: TextStyle(
                  fontSize: 13, color: t.muted, fontFeatures: _figures)),
      ]),
    ]);
  }

  /// One bar, and under it one line for each piece of it.
  List<Widget> splitRows(List<(String, String, double, Color?)> pieces) {
    final t = Tokens.of(context);
    final sum = pieces.fold(0.0, (s, p) => s + p.$3);
    // Stages have no colours of their own: they darken as the house grows.
    Color colour(int i) =>
        pieces[i].$4 ??
        Color.lerp(t.line, t.ink, 0.15 + 0.75 * i / pieces.length)!;
    return [
      ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
              height: 10,
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, p) in pieces.indexed) ...[
                      if (i > 0) const SizedBox(width: 2),
                      Expanded(
                          flex: math.max(1, (p.$3 / sum * 1000).round()),
                          child: ColoredBox(color: colour(i))),
                    ]
                  ]))),
      const SizedBox(height: 6),
      for (final (i, p) in pieces.indexed) ...[
        if (i > 0) Divider(height: 1, color: t.line),
        InkWell(
            key: ValueKey('cost-${p.$1.replaceFirst(':', '-')}'),
            onTap: () => openCost(p.$1.startsWith('basis') ? 'basis' : p.$1),
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: Row(children: [
                  Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                          color: colour(i),
                          borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(p.$2,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, color: t.ink))),
                  Text('${(p.$3 / sum * 100).round()}%',
                      style: TextStyle(
                          fontSize: 13,
                          color: t.muted,
                          fontFeatures: _figures)),
                  const SizedBox(width: 14),
                  ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 62),
                      child: Text(shortCash(p.$3),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: t.ink,
                              fontFeatures: _figures))),
                  const SizedBox(width: 4),
                  Icon(YIcons.chevronRight, size: 18, color: t.muted),
                ]))),
      ],
    ];
  }

  /// A thing and its amount, and under them what it is and how the amount
  /// is made: two short lines a long word can wrap in, not four columns.
  Widget moneyRow(
      {Key? key,
      required String name,
      String about = '',
      required String amount,
      String sum = '',
      VoidCallback? onTap,
      PriceSource? source,
      Widget? trailing}) {
    final t = Tokens.of(context);
    final small =
        TextStyle(fontSize: 14, color: t.muted, fontFeatures: _figures);
    final title = Text(name,
        style: TextStyle(
            fontSize: 16, fontWeight: FontWeight.w500, color: t.ink));
    final money = [
      if (source != null)
        Padding(
            padding: const EdgeInsetsDirectional.only(top: 4, end: 6),
            child: priceMark(source)),
      Text(amount,
          style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: t.ink,
              fontFeatures: _figures)),
    ];
    return InkWell(
        key: key,
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    // With large text the amount goes under the name, so
                    // that no word is cut in two.
                    if (MediaQuery.textScalerOf(context).scale(1) > 1.3)
                      Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 12,
                          children: [
                            title,
                            Row(mainAxisSize: MainAxisSize.min, children: money),
                          ])
                    else
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: title),
                            const SizedBox(width: 12),
                            ...money,
                          ]),
                    if (about.isNotEmpty &&
                        (sum.length > 19 || about.length > 30)) ...[
                      const SizedBox(height: 3),
                      Text(about, style: small),
                      Text(sum, style: small),
                    ] else if (about.isNotEmpty || sum.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      LayoutBuilder(
                          builder: (context, c) => Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: Text(about, style: small)),
                                    const SizedBox(width: 12),
                                    ConstrainedBox(
                                        constraints: BoxConstraints(
                                            maxWidth: c.maxWidth *
                                                (about.isEmpty ? 0.9 : 0.62)),
                                        child: Text(sum,
                                            textAlign: TextAlign.end,
                                            style: small)),
                                  ])),
                    ],
                  ])),
              if (trailing != null) trailing,
            ])));
  }

  /// Whose price an amount is made with, as a small mark before it: a
  /// pencil for the user's own, a full diamond for the region's, an empty
  /// ring for the built-in example. Shape, not colour, tells them apart.
  Widget priceMark(PriceSource source) {
    final t = Tokens.of(context);
    return Semantics(
        label: costSourceName(source),
        child: SizedBox(
            key: ValueKey('price-${source.name}'),
            width: 12,
            height: 12,
            child: switch (source) {
              PriceSource.own => Icon(YIcons.edit, size: 12, color: t.ink),
              PriceSource.region => Center(
                  child: Transform.rotate(
                      angle: math.pi / 4,
                      child: SizedBox(
                          width: 7,
                          height: 7,
                          child: ColoredBox(color: t.muted)))),
              PriceSource.example => Center(
                  child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: t.muted, width: 1.5)))),
            }));
  }

  /// The three marks, named.
  Widget priceLegend() {
    final t = Tokens.of(context);
    return Padding(
        key: const Key('price-legend'),
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Wrap(spacing: 16, runSpacing: 6, children: [
          for (final s in const [
            PriceSource.own,
            PriceSource.region,
            PriceSource.example
          ])
            Row(mainAxisSize: MainAxisSize.min, children: [
              ExcludeSemantics(child: priceMark(s)),
              const SizedBox(width: 6),
              Text(costSourceName(s),
                  style: TextStyle(fontSize: 13, color: t.muted)),
            ]),
        ]));
  }

  Widget _heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 2),
      child: Text(text,
          style: TextStyle(fontSize: 14, color: Tokens.of(context).muted)));

  List<Widget> _divided(List<Widget> rows) => [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, color: Tokens.of(context).line),
          r
        ]
      ];

  String _quantity(double v) =>
      dec(v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(v >= 10 ? 1 : 2));

  /// One stage of the building: its works, the hands, and what was paid.
  List<Widget> stageRows(List<BuildStep> steps, BuildStep step) {
    final t = Tokens.of(context);
    final e = estimate;
    final sym = currencySymbol(e.currency);
    final stages = stageCosts[step.stage] ?? const <String>[];
    final lines = [
      for (final l in e.lines)
        if (stages.contains(l.stage) && !l.custom) l
    ];
    final work = [
      for (final l in lines)
        if (!l.service && e.lineLabour(l) > 0) l
    ];
    final self = stages.any(e.selfBuild.contains);
    final made = costMakeup(e, stages);
    final small =
        TextStyle(fontSize: 13, color: t.muted, fontFeatures: _figures);
    // A product of a work, written as the list writes it.
    Widget product(CostLine l, KitShare k) => InkWell(
        key: ValueKey('cost-kit-${l.key}-${k.product.line.id}'),
        onTap: () => openCostPage(buyId(k.product)),
        child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 7, 0, 7),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(productName(k.product),
                        style: TextStyle(fontSize: 14, color: t.ink)),
                    Text(
                        [
                          productSum(k.quantity, k.product),
                          wasteNote(k.product.line.waste),
                        ].where((x) => x.isNotEmpty).join(' · '),
                        style: small),
                  ])),
              const SizedBox(width: 12),
              if (markOf(e, k.product.source) case final s?)
                Padding(
                    padding: const EdgeInsetsDirectional.only(top: 3, end: 6),
                    child: priceMark(s)),
              Text(groupDigits(k.amount),
                  style: TextStyle(
                      fontSize: 14, color: t.ink, fontFeatures: _figures)),
            ])));
    // A work: priced whole, it shows its own sum; made of one product,
    // that product as the list has it; of several, it opens into them.
    Widget workRow(CostLine l) {
      final key = ValueKey('cost-line-${l.key}');
      final name = costLineName(l.key);
      final kit = kitShares(l)..sort((a, b) => b.amount.compareTo(a.amount));
      if (kit.isEmpty) {
        return moneyRow(
            key: key,
            name: name,
            amount: groupDigits(l.total),
            sum:
                '${_quantity(l.quantity)} ${unitName(l.unit)} × ${groupDigits(l.price)} $sym',
            source: markOf(e, l.source),
            onTap:
                l.key == 'contract' ? null : () => editPrice(l, e.currency));
      }
      if (kit.length == 1) {
        final k = kit.single;
        final what = productName(k.product);
        return moneyRow(
            key: key,
            name: name,
            about: [
              if (what != name) what,
              wasteNote(k.product.line.waste),
            ].where((x) => x.isNotEmpty).join(' · '),
            amount: groupDigits(l.total),
            sum: productSum(k.quantity, k.product),
            source: markOf(e, l.source),
            // A work priced from its product's price is changed there.
            onTap: l.recipe
                ? () => openCostPage(buyId(k.product))
                : () => editPrice(l, e.currency));
      }
      final open = stageOpen.contains(l.key);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
            button: true,
            expanded: open,
            child: moneyRow(
                key: key,
                name: name,
                amount: groupDigits(l.total),
                sum: '${_quantity(l.quantity)} ${unitName(l.unit)}',
                source: markOf(e, l.source),
                trailing: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4),
                    child: Icon(open ? YIcons.chevronUp : YIcons.chevronDown,
                        size: 18, color: t.muted)),
                onTap: () {
                  Haptic.tick();
                  update(() =>
                      open ? stageOpen.remove(l.key) : stageOpen.add(l.key));
                })),
        if (open) ...[
          for (final k in kit) product(l, k),
          const SizedBox(height: 6),
        ],
      ]);
    }

    Widget sum(String key, String name, double amount) => Padding(
        key: Key(key),
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(child: Text(name, style: TextStyle(color: t.muted))),
          Text(costCash(amount.round(), e.currency),
              style: TextStyle(color: t.ink, fontFeatures: _figures)),
        ]));
    return [
      ..._divided([for (final l in lines) workRow(l)]),
      ...stageDealRows(step),
      if (step.stage == 'mep') ...serviceRows(),
      if (lines.any((l) => !l.service)) ...[
        _heading(tr3('人工', 'Жұмыс ақысы', 'Работа', 'Labour',
            ky: 'Иш акысы', uz: 'Ish haqi')),
        SwitchListTile.adaptive(
            key: const Key('cost-self'),
            contentPadding: EdgeInsets.zero,
            title: Text(tr3('自己干', 'Өзіміз істейміз', 'Делаем сами',
                'We build it ourselves',
                ky: 'Өзүбүз жасайбыз', uz: 'Oʻzimiz qilamiz')),
            value: self,
            onChanged: (v) {
              for (final s in stages) {
                action('SetCost', {'selfStage': s, 'self': v});
              }
            }),
        if (!self)
          ..._divided([
            for (final l in work)
              moneyRow(
                  key: ValueKey('cost-work-${l.key}'),
                  name: costLineName(l.key),
                  amount: groupDigits(e.lineLabour(l)),
                  sum: l.labourByShare
                      ? '${costCash((l.labourBase ?? l.total).round(), e.currency)} × ${e.labourPct}%'
                      : '${_quantity(l.labourQuantity ?? l.quantity)} ${unitName(l.unit)} × ${groupDigits(l.labourRate)} $sym',
                  onTap: () => editLabour(l, e.currency)),
          ]),
      ],
      // What a part of the house shows is the sum before the reserve;
      // the stage is that and its share of the reserve.
      if (made.reserve > 0) ...[
        const SizedBox(height: 14),
        Divider(height: 1, color: t.line),
        const SizedBox(height: 6),
        sum(
            'cost-stage-before',
            tr3('未含预备费', 'Резервсіз', 'Без резерва', 'Before the reserve',
                ky: 'Резервсиз', uz: 'Zaxirasiz'),
            made.before),
        sum(
            'cost-stage-reserve',
            e.reserveOnMaterials
                ? reserveName
                : '$reserveName ${e.contingencyPct}%',
            made.reserve),
      ],
      _heading(tr3('付款', 'Төлем', 'Оплата', 'Payments',
          ky: 'Төлөм', uz: 'Toʻlovlar')),
      ...costPaidRows(steps, step, e.currency, t),
      ...costFundsRows(steps, e.currency, t),
    ];
  }

  /// The list to take to the market: one product a row, however many
  /// stages it is bought for, narrowed by stage. Its sum is the materials
  /// of the total, or of that stage.
  Widget shoppingPage() {
    final t = Tokens.of(context);
    final e = estimate;
    final all = e.purchases;
    final stages = [
      for (final s in costStages)
        if (all.any((c) => c.line.stage == s)) s
    ];
    final stage = stages.contains(shoppingStage) ? shoppingStage : null;
    double of(String? s) => all
        .where((c) => s == null || c.line.stage == s)
        .fold(0.0, (a, c) => a + c.total);
    final groups = mergePurchases([
      for (final c in all)
        if (stage == null || c.line.stage == stage) c
    ])
      ..sort((a, b) => b.total.compareTo(a.total));
    // What the list is a part of: the house, or the stage it is narrowed to.
    final made = costMakeup(e, stage == null ? null : [stage]);
    final small =
        TextStyle(fontSize: 13, color: t.muted, fontFeatures: _figures);
    Widget pill(String? key, String name) => Btn(
        key: ValueKey('shopping-${key ?? 'all'}'),
        label: '$name ${shortCash(of(key))}',
        selected: stage == key,
        onPressed: () {
          Haptic.tick();
          update(() => shoppingStage = key);
        });
    Widget row(BuyGroup g) {
      final c = g.first;
      final l = c.line;
      final priced = c.price != null;
      final about = wasteNote(l.waste);
      if (!g.merged) {
        return moneyRow(
            key: ValueKey('buy-${l.stage}-${l.key}-${l.detail}'),
            name: productName(c),
            about: about,
            amount: priced ? groupDigits(c.total) : awaitingQuoteLabel,
            sum: priced ? productSum(c.quantity, c) : materialQuantity(l),
            source: priced ? markOf(e, c.source) : null,
            onTap: () => openCostPage(buyId(c)));
      }
      // Bought the same way for several stages: one row, which opens
      // into what each stage takes.
      final open = shoppingOpen.contains(l.id);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
            button: true,
            expanded: open,
            child: moneyRow(
                key: ValueKey('buy-all-${l.key}-${l.detail}'),
                name: productName(c),
                about: about,
                amount: groupDigits(g.total),
                sum: productSum(g.quantity, c),
                source: markOf(e, c.source),
                trailing: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 4),
                    child: Icon(open ? YIcons.chevronUp : YIcons.chevronDown,
                        size: 18, color: t.muted)),
                onTap: () {
                  Haptic.tick();
                  update(() => open
                      ? shoppingOpen.remove(l.id)
                      : shoppingOpen.add(l.id));
                })),
        if (open) ...[
          for (final r in g.rows)
            InkWell(
                key: ValueKey(
                    'buy-${r.line.stage}-${r.line.key}-${r.line.detail}'),
                onTap: () => openCostPage(buyId(r)),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Padding(
                        padding:
                            const EdgeInsetsDirectional.only(start: 14),
                        child: Row(children: [
                          Expanded(
                              child: Text(
                                  [
                                    costStageShort(r.line.stage),
                                    for (final part in r.line.parts.keys)
                                      if (costPartName(part).toLowerCase() !=
                                          costStageShort(r.line.stage)
                                              .toLowerCase())
                                        costPartName(part).toLowerCase(),
                                  ].join(' · '),
                                  style:
                                      TextStyle(fontSize: 14, color: t.ink))),
                          const SizedBox(width: 12),
                          Text(productQuantity(r.quantity, r), style: small),
                          const SizedBox(width: 12),
                          Text(groupDigits(r.total),
                              style: TextStyle(
                                  fontSize: 14,
                                  color: t.ink,
                                  fontFeatures: _figures)),
                          Icon(YIcons.chevronRight, size: 16, color: t.muted),
                        ])))),
          const SizedBox(height: 6),
        ],
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 8, 0),
          child: Row(children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(shoppingTitle,
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: t.ink)),
                  // The list's sum, and the sum it is the materials of.
                  Text.rich(
                      TextSpan(children: [
                        TextSpan(
                            text: costShort(of(stage).round(), e.currency),
                            style: TextStyle(
                                fontWeight: FontWeight.w600, color: t.ink)),
                        TextSpan(
                            text:
                                ' / ${costShort(made.total.round(), e.currency)}'),
                      ]),
                      key: const Key('cost-sum'),
                      style: TextStyle(
                          fontSize: 14,
                          color: t.muted,
                          fontFeatures: _figures)),
                ])),
            // The list goes to whoever does the buying.
            IconButton(
                key: const Key('shopping-share'),
                tooltip: tr3('导出', 'Экспорттау', 'Экспорт', 'Export',
                    ky: 'Экспорттоо', uz: 'Eksport'),
                onPressed: () => shareMaterials(
                    [for (final m in e.purchases) m.line]),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: const Icon(YIcons.share, size: 21)),
          ])),
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 2, 20, 0),
          child: makeupBar(made, only: 0)),
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 0, 6),
          child: fadeRow([
            pill(
                null,
                tr3('全部', 'Бәрі', 'Все', 'All', ky: 'Баары', uz: 'Hammasi')),
            for (final s in stages) pill(s, costStageShort(s)),
          ])),
      Expanded(
          child: ListView(
              key: PageStorageKey('shopping-$stage'),
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              children: [
            sourceLine(e, key: const Key('shopping-sources')),
            ..._divided([for (final g in groups) row(g)]),
            const SizedBox(height: 12),
            Text(
                tr3(
                    '结构配筋以工程师的设计为准。',
                    'Арматураны инженер жобасы анықтайды.',
                    'Армирование определяет проект инженера.',
                    'Reinforcement is for an engineer to design.',
                    ky: 'Арматураны инженердин долбоору аныктайт.',
                    uz: 'Armaturani muhandis loyihasi belgilaydi.'),
                style: TextStyle(fontSize: 13, color: t.muted)),
          ])),
    ]);
  }

  /// What this page adds up to, kept in sight at the bottom beside the
  /// assistant.
  Widget sumBar(String name, String amount) {
    final t = Tokens.of(context);
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 10, PhoneLayoutPart.dockGap),
        child: Row(children: [
          Expanded(
              child:
                  Text(name, style: TextStyle(fontSize: 15, color: t.muted))),
          const SizedBox(width: 8),
          ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(amount,
                      key: const Key('cost-sum'),
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: t.ink,
                          fontFeatures: _figures)))),
          const SizedBox(width: 12),
          const VoiceSlot(size: 52, beside: true),
        ]));
  }

  /// Where the prices come from and how the total is put together.
  Widget costBasisPage() {
    final t = Tokens.of(context);
    final e = estimate;
    final spec = history.present.extras.cost;
    final tenge = e.currency == Currency.kzt;
    final split = this.costParts();
    Widget row(String key, String name, String value, VoidCallback onTap) =>
        InkWell(
            key: ValueKey('basis-$key'),
            onTap: onTap,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: Row(children: [
                  Expanded(
                      child: Text(name,
                          style: TextStyle(fontSize: 16, color: t.ink))),
                  const SizedBox(width: 12),
                  ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 170),
                      child: Text(value,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                              fontSize: 15,
                              color: t.muted,
                              fontFeatures: _figures))),
                  const SizedBox(width: 4),
                  Icon(YIcons.chevronRight, size: 18, color: t.muted),
                ])));
    Widget choice<T>(String name, T value, List<(T, String)> items,
            ValueChanged<T> onChanged) =>
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(name, style: TextStyle(fontSize: 16, color: t.ink)),
                  const SizedBox(height: 8),
                  Seg<T>(
                      fill: true,
                      value: value,
                      items: items,
                      onChanged: onChanged),
                ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
          child: ListView(
              key: const PageStorageKey('cost-basis'),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
            ..._divided([
              if (tenge)
                row(
                    'region',
                    tr3('房子建在哪里', 'Үй қай жерде салынады', 'Где строится дом',
                        'Where the house is built',
                        ky: 'Үй кайда курулат', uz: 'Uy qayerda quriladi'),
                    spec.region == null ? '' : priceRegionName(spec.region!),
                    pickRegion),
              if (tenge) row('market', marketTitle, '', reviewMarketPrices),
              if (!tenge)
                choice<Currency>(
                    tr3('货币', 'Валюта', 'Валюта', 'Currency',
                        ky: 'Валюта', uz: 'Valyuta'),
                    e.currency,
                    [
                      for (final c in [Currency.kzt, e.currency])
                        (c, currencyName(c))
                    ],
                    setCostCurrency),
              choice<bool>(
                  tr3('混凝土怎么来', 'Бетон қайдан', 'Откуда бетон',
                      'Where the concrete comes from',
                      ky: 'Бетон кайдан', uz: 'Beton qayerdan'),
                  spec.concreteOnSite,
                  [
                    (
                      false,
                      tr3('买商品混凝土', 'Дайын бетон', 'Готовый бетон', 'Ready-mix',
                          ky: 'Даяр бетон', uz: 'Tayyor beton')
                    ),
                    (
                      true,
                      tr3('现场搅拌', 'Орнында араластыру', 'Мешать на месте',
                          'Mixed on site',
                          ky: 'Ордунда аралаштыруу', uz: 'Joyida aralashtirish')
                    ),
                  ], (v) {
                if (v != spec.concreteOnSite) {
                  action('SetCost', {'concreteOnSite': v});
                }
              }),
              if (spec.details.formUses > 1 ||
                  e.lines.any((l) => l.key == 'formwork'))
                row(
                    'form-uses',
                    tr3('模板用几次', 'Қалып неше рет қолданылады',
                        'Сколько раз служит опалубка',
                        'Times the formwork is used',
                        ky: 'Калып канча жолу колдонулат',
                        uz: 'Qolip necha marta ishlatiladi'),
                    '${spec.details.formUses}', () async {
                  final v = await askNumber(
                      tr3('模板用几次', 'Қалып неше рет қолданылады',
                          'Сколько раз служит опалубка',
                          'Times the formwork is used',
                          ky: 'Калып канча жолу колдонулат',
                          uz: 'Qolip necha marta ishlatiladi'),
                      spec.details.formUses);
                  if (v != null && v >= 1) patchCost({'formUses': v.round()});
                }),
              row(
                  'contingency',
                  tr3('预备费', 'Күтпеген шығын резерві',
                      'Резерв на непредвиденные расходы', 'Contingency',
                      ky: 'Күтүлбөгөн чыгымдар', uz: 'Kutilmagan xarajatlar'),
                  '${e.contingencyPct}%', () async {
                final v = await askNumber(
                    tr3('预备费百分比', 'Резерв, %', 'Резерв, %', 'Contingency, %',
                        ky: 'Күтүлбөгөн чыгымдар, %',
                        uz: 'Kutilmagan xarajatlar, %'),
                    e.contingencyPct,
                    suffix: '%');
                if (v != null) action('SetCost', {'contingencyPct': v.round()});
              }),
              if (e.contingencyPct > 0)
                choice<bool>(
                    tr3('预备费按什么算', 'Резерв неден есептеледі',
                        'С чего считать резерв', 'Contingency is a share of',
                        ky: 'Резерв эмнеден эсептелет',
                        uz: 'Zaxira nimadan hisoblanadi'),
                    spec.details.reserveOnMaterials,
                    [
                      (
                        false,
                        tr3('材料和人工', 'Бәрінен', 'Со всего', 'Everything',
                            ky: 'Баарынан', uz: 'Hammasidan')
                      ),
                      (
                        true,
                        tr3('只算材料', 'Материалдан', 'С материалов',
                            'Materials only',
                            ky: 'Материалдан', uz: 'Materialdan')
                      ),
                    ],
                    (v) => patchCost({'reserveOnMaterials': v})),
              row(
                  'target',
                  tr3('预算目标', 'Бюджет мақсаты', 'Цель по бюджету',
                      'Budget target',
                      ky: 'Бюджет максаты', uz: 'Byudjet maqsadi'),
                  spec.target == null
                      ? ''
                      : costShort(spec.target!, e.currency),
                  editCostTarget),
            ]),
            ...costTargetRows(split, t),
            _heading(tr3(
                '其他费用', 'Басқа шығындар', 'Прочие расходы', 'Other costs',
                ky: 'Башка чыгымдар', uz: 'Boshqa xarajatlar')),
            ..._divided([
              for (final k in spec.details.skipped)
                factRow(
                    costLineName(k),
                    tr3('没算进去，点此加回', 'есептелмеген, қайтару',
                        'не посчитано, вернуть', 'left out, tap to put back',
                        ky: 'эсептелген эмес, кайтаруу',
                        uz: 'hisoblanmagan, qaytarish'),
                    key: ValueKey('unskip-$k'),
                    onTap: () => patchCost({
                          'skipped': [
                            for (final x in spec.details.skipped)
                              if (x != k) x
                          ]
                        })),
              for (final item in spec.items)
                moneyRow(
                    name: item.name,
                    amount: groupDigits(item.quantity / 100 * item.price),
                    sum:
                        '${_quantity(item.quantity / 100)} ${item.unit} × ${groupDigits(item.price)}',
                    onTap: () => editCostItem(item),
                    trailing: IconButton(
                        tooltip: deleteText,
                        onPressed: () =>
                            action('DeleteCostItem', {'itemId': item.id}),
                        icon: const Icon(YIcons.close, size: 18))),
            ]),
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: Btn(
                    key: const Key('basis-add'),
                    icon: YIcons.add,
                    label: tr3(
                        '添加费用', 'Шығын қосу', 'Добавить расход', 'Add a cost',
                        ky: 'Чыгым кошуу', uz: 'Xarajat qoʻshish'),
                    onPressed: () => editCostItem(null))),
            _heading(tr3('存下的方案', 'Сақталған нұсқалар', 'Сохранённые варианты',
                'Plans kept',
                ky: 'Сакталган варианттар', uz: 'Saqlangan variantlar')),
            ...costPlanRows(split, t),
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: Btn(
                    key: const ValueKey('cost-plan-save'),
                    icon: YIcons.save,
                    label: tr3('存为方案', 'Нұсқа ретінде сақтау',
                        'Сохранить вариант', 'Keep as a plan',
                        ky: 'Вариант катары сактоо',
                        uz: 'Variant sifatida saqlash'),
                    onPressed: () => saveCostPlan(split))),
            _heading([
              tr3('单价', 'Бағалар', 'Цены', 'Prices',
                  ky: 'Баалар', uz: 'Narxlar'),
              if (e.examplePrices > 0)
                tr3(
                    '${e.examplePrices} 项还是示例价',
                    '${e.examplePrices} үлгі баға',
                    'примерных: ${e.examplePrices}',
                    '${e.examplePrices} still examples',
                    ky: '${e.examplePrices} үлгү баа',
                    uz: '${e.examplePrices} ta namuna narx'),
            ].join(' · ')),
            priceLegend(),
            costPrices(),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (spec.prices.isNotEmpty)
                Btn(
                    label: tr3(
                        '全部恢复示例单价',
                        'Барлық мысал бағаны қайтару',
                        'Вернуть все примерные цены',
                        'Restore all approximate prices',
                        ky: 'Бардык болжолдуу бааларды калыбына келтирүү',
                        uz: 'Barcha taxminiy narxlarni tiklash'),
                    icon: YIcons.refresh,
                    onPressed: () => action('SetCost', {'resetPrices': true})),
              if (spec.region != null &&
                  (spec.prices.isNotEmpty || spec.labourPrices.isNotEmpty))
                Btn(
                    label: tr3(
                        '把我的报价分享给同地区的人',
                        'Бағамды аймағыммен бөлісу',
                        'Поделиться моими ценами с регионом',
                        'Share my prices with my region',
                        ky: 'Бааларымды аймагым менен бөлүшүү',
                        uz: 'Narxlarimni hududim bilan boʻlishish'),
                    icon: YIcons.share,
                    onPressed: sharePrices),
            ]),
          ])),
      sumBar(
          tr3('总价', 'Жалпы құны', 'Итого', 'Total',
              ky: 'Жалпы баасы', uz: 'Jami'),
          costChipText),
    ]);
  }
}
