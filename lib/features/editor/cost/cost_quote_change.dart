import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_estimate.dart';
import 'package:yusal/features/editor/engine/core/document/site_records.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/haptics/haptic.dart';
import 'package:yusal/service/settings/settings.dart';

/// What a change costs: the house before and after it, and where the money
/// went. A change of the plan is looked at after it is made; another way of
/// building before it is chosen.
extension CostQuoteChangePart on HouseEditorState {
  static final _tried = Expando<CostEstimate>();

  /// Keeps the house as it was before the plan was first changed, until the
  /// person has seen what that costs. A change made on the cost itself says
  /// so at once and is not kept for later.
  void keepQuoteWas(HouseDocument was, CostEstimate before) {
    final brief = tab == 'cost';
    if (quoteWas != null && !quoteWasBrief && !brief) return;
    if ((estimate.total - before.total).abs() < 1000 && quoteWas == null) {
      // Nothing to say of it, but what comes next is told from here.
      if (brief) return;
    }
    if (quoteWas != null && !quoteWasBrief && brief) return;
    quoteWas = (doc: was, estimate: before);
    quoteWasBrief = brief;
  }

  /// The note of a change made here has gone, and the change with it,
  /// unless its page is open.
  void dropBriefWas() {
    if (quoteWasBrief && costOpen != 'change') quoteWas = null;
  }

  CostEstimate estimateOf(CostChoice c) => _tried[c] ??=
      choiceEstimate(history.present, estimate, c, book: priceBook);

