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

/// The house split by part, kept while the design and the price list
/// stay the same.
class CostPartsCache {
  CostPartsCache(this.doc, this.book, this.parts);
  final HouseDocument doc;
  final PriceBook? book;
  final CostBreakdown parts;
}

/// The cost view of the 3D page: the estimate's total, and for a tapped
/// outside wall how many blocks or bricks it needs, what its materials and
/// its part of the budget come to, and what another unit would do.
extension _CostPanel on _HouseEditorState {
  Widget costToggle() => PillToggle(
      key: const ValueKey('scene-cost'),
      label: tr3('成本', 'Құны', 'Стоимость', 'Cost', ky: 'Наркы', uz: 'Narxi'),
      selected: costView,
      onChanged: (v) {
        update(() {
          costView = v;
          costPreview = null;
          costMore = false;
          costExplode = false;
          scenePicked = null;
        });
        if (v && costHidden == null) loadCostHidden();
      });

  /// Rows folded away on this device, by project: display only, so the
  /// budget and the design never change by it.
  String get costHiddenKey => 'cost_hidden_${widget.entry.id}';

  Future<void> loadCostHidden() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(costHiddenKey) ?? const <String>[];
    if (mounted) update(() => costHidden = {...list});
  }

  void setCostHidden(String key, bool hidden) {
    final next = {...?costHidden};
    hidden ? next.add(key) : next.remove(key);
    update(() => costHidden = next);
    SharedPreferences.getInstance()
        .then((p) => p.setStringList(costHiddenKey, next.toList()..sort()));
  }

  /// The 3D view's look in the cost view: the part looked at, and the
  /// house taken apart.
  CostLook get costLook {
    final picked = scenePicked;
    final focus = switch (picked) {
      PartSource(:final part) => part,
      OpeningSource() => 'openings',
      WallSource(:final wall) => costFor(wall).cost?.wall.inner == true
          ? 'innerWalls'
          : costFor(wall).cost == null
              ? null
              : 'outerWalls',
      _ => null,
    };
    return CostLook(focus: focus, explode: costExplode);
  }

  String costPartName(String part) => switch (part) {
        'foundation' => tr3('地基', 'Іргетас', 'Фундамент', 'Foundation',
            ky: 'Пайдубал', uz: 'Poydevor'),
        'outerWalls' => tr3('外墙', 'Сыртқы қабырғалар', 'Наружные стены',
            'Outside walls',
            ky: 'Сырткы дубалдар', uz: 'Tashqi devorlar'),
        'innerWalls' => tr3('内墙', 'Ішкі қабырғалар', 'Внутренние стены',
            'Inner walls',
            ky: 'Ички дубалдар', uz: 'Ichki devorlar'),
        'floors' => tr3('楼板', 'Аражабындар', 'Перекрытия', 'Floors',
            ky: 'Жабуулар', uz: 'Qavatlararo yopma'),
        'roof' =>
          tr3('屋顶', 'Шатыр', 'Кровля', 'Roof', ky: 'Чатыр', uz: 'Tom'),
        'attic' => tr3('阁楼', 'Мансарда', 'Мансарда', 'Attic',
            ky: 'Мансарда', uz: 'Mansarda'),
        'openings' => tr3('门窗', 'Есік-терезе', 'Окна и двери',
            'Windows and doors',
            ky: 'Эшик-терезе', uz: 'Eshik-derazalar'),
        'balcony' => tr3('阳台', 'Балкон', 'Балкон', 'Balcony',
            ky: 'Балкон', uz: 'Balkon'),
        'chimney' => tr3('烟囱和炉子', 'Мұржа мен пеш', 'Дымоход и печь',
            'Chimney and stove',
            ky: 'Мор жана меш', uz: 'Moʻri va pech'),
        'finish' => tr3('装修', 'Әрлеу', 'Отделка', 'Finishing',
            ky: 'Жасалга', uz: 'Pardozlash'),
        'mep' => tr3('水电暖', 'Инженерлік желілер', 'Инженерные сети',
            'Services',
            ky: 'Инженердик тармактар', uz: 'Muhandislik tarmoqlari'),
        'site' => tr3('院子', 'Аула', 'Участок', 'Plot',
            ky: 'Короо', uz: 'Hovli'),
        'general' => tr3('通用费用', 'Жалпы шығындар', 'Общие расходы',
            'General costs',
            ky: 'Жалпы чыгымдар', uz: 'Umumiy xarajatlar'),
        _ => tr3('自定义项', 'Өз жолдарыңыз', 'Свои статьи', 'Your own lines',
            ky: 'Өз саптарыңыз', uz: 'Oʻz qatorlaringiz'),
      };

  /// The house split by part, or the cached split.
  CostBreakdown costParts() {
    final doc = history.present;
    final c = costPartsCache;
    if (c != null && identical(c.doc, doc) && identical(c.book, priceBook)) {
      return c.parts;
    }
    final e = estimate;
    final parts = costBreakdown(doc, derived,
        currency: e.currency, book: priceBook, estimate: e);
    costPartsCache = CostPartsCache(doc, priceBook, parts);
    return parts;
  }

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
    final split = costParts();
    final e = split.estimate;
    final currency = e.currency;
    final total = cost?.houseTotal ?? e.total;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    final part = switch (picked) {
      PartSource(:final part) => split.of(part),
      OpeningSource() => split.of('openings'),
      _ => null,
    };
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
          const SizedBox(width: 8),
          // Taking the house apart sits by the total: it is about the
          // whole house.
          OutlinedButton.icon(
              key: const ValueKey('cost-explode'),
              style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: costExplode ? t.accentInk : null,
                  backgroundColor: costExplode ? t.accent : null),
              onPressed: () => update(() => costExplode = !costExplode),
              icon: const Icon(YIcons.layers, size: 16),
              label: Text(costExplode
                  ? tr3('合上', 'Жинау', 'Собрать', 'Put back',
                      ky: 'Чогултуу', uz: 'Yigʻish')
                  : tr3('拆解', 'Бөлшектеу', 'Разобрать', 'Take apart',
                      ky: 'Бөлүү', uz: 'Ajratish'))),
        ]);
    Widget ownedNote() {
      final n = split.owned.length;
      if (n == 0) return const SizedBox.shrink();
      return Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
              key: const ValueKey('cost-owned-note'),
              tr3('已有材料 {n} 项，少付 {x}', 'Бар материал: {n}, {x} аз төлейсіз',
                      'Уже есть материалов: {n}, платить меньше на {x}',
                      'Materials you have: {n}, paying {x} less',
                      ky: 'Бар материал: {n}, {x} аз төлөйсүз',
                      uz: 'Bor material: {n}, {x} kam toʻlaysiz')
                  .replaceAll('{n}', '$n')
                  .replaceAll('{x}', costCash(split.ownedAmount, currency)),
              style: TextStyle(color: t.ok, fontSize: 13)));
    }
    final body = <Widget>[];
    void put(Widget w) => body.add(w);
    void putAll(Iterable<Widget> w) => body.addAll(w);
    if (cost != null) {
      put(costBack(t));
      putAll(wallCostRows(cost, wall!.swaps, t));
      put(Divider(height: 14, color: t.line));
      put(totalRow());
      put(ownedNote());
    } else if (part != null) {
      put(costBack(t));
      putAll(partCostRows(split, part, t));
      put(Divider(height: 14, color: t.line));
      put(totalRow());
      put(ownedNote());
    } else {
      put(Text(
          tr3(
              '点房子的任何部分，或下面的一行，看它要多少材料、多少钱',
              'Үйдің кез келген бөлігін не төмендегі жолды басыңыз',
              'Нажмите на любую часть дома или строку ниже',
              'Tap any part of the house, or a line below, to see what it takes and costs',
              ky: 'Үйдүн каалаган бөлүгүн же төмөнкү сапты басыңыз',
              uz: 'Uyning istalgan qismini yoki quyidagi qatorni bosing'),
          key: const ValueKey('cost-hint'),
          style: muted));
      put(const SizedBox(height: 4));
      putAll(housePartRows(split, t));
      put(Divider(height: 14, color: t.line));
      put(totalRow());
      put(ownedNote());
    }
    return Container(
        key: const ValueKey('cost-panel'),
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
    final title = w.inner
        ? tr3('内墙', 'Ішкі қабырға', 'Внутренняя стена', 'Inner wall',
            ky: 'Ички дубал', uz: 'Ichki devor')
        : tr3('外墙', 'Сыртқы қабырға', 'Наружная стена', 'Outside wall',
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

  /// Back from a wall or a part to the whole house.
  Widget costBack(Tokens t) => Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
          key: const ValueKey('cost-back'),
          style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero),
          onPressed: () => update(() {
                scenePicked = null;
                costPreview = null;
                costMore = false;
              }),
          icon: const Icon(YIcons.chevronLeft, size: 16),
          label: Text(tr3('整栋房子', 'Бүкіл үй', 'Весь дом', 'Whole house',
              ky: 'Бүт үй', uz: 'Butun uy'))));

  String get costHideLabel => tr3('收起此项', 'Жасыру', 'Свернуть',
      'Fold away', ky: 'Жашыруу', uz: 'Yigʻish');

  String get costShowLabel => tr3('重新显示', 'Қайта көрсету', 'Показать снова',
      'Show again', ky: 'Кайра көрсөтүү', uz: 'Qayta koʻrsatish');

  /// One line of the cost panel: name, quantity, amount, and its "⋯".
  Widget costLine(Tokens t,
      {required String name,
      String qty = '',
      required String amount,
      Color? dot,
      bool strong = false,
      bool struck = false,
      Key? key,
      VoidCallback? onTap,
      List<(String, VoidCallback)> menu = const []}) {
    const figures = [FontFeature.tabularFigures()];
    final weight = strong ? FontWeight.w600 : FontWeight.w400;
    return InkWell(
        key: key,
        onTap: onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              if (dot != null)
                Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                        color: dot, borderRadius: BorderRadius.circular(3))),
              Expanded(
                  flex: 5,
                  child: Text(name, style: TextStyle(fontWeight: weight))),
              if (qty.isNotEmpty)
                Expanded(
                    flex: 4,
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(qty,
                            maxLines: 1,
                            style: TextStyle(
                                fontWeight: weight, fontFeatures: figures)))),
              Expanded(
                  flex: 4,
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(amount,
                          maxLines: 1,
                          style: TextStyle(
                              fontWeight: weight,
                              fontFeatures: figures,
                              color: struck ? t.muted : null,
                              decoration: struck
                                  ? TextDecoration.lineThrough
                                  : null)))),
              SizedBox(
                  width: 32,
                  height: 26,
                  child: menu.isEmpty
                      ? null
                      : PopupMenuButton<int>(
                          key: key is ValueKey<String>
                              ? ValueKey('${key.value}-menu')
                              : null,
                          padding: EdgeInsets.zero,
                          style: const ButtonStyle(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              minimumSize: WidgetStatePropertyAll(Size(26, 26))),
                          iconSize: 18,
                          icon: Icon(YIcons.more, size: 18, color: t.muted),
                          onSelected: (i) => menu[i].$2(),
                          itemBuilder: (context) => [
                                for (var i = 0; i < menu.length; i++)
                                  PopupMenuItem(
                                      value: i, child: Text(menu[i].$1)),
                              ])),
            ])));
  }

  /// The whole house, part by part, with the contingency apart: the lines
  /// add up to the total.
  List<Widget> housePartRows(CostBreakdown split, Tokens t) {
    final cur = split.estimate.currency;
    final hidden = costHidden ?? const <String>{};
    final rows = <Widget>[];
    final folded = <PartCost>[];
    for (final p in split.parts) {
      if (hidden.contains('p:${p.part}')) {
        folded.add(p);
        continue;
      }
      rows.add(costLine(t,
          key: ValueKey('cost-part-${p.part}'),
          dot: costPartColors[p.part],
          name: costPartName(p.part),
          amount: costCash(p.budget, cur),
          onTap: () => update(() {
                scenePicked = PartSource(p.part);
                costMore = false;
              }),
          menu: [(costHideLabel, () => setCostHidden('p:${p.part}', true))]));
    }
    final contingency = split.estimate.contingency;
    if (contingency > 0) {
      rows.add(costLine(t,
          key: const ValueKey('cost-contingency'),
          name:
              '${tr3('不可预见费', 'Күтпеген шығын', 'Непредвиденные', 'Contingency', ky: 'Күтүлбөгөн чыгым', uz: 'Kutilmagan xarajat')} ${split.estimate.contingencyPct}%',
          amount: costCash(contingency, cur)));
    }
    rows.addAll(foldedRows(
        t,
        [
          for (final p in folded)
            (
              'p:${p.part}',
              costPartName(p.part),
              costCash(p.budget, cur),
              costPartColors[p.part]
            )
        ]));
    return rows;
  }

  /// Lines folded away on this device: still in the total, listed under
  /// one line that opens them.
  List<Widget> foldedRows(
      Tokens t, List<(String, String, String, Color?)> folded) {
    if (folded.isEmpty) return const [];
    final open = costShowHidden;
    return [
      InkWell(
          key: const ValueKey('cost-folded'),
          onTap: () => update(() => costShowHidden = !costShowHidden),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                  '${tr3('已收起', 'Жасырылған', 'Свёрнуто', 'Folded away', ky: 'Жашырылган', uz: 'Yigʻilgan')} ${folded.length} ${tr3('项 (仍计入总额)', '(жиынтықта бар)', '(в итоге учтены)', '(still in the total)', ky: '(жыйынтыкта бар)', uz: '(jamida bor)')} ${open ? '▾' : '▸'}',
                  style: TextStyle(color: t.muted, fontSize: 13)))),
      if (open)
        for (final (key, name, amount, dot) in folded)
          DefaultTextStyle.merge(
              style: TextStyle(color: t.muted),
              child: costLine(t,
                  key: ValueKey('cost-folded-$key'),
                  dot: dot,
                  name: name,
                  amount: amount,
                  menu: [(costShowLabel, () => setCostHidden(key, false))])),
    ];
  }

  /// Where in the design a part that is a choice can be taken out.
  VoidCallback? costDesignLink(String part) => switch (part) {
        'chimney' => chooseChimneys,
        'balcony' => () {
            final doc = history.present;
            final i = doc.floors
                .indexWhere((f) => balconiesOn(doc, f.id).isNotEmpty);
            chooseBalconies(math.max(0, i));
          },
        'roof' || 'attic' => chooseRoof,
        'site' => () => showTab('site'),
        _ => null,
      };

  /// One part of the house: its materials with the main one first, the
  /// next three, the rest folded; what buying them comes to; its budget
  /// and labour.
  List<Widget> partCostRows(CostBreakdown split, PartCost p, Tokens t) {
    final cur = split.estimate.currency;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    final hidden = costHidden ?? const <String>{};
    final about = tr3('约', 'шамамен', 'около', 'about',
        ky: 'болжол менен', uz: 'taxminan');
    final have = tr3('已有', 'бар', 'есть', 'have', ky: 'бар', uz: 'bor');
    String amountOf(WallMaterial m) => split.owned.contains(m.key)
        ? costCash(m.amount, cur)
        : m.awaitingQuote && m.amount <= 0
            ? awaitingQuoteLabel
            : costCash(m.amount, cur);
    String nameOf(WallMaterial m) =>
        '${costMaterialName(m.key)}${m.detail.isEmpty ? '' : ' ${m.detail}'}${split.owned.contains(m.key) ? ' · $have' : ''}';
    List<(String, VoidCallback)> menuOf(WallMaterial m, {bool main = false}) {
      final owned = split.owned.contains(m.key);
      return [
        if (!main)
          (costHideLabel, () => setCostHidden('m:${p.part}:${m.key}', true)),
        (
          owned
              ? tr3('取消“材料已有”', '«Бар» белгісін алу', 'Снять «уже есть»',
                  'Not had after all',
                  ky: '«Бар» белгисин алуу', uz: '«Bor» belgisini olib tashlash')
              : tr3('材料已有', 'Материал бар', 'Материал уже есть',
                  'Already have it',
                  ky: 'Материал бар', uz: 'Material bor'),
          () => action('SetCost', {'ownedKey': m.key, 'owned': !owned})
        ),
      ];
    }

    final rows = <Widget>[
      Row(children: [
        Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
                color: costPartColors[p.part],
                borderRadius: BorderRadius.circular(3))),
        Expanded(
            child: Text(costPartName(p.part),
                key: const ValueKey('cost-part-title'),
                style: const TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 16))),
      ]),
      const SizedBox(height: 4),
    ];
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
          tr3('这部分没有要买的材料：费用按单价计。', 'Бұл бөлікте сатып алатын материал жоқ.',
              'Здесь нет материалов к покупке: считается по расценке.',
              'Nothing to buy here: it is priced as a whole.',
              ky: 'Бул бөлүктө сатып ала турган материал жок.',
              uz: 'Bu qismda xarid qilinadigan material yoʻq.'),
          style: muted));
    }
    for (var i = 0; i < visible.length && i < 4; i++) {
      final m = visible[i];
      rows.add(costLine(t,
          key: ValueKey(i == 0 ? 'cost-main' : 'cost-${m.key}'),
          name: nameOf(m),
          qty: '$about ${costQty(m.quantity, m.unit)}',
          amount: amountOf(m),
          strong: i == 0,
          struck: split.owned.contains(m.key),
          menu: menuOf(m, main: i == 0)));
    }
    final rest = visible.skip(4).toList();
    if (rest.isNotEmpty) {
      final open = costMore;
      final sum = rest
          .where((m) => !split.owned.contains(m.key))
          .fold(0.0, (s, m) => s + m.amount);
      rows.add(costLine(t,
          key: const ValueKey('cost-other'),
          name:
              '${costMaterialName('other')} (${rest.length}) ${open ? '▾' : '▸'}',
          amount: costCash(sum, cur),
          onTap: () => update(() => costMore = !costMore)));
      if (open) {
        for (final m in rest) {
          rows.add(Padding(
              padding: const EdgeInsets.only(left: 14),
              child: DefaultTextStyle.merge(
                  style: muted,
                  child: costLine(t,
                      key: ValueKey('cost-${m.key}'),
                      name: nameOf(m),
                      qty: '$about ${costQty(m.quantity, m.unit)}',
                      amount: amountOf(m),
                      struck: split.owned.contains(m.key),
                      menu: menuOf(m)))));
        }
      }
    }
    // The shopping list's priced products, less what the family has, and
    // the estimate's lines for this part: two sums, named apart.
    rows
      ..addAll(foldedRows(t, [
        for (final m in folded)
          ('m:${p.part}:${m.key}', nameOf(m), amountOf(m), null)
      ]))
      ..add(Divider(height: 14, color: t.line));
    final awaiting = split.awaiting(p);
    rows.add(costLine(t,
        key: const ValueKey('cost-purchase'),
        name: awaiting > 0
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
        amount: costCash(split.toBuy(p), cur)));
    if (awaiting > 0) {
      rows.add(Text(
          '$awaiting ${tr3('项待报价', 'бағасы жоқ', 'без цены', 'awaiting a quote', ky: 'баасы жок', uz: 'narxsiz')}',
          style: TextStyle(color: t.warn, fontSize: 13)));
    }
    rows.add(costLine(t,
        key: const ValueKey('cost-part-budget'),
        name: tr3('预算 (材料和工程)', 'Смета (материал мен жұмыс)',
            'По смете (материалы и работы)', 'Budget (materials and works)',
            ky: 'Смета (материал жана иш)', uz: 'Smeta (material va ishlar)'),
        amount: costCash(p.materials, cur)));
    if (p.labour > 0) {
      rows.add(costLine(t,
          key: const ValueKey('cost-part-labour'),
          name: tr3('人工', 'Жұмыс ақысы', 'Работа', 'Labour',
              ky: 'Иш акысы', uz: 'Ish haqi'),
          amount: costCash(p.labour, cur)));
    }
    final link = costDesignLink(p.part);
    if (link != null) {
      rows.add(Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
              key: const ValueKey('cost-design-link'),
              style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero),
              onPressed: link,
              child: Text(tr3(
                  '真的不做这一项？到设计里改',
                  'Мүлде салмайсыз ба? Жобада өзгертіңіз',
                  'Совсем не делать? Измените в проекте',
                  'Not building it at all? Change the design',
                  ky: 'Таптакыр курбайсызбы? Долбоордо өзгөртүңүз',
                  uz: 'Umuman qurmaysizmi? Loyihada oʻzgartiring')))));
    }
    return rows;
  }
}
