import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/budget_watch.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart'
    show marketDay;
import 'package:yusal/features/editor/engine/core/analysis/savings.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';

/// Ways to pay less, and how the house stands against what the family
/// means to spend.
extension CostSavingsPart on HouseEditorState {
  String get savingsTitle =>
      tr3('怎么省钱', 'Қалай үнемдеуге болады', 'Как сэкономить', 'Ways to save',
          ky: 'Кантип үнөмдөсө болот', uz: 'Qanday tejash mumkin');

  /// Several commands as one step, so one undo takes them all back.
  void applyTogether(List<(String, Map<String, dynamic>)> commands) {
    beginUndoGroup();
    for (final (kind, args) in commands) {
      action(kind, args);
    }
    endUndoGroup();
  }

  List<Saving> _savings() {
    final book = SiteLedger.of(history.present.extras.cost.details.events);
    final kept = savingsCache;
    if (kept != null &&
        identical(kept.$1, estimate) &&
        identical(kept.$2, history.present)) {
      return kept.$3;
    }
    final list = findSavings(history.present, derived, estimate,
        choices: costChoiceList(),
        need: (c) => needInUnit(c, book),
        today: marketDay(),
        book: priceBook);
    savingsCache = (estimate, history.present, list);
    return list;
  }

  Widget savingsPage() {
    final t = Tokens.of(context);
    final cur = estimate.currency;
    final list = _savings();
    String m(int mm) => dec('${mm / 1000}'.replaceAll(RegExp(r'\.0$'), ''));
    Widget row(Saving s) => moneyRow(
        key: ValueKey(
            'saving-${s.kind.name}-${s.product?.line.id ?? s.choice?.group ?? s.to}'),
        name: switch (s.kind) {
          SavingKind.offer => s.product!.line.detail.isEmpty
              ? buyName(s.product!.line.key)
              : '${buyName(s.product!.line.key)} ${s.product!.line.detail}',
          SavingKind.stock => tr3(
              '屋架木料买 ${m(s.to)} 米一根的',
              'Шатыр ағашын ${m(s.to)} метрлік алу',
              'Доски для крыши длиной ${m(s.to)} м',
              'Buy the roof timber in ${m(s.to)} m lengths',
              ky: 'Чатыр жыгачын ${m(s.to)} метрлик алуу',
              uz: 'Tom yogʻochini ${m(s.to)} metrlik olish'),
          SavingKind.choice =>
            '${costGroupName(s.choice!.group)}: ${costChoiceName(s.choice!)}',
        },
        about: [
          if (s.offer case final o?) o.offer.vendor,
          if (s.offer?.offer.delivery case final d? when d > 0)
            '${tr3('运费', 'жеткізу', 'доставка', 'delivery', ky: 'жеткирүү', uz: 'yetkazish')} ${costCash(d, cur)}',
          if (s.examplePrice)
            tr3(
                '按示例价算的，先问价',
                'үлгі бағамен, алдымен сұраңыз',
                'по примерной цене, сначала уточните',
                'at an example price; ask first',
                ky: 'үлгү баа менен, адегенде сураңыз',
                uz: 'namunaviy narxda, avval soʻrang'),
        ].join(' · '),
        amount: costSigned(s.delta, cur),
        onTap: () => applyTogether(s.commands));
    List<Widget> group(String title, List<Saving> of) => [
          if (of.isNotEmpty) ...[
            pageHeading(title),
            ...pageRows([
              for (final s in of)
                Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      row(s),
                      if (s.choice case final c?)
                        ...costCautionRows(c.group, c.value, t),
                    ]),
            ]),
          ]
        ];
    final same = [
      for (final s in list)
        if (s.kind != SavingKind.choice) s
    ];
    final other = [
      for (final s in list)
        if (s.kind == SavingKind.choice) s
    ];
    return costPageList('savings', [
      ...pageRows([budgetRow(), savingPlanRow()]),
      if (houseRoom case final room?)
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(roomText(room),
                key: const Key('cost-room'),
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: room.over ? t.warnText : t.ok))),
      if (list.isEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
                tr3(
                    '现在没有更省的办法。多问几家报价再来看。',
                    'Қазір арзанырақ жолы жоқ. Бірнеше ұсыныс алып, қайта қараңыз.',
                    'Дешевле пока никак. Соберите ещё предложения и загляните снова.',
                    'Nothing cheaper for now. Add more quotes and look again.',
                    ky: 'Азыр арзаныраак жолу жок. Дагы сунуш алып, кайра караңыз.',
                    uz: 'Hozircha arzonroq yoʻl yoʻq. Yana takliflar olib, qayta qarang.'),
                key: const Key('savings-none'),
                style: TextStyle(color: t.muted, fontSize: 15))),
      ...group(
          tr3('房子不变', 'Үй өзгермейді', 'Дом не меняется',
              'The house stays the same',
              ky: 'Үй өзгөрбөйт', uz: 'Uy oʻzgarmaydi'),
          same),
      ...group(
          tr3('换材料', 'Материалды ауыстыру', 'Другой материал',
              'Another material',
              ky: 'Материалды алмаштыруу', uz: 'Boshqa material'),
          other),
    ]);
  }

  /// What is left of the money for the house, or by how much it is passed;
  /// of what has a price, while something has none.
  BudgetRoom? get houseRoom => switch (history.present.extras.cost.target) {
        final int target =>
          budgetRoom(target, estimate.total, missing: estimate.missing.length),
        _ => null,
      };

  String roomText(BudgetRoom r, {bool short = true}) {
    final cur = estimate.currency;
    final v =
        short ? costShort(r.room.abs(), cur) : costCash(r.room.abs(), cur);
    final known = r.missing > 0;
    if (r.over) {
      return known
          ? tr3(
              '只算有价格的，已超预算 $v',
              'Бағасы барлары ғана: бюджеттен $v асты',
              'Только по известным ценам: сверх бюджета $v',
              'Priced part alone: over budget by $v',
              ky: 'Баасы барлары гана: бюджеттен $v ашты',
              uz: 'Faqat narxi borlari: byudjetdan $v oshdi')
          : tr3('超出预算 $v', 'Бюджеттен $v асты', 'Сверх бюджета $v',
              'Over budget by $v',
              ky: 'Бюджеттен $v ашты', uz: 'Byudjetdan $v oshdi');
    }
    return known
        ? tr3(
            '只算有价格的，预算还剩 $v',
            'Бағасы барлары ғана: бюджетте $v қалды',
            'Только по известным ценам: остаётся $v',
            'Priced part alone: $v left of the budget',
            ky: 'Баасы барлары гана: бюджетте $v калды',
            uz: 'Faqat narxi borlari: byudjetda $v qoldi')
        : tr3('预算还剩 $v', 'Бюджетте $v қалды', 'Остаётся $v от бюджета',
            '$v left of the budget',
            ky: 'Бюджетте $v калды', uz: 'Byudjetda $v qoldi');
  }

  /// What the family means to spend, theirs to say or to leave.
  Widget budgetRow() => factRow(
      tr3('打算花多少', 'Қанша жұмсамақсыз', 'Сколько готовы потратить',
          'What you mean to spend',
          ky: 'Канча коротмоксуз', uz: 'Qancha sarflamoqchisiz'),
      houseRoom == null
          ? notSaid
          : costCash(houseRoom!.limit, estimate.currency),
      key: const Key('cost-budget'),
      onTap: editCostTarget);
}
