import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// What the pages of a phone's cost share: the way they come and go, a
/// line of money, the works of a stage, and where the prices come from.
extension PhoneCostPart on HouseEditorState {
  static const _figures = [FontFeature.tabularFigures()];

  void openCost(String? what) {
    final to = quotePlace(what);
    update(() {
      clearCostTrial();
      costOpen = to;
      costTrail = const [];
      costMore = false;
      costHow = false;
      scenePicked = null;
      quoteBack = false;
      quoteBefore = false;
      quoteLayers = false;
      // A page of its own leaves the tab it was opened from as it was.
      if (to != null && costPageName(to) == null) costLens = 'parts';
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
        // What the last change came to, over the foot of every page.
        if (changeNote != null && !quoteSaysChange)
          PositionedDirectional(
              start: PhoneLayoutPart.sideGap,
              end: PhoneLayoutPart.sideGap,
              bottom: costPageTitle != null
                  ? 16 + safeInsets.bottom
                  : PhoneLayoutPart.dockGap + 56 + 12,
              child: costChangeBar()),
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

  /// How far the house is built for this sum, and who does the work.
  /// [after] follows a choice, for a sheet to show what it did.
  Widget costScopeRows(CostEstimate e,
      {bool fill = true, VoidCallback? after}) {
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
              after?.call();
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
            if (v == e.allSelf) return;
            action('SetCost', {'selfAll': v});
            after?.call();
          }),
    ];
    return fill
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, name) in [
              tr3('造到哪一步', 'Қай күйге дейін', 'До какой готовности',
                  'How far to build',
                  ky: 'Кайсы абалга чейин', uz: 'Qaysi holatgacha'),
              tr3('谁来干', 'Кім салады', 'Кто строит', 'Who builds',
                  ky: 'Ким курат', uz: 'Kim quradi')
            ].indexed) ...[
              Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 6),
                  child: ExcludeSemantics(
                      child: Text(name,
                          style: TextStyle(
                              fontSize: 15, color: Tokens.of(context).muted)))),
              rows[i],
            ],
          ])
        : Wrap(spacing: 12, runSpacing: 8, children: rows);
  }

  Widget trialTotal(CostChoice choice, Currency currency,
          {bool preview = true}) =>
      Semantics(
          liveRegion: true,
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                  '${costChoiceName(choice)} · ${tr3('全屋', 'Үй', 'Весь дом', 'House', ky: 'Үй', uz: 'Uy')} '
                  '${costCash(choice.houseTotal.round(), currency)}'
                  '  (${costSigned(choice.delta, currency)})',
                  key: Key(
                      preview ? 'cost-preview-house' : 'cost-pending-house'),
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
      if (!self && work.isNotEmpty) ...[
        _heading(tr3('人工', 'Жұмыс ақысы', 'Работа', 'Labour',
            ky: 'Иш акысы', uz: 'Ish haqi')),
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
            'cost-stage-reserve-share',
            e.reserveOnMaterials
                ? reserveName
                : '$reserveName ${e.contingencyPct}%',
            made.reserve),
      ],
      _heading(tr3('付款', 'Төлем', 'Оплата', 'Payments',
          ky: 'Төлөм', uz: 'Toʻlovlar')),
      ...costPaidRows(steps, step, e.currency, t),
    ];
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