  List<Widget> quoteChangeRows() {
    final trial = quoteTrial;
    final was = quoteWas;
    final now = estimate;
    final (a, b) = trial != null
        ? (now, estimateOf(trial))
        : was != null
            ? (was.estimate, now)
            : (now, now);
    final x = quoteChange(a, b);
    final t = Tokens.of(context);
    final small = x.delta.abs() < 500;
    final here = costOpen ?? '';
    final goods = quoteMore.contains(here) || x.goods.length < 7
        ? x.goods
        : x.goods.take(5).toList();
    Widget side(bool before, double total) {
      final on = quoteBefore == before;
      return Expanded(
          child: Semantics(
              button: true,
              selected: on,
              child: Material(
                  color: !on
                      ? t.panel.withValues(alpha: 0)
                      : t.dark
                          ? Tokens.mix(t.ink, 0.2, t.bg)
                          : t.panel,
                  elevation: on ? 1 : 0,
                  shadowColor: Colors.black.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(13),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                      key: Key(before ? 'quote-before' : 'quote-after'),
                      onTap: on
                          ? null
                          : () {
                              Haptic.tick();
                              update(() => quoteBefore = before);
                            },
                      child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    before
                                        ? tr3('原来', 'Бұрын', 'Было', 'Before',
                                            ky: 'Мурун', uz: 'Oldin')
                                        : tr3('现在', 'Қазір', 'Стало', 'Now',
                                            ky: 'Азыр', uz: 'Hozir'),
                                    style: TextStyle(
                                        fontSize: 13, color: t.muted)),
                                FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(quoteCash(total),
                                        style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w600,
                                            color: t.ink,
                                            fontFeatures: quoteFigures))),
                              ]))))));
    }

    return [
      Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: Semantics(
              header: true,
              child: Text(
                  small
                      ? tr3('价格没有变', 'Баға өзгермейді', 'Цена не меняется',
                          'The price stays the same',
                          ky: 'Баа өзгөрбөйт', uz: 'Narx oʻzgarmaydi')
                      : x.delta < 0
                          ? tr3(
                              '便宜 ${quoteCash(-x.delta)}',
                              '${quoteCash(-x.delta)} арзан',
                              'Дешевле на ${quoteCash(-x.delta)}',
                              '${quoteCash(-x.delta)} less',
                              ky: '${quoteCash(-x.delta)} арзан',
                              uz: '${quoteCash(-x.delta)} arzon')
                          : tr3(
                              '贵 ${quoteCash(x.delta)}',
                              '${quoteCash(x.delta)} қымбат',
                              'Дороже на ${quoteCash(x.delta)}',
                              '${quoteCash(x.delta)} more',
                              ky: '${quoteCash(x.delta)} кымбат',
                              uz: '${quoteCash(x.delta)} qimmat'),
                  key: const Key('quote-delta'),
                  style: TextStyle(
                      fontSize: 22,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: x.delta < 0 && !small ? t.ok : t.ink,
                      fontFeatures: quoteFigures)))),
      if (trial != null) ...[
        Text('${costGroupName(trial.group)}: ${costChoiceName(trial)}',
            style: TextStyle(fontSize: 15, color: t.muted)),
        for (final (i, text)
            in costCautionTexts(trial.group, trial.value).indexed)
          Padding(
              key: ValueKey(
                  'cost-caution-${trial.group}-${trial.value.name}-$i'),
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(YIcons.warning, size: 18, color: t.warnText),
                    const SizedBox(width: 10),
                    Expanded(
                        child: Text(text,
                            style: TextStyle(
                                fontSize: 15, height: 1.35, color: t.ink))),
                  ])),
      ],
      const SizedBox(height: 10),
      Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
              color: Tokens.mix(t.ink, 0.06, t.bg),
              borderRadius: BorderRadius.circular(16)),
          child: Row(children: [side(true, a.total), side(false, b.total)])),
      const SizedBox(height: 6),
      for (final (s, v) in x.stages)
        QuoteRow(
            key: ValueKey('cost-delta-$s'),
            number: stageNumber(s),
            name: this.costStageName(s),
            value: quoteSigned(v),
            less: v < 0),
      if (goods.isNotEmpty)
        pageHeading(tr3('材料变化', 'Материал', 'Материалы', 'Materials',
            ky: 'Материал', uz: 'Material')),
      for (final g in goods)
        QuoteRow(
            key: ValueKey('quote-change-${g.key}-${g.detail}'),
            name: buyName(g.key),
            note: g.swapped ? '${g.was} → ${g.now}' : g.detail,
            amount: g.swapped || g.count.abs() < 0.05
                ? ''
                : '${g.count < 0 ? '−' : '+'}${quoteCount(g.count.abs(), g.unit)}',
            value: quoteSigned(g.amount),
            less: g.amount < 0),
      if (goods.length < x.goods.length)
        QuoteRow(
            key: const Key('quote-change-rest'),
            name: tr3(
                '还有 ${x.goods.length - goods.length} 样材料',
                'Тағы ${x.goods.length - goods.length} материал',
                'Ещё материалов: ${x.goods.length - goods.length}',
                '${x.goods.length - goods.length} more materials',
                ky: 'Дагы ${x.goods.length - goods.length} материал',
                uz: 'Yana ${x.goods.length - goods.length} ta material'),
            more: true,
            onTap: () => update(() => quoteMore.add(here))),
      const SizedBox(height: 20),
      trial != null ? _decide(trial) : _seen(),
    ];
  }

  Widget _two((Key, String, VoidCallback) no, (Key, String, VoidCallback) yes) {
    final t = Tokens.of(context);
    final small = OutlinedButton(
        key: no.$1,
        style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 52), foregroundColor: t.ink),
        onPressed: no.$3,
        child: Text(no.$2, textAlign: TextAlign.center));
    final main = FilledButton(
        key: yes.$1,
        style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
        onPressed: yes.$3,
        child: Text(yes.$2, textAlign: TextAlign.center));
    // One under the other where the words are too large to share a line.
    return MediaQuery.textScalerOf(context).scale(1) > 1.3
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [main, const SizedBox(height: 10), small])
        : Row(children: [
            Expanded(child: small),
            const SizedBox(width: 10),
            Expanded(child: main),
          ]);
  }

  Widget _decide(CostChoice c) => _two(
        (
          const Key('cost-cancel-choice'),
          tr3('不改了', 'Болдырмау', 'Отмена', 'Cancel',
              ky: 'Жокко чыгаруу', uz: 'Bekor qilish'),
          costBackStep
        ),
        (
          const Key('cost-apply-choice'),
          tr3('就这样改', 'Қолдану', 'Применить', 'Use this',
              ky: 'Колдонуу', uz: 'Qoʻllash'),
          () {
            Haptic.tick();
            costBackStep();
            applyChoice(c);
          }
        ),
      );

  Widget _seen() => _two(
        (
          const Key('quote-revert'),
          tr3('改回原来', 'Бұрынғысын қайтару', 'Вернуть как было',
              'Put it back',
              ky: 'Мурункусун кайтаруу', uz: 'Avvalgisini qaytarish'),
          revertQuote
        ),
        (
          const Key('quote-seen'),
          tr3('知道了', 'Түсінікті', 'Понятно', 'Got it',
              ky: 'Түшүнүктүү', uz: 'Tushunarli'),
          () {
            Haptic.tick();
            update(() {
              quoteWas = null;
              changeNote = null;
              changeWas = null;
            });
            costBackStep();
          }
        ),
      );

  /// The house as it was before the change, as one step that can itself be
  /// taken back. Payments and purchases written since stay.
  void revertQuote() {
    final was = quoteWas;
    if (was == null) return;
    Haptic.tick();
    // All that the page counts goes back, a price typed since too; what was
    // bought and paid stays, as with an undo.
    replaceDesign(withSiteRecords(was.doc, history.present));
    update(() {
      quoteWas = null;
      changeNote = null;
      changeWas = null;
    });
    costBackStep();
  }
}
