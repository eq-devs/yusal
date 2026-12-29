import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/voice/state/reply_reader.dart';
import 'package:yusal/features/voice/widgets/read_aloud_button.dart';
import 'package:yusal/service/haptics/haptic.dart';
import 'package:yusal/service/settings/settings.dart';

/// One stop of the road, and one part of the house: what it costs, what
/// that is made of and how it could be less.
extension CostStopPart on HouseEditorState {
  static const _figures = [FontFeature.tabularFigures()];

  void openStop(String stage) {
    Haptic.tick();
    update(() {
      clearCostTrial();
      costOpen = null;
      costTrail = const [];
      costLens = 'stage';
      costStep = stage;
      costApart = false;
      scenePicked = null;
      stageMore = false;
    });
    if (costHidden == null) loadCostHidden();
  }

  /// Back to the road from a stop of it.
  void closeStop() {
    update(() {
      costLens = 'parts';
      costStep = null;
      costOpen = null;
      costTrail = const [];
      scenePicked = null;
    });
  }

  /// The way back, the name and the sum of what is open under the house.
  Widget _head(String name, String sum,
      {required String back, required VoidCallback onBack, Widget? trailing}) {
    final t = Tokens.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      IconButton(
          key: const Key('cost-inside-back'),
          tooltip: back,
          onPressed: onBack,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: const Icon(YIcons.chevronLeft, size: 22)),
      Expanded(
          child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        key: const Key('cost-inside-name'),
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: t.ink)),
                    FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(sum,
                            key: const Key('cost-inside-amount'),
                            style: TextStyle(
                                fontSize: 28,
                                height: 1.25,
                                fontWeight: FontWeight.w700,
                                color: t.ink,
                                fontFeatures: _figures))),
                  ]))),
      if (trailing != null) trailing,
    ]);
  }

  String _share(double amount, double total) => tr3(
      '占总价的 ${(amount / total * 100).round()}%',
      'Үй бағасының ${(amount / total * 100).round()}%-ы',
      '${(amount / total * 100).round()}% от цены дома',
      '${(amount / total * 100).round()}% of the house',
      ky: 'Үй баасынын ${(amount / total * 100).round()}%ы',
      uz: 'Uy narxining ${(amount / total * 100).round()}%i');

  Widget costStopBody(CostBreakdown split, JourneyStop stop) {
    final t = Tokens.of(context);
    final e = split.estimate;
    final cur = e.currency;
    final stages = stageCosts[stop.stage] ?? const <String>[];
    final made = costMakeup(e, stages);
    final amount = stop.step.amount;
    final goods = mergePurchases([
      for (final c in e.purchases)
        if (stages.contains(c.line.stage)) c
    ])
      ..sort((a, b) => b.total.compareTo(a.total));
    final self = stages.any(e.selfBuild.contains);
    final labour = made.labour > 0 || self;
    final other = labour
        ? totalIf('SetCost', {'selfStage': stages.first, 'self': !self})
        : null;
    final steps = [for (final s in journeyFor(costFunds).stops) s.step];
    final small =
        TextStyle(fontSize: 14, color: t.muted, fontFeatures: _figures);
    void list() => update(() {
          shoppingStage = stages.first;
          goodsSearch = null;
          costLens = 'list';
        });
    // Other ways of building what stands here, by how much they save.
    final ways = {
      for (final part in stop.fresh)
        if ([
          for (final c in costChoiceList())
            if (c.part == part && !c.current) c
        ]
            case final others when others.isNotEmpty)
          part:
              others.fold(0.0, (least, c) => c.delta < least ? c.delta : least)
    };
    return ListView(
        key: PageStorageKey('cost-stage-rows-${stop.stage}'),
        padding: const EdgeInsets.fromLTRB(20, 6, 20, CostHomePart.costFoot),
        children: [
          Transform.translate(
              offset: const Offset(-10, 0),
              child: _head(this.costStageName(stop.stage),
                  stop.missing.isEmpty
                      ? '≈ ${costShort(amount.round(), cur)}'
                      : atLeast(costShort(amount.round(), cur)),
                  back: tr3(
                      '盖房的路', 'Құрылыс жолы', 'Путь стройки', 'The way there',
                      ky: 'Курулуш жолу', uz: 'Qurilish yoʻli'),
                  onBack: closeStop,
                  trailing: _readAloud(stop, made))),
          if (e.total > 0)
            Text(
                '${_share(amount, e.total)} · ${tr3('盖完这一步累计 ${shortCash(stop.step.due)}', 'осыған дейін барлығы ${shortCash(stop.step.due)}', 'к концу этапа всего ${shortCash(stop.step.due)}', '${shortCash(stop.step.due)} spent by its end', ky: 'ушуга чейин баары ${shortCash(stop.step.due)}', uz: 'shugacha jami ${shortCash(stop.step.due)}')}',
                key: const Key('cost-stage-due'),
                style: small),
          if (stop.missing.isNotEmpty)
            factRow(
                tr3(
                    '${buyNames(stop.missing)}没有价格',
                    'Бағасы жоқ: ${buyNames(stop.missing)}',
                    'Без цены: ${buyNames(stop.missing)}',
                    'No price: ${buyNames(stop.missing)}',
                    ky: 'Баасы жок: ${buyNames(stop.missing)}',
                    uz: 'Narxsiz: ${buyNames(stop.missing)}'),
                '',
                key: const Key('cost-stage-gaps'),
                onTap: () => openCostPage('gaps')),
          pageHeading(tr3('由什么组成', 'Неден тұрады', 'Из чего складывается',
              'What it is made of',
              ky: 'Эмнеден турат', uz: 'Nimadan iborat')),
          ...pageRows([
            if (goods.isNotEmpty)
              factRow(
                  '$materialsName · ${tr3('${goods.length} 种', '${goods.length} түрі', '${goods.length} видов', '${goods.length} kinds', ky: '${goods.length} түрү', uz: '${goods.length} xil')}',
                  costCash(made.materials.round(), cur),
                  key: const Key('cost-stage-buy'),
                  onTap: list),
            if (goods.isEmpty && made.materials > 0)
              factRow(materialsName, costCash(made.materials.round(), cur)),
            if (labour)
              factRow(
                  tr3('师傅的工钱', 'Шеберлер жұмысы', 'Работа мастеров',
                      'The builders',
                      ky: 'Усталардын иши', uz: 'Ustalar ishi'),
                  costCash(made.labour.round(), cur),
                  key: const Key('cost-stage-labour')),
            if (made.services > 0)
              factRow(servicesName, costCash(made.services.round(), cur)),
            // The sum the house taken apart is marked with.
            if (made.reserve > 0)
              factRow(worksName, costCash(made.before.round(), cur),
                  key: const Key('cost-stage-works'), strong: true),
            if (made.reserve > 0)
              factRow(
                  e.reserveOnMaterials
                      ? reserveName
                      : '$reserveName ${e.contingencyPct}%',
                  costCash(made.reserve.round(), cur),
                  key: const Key('cost-stage-reserve')),
          ]),
          if (goods.length > 1) ...[
            pageHeading(tr3(
                '最贵的', 'Ең қымбаты', 'Самое дорогое', 'What costs most',
                ky: 'Эң кымбаты', uz: 'Eng qimmati')),
            for (final g in goods.take(3))
              goodsRow(g, key: ValueKey('cost-top-${g.first.line.id}')),
            if (goods.length > 3)
              factRow(
                  tr3(
                      '还有 ${goods.length - 3} 种',
                      'Тағы ${goods.length - 3} материал',
                      'Ещё материалов: ${goods.length - 3}',
                      '${goods.length - 3} more',
                      ky: 'Дагы ${goods.length - 3} материал',
                      uz: 'Yana ${goods.length - 3} ta material'),
                  '',
                  key: const Key('cost-stage-rest'),
                  onTap: list),
          ],
          if (labour || ways.isNotEmpty) ...[
            pageHeading(tr3('省一点', 'Арзандату', 'Сделать дешевле', 'Spend less',
                ky: 'Арзандатуу', uz: 'Arzonlashtirish')),
            if (labour)
              SwitchListTile.adaptive(
                  key: const Key('cost-self'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                      tr3('这一步自己干', 'Өзіміз саламыз', 'Делаем сами',
                          'We build it ourselves',
                          ky: 'Өзүбүз курабыз', uz: 'Oʻzimiz quramiz'),
                      style: TextStyle(fontSize: 16, color: t.ink)),
                  subtitle: other == null || (other - e.total).abs() < 1000
                      ? null
                      : Text(
                          '${other < e.total ? '−' : '+'}${shortCash((other - e.total).abs())}',
                          style: TextStyle(
                              fontSize: 14,
                              color: other < e.total ? t.ok : t.muted,
                              fontFeatures: _figures)),
                  value: self,
                  onChanged: (v) {
                    for (final s in stages) {
                      action('SetCost', {'selfStage': s, 'self': v});
                    }
                  }),
            for (final MapEntry(key: part, value: least) in ways.entries)
              factRow(
                  tr3(
                      '${costPartName(part)}换个做法',
                      '${costPartName(part)}: басқа түрі',
                      '${costPartName(part)}: другой вариант',
                      '${costPartName(part)}: another way',
                      ky: '${costPartName(part)}: башка түрү',
                      uz: '${costPartName(part)}: boshqa turi'),
                  least > -1000
                      ? ''
                      : tr3(
                          '最多省 ${shortCash(-least)}',
                          '−${shortCash(-least)} дейін',
                          'до −${shortCash(-least)}',
                          'up to −${shortCash(-least)}',
                          ky: '−${shortCash(-least)} чейин',
                          uz: '−${shortCash(-least)} gacha'),
                  key: ValueKey('cost-way-$part'),
                  onTap: () => openCostPage('part:$part')),
          ],
          const SizedBox(height: 14),
          Semantics(
              button: true,
              expanded: stageMore,
              child: InkWell(
                  key: const Key('cost-stage-more'),
                  onTap: () {
                    Haptic.tick();
                    update(() => stageMore = !stageMore);
                  },
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(children: [
                        Expanded(
                            child: Text(
                                tr3('每项工程和付款', 'Жұмыстар мен төлем',
                                    'Работы и оплата', 'Works and payments',
                                    ky: 'Иштер жана төлөм',
                                    uz: 'Ishlar va toʻlov'),
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: t.ink))),
                        Icon(stageMore ? YIcons.chevronUp : YIcons.chevronDown,
                            size: 18, color: t.muted),
                      ])))),
          if (stageMore) ...stageRows(steps, stop.step),
        ]);
  }

  /// A stop read out: its name, its sum and what that is made of.
  Widget? _readAloud(JourneyStop stop, CostMakeup made) {
    final reader = ReplyReader.current;
    if (reader == null || !reader.available) return null;
    String cash(double v) => shortCash(v);
    return ReadAloudButton(
        reader: reader,
        text: [
          '${this.costStageName(stop.stage)}: ${cash(stop.step.amount)}.',
          if (made.materials > 0) '$materialsName ${cash(made.materials)}.',
          if (made.labour > 0) '$labourName ${cash(made.labour)}.',
          if (made.services > 0) '$servicesName ${cash(made.services)}.',
          if (made.reserve > 0) '$reserveName ${cash(made.reserve)}.',
        ].join(' '));
  }

  /// A part of the house: what it costs, the other ways of building it and
  /// what it takes.
  Widget costPartBody(CostBreakdown split, PartCost part) {
    final t = Tokens.of(context);
    final e = split.estimate;
    return ListView(
        key: PageStorageKey('cost-part:${part.part}'),
        padding: const EdgeInsets.fromLTRB(20, 6, 20, CostHomePart.costFoot),
        children: [
          Transform.translate(
              offset: const Offset(-10, 0),
              child: _head(costPartName(part.part),
                  '≈ ${costShort(part.budget.round(), e.currency)}',
                  back: tr3('返回', 'Артқа', 'Назад', 'Back',
                      ky: 'Артка', uz: 'Orqaga'),
                  onBack: costBackStep)),
          if (e.total > 0)
            Text(
                [
                  _share(part.budget, e.total),
                  if (e.contingency >= 1) withReserve(part.budget, e),
                ].join('\n'),
                key: const Key('cost-part-basis'),
                style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    color: t.muted,
                    fontFeatures: _figures)),
          const SizedBox(height: 12),
          costMadeOf(part, e.currency),
          partCalculation(split, part),
          ...partCostRows(split, part, t, head: false),
          ...partPlaceRows(part.part),
        ]);
  }
}
