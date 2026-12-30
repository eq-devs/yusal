import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/cost/cost_form.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';

/// Which prices the total still leans on: what has none, what is out of
/// date, what waits for a delivery price, and the examples, the biggest
/// sums first.
extension CostGapsPart on HouseEditorState {
  String get gapsTitle =>
      tr3('核对价格', 'Бағаларды тексеру', 'Проверить цены', 'Check the prices',
          ky: 'Бааларды текшерүү', uz: 'Narxlarni tekshirish');

  /// Official prices are called old after this many days (yusal-api's
  /// resolver says the same).
  static const _oldAfter = 75;

  Widget gapsPage() {
    final t = Tokens.of(context);
    final e = estimate;
    final cur = e.currency;
    final none = [
      for (final c in e.purchases)
        if (c.price == null) c
    ];
    final delivery = [
      for (final m in e.marketLines)
        if (m.deliveryPending) m
    ];
    final waiting = [
      for (final m in e.marketLines)
        if (!m.priced) m
    ];
    final before =
        dayText(DateTime.now().subtract(const Duration(days: _oldAfter)));
    final old = [
      for (final c in e.purchases)
        if (c.source == PriceSource.region &&
            c.total > 0 &&
            (c.quote?.date ?? '').compareTo(before) < 0)
          c
    ]..sort((a, b) => b.total.compareTo(a.total));
    final examples = [
      for (final c in e.purchases)
        if (c.price != null && c.source == PriceSource.example && c.total > 0) c
    ]..sort((a, b) => b.total.compareTo(a.total));
    // Lines priced whole: services, fees and what the list does not cover.
    final works = [
      for (final l in e.lines)
        if (!l.custom &&
            l.kit.isEmpty &&
            l.source == PriceSource.example &&
            l.total > 0)
          l
    ]..sort((a, b) => b.total.compareTo(a.total));
    // The five that move the total most, whichever kind they are.
    final top = ([
      for (final c in examples) (c.total + 0.0, c as Object),
      for (final l in works) (l.total + 0.0, l as Object),
    ]..sort((a, b) => b.$1.compareTo(a.$1)))
        .take(5)
        .toList();
    final first = {for (final (_, o) in top) o};
    examples.removeWhere(first.contains);
    works.removeWhere(first.contains);
    Widget work(CostLine l) => moneyRow(
        key: ValueKey('gap-line-${l.key}'),
        name: l.name ?? costLineName(l.key),
        amount: costCash(l.total.round(), cur),
        sum: '${costCash(l.price, cur)}/${unitName(l.unit)}',
        onTap: () => editPrice(l, cur));
    Widget product(MaterialCost c) => moneyRow(
        key: ValueKey('gap-${buyId(c)}'),
        name: buyName(c.line.key),
        about: [c.line.detail, c.quote?.date ?? '']
            .where((s) => s.isNotEmpty)
            .join(' · '),
        amount: c.price == null ? awaitingQuoteLabel : costCash(c.total, cur),
        sum: c.price == null
            ? materialQuantity(c.line)
            : '${costCash(c.price!, cur)}/${unitName(c.unit)}',
        onTap: () => editMaterialPrice(c, cur));
    List<Widget> group(String title, List<Widget> rows, num sum) => rows.isEmpty
        ? const []
        : [
            pageHeading(title,
                value: sum > 0 ? costCash(sum.round(), cur) : '${rows.length}'),
            ...pageRows(rows),
          ];
    return costPageList('gaps', [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        sourceBar(e),
        ...group(
            top.length == 1
                ? tr3(
                    '这一项还在用示例价',
                    'Осы бір жол әлі үлгі бағамен',
                    'Одна позиция ещё по примерной цене',
                    'One item still at an example price',
                    ky: 'Бир сап дагы эле үлгү баада',
                    uz: 'Bitta qator hali namuna narxda')
                : tr3(
                    '金额最大的 ${top.length} 项还在用示例价',
                    'Ең қымбат ${top.length} жол әлі үлгі бағамен',
                    'Самые дорогие по примерной цене: ${top.length}',
                    'The ${top.length} biggest still at example prices',
                    ky: 'Эң кымбат ${top.length} сап дагы эле үлгү баада',
                    uz: 'Eng qimmat ${top.length} qator hali namuna narxda'),
            [
              for (final (_, o) in top)
                o is MaterialCost ? product(o) : work(o as CostLine)
            ],
            top.fold(0.0, (s, x) => s + x.$1)),
        ...group(
            tr3('还没有价格', 'Бағасы жоқ', 'Нет цены', 'No price yet',
                ky: 'Баасы жок', uz: 'Narxi yoʻq'),
            [
              for (final c in none) product(c),
              for (final m in waiting)
                factRow(marketPartName(m),
                    '${dec(m.quantity.toStringAsFixed(2))} ${unitName(m.unit)}',
                    onTap: reviewMarketPrices),
            ],
            0),
        ...group(
            tr3('运费没报', 'Жеткізу бағасы жоқ', 'Доставка без цены',
                'Delivery not priced',
                ky: 'Жеткирүү баасы жок', uz: 'Yetkazish narxi yoʻq'),
            [
              for (final m in delivery)
                factRow(marketPartName(m), costCash(m.amount!, cur),
                    onTap: reviewMarketPrices)
            ],
            0),
        ...group(
            tr3('价格旧了', 'Бағасы ескірген', 'Цена устарела', 'Prices gone old',
                ky: 'Баасы эскирген', uz: 'Narxi eskirgan'),
            [for (final c in old) product(c)],
            old.fold(0.0, (s, c) => s + c.total)),
        ...group(
            tr3(
                '其它示例价材料',
                'Үлгі бағалы басқа материалдар',
                'Другие материалы по примерной цене',
                'Other materials at example prices',
                ky: 'Үлгү баадагы башка материалдар',
                uz: 'Namuna narxdagi boshqa materiallar'),
            [for (final c in examples) product(c)],
            examples.fold(0.0, (s, c) => s + c.total)),
        ...group(
            tr3(
                '其它示例价整项',
                'Үлгі бағалы басқа қызметтер',
                'Другие работы по примерной цене',
                'Other whole items at example prices',
                ky: 'Үлгү баадагы башка кызматтар',
                uz: 'Namuna narxdagi boshqa xizmatlar'),
            [for (final l in works) work(l)],
            works.fold(0.0, (s, l) => s + l.total)),
        if (none.isEmpty &&
            waiting.isEmpty &&
            delivery.isEmpty &&
            old.isEmpty &&
            top.isEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(
                  tr3(
                      '每一项都有真实价格。',
                      'Әр жолдың нақты бағасы бар.',
                      'У каждой строки есть настоящая цена.',
                      'Every line has a real price.',
                      ky: 'Ар бир саптын чыныгы баасы бар.',
                      uz: 'Har bir qatorning haqiqiy narxi bor.'),
                  key: const Key('gaps-none'),
                  style: TextStyle(fontSize: 16, color: t.muted))),
      ]),
    ]);
  }

  /// The sum of the materials and services priced from each source, those
  /// that have one.
  List<(PriceSource, double)> _sourceSums(CostEstimate e) => [
        for (final s in PriceSource.values)
          if (e.lines.fold(0.0, (a, l) => a + l.from(s)) case final v
              when v > 0)
            (s, v)
      ];

  /// How much of the total comes from whose prices, one line under the
  /// figure; a tap lists what to price first.
  Widget sourceStrip(CostEstimate e) {
    final t = Tokens.of(context);
    final shown = _sourceSums(e);
    if (shown.isEmpty) return const SizedBox.shrink();
    return InkWell(
        key: const Key('cost-sources'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => openCostPage('gaps'),
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _sourceBands(shown, 6),
                  const SizedBox(height: 6),
                  Wrap(spacing: 12, runSpacing: 2, children: [
                    for (final (s, v) in shown)
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        ExcludeSemantics(child: priceMark(s)),
                        const SizedBox(width: 4),
                        Flexible(
                            child: Text('${costSourceName(s)} ${shortCash(v)}',
                                style: TextStyle(
                                    fontSize: 13,
                                    color: t.muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures()
                                    ]))),
                      ]),
                  ]),
                ])));
  }

  Widget _sourceBands(List<(PriceSource, double)> shown, double height) {
    final t = Tokens.of(context);
    final all = shown.fold(0.0, (a, s) => a + s.$2);
    Color colour(PriceSource s) => switch (s) {
          PriceSource.own => t.ink,
          PriceSource.region => t.muted,
          PriceSource.example => t.line,
        };
    return ExcludeSemantics(
        child: ClipRRect(
            borderRadius: BorderRadius.circular(height / 2),
            child: SizedBox(
                height: height,
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, (s, v)) in shown.indexed) ...[
                        if (i > 0) const SizedBox(width: 2),
                        Expanded(
                            flex: (v / all * 1000).ceil(),
                            child: ColoredBox(color: colour(s))),
                      ]
                    ]))));
  }

  /// The same with each share and sum on a line of its own.
  Widget sourceBar(CostEstimate e) {
    final t = Tokens.of(context);
    final shown = _sourceSums(e);
    final all = shown.fold(0.0, (a, s) => a + s.$2);
    if (all <= 0) {
      return Text(
          tr3('还没有可以核算的金额', 'Есептелетін сома жоқ', 'Пока нечего считать',
              'Nothing to add up yet',
              ky: 'Эсептеле турган сумма жок', uz: 'Hisoblanadigan summa yoʻq'),
          style: TextStyle(color: t.muted));
    }
    return Column(
        key: const Key('source-bar'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sourceBands(shown, 10),
          const SizedBox(height: 6),
          for (final (s, v) in shown)
            Row(children: [
              priceMark(s),
              const SizedBox(width: 10),
              Expanded(
                  child: factRow(costSourceName(s),
                      '${(v / all * 100).round()}% · ${costCash(v.round(), e.currency)}')),
            ]),
        ]);
  }
}
