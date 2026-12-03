part of '../page.dart';

/// What the cost panel last worked out, kept while the design, the wall
/// and the price list stay the same: the swaps price the house three
/// times over.
class CostPanelCache {
  CostPanelCache(this.doc, this.ref, this.book, this.cost, this.swaps);
  final HouseDocument doc;
  final WallRef ref;
  final PriceBook? book;
  final WallCost? cost;
  final List<UnitSwap> swaps;
}

/// The cost view of the 3D page: the estimate's total, and for a tapped
/// outside wall how many blocks or bricks it needs, what its materials and
/// its part of the budget come to, and what another unit would do.
extension _CostPanel on _HouseEditorState {
  Widget costToggle() => PillToggle(
      key: const ValueKey('scene-cost'),
      label: tr3('成本', 'Құны', 'Стоимость', 'Cost', ky: 'Наркы', uz: 'Narxi'),
      selected: costView,
      onChanged: (v) => update(() {
            costView = v;
            costPreview = null;
            costMore = false;
            scenePicked = null;
          }));

  String costCash(num v, Currency c) =>
      '${currencySymbol(c)} ${groupDigits(v)}';

  String costSourceName(PriceSource s, {bool recipe = false}) => recipe
      ? tr3('按材料价推算', 'материал бағасынан', 'по ценам материалов',
          'worked out from material prices',
          ky: 'материал баасынан', uz: 'material narxidan')
      : switch (s) {
          PriceSource.own => tr3(
              '你的报价', 'сіздің бағаңыз', 'ваша цена', 'your price',
              ky: 'сиздин баа', uz: 'sizning narxingiz'),
          PriceSource.region => tr3(
              '地区价', 'аймақ бағасы', 'цена региона', 'regional price',
              ky: 'аймак баасы', uz: 'hudud narxi'),
          PriceSource.example => tr3(
              '示例价', 'үлгі баға', 'примерная цена', 'example price',
              ky: 'үлгү баа', uz: 'namuna narx'),
        };

  String costMaterialName(String key) => switch (key) {
        'mortar' => tr3('砂浆 (水泥和砂)', 'Ерітінді (цемент пен құм)',
            'Раствор (цемент и песок)', 'Mortar (cement and sand)',
            ky: 'Эритме (цемент жана кум)', uz: 'Qorishma (sement va qum)'),
        'other' => tr3(
            '其他材料', 'Басқа материалдар', 'Прочие материалы', 'Other materials',
            ky: 'Башка материалдар', uz: 'Boshqa materiallar'),
        _ => buyName(key),
      };

  String costQty(double v, String unit) {
    final text =
        v >= 100 ? groupDigits(v) : dec(v.toStringAsFixed(v >= 10 ? 1 : 2));
    return '$text ${unitName(unit)}';
  }

  String get awaitingQuoteLabel =>
      tr3('待报价', 'баға күтілуде', 'ждёт цены', 'awaiting quote',
          ky: 'баа күтүлүүдө', uz: 'narx kutilmoqda');

  /// Works out the tapped wall, or takes it from the cache.
  CostPanelCache costFor(WallRef ref) {
    final doc = history.present;
    final c = costCache;
    if (c != null &&
        identical(c.doc, doc) &&
        c.ref == ref &&
        identical(c.book, priceBook)) {
      return c;
    }
    final e = estimate;
    return costCache = CostPanelCache(
        doc,
        ref,
        priceBook,
        wallCost(doc, derived, ref,
            currency: e.currency, book: priceBook, estimate: e),
        unitSwaps(doc, derived, ref, currency: e.currency, book: priceBook));
  }

