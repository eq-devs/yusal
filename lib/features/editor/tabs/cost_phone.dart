part of '../page.dart';

/// The phone's cost page. The house and what it comes to stay at the top;
/// under them the same money split one of two ways, by part or by stage. A
/// line opens its own workings in place: the house above shows that part
/// and the figure becomes its own. What to buy, and where the prices come
/// from, are pages of their own.
extension _PhoneCost on _HouseEditorState {
  static const _figures = [FontFeature.tabularFigures()];

  void openCost(String? what) {
    update(() {
      costOpen = what;
      costMore = false;
      costHow = false;
      scenePicked = null;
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
  String? get costPageTitle => tab != 'cost'
      ? null
      : switch (costOpen) {
          'list' => shoppingTitle,
          'basis' => costBasisTitle,
          _ => null,
        };

  Widget phoneCost() => costSlide(
      page: costPageTitle == null ? 'main' : costOpen!,
      deep: costPageTitle != null,
      child: switch (costOpen) {
        'list' => shoppingPage(),
        'basis' => costBasisPage(),
        _ => costMain(),
      });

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

  Widget costMain() {
    final t = Tokens.of(context);
    final split = this.costParts();
    final e = split.estimate;
    final steps = buildSteps(e);
    final open = costOpen ?? '';
    final part = open.startsWith('part:') ? split.of(open.substring(5)) : null;
    final step = open.startsWith('stage:')
        ? steps.where((s) => s.stage == open.substring(6)).firstOrNull
        : null;
    final inside = part != null || step != null;
    return LayoutBuilder(builder: (context, box) {
      // On a short screen, or with large text, the figure matters more.
      final room = box.maxHeight / MediaQuery.textScalerOf(context).scale(1);
      final model = room < 430 ? 0.0 : math.min(190.0, room * 0.27);
      final List<Widget> rows = part != null
          ? partCostRows(split, part, t, head: false)
          : step != null
              ? stageRows(steps, step)
              : costByStage
                  ? splitRows([
                      for (final s in steps)
                        if (s.amount > 0)
                          (
                            'stage:${s.stage}',
                            this.costStageName(s.stage),
                            s.amount,
                            null
                          )
                    ])
                  : splitRows([
                      for (final p in [
                        ...split.parts
                      ]..sort((a, b) => b.budget.compareTo(a.budget)))
                        if (p.budget > 0)
                          (
                            'part:${p.part}',
                            costPartName(p.part),
                            p.budget,
                            costPartColors[p.part] ?? costShell
                          )
                    ]);
      final choose = Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Seg<bool>(
              key: const Key('cost-split'),
              fill: true,
              value: costByStage,
              items: [
                (
                  false,
                  tr3('按部位', 'Бөлік бойынша', 'По частям', 'By part',
                      ky: 'Бөлүк боюнча', uz: 'Qism boʻyicha')
                ),
                (
                  true,
                  tr3('按阶段', 'Кезең бойынша', 'По этапам', 'By stage',
                      ky: 'Этап боюнча', uz: 'Bosqich boʻyicha')
                ),
              ],
              onChanged: (v) => update(() => costByStage = v)));
      return Column(
          key: const Key('cost-overview'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (model > 0)
              SizedBox(height: model, child: costModel(part, step)),
            Expanded(
                child: costSlide(
                    page: open,
                    deep: inside,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                              padding: EdgeInsets.fromLTRB(
                                  inside ? 4 : 16, 6, 16, 10),
                              child: inside
                                  ? costInsideHead(split, part, step)
                                  : costHead(e)),
                          if (!inside && model > 0) choose,
                          Expanded(
                              child: ListView(
                                  key:
                                      PageStorageKey('cost-$open-$costByStage'),
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 0, 16, 12),
                                  children: [
                                if (!inside && model == 0) choose,
                                ...rows,
                              ])),
                        ]))),
            Padding(
                padding:
                    const EdgeInsets.fromLTRB(10, 8, 10, _PhoneLayout.dockGap),
                child: shoppingBar()),
          ]);
    });
  }

  /// The house, coloured by where the money goes; with a line open, that
  /// part or what stands by the end of that stage. A tap goes to 3D.
  Widget costModel(PartCost? part, BuildStep? step) => Semantics(
      button: true,
      label: '3D',
      excludeSemantics: true,
      child: GestureDetector(
          key: const Key('budget-view-model'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            showTab('ext');
            if (part != null) {
              update(() => scenePicked = PartSource(part.part));
            }
          },
          child: ClipRect(
              child: IgnorePointer(
                  child: SceneView(
                      doc: history.present,
                      derived: derived,
                      roomName: displayRoomName,
                      settings: SceneSettings(
                          hour: 11,
                          backdrop: Tokens.of(context).bg,
                          site: false,
                          furniture: false,
                          foundation: part?.part == 'foundation'),
                      walk: false,
                      cost: CostLook(
                          focus: part != null &&
                                  costPartColors.containsKey(part.part) &&
                                  !const {
                                    'finish',
                                    'mep',
                                    'general',
                                    'site',
                                    'other'
                                  }.contains(part.part)
                              ? part.part
                              : null,
                          built: step?.parts))))));

  /// The whole house: its figure, and under it how sure that is and whose
  /// prices it uses, which opens them.
  Widget costHead(CostEstimate e) {
    final t = Tokens.of(context);
    final region = history.present.extras.cost.region;
    final month = [
      for (final l in e.lines)
        if (l.source == PriceSource.region && l.quote != null) l.quote!.date
    ].fold('', (a, b) => b.compareTo(a) > 0 ? b : a);
    final prices = region == null
        ? tr3('示例单价', 'үлгі бағалар', 'примерные цены', 'example prices',
            ky: 'үлгү баалар', uz: 'namuna narxlar')
        : [
            priceRegionName(region),
            if (month.length >= 7) month.substring(0, 7),
          ].join(' ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
        Text(costChipText,
            key: const Key('cost-total'),
            style: TextStyle(
                fontSize: 32,
                height: 1.15,
                fontWeight: FontWeight.w700,
                color: t.ink,
                fontFeatures: _figures)),
        Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text('${shortCash(e.perArea)} / $unitM2',
                style: TextStyle(
                    fontSize: 14, color: t.muted, fontFeatures: _figures))),
      ]),
      InkWell(
          key: const Key('cost-basis'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => openCost('basis'),
          child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Row(children: [
                Flexible(
                    child: Text(
                        '${shortCash(e.low)} – ${shortCash(e.high)} · $prices',
                        style: TextStyle(
                            fontSize: 14,
                            color: t.muted,
                            fontFeatures: _figures))),
                Icon(YIcons.chevronRight, size: 18, color: t.muted),
              ]))),
    ]);
  }

  /// A part or a stage: back to the whole, its name and its figure.
  Widget costInsideHead(CostBreakdown split, PartCost? part, BuildStep? step) {
    final t = Tokens.of(context);
    final e = split.estimate;
    final amount = part?.budget ?? step!.amount;
    return Row(children: [
      IconButton(
          key: const Key('cost-inside-back'),
          tooltip: tr3('整栋房子', 'Бүкіл үй', 'Весь дом', 'Whole house',
              ky: 'Бүт үй', uz: 'Butun uy'),
          onPressed: () => openCost(null),
          icon: const Icon(YIcons.chevronLeft, size: 22)),
      Expanded(
          child: Text(
              part != null
                  ? costPartName(part.part)
                  : this.costStageName(step!.stage),
              key: const Key('cost-inside-name'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w700, color: t.ink))),
      const SizedBox(width: 8),
      Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 160),
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('≈ ${costShort(amount.round(), e.currency)}',
                    key: const Key('cost-inside-amount'),
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: t.ink,
                        fontFeatures: _figures)))),
        if (e.total > 0)
          Text('${(amount / e.total * 100).round()}%',
              style: TextStyle(
                  fontSize: 13, color: t.muted, fontFeatures: _figures)),
      ]),
    ]);
  }

  /// One bar, and under it one line for each piece of it.
  List<Widget> splitRows(List<(String, String, double, Color?)> pieces) {
    final t = Tokens.of(context);
    final sum = pieces.fold(0.0, (s, p) => s + p.$3);
    // Stages have no colours of their own: they darken as the house grows.
    Color colour(int i) =>
        pieces[i].$4 ??
        Color.lerp(t.line, t.ink, 0.15 + 0.75 * i / pieces.length)!;
    return [
      ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: SizedBox(
              height: 10,
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, p) in pieces.indexed) ...[
                      if (i > 0) const SizedBox(width: 2),
                      Expanded(
                          flex: math.max(1, (p.$3 / sum * 1000).round()),
                          child: ColoredBox(color: colour(i))),
                    ]
                  ]))),
      const SizedBox(height: 6),
      for (final (i, p) in pieces.indexed) ...[
        if (i > 0) Divider(height: 1, color: t.line),
        InkWell(
            key: ValueKey('cost-${p.$1.replaceFirst(':', '-')}'),
            onTap: () => openCost(p.$1),
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: Row(children: [
                  Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                          color: colour(i),
                          borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Text(p.$2,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, color: t.ink))),
                  Text('${(p.$3 / sum * 100).round()}%',
                      style: TextStyle(
                          fontSize: 13,
                          color: t.muted,
                          fontFeatures: _figures)),
                  const SizedBox(width: 14),
                  ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 62),
                      child: Text(shortCash(p.$3),
                          textAlign: TextAlign.end,
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: t.ink,
                              fontFeatures: _figures))),
                  const SizedBox(width: 4),
                  Icon(YIcons.chevronRight, size: 18, color: t.muted),
                ]))),
      ],
    ];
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
      Widget? trailing}) {
    final t = Tokens.of(context);
    final small =
        TextStyle(fontSize: 14, color: t.muted, fontFeatures: _figures);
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
                    Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                              child: Text(name,
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                      color: t.ink))),
                          const SizedBox(width: 12),
                          Text(amount,
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: t.ink,
                                  fontFeatures: _figures)),
                        ]),
                    if (about.isNotEmpty || sum.isNotEmpty) ...[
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
    return [
      ..._divided([
        for (final l in lines)
          moneyRow(
              key: ValueKey('cost-line-${l.key}'),
              name: costLineName(l.key),
              amount: groupDigits(l.total),
              sum:
                  '${_quantity(l.quantity)} ${unitName(l.unit)} × ${groupDigits(l.price)} $sym',
              onTap: () => editPrice(l, e.currency)),
      ]),
      if (lines.any((l) => !l.service)) ...[
        _heading(tr3('人工', 'Жұмыс ақысы', 'Работа', 'Labour',
            ky: 'Иш акысы', uz: 'Ish haqi')),
        SwitchListTile.adaptive(
            key: const Key('cost-self'),
            contentPadding: EdgeInsets.zero,
            title: Text(tr3('自己干', 'Өзіміз істейміз', 'Делаем сами',
                'We build it ourselves',
                ky: 'Өзүбүз жасайбыз', uz: 'Oʻzimiz qilamiz')),
            value: self,
            onChanged: (v) {
              for (final s in stages) {
                action('SetCost', {'selfStage': s, 'self': v});
              }
            }),
        if (!self && e.labourByWork)
          ..._divided([
            for (final l in work)
              moneyRow(
                  key: ValueKey('cost-work-${l.key}'),
                  name: costLineName(l.key),
                  amount: groupDigits(e.lineLabour(l)),
                  sum:
                      '${_quantity(l.quantity)} ${unitName(l.unit)} × ${groupDigits(l.labourRate)} $sym',
                  onTap: () => editLabour(l, e.currency)),
          ])
        else if (!self)
          moneyRow(
              name: tr3(
                  '按材料的 ${e.labourPct}% 算',
                  'Материалдың ${e.labourPct}%-ы',
                  '${e.labourPct}% от материалов',
                  '${e.labourPct}% of materials',
                  ky: 'Материалдын ${e.labourPct}%ы',
                  uz: 'Materialning ${e.labourPct}%i'),
              amount:
                  groupDigits(stages.fold(0.0, (s, k) => s + e.stageLabour(k))),
              onTap: askLabourShare),
      ],
      _heading(tr3('付款', 'Төлем', 'Оплата', 'Payments',
          ky: 'Төлөм', uz: 'Toʻlovlar')),
      ...costPaidRows(steps, step, e.currency, t),
      ...costFundsRows(steps, e.currency, t),
    ];
  }

  Future<void> askLabourShare() async {
    final v = await askNumber(
        tr3('人工占材料的百分比', 'Жұмыс ақысы, материалдан %',
            'Работа, % от материалов', 'Labour, % of materials',
            ky: 'Жумуш, материалдардын %', uz: 'Ish haqi, materiallarning %'),
        estimate.labourPct,
        suffix: '%');
    if (v != null) action('SetCost', {'labourPct': v.round()});
  }

  /// What to buy, one button beside the assistant.
  Widget shoppingBar() {
    final t = Tokens.of(context);
    final count =
        materialList(history.present, derived, estimate: estimate).length;
    return Row(children: [
      Expanded(
          child: Material(
              color: t.panel,
              elevation: 3,
              shadowColor: Colors.black.withValues(alpha: 0.2),
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                  key: const Key('open-shopping'),
                  onTap: () => openCost('list'),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(children: [
                            Icon(YIcons.list, size: 21, color: t.ink),
                            const SizedBox(width: 12),
                            Expanded(
                                child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(shoppingTitle,
                                            style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w600,
                                                color: t.ink))))),
                            const SizedBox(width: 8),
                            Text(
                                tr3('$count 样', '$count түр', '$count поз.',
                                    '$count items',
                                    ky: '$count түр', uz: '$count xil'),
                                style: TextStyle(
                                    fontSize: 15,
                                    color: t.muted,
                                    fontFeatures: _figures)),
                            const SizedBox(width: 4),
                            Icon(YIcons.chevronRight, size: 18, color: t.muted),
                          ])))))),
      const SizedBox(width: 10),
      const VoiceSlot(size: 52, beside: true),
    ]);
  }

  /// The list to take to the market: narrowed by the stage it is for, one
  /// thing a row.
  Widget shoppingPage() {
    final t = Tokens.of(context);
    final e = estimate;
    final sym = currencySymbol(e.currency);
    final all = priceMaterials(
        materialList(history.present, derived, estimate: e),
        e.currency,
        history.present.extras.cost,
        book: priceBook?.currency == e.currency ? priceBook : null);
    final stages = [
      for (final s in costStages)
        if (all.any((c) => c.line.stage == s)) s
    ];
    final stage = stages.contains(shoppingStage) ? shoppingStage : null;
    final shown = [
      for (final c in all)
        if (stage == null || c.line.stage == stage) c
    ]..sort((a, b) => b.total.compareTo(a.total));
    Widget pill(String? key, String name, int count) => Btn(
        key: ValueKey('shopping-${key ?? 'all'}'),
        label: '$name $count',
        selected: stage == key,
        onPressed: () {
          Haptic.tick();
          update(() => shoppingStage = key);
        });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 0, 6),
          child: fadeRow([
            pill(
                null,
                tr3('全部', 'Бәрі', 'Все', 'All', ky: 'Баары', uz: 'Hammasi'),
                all.length),
            for (final s in stages)
              pill(s, costStageName(s),
                  all.where((c) => c.line.stage == s).length),
          ])),
      Expanded(
          child: ListView(
              key: PageStorageKey('shopping-$stage'),
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
            ..._divided([
              for (final c in shown)
                moneyRow(
                    key: ValueKey(
                        'buy-${c.line.stage}-${c.line.key}-${c.line.detail}'),
                    name: buyName(c.line.key),
                    about: [
                      if (c.line.detail.isNotEmpty) c.line.detail,
                      if (c.line.waste > 0)
                        tr3(
                            '含损耗 ${c.line.waste}%',
                            'қалдығы ${c.line.waste}%',
                            'с запасом ${c.line.waste}%',
                            '${c.line.waste}% spare',
                            ky: 'запасы ${c.line.waste}%',
                            uz: 'zaxirasi ${c.line.waste}%'),
                    ].join(' · '),
                    amount: c.price == null
                        ? awaitingQuoteLabel
                        : groupDigits(c.total),
                    sum: c.price == null
                        ? materialQuantity(c.line)
                        : '${_quantity(c.quantity)} ${unitName(c.unit)} × ${groupDigits(c.price!)} $sym',
                    onTap: () => editMaterialPrice(c, e.currency)),
            ]),
            const SizedBox(height: 12),
            Text(
                tr3(
                    '结构配筋以工程师的设计为准。',
                    'Арматураны инженер жобасы анықтайды.',
                    'Армирование определяет проект инженера.',
                    'Reinforcement is for an engineer to design.',
                    ky: 'Арматураны инженердин долбоору аныктайт.',
                    uz: 'Armaturani muhandis loyihasi belgilaydi.'),
                style: TextStyle(fontSize: 13, color: t.muted)),
          ])),
      sumBar(
          tr3('合计，不含人工', 'Барлығы, жұмыссыз', 'Итого без работы',
              'Total without labour',
              ky: 'Бардыгы, жумушсуз', uz: 'Jami, ishsiz'),
          costShort(
              shown.fold(0.0, (s, c) => s + c.total).round(), e.currency)),
    ]);
  }

  /// What this page adds up to, kept in sight at the bottom beside the
  /// assistant.
  Widget sumBar(String name, String amount) {
    final t = Tokens.of(context);
    return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 10, _PhoneLayout.dockGap),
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
              if (tenge) row('market', _marketTitle, '', reviewMarketPrices),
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
                  tr3('人工怎么算', 'Жұмыс ақысы қалай есептеледі',
                      'Как считать работу', 'How labour is priced',
                      ky: 'Жумуш кантип эсептелет',
                      uz: 'Ish haqi qanday hisoblanadi'),
                  e.labourByWork,
                  [
                    (
                      false,
                      tr3('按材料比例', 'Материалдан %', '% от материалов',
                          '% of materials',
                          ky: 'Материалдардын %', uz: 'Materiallarning %')
                    ),
                    (
                      true,
                      tr3('按工程量', 'Көлем бойынша', 'По объёму', 'By work done',
                          ky: 'Көлөм боюнча', uz: 'Hajm boʻyicha')
                    ),
                  ], (v) {
                if (v != e.labourByWork) action('SetCost', {'labourByWork': v});
              }),
              if (!e.labourByWork)
                row(
                    'labour',
                    tr3('人工占材料的百分比', 'Жұмыс ақысы, материалдан %',
                        'Работа, % от материалов', 'Labour, % of materials',
                        ky: 'Жумуш, материалдардын %',
                        uz: 'Ish haqi, materiallarning %'),
                    '${e.labourPct}%',
                    askLabourShare),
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
              for (final item in spec.items)
                moneyRow(
                    name: item.name,
                    amount: groupDigits(item.quantity / 100 * item.price),
                    sum:
                        '${_quantity(item.quantity / 100)} ${item.unit} × ${groupDigits(item.price)}',
                    onTap: () => editCostItem(item),
                    trailing: IconButton(
                        tooltip: tr3('删除', 'Жою', 'Удалить', 'Delete',
                            ky: 'Өчүрүү', uz: 'Oʻchirish'),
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
