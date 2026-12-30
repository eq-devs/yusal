import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// What one part of the house comes to: its materials, other ways of
/// building it, and the sums behind the figure.
extension CostPartRowsPart on HouseEditorState {
  /// Where in the design a part that is a choice can be taken out.
  VoidCallback? costDesignLink(String part) => switch (part) {
        'chimney' => chooseChimneys,
        'balcony' => () {
            final doc = history.present;
            final i =
                doc.floors.indexWhere((f) => balconiesOn(doc, f.id).isNotEmpty);
            chooseBalconies(math.max(0, i));
          },
        'roof' || 'attic' => chooseRoof,
        'site' => () => showTab('site'),
        _ => null,
      };

  /// One part of the house: what it comes to as one figure, its materials
  /// with the main one first, the next three and the rest folded, other
  /// ways of building it, and the sums behind the figure for whoever asks.
  /// Without the [head] where the page already says the name and figure.
  List<Widget> partCostRows(CostBreakdown split, PartCost p, Tokens t,
      {bool head = true}) {
    final cur = split.estimate.currency;
    final total = split.estimate.total;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    final hidden = costHidden ?? const <String>{};
    final about = tr3('约', 'шамамен', 'около', 'about',
        ky: 'болжол менен', uz: 'taxminan');
    final have = tr3('已有', 'бар', 'есть', 'have', ky: 'бар', uz: 'bor');
    final spec = history.present.extras.cost;
    bool all(WallMaterial m) => split.owned.contains(m.key);
    bool some(WallMaterial m) => (split.ownedShare[m.key] ?? 0) > 0;
    String amountOf(WallMaterial m) => all(m)
        ? costCash(m.amount.round(), cur)
        : m.awaitingQuote && m.amount <= 0
            ? awaitingQuoteLabel
            : costCash((m.amount * split.buyShare(m.key)).round(), cur);
    String nameOf(WallMaterial m) =>
        '${costMaterialName(m.key)}${m.detail.isEmpty ? '' : ' ${m.detail}'}';
    String markOf(WallMaterial m) {
      final qty = spec.ownedQty[m.key];
      return all(m)
          ? have
          : some(m) && qty != null
              ? '$have ${costQty(qty / 100, m.unit)}'
              : '';
    }

    // What the whole house needs of a product: what "have some" is of.
    double needOf(WallMaterial m) => split.parts
        .expand((x) => x.rows)
        .where((r) => r.key == m.key)
        .fold(0.0, (s, r) => s + r.quantity);
    List<(String, VoidCallback)> menuOf(WallMaterial m, {bool main = false}) {
      return [
        if (!main)
          (costHideLabel, () => setCostHidden('m:${p.part}:${m.key}', true)),
        if (some(m))
          (
            tr3('取消“材料已有”', '«Бар» белгісін алу', 'Снять «уже есть»',
                'Not had after all',
                ky: '«Бар» белгисин алуу', uz: '«Bor» belgisini olib tashlash'),
            () => action('SetCost', {'ownedKey': m.key, 'owned': false})
          )
        else
          (
            tr3('材料已有 (全部)', 'Материал бар (түгел)', 'Материал уже есть (весь)',
                'Already have it (all)',
                ky: 'Материал бар (баары)', uz: 'Material bor (hammasi)'),
            () => action('SetCost', {'ownedKey': m.key, 'owned': true})
          ),
        (
          tr3('已有一部分…', 'Бір бөлігі бар…', 'Есть часть…', 'Have some of it…',
              ky: 'Бир бөлүгү бар…', uz: 'Bir qismi bor…'),
          () => editOwned(m, needOf(m))
        ),
        (
          tr3('改单价…', 'Бағасын өзгерту…', 'Изменить цену…', 'Change the price…',
              ky: 'Баасын өзгөртүү…', uz: 'Narxini oʻzgartirish…'),
          () => editRowPrice(m, cur)
        ),
      ];
    }

    Widget line(WallMaterial m, String key, {bool main = false}) => !head
        ? moneyRow(
            key: ValueKey(key),
            name: nameOf(m),
            about: [
              '$about ${costQty(m.quantity, m.unit)}',
              if (markOf(m).isNotEmpty) markOf(m),
            ].join(' · '),
            amount: amountOf(m),
            source: m.price == null || all(m) ? null : m.source,
            onTap: all(m) ? null : () => editRowPrice(m, cur),
            trailing: costRowMenu(t, key, menuOf(m, main: main)))
        : costLine(t,
            key: ValueKey(key),
            name: nameOf(m),
            note: [
              '$about ${costQty(m.quantity, m.unit)}',
              if (markOf(m).isNotEmpty) markOf(m),
            ].join(' · '),
            below: true,
            amount: amountOf(m),
            strong: main,
            struck: all(m),
            onAmount: all(m) ? null : () => editRowPrice(m, cur),
            menu: menuOf(m, main: main));

    final rows = <Widget>[
      if (head) ...[
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
              width: 12,
              height: 12,
              margin: const EdgeInsets.only(right: 8, bottom: 6),
              decoration: BoxDecoration(
                  color: costColor(p.part),
                  borderRadius: BorderRadius.circular(3))),
          Expanded(
              child: Text(costPartName(p.part),
                  key: const ValueKey('cost-part-title'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 16))),
          Text(costCash(p.budget.round(), cur),
              key: const ValueKey('cost-part-amount'),
              style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 20,
                  fontFeatures: [FontFeature.tabularFigures()])),
          const SizedBox(width: 6),
        ]),
        Text(
            '${tr3('占全屋 {p}%', 'бүкіл үйдің {p}%', '{p}% от всего дома', '{p}% of the whole house', ky: 'бүт үйдүн {p}%', uz: 'butun uyning {p}%').replaceAll('{p}', '${total <= 0 ? 0 : (p.budget / total * 100).round()}')} · ${tr3('材料和人工都算在内', 'материал мен жұмыс кіреді', 'материалы и работа', 'materials and labour', ky: 'материал жана иш кирет', uz: 'material va ish haqi')}',
            style: muted),
        const SizedBox(height: 4),
      ],
    ];
    // Other ways of building this part, each with what it does to the
    // whole budget; a tap stages the change until confirmation.
    final choiceRows = <Widget>[];
    final choices = [
      for (final c in costChoiceList())
        if (c.part == p.part) c
    ];
    for (final g in {for (final c in choices) c.group}) {
      choiceRows
        ..add(const SizedBox(height: 8))
        ..add(Text(
            '${tr3('换一种', 'Басқасы', 'Другой вариант', 'Another', ky: 'Башкасы', uz: 'Boshqasi')} · ${costGroupName(g)}',
            style: muted))
        ..add(const SizedBox(height: 4))
        ..add(Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in choices)
            if (c.group == g)
              GestureDetector(
                onLongPressStart: c.current
                    ? null
                    : (_) {
                        update(() => heldCostChoice = c);
                      },
                onLongPressEnd: (_) {
                  if (identical(heldCostChoice, c)) {
                    update(() => heldCostChoice = null);
                  }
                },
                onLongPressCancel: () {
                  if (identical(heldCostChoice, c)) {
                    update(() => heldCostChoice = null);
                  }
                },
                child: ChoiceChip(
                  key: ValueKey('cost-choice-$g-${c.value.name}'),
                  selected:
                      choices.contains(heldCostChoice ?? pendingCostChoice) &&
                              (heldCostChoice ?? pendingCostChoice)?.group == g
                          ? identical(heldCostChoice ?? pendingCostChoice, c)
                          : c.current,
                  label: Text(c.current
                      ? costChoiceName(c)
                      : '${costChoiceName(c)} ${costSigned(c.delta, cur)}'),
                  onSelected: (value) => update(() {
                    pendingCostChoice = value && !c.current ? c : null;
                  }),
                ),
              ),
        ]))
        ..add(Text(
            tr3(
                '长按预览全屋总价，轻点后确认更换',
                'Үй бағасын көру үшін басып тұрыңыз. Ауыстыру үшін түртіп, растаңыз.',
                'Удерживайте для просмотра суммы. Нажмите и подтвердите замену.',
                'Hold for the house total. Tap and confirm to change.',
                ky: 'Жалпы бааны көрүү үчүн басып туруңуз. Өзгөртүү үчүн тийип, ырастаңыз.',
                uz: 'Jami narx uchun bosib turing. Almashtirish uchun bosing va tasdiqlang.'),
            style: muted))
        ..addAll([
          for (final c in choices)
            if (c.group == g && !c.current)
              ...costCautionRows(g, c.value, t, name: costChoiceName(c)),
          for (final c in choices)
            if (c.group == g && identical(pendingCostChoice, c)) ...[
              trialTotal(c, cur, preview: false),
              FilledButton(
                key: ValueKey('cost-confirm-$g'),
                onPressed: () {
                  if (!costChoiceList().contains(c)) return;
                  clearCostTrial();
                  applyChoice(c);
                },
                child: Text(
                    '${tr3('确认更换', 'Ауыстыру', 'Заменить', 'Apply', ky: 'Алмаштыруу', uz: 'Almashtirish')} · ${costGroupName(g)}'),
              ),
            ],
        ]);
    }

    // On a phone the ways to build the part come before what it takes.
    if (!head) rows.addAll(choiceRows);
    final visible = [
      for (final m in p.rows)
        if (!hidden.contains('m:${p.part}:${m.key}')) m
    ];
    final folded = [
      for (final m in p.rows)
        if (hidden.contains('m:${p.part}:${m.key}')) m
    ];
    // The main material stays first and is never folded away.
    if (p.rows.isNotEmpty && !identical(visible.firstOrNull, p.rows.first)) {
      visible.insert(0, p.rows.first);
      folded.remove(p.rows.first);
    }
    if (visible.isEmpty) {
      rows.add(Text(
          tr3(
              '这部分没有要买的材料。',
              'Бұл бөлікте сатып алатын материал жоқ.',
              'Здесь нет материалов к покупке: считается по расценке.',
              'Nothing to buy here: it is priced as a whole.',
              ky: 'Бул бөлүктө сатып ала турган материал жок.',
              uz: 'Bu qismda xarid qilinadigan material yoʻq.'),
          style: muted));
    }
    for (var i = 0; i < visible.length && i < 4; i++) {
      final m = visible[i];
      rows.add(line(m, i == 0 ? 'cost-main' : 'cost-${m.key}', main: i == 0));
    }
    final rest = visible.skip(4).toList();
    if (rest.isNotEmpty) {
      final open = costMore;
      final sum =
          rest.fold(0.0, (s, m) => s + m.amount * split.buyShare(m.key));
      rows.add(costLine(t,
          key: const ValueKey('cost-other'),
          name:
              '${costMaterialName('other')} (${rest.length}) ${open ? '▾' : '▸'}',
          amount: costCash(sum.round(), cur),
          onTap: () => update(() => costMore = !costMore)));
      if (open) {
        for (final m in rest) {
          rows.add(Padding(
              padding: const EdgeInsets.only(left: 14),
              child: DefaultTextStyle.merge(
                  style: muted, child: line(m, 'cost-${m.key}'))));
        }
      }
    }
    rows.addAll(foldedRows(t, [
      for (final m in folded)
        ('m:${p.part}:${m.key}', nameOf(m), amountOf(m), null)
    ]));

    if (head) rows.addAll(choiceRows);
    // The sums behind the figure: the shopping list's priced products,
    // less what the family has, and the estimate's lines for this part.
    final awaiting = split.awaiting(p);
    rows
      ..add(const SizedBox(height: 4))
      ..add(InkWell(
          key: const ValueKey('cost-how'),
          onTap: () => update(() => costHow = !costHow),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                  '${tr3('这个数怎么算的', 'Бұл сан қалай шықты', 'Как получена сумма', 'How this figure is worked out', ky: 'Бул сан кантип чыкты', uz: 'Bu son qanday chiqdi')} ${costHow ? '▾' : '▸'}',
                  style: muted))));
    if (costHow) {
      rows.add(costLine(t,
          key: const ValueKey('cost-part-budget'),
          name: tr3(
              '预算里的材料和工程',
              'Сметадағы материал мен жұмыс',
              'Материалы и работы по смете',
              'Materials and works in the budget',
              ky: 'Сметадагы материал жана иш',
              uz: 'Smetadagi material va ishlar'),
          amount: costCash(p.materials.round(), cur)));
      if (p.labour > 0) {
        rows.add(costLine(t,
            key: const ValueKey('cost-part-labour'),
            name: tr3('人工', 'Жұмыс ақысы', 'Работа', 'Labour',
                ky: 'Иш акысы', uz: 'Ish haqi'),
            amount: costCash(p.labour.round(), cur)));
      }
      rows.add(costLine(t,
          key: const ValueKey('cost-purchase'),
          name: awaiting > 0
              ? tr3(
                  '其中要买的材料 (已报价部分)',
                  'Оның ішінде сатып алатын материал (бағасы барлары)',
                  'Из них закупка материалов (с ценой)',
                  'Of which materials to buy (priced part)',
                  ky: 'Анын ичинде сатып алуучу материал (баасы барлары)',
                  uz: 'Shundan xarid qilinadigan material (narxi borlari)')
              : tr3('其中要买的材料', 'Оның ішінде сатып алатын материал',
                  'Из них закупка материалов', 'Of which materials to buy',
                  ky: 'Анын ичинде сатып алуучу материал',
                  uz: 'Shundan xarid qilinadigan material'),
          amount: costCash(split.toBuy(p).round(), cur)));
    }
    if (awaiting > 0) {
      rows.add(Text(
          '$awaiting ${tr3('项待报价', 'бағасы жоқ', 'без цены', 'awaiting a quote', ky: 'баасы жок', uz: 'narxsiz')}',
          style: TextStyle(color: t.warn, fontSize: 13)));
    }
    final link = costDesignLink(p.part);
    rows.add(Wrap(spacing: 4, children: [
      if (p.rows.any((m) => m.quantity > 0))
        TextButton.icon(
            key: const ValueKey('cost-quote'),
            onPressed: () => shareCostQuote(split, p),
            icon: const Icon(YIcons.send, size: 16),
            label: Text(tr3(
                '找人报价', 'Баға сұрау', 'Запросить цену', 'Ask for a quote',
                ky: 'Баа суроо', uz: 'Narx soʻrash'))),
      if (link != null)
        TextButton(
            key: const ValueKey('cost-design-link'),
            onPressed: link,
            child: Text(tr3(
                '真的不做这一项？到设计里改',
                'Мүлде салмайсыз ба? Жобада өзгертіңіз',
                'Совсем не делать? Измените в проекте',
                'Not building it at all? Change the design',
                ky: 'Таптакыр курбайсызбы? Долбоордо өзгөртүңүз',
                uz: 'Umuman qurmaysizmi? Loyihada oʻzgartiring'))),
    ]));
    return rows;
  }
}
