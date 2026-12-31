import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/cost_structure.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_draft.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/render2d/structure_names.dart';
import 'package:yusal/features/editor/model/left_out.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/service/settings/settings.dart';

/// The price as one page: the house above, and under it the whole of the
/// price or the stage worked on. Going from one to the other the house
/// stays where it is; only what is shown of it changes.
extension PriceWorkPart on HouseEditorState {
  /// The picture of each stage, the same on the house and under it.
  static const workIcons = {
    'prep': YIcons.doc,
    'found': YIcons.foundation,
    'walls': YIcons.wall,
    'roof': YIcons.roof,
    'openings': YIcons.window,
    'mep': YIcons.bolt,
    'finish': YIcons.palette,
    'site': YIcons.fence,
  };

  /// How much of the screen the lower part takes: more where there is
  /// more to read.
  double _share(String? stage) => stage == null ? 0.47 : 0.54;

  Widget priceWork() => Builder(builder: (context) {
        final t = Tokens.of(context);
        return priceFrame(
            StageLook(t.bg, t.ink),
            LayoutBuilder(builder: (context, box) {
              final stage = quoteStage;
              final sum = draftSumNow;
              final high = box.maxHeight;
              final large = stageLarge(context);
              final sheet = (high * (_share(stage) + (large ? 0.08 : 0)))
                  .clamp(math.min(260.0, high * 0.7), high * 0.7)
                  .toDouble();
              // The house runs a little under the sheet's round corners.
              final house = high - sheet + 22;
              final slow = Motion.reduced(context) ? Duration.zero : Motion.enter;
              return Stack(children: [
                AnimatedPositioned(
                    duration: slow,
                    curve: Curves.easeOutCubic,
                    top: 0,
                    left: 0,
                    right: 0,
                    height: house,
                    child: _workHouse(stage)),
                Positioned(
                    top: safeInsets.top,
                    left: 0,
                    right: 0,
                    child: _workBar(context, stage, sum)),
                // At the foot of the house: clear of what is said at the top.
                AnimatedPositionedDirectional(
                    duration: slow,
                    curve: Curves.easeOutCubic,
                    start: 10,
                    bottom: sheet + 10,
                    child: _WorkTools(
                        lift: stage == null ? workLift : null,
                        glass: workGlass,
                        onUndo: history.canUndo ? undo : null,
                        onRedo: history.canRedo ? redo : null,
                        high: math.max(0.0, house - safeInsets.top - 52 - 40))),
                AnimatedPositioned(
                    duration: slow,
                    curve: Curves.easeOutCubic,
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: sheet,
                    child: _workSheet(context, stage, sum)),
              ]);
            }));
      });

  Widget _workHouse(String? stage) => Padding(
      padding: EdgeInsets.only(top: safeInsets.top + 44, bottom: 22),
      child: LayoutBuilder(
          builder: (context, room) => RepaintBoundary(
              child: ListenableBuilder(
                  listenable: Listenable.merge([workLift, workGlass, costHeld]),
                  builder: (context, _) => stage == null
                      ? priceHomeHouse(context, room.biggest,
                          lift: workLift.value, glass: workGlass.value)
                      : stageScene(context, stage, room.biggest,
                          glass: workGlass.value)))));

