import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// What a tapped wall comes to: how many blocks or bricks it needs, what
/// its materials and its part of the budget come to, and what another unit
/// would do.
extension CostWallRowsPart on HouseEditorState {
  /// Blocks or bricks taken off the pallet for one wall of [doc], the cut
  /// ones among them: what the shopping list counts too.
  int laidBlocks(WallRef ref, HouseDocument doc) =>
      wallLayout(doc, derived, ref)!.mothers;

  List<Widget> wallCostRows(WallCost c, List<UnitSwap> swaps, Tokens t) {
    final doc = history.present;
    final w = c.wall;
    final cur = c.currency;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    const figures = [FontFeature.tabularFigures()];
    final floor = w.floor < doc.floors.length
        ? displayFloorName(doc.floors[w.floor].name)
        : '';
    final title = w.inner
        ? tr3('内墙', 'Ішкі қабырға', 'Внутренняя стена', 'Inner wall',
            ky: 'Ички дубал', uz: 'Ichki devor')
        : tr3('外墙', 'Сыртқы қабырға', 'Наружная стена', 'Outside wall',
            ky: 'Сырткы дубал', uz: 'Tashqi devor');
    final size =
        '${m2dp(w.length)} × ${m2dp(w.height)} $unitM · ${tr3('扣掉门窗后', 'есік-терезесіз', 'без проёмов', 'net of openings', ky: 'эшик-терезесиз', uz: 'eshik-derazasiz')} ${dec(w.net.toStringAsFixed(1))} ${unitName('m2')}';
    String amountOf(WallMaterial m) => m.awaitingQuote && m.amount <= 0
        ? awaitingQuoteLabel
        : costCash(m.amount, cur);
    // Three columns are too narrow for large text.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    Widget row(String name, String qty, String amount,
            {bool strong = false, Key? key, VoidCallback? onTap}) =>
        InkWell(
            key: key,
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: large
                    ? Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                            Text(name,
                                style: TextStyle(
                                    fontWeight: strong
                                        ? FontWeight.w600
                                        : FontWeight.w400)),
                            if (qty.isNotEmpty) Text(qty),
                            Text(amount,
                                style: const TextStyle(fontFeatures: figures)),
                          ])
                    : Row(children: [
                        Expanded(
                            flex: 5,
                            child: Text(name,
                                style: TextStyle(
                                    fontWeight: strong
                                        ? FontWeight.w600
                                        : FontWeight.w400))),
                        Expanded(
                            flex: 4,
                            child: Text(qty,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                    fontWeight: strong
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    fontFeatures: figures))),
                        Expanded(
                            flex: 4,
                            child: Text(amount,
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontFeatures: figures))),
                      ])));
    final main = c.materials.first;
    final about = tr3('约', 'шамамен', 'около', 'about',
        ky: 'болжол менен', uz: 'taxminan');
    final rows = <Widget>[
      Text('$title · $floor',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
      Text(size, style: muted),
      const SizedBox(height: 6),
      // The blocks or bricks always come first and are never folded away.
      row(
          '${masonryUnitName(c.unit)}${main.detail.isEmpty ? '' : ' ${main.detail}'}',
          '${groupDigits(laidBlocks(c.wall.ref, history.present))} ${unitName('pcs')}',
          amountOf(main),
          strong: true,
          key: const ValueKey('cost-main')),
    ];
    void add(Widget w) => rows.add(w);
    for (final m in c.materials.skip(1)) {
      final open = m.key == 'other' && costMore;
      add(row(
          m.key == 'other'
              ? '${costMaterialName(m.key)} ${open ? '▾' : '▸'}'
              : costMaterialName(m.key),
          m.parts.isNotEmpty ? '' : '$about ${costQty(m.quantity, m.unit)}',
          amountOf(m),
          key: ValueKey('cost-${m.key}'),
          onTap: m.key == 'other'
              ? () => update(() => costMore = !costMore)
              : null));
      if (m.key == 'mortar' || open) {
        for (final p in m.parts) {
          add(Padding(
              padding: const EdgeInsets.only(left: 14),
              child: DefaultTextStyle.merge(
                  style: muted,
                  child: row(costMaterialName(p.key),
                      '$about ${costQty(p.quantity, p.unit)}', amountOf(p)))));
        }
      }
    }
    // Two different sums, named apart: the shopping list's priced products
    // and the estimate's line for laying this wall.
    final awaiting = c.awaitingQuote;
    add(Divider(height: 14, color: t.line));
    add(row(
        awaiting > 0
            ? tr3(
                '预计材料采购费 (已报价部分)',
                'Материал сатып алу (бағасы барлары)',
                'Закупка материалов (с ценой)',
                'Expected material spend (priced part)',
                ky: 'Материал сатып алуу (баасы барлары)',
                uz: 'Material xaridi (narxi borlari)')
            : tr3('预计材料采购费', 'Материал сатып алу', 'Закупка материалов',
                'Expected material spend',
                ky: 'Материал сатып алуу', uz: 'Material xaridi'),
        '',
        costCash(c.purchase, cur),
        key: const ValueKey('cost-purchase')));
    if (awaiting > 0) {
      add(Text(
          '$awaiting ${tr3('项待报价', 'бағасы жоқ', 'без цены', 'awaiting a quote', ky: 'баасы жок', uz: 'narxsiz')}',
          style: TextStyle(color: t.warn, fontSize: 13)));
    }
    final masonry = c.masonryBudget;
    if (masonry != null) {
      add(row(
          tr3('砌筑预算', 'Қалау сметасы', 'Кладка по смете', 'Masonry budget',
              ky: 'Тургузуу сметасы', uz: 'Terish smetasi'),
          '',
          costCash(masonry.amount, cur),
          key: const ValueKey('cost-masonry-budget')));
      add(Text(
          '${tr3('单价来源', 'Баға көзі', 'Источник цены', 'Price', ky: 'Баа булагы', uz: 'Narx manbai')}: ${costSourceName(masonry.source, recipe: masonry.recipe)}',
          style: muted));
    }
    if (c.budgetLabour > 0) {
      add(row(
          tr3('人工 (这面墙)', 'Жұмыс (осы қабырға)', 'Работа (эта стена)',
              'Labour (this wall)',
              ky: 'Иш (бул дубал)', uz: 'Ish haqi (shu devor)'),
          '',
          costCash(c.budgetLabour, cur)));
    }

    // Another unit for the outside walls: how many this wall would take
    // and what the whole budget would become. The unit is one setting for
    // every outside wall, so applying it says so.
    final now = swaps.where((s) => s.unit == c.unit).firstOrNull;
    final preview = costPreview == null || costPreview == c.unit
        ? null
        : swaps.where((s) => s.unit == costPreview).firstOrNull;
    add(const SizedBox(height: 8));
    add(Text(
        tr3('换一种墙体材料', 'Басқа материал', 'Другой материал стен',
            'Another wall material',
            ky: 'Башка материал', uz: 'Boshqa devor materiali'),
        style: muted));
    add(Wrap(spacing: 6, runSpacing: 6, children: [
      for (final s in swaps)
        ChoiceChip(
            key: ValueKey('cost-unit-${s.unit.name}'),
            label: Text(masonryUnitName(s.unit)),
            selected: (costPreview ?? c.unit) == s.unit,
            onSelected: (_) => update(() => costPreview = s.unit)),
    ]));
    if (preview != null && now != null) {
      final delta = preview.houseTotal - now.houseTotal;
      add(const SizedBox(height: 6));
      add(row(
          tr3('这面墙', 'Осы қабырға', 'Эта стена', 'This wall',
              ky: 'Бул дубал', uz: 'Shu devor'),
          '${groupDigits(laidBlocks(c.wall.ref, withChoice(history.present, w.inner ? 'innerUnit' : 'outerUnit', preview.unit)))} ${unitName('pcs')}',
          '',
          key: const ValueKey('cost-preview-pieces')));
      add(row(
          tr3('整栋预算变化', 'Бүкіл смета өзгерісі', 'Изменение всей сметы',
              'Whole budget change',
              ky: 'Бүт сметанын өзгөрүшү', uz: 'Butun smeta farqi'),
          '',
          '${delta > 0 ? '+' : delta < 0 ? '−' : ''}${costCash(delta.abs(), c.currency)}',
          key: const ValueKey('cost-preview-delta')));
      add(Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
              key: const ValueKey('cost-apply'),
              onPressed: () {
                final u = preview.unit;
                update(() => costPreview = null);
                action('SetCost', {w.inner ? 'innerUnit' : 'outerUnit': u});
              },
              child: Text(w.inner
                  ? tr3(
                      '应用到全部内墙',
                      'Барлық ішкі қабырғаға',
                      'Применить ко всем внутренним стенам',
                      'Apply to all inner walls',
                      ky: 'Бардык ички дубалдарга',
                      uz: 'Barcha ichki devorlarga')
                  : tr3(
                      '应用到全部外墙',
                      'Барлық сыртқы қабырғаға',
                      'Применить ко всем наружным стенам',
                      'Apply to all outside walls',
                      ky: 'Бардык сырткы дубалдарга',
                      uz: 'Barcha tashqi devorlarga')))));
    }
    return rows;
  }
}
