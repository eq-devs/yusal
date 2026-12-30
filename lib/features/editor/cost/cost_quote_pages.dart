import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/analysis/structure_members.dart';
import 'package:yusal/features/editor/cost/cost_structure.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/cost/quote_steps.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/analysis/market_list.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render2d/structure_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/voice/state/reply_reader.dart';
import 'package:yusal/features/voice/widgets/read_aloud_button.dart';
import 'package:yusal/service/settings/settings.dart';

/// The rows under the house for what is looked at: a stage, the walls, one
/// wall, one product.
extension CostQuotePagesPart on HouseEditorState {
  static final _walls = Expando<Map<String, HouseWallCost>>();

  HouseWallCost quoteWallCost(HouseWall w) =>
      (_walls[estimate] ??= {})[wallPageOf(w.ref)] ??= houseWallCost(
          history.present, derived, w,
          estimate: estimate, book: priceBook);

  void openStop(String stage) => openCostPage('stage:$stage');

  /// Beside what is open rather than into it: the way back stays.
  void swapCost(String what) {
    final from = costTrail;
    if (what == costOpen) return;
    openCost(what);
    update(() => costTrail = from);
  }

  List<Widget> quoteRows(CostBreakdown split) {
    if (quoteStage case final s?) return _stage(split, s);
    if (quoteWalls case final p?) return _wallsRows(split, p);
    if (quoteWall case final w?) return _wall(split, w);
    if (quoteLine case (:final stage, :final line)?) return _line(stage, line);
    if (quoteGood case (:final good, :final stage)) return _good(good, stage);
    return quoteChangeRows();
  }

