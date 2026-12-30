import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// What the total takes in and how exact it is.
extension CostScopePart on HouseEditorState {
  /// Products whose amount is not measured on the drawings.
  Set<String> get roughGoods => {
        for (final l in estimate.lines)
          if (l.estimated)
            for (final k in kitShares(l)) k.product.line.id
      };

  Future<void> openScope() async {
    final to = await showMotionSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(builder: (context, again) {
              final t = Tokens.of(context);
              final e = estimate;
              Widget heading(String s) => Padding(
                  padding: const EdgeInsets.only(top: 22, bottom: 4),
                  child: Semantics(
                      header: true,
                      child: Text(s,
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: t.ink))));
              void go(String page) => Navigator.pop(context, page);
              return SafeArea(
                  child: SingleChildScrollView(
                      key: const Key('cost-scope-sheet'),
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Semantics(
                                header: true,
                                child: Text(
                                    tr3(
                                        '这个价格包含什么？',
                                        'Бұл бағаға не кіреді?',
                                        'Что входит в эту цену?',
                                        'What does this price include?',
                                        ky: 'Бул баага эмне кирет?',
                                        uz: 'Bu narxga nima kiradi?'),
                                    style: TextStyle(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w700,
                                        color: t.ink))),
                            costScopeRows(e, after: () => again(() {})),
                            const SizedBox(height: 14),
                            QuoteRow(
                                key: const Key('cost-plan-total'),
                                name: tr3('一共', 'Барлығы', 'Всего', 'In all',
                                    ky: 'Баары', uz: 'Jami'),
                                value: e.missing.isEmpty
                                    ? costCash(e.total.round(), e.currency)
                                    : atLeast(costCash(
                                        e.total.round(), e.currency))),
                            const SizedBox(height: 10),
                            Text(
                                [
                                  costLeftOutText(),
                                  if (e.missing.isEmpty)
                                    '${shortCash(e.perArea)} / $unitM2',
                                ].join('\n'),
                                key: const Key('cost-left-out'),
                                style: TextStyle(
                                    fontSize: 14,
                                    height: 1.4,
                                    color: t.muted,
                                    fontFeatures: quoteFigures)),
                            heading(tr3(
                                '价格有多准？',
                                'Баға қаншалықты дәл?',
                                'Насколько точна цена?',
                                'How exact is it?',
                                ky: 'Баа канчалык так?',
                                uz: 'Narx qanchalik aniq?')),
                            ..._sure(e, go),
                            const SizedBox(height: 14),
                            ...pageRows([
                              factRow(
                                  tr3('换便宜的材料', 'Материалды арзанына ауыстыру',
                                      'Взять материалы дешевле',
                                      'Choose cheaper materials',
                                      ky: 'Материалды арзанына алмаштыруу',
                                      uz: 'Arzonroq material tanlash'),
                                  '',
                                  key: const Key('cost-plan-savings'),
                                  onTap: () => go('savings')),
                              factRow(heatTitle, '',
                                  key: const Key('cost-open-heat'),
                                  onTap: () => go('heat')),
                              factRow(costBasisTitle, '',
                                  key: const Key('cost-basis'),
                                  onTap: () => go('basis')),
                              factRow(siteTitle, '',
                                  key: const Key('open-site'),
                                  onTap: () => go('site')),
                            ]),
                          ])));
            }));
    if (to != null && mounted) openCostPage(to);
  }

  List<Widget> _sure(CostEstimate e, void Function(String page) go) {
    final goods = quoteGoods(e);
    final rough = roughGoods;
    String items(int n) => tr3(
        '$n 样', '$n материал', 'материалов: $n', '$n materials',
        ky: '$n материал', uz: '$n ta material');
    int by(PriceSource s) =>
        goods.where((g) => g.priced && g.first.source == s).length;
    final least = goods.where((g) => !g.priced).length;
    final guessed = goods.where((g) => rough.contains(g.id)).length;
    return [
      if (e.missing.isEmpty && e.high > e.low)
        QuoteRow(
            key: const Key('cost-range'),
            name: tr3('大概在', 'Шамамен', 'Примерно', 'About',
                ky: 'Болжол менен', uz: 'Taxminan'),
            value: range(e)),
      for (final (s, name) in [
        (
          PriceSource.example,
          tr3('按示例价', 'Үлгі бағамен', 'По примерным ценам',
              'At example prices',
              ky: 'Үлгү баа менен', uz: 'Namuna narxda')
        ),
        (
          PriceSource.region,
          tr3('按地区价', 'Аймақ бағасымен', 'По ценам региона',
              'At regional prices',
              ky: 'Аймак баасы менен', uz: 'Hudud narxida')
        ),
        (
          PriceSource.own,
          tr3('按你的价格', 'Өз бағаңызбен', 'По вашим ценам',
              'At your own prices',
              ky: 'Өз бааңыз менен', uz: 'Oʻz narxingizda')
        ),
      ])
        if (by(s) > 0)
          QuoteRow(
              key: ValueKey('sure-${s.name}'),
              name: name,
              value: items(by(s)),
              arrow: s == PriceSource.example,
              onTap: s == PriceSource.example ? () => go('gaps') : null),
      if (guessed > 0)
        QuoteRow(
            key: const Key('sure-rough'),
            name: tr3('用量是估算', 'Мөлшері шамамен', 'Количество примерное',
                'Amount estimated',
                ky: 'Өлчөмү болжолдуу', uz: 'Miqdori taxminiy'),
            value: items(guessed)),
      if (least > 0)
        QuoteRow(
            key: const Key('sure-missing'),
            name: tr3('没有价格', 'Бағасы жоқ', 'Нет цены', 'No price',
                ky: 'Баасы жок', uz: 'Narxi yoʻq'),
            value: items(least),
            warn: true,
            arrow: true,
            onTap: () => go('gaps')),
    ];
  }
}