  Widget costPanel() {
    final t = Tokens.of(context);
    final picked = scenePicked;
    final wall = picked is WallSource ? costFor(picked.wall) : null;
    final cost = wall?.cost;
    final e = cost == null ? estimate : null;
    final currency = cost?.currency ?? e!.currency;
    final total = cost?.houseTotal ?? e!.total;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    Widget totalRow() => Row(children: [
          Expanded(
              child: Text(
                  tr3('预算总额', 'Смета барлығы', 'Итого по смете', 'Budget total',
                      ky: 'Сметанын жыйындысы', uz: 'Smeta jami'),
                  style: muted)),
          Text(costCash(total, currency),
              key: const ValueKey('cost-total'),
              style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()])),
        ]);
    final body = <Widget>[];
    void put(Widget w) => body.add(w);
    void putAll(Iterable<Widget> w) => body.addAll(w);
    if (cost == null) {
      put(Text(
          picked == null
              ? tr3(
                  '点一面外墙，看它要多少砖、多少钱',
                  'Сыртқы қабырғаны басыңыз: қанша блок, қанша ақша',
                  'Нажмите на наружную стену: сколько блоков и сколько денег',
                  'Tap an outside wall to see how many blocks it takes and what it costs',
                  ky: 'Сырткы дубалды басыңыз: канча блок, канча акча',
                  uz: 'Tashqi devorni bosing: qancha blok va qancha pul')
              : tr3(
                  '这一版先支持外墙。点一面外墙试试。',
                  'Әзірге тек сыртқы қабырғалар. Сыртқы қабырғаны басыңыз.',
                  'Пока только наружные стены. Нажмите на наружную стену.',
                  'Outside walls only for now. Tap an outside wall.',
                  ky: 'Азырынча сырткы дубалдар гана. Сырткы дубалды басыңыз.',
                  uz: 'Hozircha faqat tashqi devorlar. Tashqi devorni bosing.'),
          key: const ValueKey('cost-hint'),
          style: muted));
      put(const SizedBox(height: 6));
      put(totalRow());
    } else {
      putAll(wallCostRows(cost, wall!.swaps, t));
      put(Divider(height: 14, color: t.line));
      put(totalRow());
    }
    return Container(
        key: const ValueKey('cost-panel'),
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.3),
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        decoration: BoxDecoration(
            color: t.panel.withValues(alpha: 0.96),
            border: Border.all(color: t.line),
            borderRadius: BorderRadius.circular(14)),
        child: SingleChildScrollView(
            padding: const EdgeInsets.only(right: 6),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: body)));
  }

  List<Widget> wallCostRows(WallCost c, List<UnitSwap> swaps, Tokens t) {
    final doc = history.present;
    final w = c.wall;
    final cur = c.currency;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    const figures = [FontFeature.tabularFigures()];
    final floor = w.floor < doc.floors.length
        ? displayFloorName(doc.floors[w.floor].name)
        : '';
    final title = tr3('外墙', 'Сыртқы қабырға', 'Наружная стена', 'Outside wall',
        ky: 'Сырткы дубал', uz: 'Tashqi devor');
    final size =
        '${m2dp(w.length)} × ${m2dp(w.height)} m · ${tr3('扣掉门窗后', 'есік-терезесіз', 'без проёмов', 'net of openings', ky: 'эшик-терезесиз', uz: 'eshik-derazasiz')} ${dec(w.net.toStringAsFixed(1))} ${unitName('m2')}';
    String amountOf(WallMaterial m) => m.awaitingQuote && m.amount <= 0
        ? awaitingQuoteLabel
        : costCash(m.amount, cur);
    Widget row(String name, String qty, String amount,
            {bool strong = false, Key? key, VoidCallback? onTap}) =>
        InkWell(
            key: key,
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Expanded(
                      flex: 5,
                      child: Text(name,
                          style: TextStyle(
                              fontWeight:
                                  strong ? FontWeight.w600 : FontWeight.w400))),
                  Expanded(
                      flex: 4,
                      child: Text(qty,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontWeight:
                                  strong ? FontWeight.w600 : FontWeight.w400,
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
      row('${masonryUnitName(c.unit)}${main.detail.isEmpty ? '' : ' ${main.detail}'}',
          '$about ${groupDigits(c.pieces)} ${unitName('pcs')}', amountOf(main),
          strong: true, key: const ValueKey('cost-main')),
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
          '$about ${groupDigits(preview.pieces)} ${unitName('pcs')}',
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
                action('SetCost', {'outerUnit': u});
              },
              child: Text(tr3(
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