  /// The way back, what is looked at, and what the house comes to.
  Widget _workBar(BuildContext context, String? stage, DraftSum? sum) {
    final k = StageLook.of(context);
    final t = Tokens.of(context);
    final e = sum?.after ?? estimate;
    final more =
        sum == null ? 0.0 : shownGap(sum.after.total, sum.before.total);
    // Large words need as much room as a narrower phone has.
    final room = MediaQuery.sizeOf(context).width /
        MediaQuery.textScalerOf(context).scale(1);
    final narrow = sum != null ? room < 360 : stage != null && room < 300;
    final pill = Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: Material(
                    color: t.panel,
                    shape: StadiumBorder(side: BorderSide(color: t.line)),
                    clipBehavior: Clip.antiAlias,
                    child: StageTap(
                        key: const Key('work-total'),
                        radius: 22,
                        onTap: sum != null
                            ? () => openCostPage('draft')
                            : () => openCost(null),
                        child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 7),
                            child: Text.rich(
                                TextSpan(children: [
                                  TextSpan(
                                      text: headlineTotal(e,
                                          (v) => costShort(v, e.currency))),
                                  if (more.abs() >= 1)
                                    TextSpan(
                                        text:
                                            '  ${more < 0 ? '−' : '+'}${_millions(more.abs())}',
                                        style: TextStyle(
                                            color: more < 0
                                                ? t.ok
                                                : t.warnText)),
                                ]),
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: k.ink,
                                    fontFeatures: stageFigures))))));
    return SizedBox(
        height: 44,
        child: Row(children: [
          const SizedBox(width: 6),
          priceBack(),
          // On a narrow phone the sum stays whole and the size gives way.
          if (!narrow)
            Expanded(
                child: Text(PriceHomePart(this).houseSize,
                    key: const Key('price-size'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600))),
          if (narrow)
            Expanded(
                child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FittedBox(fit: BoxFit.scaleDown, child: pill)))
          else if (stage != null || sum != null)
            pill,
          if (stage == null && sum == null) ...[
            priceButton(
                key: const Key('cost-lens-list'),
                name: marketListTitle,
                icon: YIcons.list,
                onTap: openList),
            priceButton(
                key: const Key('editor-more'),
                name: '更多操作'.trKey('Басқа әрекеттер', 'Другие действия',
                    'More actions', 'Дагы аракеттер', 'Boshqa amallar'),
                icon: YIcons.more,
                turns: 1,
                onTap: phoneMore),
          ],
          const VoiceSlot(),
          const SizedBox(width: 8),
        ]));
  }

  /// A difference short enough to stand beside the total: 1,1 or 0,09.
  String _millions(double v) => dec((v / 1e6)
      .toStringAsFixed(v >= 95000 ? 1 : 2));

  Widget _workSheet(BuildContext context, String? stage, DraftSum? sum) {
    final t = Tokens.of(context);
    final k = StageLook.of(context);
    final j = journeyFor(0);
    return Material(
        key: const Key('work-sheet'),
        color: t.panel,
        elevation: 12,
        shadowColor: t.ink.withValues(alpha: 0.18),
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
        clipBehavior: Clip.antiAlias,
        child: StageScope(
            look: StageLook(t.panel, t.ink),
            child: Column(children: [
              const SizedBox(height: 8),
              _tabs(context, stage, j),
              Expanded(
                  child: AnimatedSwitcher(
                      duration:
                          Motion.reduced(context) ? Duration.zero : Motion.fast,
                      child: QuoteKeep(
                          key: ValueKey('work-${stage ?? ''}'),
                          start: quoteRead[costOpen ?? ''] ?? 0,
                          onRead: (v) => quoteRead[costOpen ?? ''] = v,
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: stage == null
                                  ? _whole(context, j, sum)
                                  : _stage(context, stage, j, sum))))),
              if (sum != null) _draftBar(context, sum, k),
            ])));
  }

  /// The whole and each stage, one tap from any of them.
  Widget _tabs(BuildContext context, String? stage, CostJourney j) {
    final k = StageLook.of(context);
    Widget tab(String? s, IconData icon, String name) {
      final on = s == stage;
      // The name of the stage is the heading under the row: here its
      // picture alone, each a full finger wide.
      final pill = AnimatedContainer(
          duration: Motion.reduced(context) ? Duration.zero : Motion.fast,
          width: 38,
          height: 38,
          decoration: BoxDecoration(
              color: on ? k.ink : k.ink.withValues(alpha: 0),
              shape: BoxShape.circle),
          child: Icon(icon, size: 20, color: on ? k.bg : k.soft));
      final tap = Semantics(
          button: true,
          selected: on,
          label: name,
          excludeSemantics: true,
          child: InkResponse(
              key: ValueKey('work-tab-${s ?? 'home'}'),
              radius: 26,
              onTap: () {
                if (on) return;
                Haptic.tick();
                if (s == null) {
                  openCost(null);
                } else {
                  swapCost('stage:$s');
                }
              },
              child: SizedBox(height: 44, child: Center(child: pill))));
      return Expanded(child: tap);
    }

    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: [
          tab(null, YIcons.home, priceName),
          for (final o in j.stops)
            tab(o.stage, workIcons[o.stage] ?? YIcons.dot,
                costStageName(o.stage)),
        ]));
  }

  List<Widget> _whole(BuildContext context, CostJourney j, DraftSum? sum) {
    final k = StageLook.of(context);
    return [
      ...priceHead(sum?.after ?? estimate, k),
      const SizedBox(height: 6),
      for (final s in quoteOrder)
        if (j.of(s) case final stop?)
          _WorkLine(
              key: ValueKey('cost-stage-$s'),
              icon: workIcons[s] ?? YIcons.dot,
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
        else if (s != 'handover' && s != 'site')
          _WorkLine(
              key: ValueKey('cost-stage-$s'),
              icon: workIcons[s] ?? YIcons.dot,
              number: stageNumber(s),
              name: costStageName(s),
              price: leftOutName,
              out: true,
              onTap: openScope),
      Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: factRow(
              plansTitle, '${(costPlans ?? const []).length}',
              key: const Key('work-plans'),
              onTap: () => openCostPage('plans'))),
      paymentsRow(k),
      SizedBox(height: 10 + safeInsets.bottom),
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
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 12,
              children: [
                Semantics(
                    header: true,
                    child: Text(costStageName(s),
                        key: const Key('cost-inside-name'),
                        style: const TextStyle(
                            fontSize: 24,
                            height: 1.2,
                            letterSpacing: -0.3,
                            fontWeight: FontWeight.w700))),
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
      ...stageBody(s),
      stageEnd(s),
      SizedBox(height: safeInsets.bottom + 20),
    ];
  }

  /// What is tried and not yet taken: there on every page until it is.
  Widget _draftBar(BuildContext context, DraftSum sum, StageLook k) {
    final t = Tokens.of(context);
    final n = sum.draft.changes.length;
    final more = shownGap(sum.after.total, sum.before.total);
    return Material(
        color: t.panel,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Divider(height: 1, color: t.line),
          StageTap(
              key: const Key('draft-bar'),
              radius: 0,
              onTap: () => openCostPage('draft'),
              child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      20, 0, 14, math.max(0, safeInsets.bottom - 6)),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 50),
                      child: Row(children: [
                        Expanded(
                            child: Text(draftCountName(n),
                                style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600))),
                        Text(costSigned(more, sum.after.currency),
                            key: const Key('draft-bar-sum'),
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: more < 0 ? t.ok : t.warnText,
                                fontFeatures: stageFigures)),
                        const SizedBox(width: 4),
                        Icon(YIcons.chevronRight, size: 18, color: k.soft),
                      ])))),
        ]));
  }

  String draftCountName(int n) => tr3(
      '$n 项修改', '$n өзгеріс', 'Изменений: $n', n == 1 ? '1 change' : '$n changes',
      ky: '$n өзгөртүү', uz: '$n ta oʻzgarish');
}

