import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/shared/motion/sheet_scroll.dart';
import 'package:yusal/features/editor/model/left_out.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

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

/// The cost view's own screen: the total above the house, the bar split by
/// part, and the sheet under the house with its three workspaces.
extension CostPanelPart on HouseEditorState {
  /// Always in sight above the house: the total, what the last change
  /// did to it, the range it stands in, and the house as one bar split
  /// by part.
  Widget costHud() {
    final t = Tokens.of(context);
    final picked = scenePicked;
    final staged = costStage != null;
    final wall = picked is WallSource && !staged ? costFor(picked.wall) : null;
    final split = this.costParts();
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
                                  e.examplesInTotal
                                      ? headlineTotal(e, (v) => costCash(v, currency), v)
                                      : e.complete
                                          ? costCash(v.round(), currency)
                                          : atLeast(costCash(v.round(), currency)),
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
      return line(
          '${i + 1}/${steps.length} · ${costStageName(steps[i].stage, seven: split.estimate.sevenStages)}',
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
    final split = this.costParts();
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
      if (mode == CostWorkspace.estimate) {
        putAll(costChangeRows(split.estimate.currency, t));
      }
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
}