  /// What is looked at and what it comes to, with what stands under them.
  Widget quoteHead(String name, String sum, {Widget? trailing}) {
    final t = Tokens.of(context);
    return Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 2),
        child: Row(children: [
          Expanded(
              child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 14,
                  children: [
                Semantics(
                    header: true,
                    child: Text(name,
                        key: const Key('cost-inside-name'),
                        style: TextStyle(
                            fontSize: 21,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                            color: t.ink))),
                Text(sum,
                    key: const Key('cost-inside-amount'),
                    style: TextStyle(
                        fontSize: 22,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: t.ink,
                        fontFeatures: quoteFigures)),
              ])),
          if (trailing != null) trailing,
        ]));
  }

  Widget quoteUnder(String name, String value, {Key? key, Color? color}) {
    final t = Tokens.of(context);
    final style =
        TextStyle(fontSize: 14, color: t.muted, fontFeatures: quoteFigures);
    return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Wrap(
            key: key,
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            children: [
              Text(name, style: style),
              Text(value,
                  style: style.copyWith(
                      color: color ?? t.ink, fontWeight: FontWeight.w500)),
            ]));
  }

  Widget _note(String text, {Key? key}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(text,
          key: key,
          style: TextStyle(
              fontSize: 13, height: 1.35, color: Tokens.of(context).muted)));

  // --------------------------------------------------------------- a stage

  List<Widget> _stage(CostBreakdown split, String s) {
    final e = split.estimate;
    final stop = journeyFor(0).of(s)!;
    final made = costMakeup(e, stageCosts[s] ?? const []);
    final amount = quoteCash(stop.step.amount);
    final paid = paidSoFar[s] ?? 0;
    return [
      quoteHead(this.costStageName(s),
          stop.complete ? amount : atLeast(amount),
          trailing: _readAloud(stop, made)),
      quoteUnder(
          tr3('盖到这一步累计', 'Осы кезең біткенше барлығы', 'Всего к концу этапа',
              'In all by the end of it',
              ky: 'Ушул баскыч бүткүчө баары',
              uz: 'Shu bosqich oxirigacha jami'),
          quoteCash(stop.step.due),
          key: const Key('cost-stage-due')),
      if (paid > 0)
        quoteUnder(
            tr3('已付', 'Төленді', 'Оплачено', 'Paid',
                ky: 'Төлөндү', uz: 'Toʻlandi'),
            quoteCash(paid.toDouble()),
            key: const Key('cost-stage-paid'),
            color: Tokens.of(context).ok),
      if (stop.gaps.isNotEmpty)
        structureNotice(stop.gaps, key: const Key('cost-stage-structure')),
      if (stop.missing.isNotEmpty)
        QuoteNotice(
            key: const Key('cost-stage-gaps'),
            icon: YIcons.warning,
            warn: true,
            text: tr3(
                '${buyNames(stop.missing)}没有价格',
                'Бағасы жоқ: ${buyNames(stop.missing)}',
                'Без цены: ${buyNames(stop.missing)}',
                'No price: ${buyNames(stop.missing)}',
                ky: 'Баасы жок: ${buyNames(stop.missing)}',
                uz: 'Narxsiz: ${buyNames(stop.missing)}'),
            onTap: () => openCostPage('gaps')),
      if (s == 'walls') ...[
        for (final p in const ['outerWalls', 'innerWalls'])
          if ((split.of(p)?.budget ?? 0) > 0)
            QuoteRow(
                key: ValueKey('quote-part-$p'),
                name: costPartName(p),
                value: quoteSum(sumInStage(s, p)),
                arrow: true,
                onTap: () => openCostPage('part:$p')),
        for (final l in linesOf(s))
          if (memberLines.containsValue(l.key))
            QuoteRow(
                key: ValueKey('quote-member-${l.key}'),
                name: costLineName(l.key),
                value: quoteSum(lineSum(l)),
                arrow: true,
                onTap: () => openCostPage('line:$s/${l.key}')),
        const SizedBox(height: 10),
      ],
      ...goodsRows(quoteGoods(e, s), stage: s, first: s == 'openings' ? 99 : 5),
      ...makeupRows(made, e),
      ..._waysOf({
        for (final c in costChoiceList())
          if (quotePlace('part:${c.part}') == 'stage:$s' ||
              s == 'walls' && quotePlace('part:${c.part}')!.startsWith('part:'))
            c
      }),
      ..._handsOf(s, made, e),
      const SizedBox(height: 14),
      ...pageRows([
        if (s == 'walls') structureRow(),
        factRow(worksTitle, '',
            key: const Key('cost-stage-more'),
            onTap: () => openCostPage('works:$s')),
        factRow(marketStageTitle, '',
            key: const Key('cost-stage-buy'), onTap: () => openMarket(s)),
        ...partPlaceRows(s == 'found' ? 'foundation' : s),
      ]),
    ];
  }

  String get worksTitle => tr3(
      '每项工程和付款', 'Жұмыстар мен төлем', 'Работы и оплата', 'Works and payments',
      ky: 'Иштер жана төлөм', uz: 'Ishlar va toʻlov');
  String get marketStageTitle =>
      tr3('去采购', 'Сатып алуға өту', 'К закупке', 'To the shopping list',
          ky: 'Сатып алууга өтүү', uz: 'Xaridga oʻtish');

  /// The shopping list at a stage of the building.
  void openMarket(String stage) => update(() {
        costOpen = null;
        costTrail = const [];
        shoppingStage = [
          for (final k in stageCosts[stage] ?? const <String>[])
            if (estimate.purchases.any((c) => c.line.stage == k)) k
        ].firstOrNull;
        goodsSearch = null;
        costLens = 'list';
      });

  /// A stage's works one by one and what was paid for them.
  Widget worksPage(String stage) {
    final steps = [for (final s in journeyFor(0).stops) s.step];
    final step = steps.where((s) => s.stage == stage).firstOrNull;
    return costPageList(
        'works-$stage', step == null ? const [] : stageRows(steps, step));
  }

  /// Built by the family itself, the stage has no hands to pay.
  List<Widget> _handsOf(String s, CostMakeup made, CostEstimate e) {
    final t = Tokens.of(context);
    final stages = stageCosts[s] ?? const <String>[];
    final self = stages.any(e.selfBuild.contains);
    if (made.labour <= 0 && !self) return const [];
    final other =
        totalIf('SetCost', {'selfStage': stages.first, 'self': !self});
    return [
      const SizedBox(height: 8),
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
              : Text(quoteSigned(other - e.total),
                  style: TextStyle(
                      fontSize: 14,
                      color: other < e.total ? t.ok : t.muted,
                      fontFeatures: quoteFigures)),
          value: self,
          onChanged: (v) {
            for (final k in stages) {
              action('SetCost', {'selfStage': k, 'self': v});
            }
          }),
    ];
  }

  /// The other ways of building it, the cheapest first, each with what it
  /// does to the whole house. A tap tries it; nothing changes yet.
  List<Widget> _waysOf(Set<CostChoice> all) {
    final ways = [
      for (final c in all)
        if (!c.current) c
    ]..sort((a, b) => a.delta.compareTo(b.delta));
    if (ways.isEmpty) return const [];
    final id = 'ways ${costOpen ?? ''}';
    final shown = quoteMore.contains(id) || ways.length < 6
        ? ways
        : ways.take(4).toList();
    return [
      pageHeading(tr3(
          '换个做法', 'Басқаша салсақ', 'Построить иначе', 'Build it another way',
          ky: 'Башкача курсак', uz: 'Boshqacha qursak')),
      for (final c in shown)
        QuoteRow(
            key: ValueKey('try-${c.group}-${c.value.name}'),
            name: costChoiceName(c),
            note: costGroupName(c.group),
            value: c.delta.abs() < 500 ? '0' : quoteSigned(c.delta),
            less: c.delta < -500,
            icon: costCautionTexts(c.group, c.value).isEmpty
                ? null
                : YIcons.warning,
            onTap: () => openCostPage('try:${c.group}/${c.value.name}')),
      if (shown.length < ways.length)
        QuoteRow(
            key: const Key('quote-ways-rest'),
            name: tr3(
                '还有 ${ways.length - shown.length} 种',
                'Тағы ${ways.length - shown.length}',
                'Ещё ${ways.length - shown.length}',
                '${ways.length - shown.length} more',
                ky: 'Дагы ${ways.length - shown.length}',
                uz: 'Yana ${ways.length - shown.length}'),
            more: true,
            onTap: () => update(() => quoteMore.add(id))),
    ];
  }

  /// A stop read out: its name, its sum and what that is made of.
  Widget? _readAloud(JourneyStop stop, CostMakeup made) {
    final reader = ReplyReader.current;
    if (reader == null || !reader.available) return null;
    return ReadAloudButton(
        reader: reader,
        text: [
          '${this.costStageName(stop.stage)}: ${shortCash(stop.step.amount)}.',
          if (made.materials > 0)
            '$materialsName ${shortCash(made.materials)}.',
          if (made.labour > 0) '$labourName ${shortCash(made.labour)}.',
          if (made.services > 0) '$servicesName ${shortCash(made.services)}.',
          if (made.reserve > 0) '$reserveName ${shortCash(made.reserve)}.',
        ].join(' '));
  }

  // -------------------------------------------------- one line of a stage

  /// What one thing of a stage is made of, down to the products.
  List<Widget> _line(String stage, CostLine l) {
    final e = estimate;
    final shares = kitShares(l);
    final bought = shares.fold(0.0, (s, k) => s + k.amount);
    final labour = e.lineLabour(l);
    final before = l.total + labour;
    final services = l.total - bought;
    return [
      quoteHead(
          costLineName(l.key),
          l.missing.isEmpty
              ? quoteCash(lineSum(l))
              : atLeast(quoteCash(lineSum(l)))),
      if (l.quantity > 0 && l.unit.isNotEmpty)
        quoteUnder(this.costStageName(stage), quoteCount(l.quantity, l.unit),
            key: const Key('quote-line-size')),
      for (final k in shares)
        QuoteRow(
            key: ValueKey('quote-line-${k.product.line.id}'),
            name: buyName(k.product.line.key),
            note: k.product.line.detail,
            amount: _about(k.quantity, k.product.unit),
            value: quoteSum(k.amount.toDouble()),
            onTap: () => openCostPage('mat:$stage/${k.product.line.id}')),
      const SizedBox(height: 8),
      if (services >= 1)
        QuoteRow(
            name: shares.isEmpty ? materialsName : servicesName,
            value: quoteSum(services),
            low: true),
      if (labour > 0)
        QuoteRow(name: labourName, value: quoteSum(labour), low: true),
      if (e.reserveShare > 0)
        QuoteRow(
            name: e.reserveOnMaterials
                ? reserveName
                : '$reserveName ${e.contingencyPct}%',
            value: quoteSum(before * e.reserveShare),
            low: true),
    ];
  }

  // ------------------------------------------------------------- the walls

  /// A part of the house with its share of the reserve, as every sum here.
  double _partSum(CostBreakdown split, String part) =>
      (split.of(part)?.budget ?? 0) * (1 + split.estimate.reserveShare);

  List<Widget> _wallsRows(CostBreakdown split, String part) {
    final whole = _partSum(split, part);
    final reserve = 1 + split.estimate.reserveShare;
    final walls = [
      for (final w
          in houseWalls(history.present, derived, inner: part == 'innerWalls'))
        (w, quoteWallCost(w).before * reserve)
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    // Belts, lintels, columns and gables are no one wall's.
    final rest = whole - walls.fold(0.0, (s, w) => s + w.$2);
    return [
      quoteHead(costPartName(part), quoteCash(whole)),
      // What of it is built later than the walls themselves.
      for (final s in journeyFor(0).stops)
        if (s.stage != 'walls' && sumInStage(s.stage, part) >= 500)
          quoteUnder(
              tr3(
                  '其中在「${this.costStageName(s.stage)}」阶段',
                  'Оның ішінде «${this.costStageName(s.stage)}» кезеңінде',
                  'Из них на этапе «${this.costStageName(s.stage)}»',
                  'Of it, at "${this.costStageName(s.stage)}"',
                  ky: 'Анын ичинде «${this.costStageName(s.stage)}» баскычында',
                  uz: 'Shundan «${this.costStageName(s.stage)}» bosqichida'),
              quoteCash(sumInStage(s.stage, part)),
              key: ValueKey('cost-walls-later-${s.stage}')),
      for (final (i, (w, sum)) in walls.indexed)
        QuoteRow(
            key: ValueKey('cost-wall-$i'),
            name: wallName(w),
            note: '${quoteNumber(w.length / 1000)} × '
                '${quoteNumber(w.height / 1000)} $unitM',
            amount: '${quoteNumber(w.net)}\u00a0$unitM2',
            value: quoteSum(sum),
            onTap: () => openCostPage(wallPageOf(w.ref))),
      if (rest >= 500)
        QuoteRow(
            key: const Key('cost-walls-shared'),
            name: _sharedName(split.of(part)!),
            note: tr3('整栋一起算', 'Бүкіл үйге ортақ', 'Общее на весь дом',
                'For the whole house',
                ky: 'Бүт үйгө орток', uz: 'Butun uy uchun umumiy'),
            value: quoteSum(rest)),
      ..._waysOf({
        for (final c in costChoiceList())
          if (c.part == part) c
      }),
      const SizedBox(height: 14),
      ...pageRows([
        houseMasonryRow(inner: part == 'innerWalls'),
        ...partPlaceRows(part)
      ]),
    ];
  }

  /// What the walls of [p] have in common, by its lines.
  String _sharedName(PartCost p) => [
        for (final l in p.lines)
          if (const {'ringBeam', 'lintel', 'column', 'tieColumn'}
              .contains(l.key))
            workPackageName(l.key),
        if (p.part == 'outerWalls' && history.present.roof.pitched)
          tr3('山墙', 'Маңдай қабырға', 'Фронтоны', 'Gables',
              ky: 'Маңдай дубал', uz: 'Peshtoq devor'),
      ].join(', ');

  List<Widget> _wall(CostBreakdown split, HouseWall w) {
    final e = split.estimate;
    final cost = quoteWallCost(w);
    final block = history.present.extras.cost
        .wallProduct(wallId(w.ref), outside: !w.inner)
        .unit
        .key;
    Widget good(WallMaterial m) {
      final layer = w.inner ? null : wallLayerOf(m.key);
      final laid = m.key == block;
      return QuoteRow(
          key: ValueKey('quote-wall-${m.key}'),
          name: buyName(m.key),
          note: m.detail,
          amount: laid
              ? quoteCount(cost.blocks.toDouble(), 'pcs')
              : _about(m.quantity, m.unit),
          on: layer == null || !quoteLayers ? null : true,
          onTap: layer != null
              ? () => update(() => quoteLayers = true)
              : laid && quoteLayers
                  ? () => update(() => quoteLayers = false)
                  : null);
    }

    return [
      quoteHead(wallName(w), quoteCash(cost.before * (1 + e.reserveShare))),
      _area(w),
      for (final m in cost.goods)
        if (m.key != 'other' && m.parts.isEmpty) good(m),
      for (final m in cost.goods)
        if (m.key != 'other' && m.parts.isNotEmpty)
          for (final p in m.parts) good(p),
      const SizedBox(height: 8),
      QuoteRow(name: materialsName, value: quoteSum(cost.materials), low: true),
      if (cost.labour > 0)
        QuoteRow(name: labourName, value: quoteSum(cost.labour), low: true),
      if (e.reserveShare > 0)
        QuoteRow(
            name: e.reserveOnMaterials
                ? reserveName
                : '$reserveName ${e.contingencyPct}%',
            value: quoteSum(cost.before * e.reserveShare),
            low: true),
      if (quoteLayers)
        _note(
            tr3('图上把各层拉开了画。', 'Қабаттар сызбада алшақ көрсетілген.',
                'Слои на рисунке раздвинуты.', 'The layers are drawn apart.',
                ky: 'Катмарлар сүрөттө ажыратылып көрсөтүлгөн.',
                uz: 'Qatlamlar rasmda ajratib koʻrsatilgan.'),
            key: const Key('quote-wall-layers')),
      ...wallMasonryRows(w),
      Divider(height: 1, color: Tokens.of(context).line),
      ...pageRows([
        factRow(
            tr3('在平面图上看', 'Жоспарда көру', 'Показать на плане',
                'Show on the plan',
                ky: 'Планда көрүү', uz: 'Rejada koʻrish'),
            '',
            key: const Key('cost-wall-plan'),
            onTap: () => wallToPlan(w)),
      ]),
    ];
  }

  /// A share of what is bought; less than a tonne is said in kilos.
  String _about(double v, String unit) => unit == 't' && v < 1
      ? _about(v * 1000, 'kg')
      : '≈\u00a0${quoteCount(_round(v), unit)}';

  static double _round(double v) =>
      v >= 10 ? v.roundToDouble() : (v * 10).round() / 10;

  /// The wall, less its openings, is what is laid.
  Widget _area(HouseWall w) {
    final t = Tokens.of(context);
    Widget figure(String name, String value, {Color? color}) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(value,
                  style: TextStyle(
                      fontSize: 18,
                      height: 1.25,
                      fontWeight: FontWeight.w600,
                      color: color ?? t.ink,
                      fontFeatures: quoteFigures)),
              Text(name, style: TextStyle(fontSize: 13, color: t.muted)),
            ]);
    Widget sign(String s) =>
        Text(s, style: TextStyle(fontSize: 18, height: 1.25, color: t.muted));
    return Padding(
        key: const Key('quote-wall-area'),
        padding: const EdgeInsets.only(top: 6, bottom: 10),
        child: Wrap(spacing: 10, runSpacing: 6, children: [
          figure(
              tr3('整面墙', 'Қабырға', 'Стена', 'Wall', ky: 'Дубал', uz: 'Devor'),
              quoteNumber(w.gross)),
          if (w.open > 0) ...[
            sign('−'),
            figure(
                tr3('门窗', 'Терезе, есік', 'Окна, двери', 'Openings',
                    ky: 'Терезе, эшик', uz: 'Deraza, eshik'),
                quoteNumber(w.open)),
            sign('='),
            figure(
                tr3('要砌的', 'Қаланатын жер', 'Кладём', 'To lay',
                    ky: 'Каланчу жер', uz: 'Teriladigan'),
                '${quoteNumber(w.net)}\u00a0$unitM2',
                color: quoteAccent(t)),
          ] else
            sign(unitM2),
        ]));
  }

  // ------------------------------------------------------------- a product

  List<Widget> _good(QuoteGood g, String? stage) {
    final t = Tokens.of(context);
    final here = stage == null ? g : g.at(stage)!;
    final c = here.first;
    final cur = estimate.currency;
    final need = here.rows.fold(0.0, (s, r) => s + r.line.quantity);
    final used = here.rows.fold(
        0.0, (s, r) => s + r.line.parts.values.fold(0.0, (a, v) => a + v));
    final waste = c.line.waste;
    final packs = c.line.packs != null && c.line.packSize != null;
    final est = roughGoods.contains(g.id);
    final form = goodForm(g.key, c.line.unit, c.line.pack);
    final got = goodsGot;
    final begun = here.rows.any((r) => (got[r] ?? 0) > 0);
    final buying = leftToBuy(here.group, got);
    final left = buying.left;
    String buys(double v) =>
        quoteCount(v, buying.packs ? c.line.pack : c.line.unit);
    final bought = buys(buying.all - left);
    return [
      Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Semantics(
                    header: true,
                    child: Text(buyName(g.key),
                        key: const Key('cost-inside-name'),
                        style: TextStyle(
                            fontSize: 21,
                            height: 1.25,
                            fontWeight: FontWeight.w700,
                            color: t.ink))),
                if (g.detail.isNotEmpty)
                  Text(g.detail,
                      style: TextStyle(fontSize: 16, color: t.muted)),
              ])),
      Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(quoteCount(here.count, here.unit),
                        key: const Key('quote-count'),
                        style: TextStyle(
                            fontSize: 32,
                            height: 1.2,
                            letterSpacing: -0.5,
                            fontWeight: FontWeight.w700,
                            color: t.ink,
                            fontFeatures: quoteFigures))),
                Text(here.priced ? quoteCash(here.total) : awaitingQuoteLabel,
                    key: const Key('cost-inside-amount'),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: here.priced ? t.ink : t.warnText,
                        fontFeatures: quoteFigures)),
              ])),
      for (final s in g.stages)
        QuoteRow(
            key: ValueKey('quote-goes-$s'),
            number: stageNumber(s),
            name: this.costStageName(s),
            amount: quoteCount(g.at(s)!.count, g.unit),
            on: g.stages.length < 2 || stage == null ? null : stage == s,
            faint: stage != null && stage != s,
            onTap: g.stages.length < 2
                ? null
                : () => swapCost('mat:${stage == s ? '' : s}/${g.id}')),
      if (stage != null && g.stages.length > 1)
        QuoteRow(
            key: const Key('quote-goes-all'),
            name: tr3('整栋用量', 'Бүкіл үйге', 'На весь дом', 'The whole house',
                ky: 'Бүт үйгө', uz: 'Butun uyga'),
            amount: quoteCount(g.count, g.unit),
            more: true,
            onTap: () => swapCost('mat:/${g.id}')),
      pageHeading(tr3(
          '怎么算出来的', 'Қалай шықты', 'Как посчитано', 'How it is worked out',
          ky: 'Кантип чыкты', uz: 'Qanday hisoblandi')),
      if (used > 0)
        QuoteStep(
            key: const Key('quote-step-drawn'),
            kind: StepKind.drawn,
            form: form,
            name: tr3('按图纸要用', 'Сызба бойынша', 'По чертежу', 'By the drawings',
                ky: 'Чийме боюнча', uz: 'Chizma boʻyicha'),
            value: '${est ? '≈\u00a0' : ''}${quoteCount(used, c.line.unit)}'),
      if (waste > 0 && need - used > 0.005)
        QuoteStep(
            key: const Key('quote-step-spare'),
            kind: StepKind.spare,
            form: form,
            name:
                '${tr3('损耗预留', 'Қосымша қор', 'Запас на отходы', 'Spare for waste', ky: 'Кошумча запас', uz: 'Chiqindi uchun zaxira')} $waste%',
            value: '+${quoteCount(need - used, c.line.unit)}'),
      if (packs)
        QuoteStep(
            key: const Key('quote-step-packs'),
            kind: StepKind.packs,
            form: form,
            name: tr3('按整件买', 'Бүтіндей алу', 'Целыми', 'In whole ones',
                ky: 'Бүтүн алуу', uz: 'Butun olish'),
            note: '1 ${packName(c.line.pack)} = '
                '${quoteNumber(c.line.packSize!)} ${unitName(c.line.unit)}',
            value: quoteCount(here.count, here.unit)),
      QuoteStep(
          key: const Key('quote-price'),
          kind: StepKind.price,
          form: form,
          name: c.price == null
              ? tr3('单价', 'Бірлік бағасы', 'Цена за единицу', 'Unit price',
                  ky: 'Бирдиктин баасы', uz: 'Birlik narxi')
              : '${costCash(c.price!, cur)}/${unitName(c.unit)}',
          note: c.price == null ? '' : costSourceName(c.source),
          value: here.priced ? quoteCash(here.total) : awaitingQuoteLabel,
          strong: true,
          warn: c.price == null,
          trailing: YIcons.edit,
          onTap: () => editMaterialPrice(c, cur)),
      if (est)
        _note(tr3(
            '用量是估算的，下单前请和施工队核对。',
            'Мөлшері шамамен. Тапсырыс алдында құрылысшымен тексеріңіз.',
            'Количество примерное. Перед заказом сверьтесь с бригадой.',
            'The amount is estimated. Check with your builder before ordering.',
            ky: 'Өлчөмү болжолдуу. Буйрутма алдында бригада менен текшериңиз.',
            uz: 'Miqdor taxminiy. Buyurtmadan oldin brigada bilan tekshiring.')),
      if (placesOf(g).isEmpty)
        _note(tr3('模型里看不到', 'Модельде көрінбейді', 'На модели не видно',
            'Not seen in the model',
            ky: 'Моделде көрүнбөйт', uz: 'Modelda koʻrinmaydi')),
      const SizedBox(height: 6),
      QuoteNotice(
          key: const Key('quote-to-buy'),
          icon: YIcons.list,
          text: begun
              ? tr3(
                  '已买 $bought，还差 ${buys(left)}',
                  '$bought алынды, ${buys(left)} қалды',
                  'Куплено $bought, осталось ${buys(left)}',
                  '$bought bought, ${buys(left)} left',
                  ky: '$bought алынды, ${buys(left)} калды',
                  uz: '$bought olindi, ${buys(left)} qoldi')
              : marketStageTitle,
          onTap: () => openCostPage(buyId(c))),
    ];
  }
}