/// A stage under the house: its picture, its number, what it comes to, and
/// what a draft adds to it.
class _WorkLine extends StatelessWidget {
  const _WorkLine(
      {super.key,
      required this.icon,
      required this.number,
      required this.name,
      required this.price,
      this.more = '',
      this.up = false,
      this.out = false,
      required this.onTap});
  final IconData icon;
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
                      Icon(icon, size: 19, color: ink),
                      const SizedBox(width: 10),
                      Text('$number',
                          style: TextStyle(
                              fontSize: 13,
                              color: k.soft,
                              fontFeatures: stageFigures)),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 10,
                                  children: [
                                    Text(name,
                                        style: TextStyle(
                                            fontSize: 16,
                                            height: 1.25,
                                            fontWeight: FontWeight.w600,
                                            color: ink)),
                                    Text.rich(
                                        TextSpan(children: [
                                          if (more.isNotEmpty)
                                            TextSpan(
                                                text: '$more   ',
                                                style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w600,
                                                    color: up
                                                        ? t.warnText
                                                        : t.ok)),
                                          TextSpan(text: price),
                                        ]),
                                        style: TextStyle(
                                            fontSize: out ? 14 : 16,
                                            fontWeight: out
                                                ? FontWeight.w400
                                                : FontWeight.w600,
                                            color: ink,
                                            fontFeatures: stageFigures)),
                                  ]))),
                      const SizedBox(width: 2),
                      Icon(YIcons.chevronRight, size: 16, color: k.soft),
                    ])))));
  }
}

