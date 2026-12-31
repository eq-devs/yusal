import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/cost_structure.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_draft.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/render2d/structure_names.dart';
import 'package:yusal/features/editor/model/left_out.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/service/settings/settings.dart';

/// The price as one page: the house above, and under it the whole of the
/// price or the stage worked on. Going from one to the other the house
/// stays where it is; only what is shown of it changes.
extension PriceWorkPart on HouseEditorState {
  /// How much of the screen the lower part takes: more where there is
  /// more to read.
  double _share(String? stage) => workPickNow != null
      ? 0.54
      : stage == null
          ? 0.45
          : 0.5;

  /// The stages the price is told in, those left out of it among them.
  List<String> _told(CostJourney j) => [
        for (final s in quoteOrder)
          if (j.of(s) != null || s != 'handover' && s != 'site') s
      ];

  Widget priceWork() => Builder(builder: (context) {
        final t = Tokens.of(context);
        return priceFrame(
            StageLook(t.bg, t.ink),
            LayoutBuilder(builder: (context, box) {
              final stage = quoteStage;
              final sum = draftSumNow;
              final j = journeyFor(0);
              final high = box.maxHeight;
              // Under the bar and the switch of the drawing, which stay.
              final head = safeInsets.top + (priceShell ? topBar : 0);
              final open = high - head;
              final large = stageLarge(context);
              final low = math.min(
                  high * (_share(stage) + (large ? 0.06 : 0)), open * 0.62);
              final foot = safeInsets.bottom + PhoneLayoutPart.dockGap;
              // The rows end where the bar does, or what is tried above it:
              // no sum goes under the assistant.
              final under = foot + 64 + (sum == null ? 0 : 60);
              final slow =
                  Motion.reduced(context) ? Duration.zero : Motion.enter;
              return Stack(children: [
                AnimatedPositioned(
                    duration: slow,
                    curve: Curves.easeOutCubic,
                    top: head + 44,
                    left: 0,
                    right: 0,
                    height: math.max(0, open - 44 - low),
                    child: _workHouse(stage)),
                Positioned(
                    top: head,
                    left: 0,
                    right: 0,
                    height: 44,
                    child: stage == null
                        ? _wholeLine(context, sum?.after ?? estimate)
                        : _stageLine(context, stage, j)),
                AnimatedPositioned(
                    key: const Key('work-sheet'),
                    duration: slow,
                    curve: Curves.easeOutCubic,
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: low,
                    child: ColoredBox(
                        color: t.bg,
                        child: Padding(
                            padding: EdgeInsets.only(bottom: under),
                            child: _FootFade(
                            child: AnimatedSwitcher(
                                duration: Motion.reduced(context)
                                    ? Duration.zero
                                    : Motion.fast,
                                child: QuoteKeep(
                                    key: ValueKey('work-${stage ?? ''}'),
                                    start: quoteRead[costOpen ?? ''] ?? 0,
                                    onRead: (v) =>
                                        quoteRead[costOpen ?? ''] = v,
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          ...stage == null
                                              ? _whole(context, j, sum)
                                              : _stage(context, stage, j, sum),
                                          const SizedBox(height: 28),
                                        ]))))))),
                // Undo stands where it does over the plan, on the
                // assistant's line; with a panel up the assistant is here.
                AnimatedPositionedDirectional(
                    duration: slow,
                    curve: Curves.easeOutCubic,
                    end: PhoneLayoutPart.sideGap,
                    bottom: low + 8,
                    child: ConstrainedBox(
                        constraints: BoxConstraints(
                            maxWidth: math.max(120, box.maxWidth - 110)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(child: undoRedo()),
                          if (workPanelOpen) ...[
                            const SizedBox(width: 8),
                            const VoiceSlot(size: 52, beside: true),
                          ],
                        ]))),
                Positioned(
                    left: PhoneLayoutPart.sideGap,
                    right: PhoneLayoutPart.sideGap,
                    bottom: foot,
                    child: _workDock(context, stage, sum, low - foot)),
              ]);
            }));
      });

  Widget _workHouse(String? stage) => LayoutBuilder(
      builder: (context, room) => RepaintBoundary(
          child: ListenableBuilder(
              listenable: Listenable.merge([workLift, workGlass, costHeld]),
              builder: (context, _) => stage == null
                  ? priceHomeHouse(context, room.biggest,
                      // Whole while a material is looked at on it.
                      lift: workPickNow == null ? workLift.value : 0,
                      glass: workGlass.value)
                  : stageScene(context, stage, room.biggest,
                      glass: workGlass.value))));

  /// What the price is for and how sure it is, and what it does not have.
  Widget _wholeLine(BuildContext context, CostEstimate e) {
    final t = Tokens.of(context);
    final out = leftOutNames(history.present, e).length;
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          Expanded(
              child: StageTap(
                  key: const Key('cost-scope-open'),
                  radius: 12,
                  onTap: openScope,
                  child: Container(
                      height: 44,
                      alignment: AlignmentDirectional.centerStart,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                              [
                                scopeName(history
                                    .present.extras.cost.details.scope),
                                if (e.complete && e.high > e.low) range(e),
                              ].join(' · '),
                              key: const Key('cost-scope-line'),
                              style: TextStyle(
                                  fontSize: 14,
                                  color: t.muted,
                                  fontFeatures: stageFigures)))))),
          const SizedBox(width: 8),
          StageTap(
              key: const Key('cost-not-in'),
              radius: 22,
              onTap: openNotIn,
              child: SizedBox(
                  height: 44,
                  child: Center(
                      widthFactor: 1,
                      child: DecoratedBox(
                          decoration: BoxDecoration(
                              color: softFill(t),
                              borderRadius: BorderRadius.circular(16)),
                          child: Padding(
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                  12, 6, 8, 6),
                              child:
                                  Row(mainAxisSize: MainAxisSize.min, children: [
                                Text('$notInName $out',
                                    textScaler: MediaQuery.textScalerOf(context)
                                        .clamp(maxScaleFactor: 1.3),
                                    style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: t.ink)),
                                const SizedBox(width: 2),
                                Icon(YIcons.chevronRight,
                                    size: 14, color: t.muted),
                              ])))))),
        ]));
  }

  /// What the total does not have, a line to each.
  Future<void> openNotIn() => showMotionSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        final t = Tokens.of(context);
        final names = leftOutNames(history.present, draftSumNow?.after ?? estimate);
        return SafeArea(
            child: SingleChildScrollView(
                key: const Key('cost-not-in-sheet'),
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                          header: true,
                          child: Text(
                              tr3('价格里不包括', 'Бағаға кірмейді',
                                  'Не входит в цену', 'Not in the price',
                                  ky: 'Баага кирбейт', uz: 'Narxga kirmaydi'),
                              style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: t.ink))),
                      const SizedBox(height: 6),
                      for (final (i, n) in names.indexed)
                        Container(
                            constraints: const BoxConstraints(minHeight: 46),
                            alignment: AlignmentDirectional.centerStart,
                            decoration: i == names.length - 1
                                ? null
                                : BoxDecoration(
                                    border: Border(
                                        bottom: BorderSide(color: t.line))),
                            child: Text(
                                n.isEmpty
                                    ? n
                                    : '${n[0].toUpperCase()}${n.substring(1)}',
                                style: TextStyle(fontSize: 16, color: t.ink))),
                      const SizedBox(height: 14),
                      FilledButton(
                          key: const Key('cost-not-in-ok'),
                          style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 52)),
                          onPressed: () => Navigator.pop(context),
                          child: Text(tr3('知道了', 'Түсінікті', 'Понятно',
                              'Got it', ky: 'Түшүнүктүү', uz: 'Tushunarli'))),
                    ])));
      });

  /// Back to the whole, and from stage to stage.
  Widget _stageLine(BuildContext context, String stage, CostJourney j) {
    final t = Tokens.of(context);
    final at = j.stops.indexWhere((o) => o.stage == stage);
    void to(int i) {
      Haptic.tick();
      swapCost('stage:${j.stops[i].stage}');
    }

    Widget step(String key, IconData icon, int i) => IconButton(
        key: Key(key),
        tooltip: i < 0 || i >= j.stops.length
            ? null
            : costStageName(j.stops[i].stage),
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: at < 0 || i < 0 || i >= j.stops.length ? null : () => to(i),
        icon: Icon(icon, size: 18));
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(children: [
          Expanded(
              child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: StageTap(
                  key: const Key('work-all'),
                  radius: 12,
                  onTap: () {
                    Haptic.tick();
                    openCost(null);
                  },
                  child: SizedBox(
                      height: 44,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const SizedBox(width: 8),
                        Icon(YIcons.chevronLeft, size: 18, color: t.muted),
                        const SizedBox(width: 4),
                        Flexible(
                            child: Text(
                                tr3('全部阶段', 'Барлық кезеңдер', 'Все этапы',
                                    'All stages',
                                    ky: 'Бардык этаптар',
                                    uz: 'Barcha bosqichlar'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: t.ink))),
                        const SizedBox(width: 8),
                      ]))))),
          step('work-prev', YIcons.chevronLeft, at - 1),
          Text('${stageNumber(stage)} / ${stageNumber(_told(j).last)}',
              key: const Key('work-at'),
              textScaler: MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: 1.3),
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: t.ink,
                  fontFeatures: stageFigures)),
          step('work-next', YIcons.chevronRight, at + 1),
        ]));
  }

  /// The bar at the foot, in the place and form of the drawing's own; the
  /// panel asked for rises in it, no higher than the house.
  Widget _workDock(
      BuildContext context, String? stage, DraftSum? sum, double most) {
    final t = Tokens.of(context);
    final pick = workPickNow;
    final still = Motion.reduced(context);
    final tools = Padding(
        padding: const EdgeInsets.all(PhoneLayoutPart.barPad),
        child: Row(children: [
          dockButton(
              'work-stages',
              YIcons.budget,
              tr3('阶段', 'Кезеңдер', 'Этапы', 'Stages',
                  ky: 'Этаптар', uz: 'Bosqichlar'),
              !workShow, () {
            Haptic.tick();
            if (workShow) closeWorkPanel();
            if (stage != null) openCost(null);
          }),
          dockButton(
              'cost-lens-list',
              YIcons.list,
              tr3('清单', 'Тізім', 'Список', 'List', ky: 'Тизме', uz: 'Roʻyxat'),
              false, () {
            workShow = false;
            openList();
          }),
          dockButton('work-plans', YIcons.copy, plansTitle, false, () {
            workShow = false;
            openCostPage('plans');
          }),
          dockButton('work-show', YIcons.eye, sceneShowName, workShow, () {
            Haptic.tick();
            update(() => workShow = !workShow);
          }),
        ]));
    final body = pick != null
        ? pickPanel(pick)
        : Column(mainAxisSize: MainAxisSize.min, children: [
            if (workShow)
              Flexible(
                  child: SingleChildScrollView(
                      child: showWorkPanel(apart: stage == null))),
            tools,
          ]);
    final card = DecoratedBox(
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PhoneLayoutPart.barRadius),
            boxShadow: [
              BoxShadow(
                  color: Colors.black.withValues(alpha: t.dark ? 0.32 : 0.12),
                  blurRadius: 18,
                  offset: const Offset(0, 4))
            ]),
        child: Material(
            color: t.panel,
            borderRadius: BorderRadius.circular(PhoneLayoutPart.barRadius),
            clipBehavior: Clip.antiAlias,
            child: StageScope(
                look: StageLook(t.panel, t.ink),
                child: AnimatedSize(
                    duration: still ? Duration.zero : Motion.enter,
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.bottomCenter,
                    child: ConstrainedBox(
                        constraints: BoxConstraints(
                            minWidth: double.infinity,
                            maxHeight: math.max(120, most)),
                        child: body)))));
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (sum != null && !workPanelOpen) ...[
            _draftBar(context, sum),
            const SizedBox(height: 8),
          ],
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: card),
            if (!workPanelOpen)
              ValueListenableBuilder<int>(
                  valueListenable: VoiceSlot.revision,
                  builder: (context, _, slot) => Padding(
                      padding: EdgeInsetsDirectional.only(
                          start: VoiceSlot.wanted() ? 12 : 0),
                      child: slot),
                  child: const SizedBox(
                      height: 64,
                      child: Center(
                          widthFactor: 1,
                          child: VoiceSlot(size: 52, beside: true)))),
          ]),
        ]);
  }

  List<Widget> _whole(BuildContext context, CostJourney j, DraftSum? sum) {
    final k = StageLook.of(context);
    return [
      ...homeNotices(sum?.after ?? estimate),
      for (final s in _told(j))
        if (j.of(s) case final stop?)
          _WorkLine(
              key: ValueKey('cost-stage-$s'),
              number: stageNumber(s),
              name: costStageName(s),
              price: stop.step.amount < 1 && !stop.complete
                  ? awaitingQuoteLabel
                  : stop.complete
                      ? groupDigits(
                          (stop.step.amount + (sum?.stages[s] ?? 0)).round())
                      : atLeast(groupDigits(
                          (stop.step.amount + (sum?.stages[s] ?? 0)).round())),
              more: _signed(_stageGap(stop, sum)),
              up: _stageGap(stop, sum) > 0,
              onTap: () => openStop(s))
        else
          _WorkLine(
              key: ValueKey('cost-stage-$s'),
              number: stageNumber(s),
              name: costStageName(s),
              price: leftOutName,
              out: true,
              onTap: openScope),
      paymentsRow(k),
    ];
  }

  /// What the draft adds to the stage of [stop], as its two sums show it.
  double _stageGap(JourneyStop stop, DraftSum? sum) {
    final more = sum?.stages[stop.stage] ?? 0;
    return shownGap(stop.step.amount + more, stop.step.amount);
  }

  String _signed(double? v) => v == null || v.abs() < 1
      ? ''
      : '${v < 0 ? '−' : '+'}${groupDigits(v.abs().round())}';

  List<Widget> _stage(
      BuildContext context, String s, CostJourney j, DraftSum? sum) {
    final t = Tokens.of(context);
    final stop = j.of(s);
    if (stop == null) return const [];
    final more = _stageGap(stop, sum);
    final amount =
        itemMoney(stop.step.amount + (sum?.stages[s] ?? 0));
    return [
      Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
          child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  StageDot(stageNumber(s)),
                  const SizedBox(width: 10),
                  Flexible(
                      child: Semantics(
                          header: true,
                          child: Text(costStageName(s),
                              key: const Key('cost-inside-name'),
                              style: const TextStyle(
                                  fontSize: 24,
                                  height: 1.2,
                                  letterSpacing: -0.3,
                                  fontWeight: FontWeight.w700)))),
                ]),
                Text.rich(
                    TextSpan(children: [
                      TextSpan(text: stop.complete ? amount : atLeast(amount)),
                      if (more.abs() >= 1)
                        TextSpan(
                            text: '  ${_signed(more)}',
                            style: TextStyle(
                                fontSize: 15,
                                color: more < 0 ? t.ok : t.warnText)),
                    ]),
                    key: const Key('cost-inside-amount'),
                    style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        fontFeatures: stageFigures)),
              ])),
      if (stop.gaps.isNotEmpty)
        StageNotice(
            key: const Key('cost-stage-structure'),
            icon: YIcons.warning,
            text: '$noDataName: ${gapNames(stop.gaps)}',
            onTap: () => openCostPage('structure')),
      if (stop.missing.isNotEmpty)
        StageNotice(
            key: const Key('cost-stage-gaps'),
            icon: YIcons.warning,
            text: tr3(
                '${buyNames(stop.missing)}没有价格',
                'Бағасы жоқ: ${buyNames(stop.missing)}',
                'Без цены: ${buyNames(stop.missing)}',
                'No price: ${buyNames(stop.missing)}',
                ky: 'Баасы жок: ${buyNames(stop.missing)}',
                uz: 'Narxsiz: ${buyNames(stop.missing)}'),
            onTap: () => openCostPage('gaps')),
      ...madeOf(s),
      if (s == 'walls' && history.present.floors.length > 1) storeySwitch(),
      if (s == 'walls' && workFloorNow != null)
        ...storeyWalls(workFloorNow!)
      else
        ...stageBody(s),
      stageEnd(s),
    ];
  }

  /// What is tried and not yet taken: there on every page until it is.
  Widget _draftBar(BuildContext context, DraftSum sum) {
    const ink = Color(0xff1b0e05);
    final n = sum.draft.changes.length;
    final more = shownGap(sum.after.total, sum.before.total);
    return Material(
        color: StageLook.point,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            key: const Key('draft-bar'),
            onTap: () => openCostPage('draft'),
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                    padding: const EdgeInsetsDirectional.only(start: 18, end: 12),
                    child: Row(children: [
                      Expanded(
                          child: Text(draftCountName(n),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 16,
                                  color: ink,
                                  fontWeight: FontWeight.w600))),
                      const SizedBox(width: 8),
                      Text(costSigned(more, sum.after.currency),
                          key: const Key('draft-bar-sum'),
                          style: const TextStyle(
                              fontSize: 16,
                              color: ink,
                              fontWeight: FontWeight.w700,
                              fontFeatures: stageFigures)),
                      const SizedBox(width: 4),
                      const Icon(YIcons.chevronRight, size: 18, color: ink),
                    ])))));
  }

  String draftCountName(int n) => tr3(
      '$n 项修改', '$n өзгеріс', 'Изменений: $n', n == 1 ? '1 change' : '$n changes',
      ky: '$n өзгөртүү', uz: '$n ta oʻzgarish');
}