/// How far the house is taken apart, and a look through it: both in sight,
/// neither a gesture to be found out.
class _WorkTools extends StatelessWidget {
  const _WorkTools(
      {required this.lift,
      required this.glass,
      required this.high,
      this.onUndo,
      this.onRedo});

  /// A step back and forth in the house, there only when there is one.
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;

  /// Null where the house is not taken apart.
  final ValueNotifier<double>? lift;
  final ValueNotifier<bool> glass;
  final double high;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final k = StageLook.of(context);
    final steps = (onUndo == null ? 0 : 1) + (onRedo == null ? 0 : 1);
    final track = (high - 56 - 44.0 * steps).clamp(0.0, 132.0);
    Widget step(Key key, IconData icon, String name, VoidCallback onTap) =>
        IconButton(
            key: key,
            tooltip: name,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: () {
              Haptic.tick();
              onTap();
            },
            icon: Icon(icon, size: 20, color: k.ink));
    final l = lift;
    return Material(
        color: t.panel.withValues(alpha: 0.92),
        shape: StadiumBorder(side: BorderSide(color: t.line)),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
            width: 44,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (l != null && track >= 72)
                SizedBox(
                    height: track,
                    child: RotatedBox(
                        quarterTurns: 3,
                        child: ValueListenableBuilder<double>(
                            valueListenable: l,
                            builder: (context, v, _) => SliderTheme(
                                data: SliderThemeData(
                                    trackHeight: 3,
                                    activeTrackColor: k.ink,
                                    inactiveTrackColor: t.line,
                                    thumbColor: k.ink,
                                    overlayColor: k.ink.withValues(alpha: 0.08),
                                    thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 8)),
                                child: Slider(
                                    key: const Key('work-lift'),
                                    value: v,
                                    semanticFormatterCallback: (v) =>
                                        '${(v * 100).round()} %',
                                    label: tr3('拆开', 'Ашу', 'Разобрать',
                                        'Take apart',
                                        ky: 'Ачуу', uz: 'Ochish'),
                                    onChanged: (v) => l.value = v))))),
              ValueListenableBuilder<bool>(
                  valueListenable: glass,
                  builder: (context, on, _) => Semantics(
                      button: true,
                      toggled: on,
                      label: tr3('看里面', 'Ішін көру', 'Заглянуть внутрь',
                          'See inside',
                          ky: 'Ичин көрүү', uz: 'Ichini koʻrish'),
                      excludeSemantics: true,
                      child: GestureDetector(
                          key: const Key('work-glass'),
                          behavior: HitTestBehavior.opaque,
                          // Held it shows; a tap keeps it for those who
                          // cannot hold.
                          onTapDown: (_) {
                            Haptic.tick();
                            glass.value = true;
                          },
                          onTapUp: (_) => glass.value = false,
                          onTapCancel: () => glass.value = false,
                          child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Icon(on ? YIcons.eye : YIcons.eyeOff,
                                  size: 20, color: k.ink))))),
              if (onUndo case final undo?)
                step(
                    const Key('work-undo'),
                    YIcons.undo,
                    '撤销'.trKey('Болдырмау', 'Отменить', 'Undo',
                        'Артка кайтаруу', 'Bekor qilish'),
                    undo),
              if (onRedo case final redo?)
                step(
                    const Key('work-redo'),
                    YIcons.redo,
                    '重做'.trKey('Қайталау', 'Повторить', 'Redo',
                        'Кайра аткаруу', 'Qaytarish'),
                    redo),
            ])));
  }
}