/// A stage under the house: the number it has on it, what it comes to, and
/// what a draft adds to it.
class _WorkLine extends StatelessWidget {
  const _WorkLine(
      {super.key,
      required this.number,
      required this.name,
      required this.price,
      this.more = '',
      this.up = false,
      this.out = false,
      required this.onTap});
  final int number;
  final String name;
  final String price;
  final String more;
  final bool up;
  final bool out;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    final t = Tokens.of(context);
    final ink = out ? k.soft : k.ink;
    final title = Text(name,
        style: TextStyle(
            fontSize: 16,
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: ink));
    final money = Column(
        crossAxisAlignment: stageLarge(context)
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          Text(price,
              style: TextStyle(
                  fontSize: out ? 14 : 16,
                  height: 1.2,
                  fontWeight: out ? FontWeight.w400 : FontWeight.w600,
                  color: ink,
                  fontFeatures: stageFigures)),
          if (more.isNotEmpty)
            Text(more,
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: up ? t.warnText : t.ok,
                    fontFeatures: stageFigures)),
        ]);
    return StageTap(
        onTap: onTap,
        radius: 0,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: DecoratedBox(
                decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.line))),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 46),
                    child: Row(children: [
                      StageDot(number, out: out),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              // The sums stand in one column; large words
                              // put them under the name.
                              child: stageLarge(context)
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [title, money])
                                  : Row(children: [
                                      Expanded(child: title),
                                      const SizedBox(width: 10),
                                      money,
                                    ]))),
                      const SizedBox(width: 2),
                      Icon(YIcons.chevronRight, size: 16, color: k.soft),
                    ])))));
  }
}

/// The number of a stage, as it stands on the house.
class StageDot extends StatelessWidget {
  const StageDot(this.number, {super.key, this.out = false});
  final int number;

  /// Left out of the price: nothing of it stands on the house.
  final bool out;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Container(
        width: 26,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: out ? softFill(t) : StageLook.point,
            shape: BoxShape.circle),
        child: Text('$number',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
                fontSize: 14,
                height: 1,
                fontWeight: FontWeight.w700,
                color: out ? t.muted : const Color(0xff1b0e05))));
  }
}

/// Rows that go out of sight over the bar at the foot instead of being cut
/// by it.
class _FootFade extends StatelessWidget {
  const _FootFade({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bg = Tokens.of(context).bg;
    return Stack(children: [
      Positioned.fill(child: child),
      Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 28,
          child: IgnorePointer(
              child: DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [bg.withValues(alpha: 0), bg]))))),
    ]);
  }
}
