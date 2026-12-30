import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/goods_picture.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/market_list.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// The list taken to the market: what is bought where, counted the way it
/// is loaded, ticked off as it is bought and sent to whoever needs it.
extension CostMarketPart on HouseEditorState {
  static const _figures = [FontFeature.tabularFigures()];

  String get marketListTitle =>
      tr3('采购清单', 'Базар тізімі', 'Список покупок', 'Shopping list',
          ky: 'Базар тизмеси', uz: 'Bozor roʻyxati');

  Map<MaterialCost, double> get goodsGot =>
      gotOf(estimate.purchases, history.present.extras.cost.details.events);

  /// The first stage of the shopping list with something still to buy.
  String? nextStageToBuy() => nextToBuy(estimate.purchases, goodsGot);

  String shopName(Shop s) => switch (s) {
        Shop.concrete => tr3('混凝土站', 'Бетон зауытынан', 'На бетонном заводе',
            'From the concrete plant',
            ky: 'Бетон заводунан', uz: 'Beton zavodidan'),
        Shop.metal => tr3(
            '钢材市场', 'Металл базасынан', 'На металлобазе', 'From the metal yard',
            ky: 'Металл базасынан', uz: 'Metall bazasidan'),
        Shop.quarry => tr3(
            '砂石场', 'Құм-қиыршық тас', 'Песок и щебень', 'Sand and gravel',
            ky: 'Кум-шагыл', uz: 'Qum va shagʻal'),
        Shop.building => tr3('建材市场', 'Құрылыс базарынан',
            'На строительном рынке', 'From the building market',
            ky: 'Курулуш базарынан', uz: 'Qurilish bozoridan'),
        Shop.roofing => tr3('屋面材料店', 'Шатыр дүкенінен', 'В магазине кровли',
            'From the roofing shop',
            ky: 'Чатыр дүкөнүнөн', uz: 'Tom materiallari doʻkonidan'),
        Shop.openings => tr3(
            '门窗店', 'Есік-терезе дүкенінен', 'Окна и двери', 'Windows and doors',
            ky: 'Эшик-терезе дүкөнүнөн', uz: 'Eshik-deraza doʻkonidan'),
        Shop.services => tr3('水电暖材料店', 'Су, электр, жылу дүкенінен',
            'Сантехника и электрика', 'Plumbing and electrics',
            ky: 'Суу, электр, жылуулук дүкөнүнөн',
            uz: 'Santexnika va elektr doʻkonidan'),
        Shop.finish => tr3('装修材料店', 'Әрлеу дүкенінен', 'Всё для отделки',
            'From the finishing shop',
            ky: 'Жасалга дүкөнүнөн', uz: 'Pardoz doʻkonidan'),
      };

  String goodsQuantity(double v, String unit) {
    final text = unit == 'pcs'
        ? '${v.round()}'
        : dec(v >= 100
            ? v.toStringAsFixed(0)
            : v.toStringAsFixed(v >= 10 ? 1 : 2));
    return '$text ${unitName(unit)}';
  }

  /// How much of it, as a person loads it, and the same in the unit it is
  /// measured or trucked by.
  (String, String) goodsCount(BuyGroup g) {
    final l = loadOf(g);
    final plain = goodsQuantity(l.quantity, l.unit);
    if (l.packs > 0) {
      return (
        '${groupDigits(l.packs)} ${packName(l.pack)}',
        l.tonnes >= 1
            ? '${dec(l.tonnes.toStringAsFixed(2))} ${unitName('t')}'
            : plain
      );
    }
    final cars = l.mixers + l.tippers;
    if (cars == 0) return (plain, '');
    return (
      plain,
      l.mixers > 0
          ? tr3('约 $cars 车罐车', '≈ $cars миксер', '≈ $cars миксеров',
              '≈ $cars mixers', ky: '≈ $cars миксер', uz: '≈ $cars mikser')
          : tr3('约 $cars 车', '≈ $cars КамАЗ', '≈ $cars КамАЗов',
              '≈ $cars tippers',
              ky: '≈ $cars КамАЗ', uz: '≈ $cars KamAZ')
    );
  }

  /// How much of [g] is bought, of how much.
  String boughtText(BuyGroup g, Map<MaterialCost, double> got,
      {bool unit = true}) {
    final now = leftToBuy(g, got);
    final l = g.first.line;
    String n(double v) => now.packs
        ? groupDigits(v)
        : dec(v == v.roundToDouble()
            ? v.toStringAsFixed(0)
            : v.toStringAsFixed(1));
    final of = '${n(now.all - now.left)} / ${n(now.all)}';
    return unit ? '$of ${now.packs ? packName(l.pack) : unitName(l.unit)}' : of;
  }

  /// One product: its picture, its name, how much and for how much. With
  /// [got], a tick for having bought it stands before it.
  Widget goodsRow(BuyGroup g,
      {Key? key, Map<MaterialCost, double>? got, String? stage}) {
    final t = Tokens.of(context);
    final c = g.first;
    final l = c.line;
    final done = got != null && boughtAll(g, got);
    final here = got != null && !done && g.rows.any((r) => (got[r] ?? 0) > 0);
    final left = here ? leftToBuy(g, got) : null;
    final count = left == null
        ? goodsCount(g).$1
        : _more(left.packs
            ? '${groupDigits(left.left)} ${packName(l.pack)}'
            : goodsQuantity(left.left, l.unit));
    final due = here ? dueFor(g.rows, got) : g.total;
    final spec = [
      l.detail,
      if (here)
        tr3(
            '已买 ${boughtText(g, got, unit: false)}',
            '${boughtText(g, got, unit: false)} алынды',
            'куплено ${boughtText(g, got, unit: false)}',
            '${boughtText(g, got, unit: false)} bought',
            ky: '${boughtText(g, got, unit: false)} алынды',
            uz: '${boughtText(g, got, unit: false)} olindi'),
    ].where((x) => x.isNotEmpty).join(' · ');
    final faint = done ? t.muted : t.ink;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final narrow = scale > 1.3 || MediaQuery.sizeOf(context).width < 340;
    final money = Row(mainAxisSize: MainAxisSize.min, children: [
      if (c.price != null)
        if (markOf(estimate, c.source) case final s?)
          Padding(
              padding: const EdgeInsetsDirectional.only(end: 5),
              child: priceMark(s)),
      Text(c.price == null ? awaitingQuoteLabel : groupDigits(due),
          style: TextStyle(
              fontSize: 14,
              color: c.price == null ? t.warnText : t.muted,
              fontFeatures: _figures)),
    ]);
    final much = [
      Text(count,
          style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: faint,
              fontFeatures: _figures)),
      money,
    ];
    final name = [
      Text(buyName(l.key),
          style: TextStyle(
              fontSize: 16,
              height: 1.25,
              fontWeight: FontWeight.w500,
              color: faint,
              decoration: done ? TextDecoration.lineThrough : null)),
      if (spec.isNotEmpty)
        Text(spec, style: TextStyle(fontSize: 13, color: t.muted)),
    ];
    return Row(key: key, children: [
      if (got != null)
        Semantics(
            checked: done,
            label:
                '${tr3('买了', 'Алдым', 'Куплено', 'Bought', ky: 'Алдым', uz: 'Oldim')}: ${productName(c)}',
            child: InkResponse(
                key: ValueKey('got-${l.id}'),
                radius: 24,
                onTap: () => tickGoods(g, got),
                child: SizedBox(
                    width: 44,
                    height: 56,
                    child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: AnimatedContainer(
                            duration: Motion.reduced(context)
                                ? Duration.zero
                                : Motion.fast,
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: done ? t.ok : Colors.transparent,
                                border: Border.all(
                                    color: done ? t.ok : t.muted, width: 2)),
                            child: done
                                ? Icon(YIcons.check, size: 16, color: t.bg)
                                : null))))),
      Expanded(
          child: InkWell(
              onTap: () => openCostPage(buyId(c)),
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(children: [
                    if (scale <= 1.6) ...[
                      Opacity(
                          opacity: done ? 0.5 : 1, child: GoodsPicture(l.key)),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          ...name,
                          if (narrow)
                            Wrap(
                                spacing: 10,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: much),
                        ])),
                    if (!narrow) ...[
                      const SizedBox(width: 10),
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: much),
                    ],
                  ])))),
    ]);
  }

  String _more(String much) =>
      tr3('还要 $much', 'тағы $much', 'ещё $much', '$much more',
          ky: 'дагы $much', uz: 'yana $much');

  /// The list, narrowed to a stage of the building, by where each thing is
  /// bought. Its sum is the materials of the total, or of that stage.
  Widget shoppingPage() {
    final t = Tokens.of(context);
    final e = estimate;
    final all = e.purchases;
    final got = goodsGot;
    final stages = [
      for (final s in costStages)
        if (all.any((c) => c.line.stage == s)) s
    ];
    final stage = stages.contains(shoppingStage) ? shoppingStage : null;
    final here = [
      for (final c in all)
        if (stage == null || c.line.stage == stage) c
    ];
    final groups = mergePurchases(here);
    final sum = here.fold(0.0, (a, c) => a + c.total);
    final unpriced = here.any((c) => c.price == null);
    final done = groups.where((g) => boughtAll(g, got)).length;
    final due = dueFor(here, got);
    final begun = here.any((c) => (got[c] ?? 0) > 0);
    String cash(double v) =>
        costShort(v.round(), e.currency).replaceAll(' ', '\u00a0');
    final plain = costShort(sum.round(), e.currency);
    final whole = unpriced ? atLeast(plain) : plain;
    final words = (goodsSearch ?? '').trim().toLowerCase();
    final found = [
      for (final g in groups)
        if (words.isEmpty || productName(g.first).toLowerCase().contains(words))
          g
    ];
    Widget pill(String? key, String name) => Btn(
        key: ValueKey('shopping-${key ?? 'all'}'),
        label: name,
        selected: stage == key,
        onPressed: () {
          Haptic.tick();
          update(() => shoppingStage = key);
        });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 8, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Semantics(
                      header: true,
                      child: Text(marketListTitle,
                          style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              color: t.ink))),
                  Text(
                      begun
                          ? tr3('还要花 ${cash(due)}', 'Тағы ${cash(due)} керек',
                              'Осталось ${cash(due)}', '${cash(due)} to go',
                              ky: 'Дагы ${cash(due)} керек',
                              uz: 'Yana ${cash(due)} kerak')
                          : whole,
                      key: const Key('cost-sum'),
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: t.ink,
                          fontFeatures: _figures)),
                  Text(
                      !begun
                          ? tr3(
                              '要买 ${groups.length} 样',
                              '${groups.length} зат алу керек',
                              'Купить: ${groups.length}',
                              '${groups.length} to buy',
                              ky: '${groups.length} нерсе алуу керек',
                              uz: '${groups.length} ta narsa olish kerak')
                          : tr3(
                              '买了 $done / ${groups.length} 样 · 一共 $whole',
                              '$done / ${groups.length} алынды · барлығы $whole',
                              'Куплено $done / ${groups.length} · всего $whole',
                              '$done / ${groups.length} bought · $whole in all',
                              ky:
                                  '$done / ${groups.length} алынды · баары $whole',
                              uz:
                                  '$done / ${groups.length} olindi · jami $whole'),
                      key: const Key('shopping-left'),
                      style: TextStyle(
                          fontSize: 14,
                          color: t.muted,
                          fontFeatures: _figures)),
                  if (begun)
                    Padding(
                        padding:
                            const EdgeInsetsDirectional.only(top: 8, end: 12),
                        child: ExcludeSemantics(
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                    key: const Key('shopping-progress'),
                                    value: groups.isEmpty
                                        ? 0
                                        : done / groups.length,
                                    minHeight: 6,
                                    color: t.ok,
                                    backgroundColor:
                                        Tokens.mix(t.ink, 0.12, t.bg))))),
                ])),
            IconButton(
                key: const Key('shopping-search'),
                isSelected: goodsSearch != null,
                tooltip: tr3('查找', 'Іздеу', 'Найти', 'Search',
                    ky: 'Издөө', uz: 'Qidirish'),
                onPressed: () =>
                    update(() => goodsSearch = goodsSearch == null ? '' : null),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Icon(goodsSearch == null ? YIcons.search : YIcons.close,
                    size: 22)),
          ])),
      if (goodsSearch != null)
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: TextFormField(
                key: const Key('shopping-find'),
                autofocus: true,
                initialValue: goodsSearch,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                    isDense: true,
                    hintText: tr3('材料名称', 'Материал атауы',
                        'Название материала', 'Name of a material',
                        ky: 'Материалдын аты', uz: 'Material nomi')),
                onChanged: (v) => update(() => goodsSearch = v))),
      Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 0, 6),
          child: fadeRow([
            for (final s in stages) pill(s, costStageShort(s)),
            pill(null,
                '${tr3('全部', 'Бәрі', 'Все', 'All', ky: 'Баары', uz: 'Hammasi')} · ${mergePurchases(all).length}'),
          ])),
      Expanded(
          child: ListView(
              key: PageStorageKey('shopping-$stage'),
              padding:
                  const EdgeInsets.fromLTRB(20, 0, 20, CostHomePart.costFoot),
              children: [
            for (final (shop, rows) in byShop(found)) ...[
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: pageHeading(shopName(shop))),
                if (rows.any((g) => !boughtAll(g, got)))
                  IconButton(
                      key: ValueKey('shop-send-${shop.name}'),
                      tooltip:
                          '${tr3('发给卖家', 'Сатушыға жіберу', 'Отправить продавцу', 'Send to the seller', ky: 'Сатуучуга жөнөтүү', uz: 'Sotuvchiga yuborish')}: ${shopName(shop)}',
                      onPressed: () => sendCost(shop: shop),
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 44),
                      padding: const EdgeInsets.only(bottom: 3),
                      alignment: Alignment.bottomCenter,
                      icon: Icon(YIcons.share, size: 18, color: t.muted)),
              ]),
              ...pageRows([
                for (final g in rows)
                  goodsRow(g,
                      key: ValueKey(g.merged
                          ? 'buy-all-${g.first.line.key}-${g.first.line.detail}'
                          : 'buy-${g.first.line.stage}-${g.first.line.key}-${g.first.line.detail}'),
                      got: got),
              ]),
            ],
            if (found.isEmpty)
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Text(
                      tr3('没找到', 'Табылмады', 'Ничего не найдено',
                          'Nothing found',
                          ky: 'Табылган жок', uz: 'Topilmadi'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: t.muted))),
            const SizedBox(height: 12),
            sourceLine(e, key: const Key('shopping-sources')),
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
    ]);
  }

  /// Every row of the list for the product [c] is one of, bought the same
  /// way: what the whole house takes of it.
  BuyGroup groupOf(MaterialCost c) => c.price == null
      ? BuyGroup([
          for (final o in estimate.purchases)
            if (o.line.id == c.line.id && o.price == null) o
        ])
      : mergePurchases(estimate.purchases)
          .firstWhere((g) => g.rows.contains(c), orElse: () => BuyGroup([c]));

  // ------------------------------------------------------------- sending

  /// The list as a seller can answer it: what and how much, and no price
  /// of ours to lean on. What is bought already is left out.
  String sellerText(String? stage, {Shop? shop, String? item}) {
    final got = goodsGot;
    final groups = [
      for (final (at, rows) in byShop(mergePurchases([
        for (final c in estimate.purchases)
          if (item != null
              ? c.line.id == item
              : stage == null || c.line.stage == stage)
            c
      ])))
        if (shop == null || at == shop)
          for (final g in rows)
            if (!boughtAll(g, got)) g
    ];
    final what = stage == null
        ? tr3('盖房需要', 'Үйге керек', 'Для дома нужно', 'For a house I need',
            ky: 'Үйгө керек', uz: 'Uyga kerak')
        : '${tr3('盖房需要', 'Үйге керек', 'Для дома нужно', 'For a house I need', ky: 'Үйгө керек', uz: 'Uyga kerak')} (${costStageShort(stage).toLowerCase()})';
    return [
      '${tr3('您好！', 'Сәлеметсіз бе! ', 'Здравствуйте! ', 'Hello! ', ky: 'Саламатсызбы! ', uz: 'Assalomu alaykum! ')}$what:',
      '',
      for (final (i, g) in groups.indexed)
        '${i + 1}. ${productName(g.first)} — ${_left(g, got)}',
      '',
      tr3('麻烦写一下价格，谢谢！', 'Бағасын жазып жібересіз бе?',
          'Напишите, пожалуйста, цены.', 'Could you send me your prices?',
          ky: 'Баасын жазып жибересизби?',
          uz: 'Narxini yozib yubora olasizmi?'),
    ].join('\n');
  }

  String _left(BuyGroup g, Map<MaterialCost, double> got) {
    if (g.rows.any((c) => (got[c] ?? 0) > 0)) {
      final now = leftToBuy(g, got);
      return now.packs
          ? '${groupDigits(now.left)} ${packName(g.first.line.pack)}'
          : goodsQuantity(now.left, g.first.line.unit);
    }
    final (count, same) = goodsCount(g);
    return same.isEmpty ? count : '$count ($same)';
  }

  /// Asks who it is for and shows what will go before it goes.
  /// From the list of a [shop] it is that shop's; from a product's page,
  /// that product.
  Future<void> sendCost({Shop? shop}) async {
    final item = purchaseOf(costOpen ?? '')?.line.id;
    final next = item != null
        ? null
        : costLens == 'list'
            ? shoppingStage
            : quoteStage != null
                ? stageCosts[quoteStage]?.first
                : nextStageToBuy();
    final only =
        estimate.purchases.any((c) => c.line.stage == next) ? next : null;
    // The list goes to who sells it, the budget to who pays for it.
    final goods = item != null || costLens != 'parts';
    var to = goods ? 'seller' : 'family';
    String? stage = only;
    final done = await showMotionSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(builder: (context, again) {
              final t = Tokens.of(context);
              Widget who(String id, IconData icon, String name, String what) =>
                  Semantics(
                      button: true,
                      selected: to == id,
                      child: InkWell(
                          key: ValueKey('send-$id'),
                          onTap: () {
                            Haptic.tick();
                            again(() => to = id);
                          },
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 60),
                              child: Row(children: [
                                Icon(icon, size: 22, color: t.ink),
                                const SizedBox(width: 14),
                                Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                      Text(name,
                                          style: TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w600,
                                              color: t.ink)),
                                      Text(what,
                                          style: TextStyle(
                                              fontSize: 14, color: t.muted)),
                                    ])),
                                Icon(
                                    to == id
                                        ? YIcons.checkCircle
                                        : YIcons.radioOff,
                                    size: 24,
                                    color: to == id ? t.ink : t.muted),
                              ]))));
              return SafeArea(
                  child: SingleChildScrollView(
                      key: const Key('cost-send-sheet'),
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                                tr3('发给谁？', 'Кімге жібересіз?',
                                    'Кому отправить?', 'Who is it for?',
                                    ky: 'Кимге жөнөтөсүз?',
                                    uz: 'Kimga yuborasiz?'),
                                style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: t.ink)),
                            const SizedBox(height: 6),
                            ...pageRows([
                              who(
                                  'seller',
                                  YIcons.chat,
                                  tr3('卖家', 'Сатушыға', 'Продавцу', 'A seller',
                                      ky: 'Сатуучуга', uz: 'Sotuvchiga'),
                                  tr3(
                                      '只有数量，请他报价',
                                      'Тек мөлшері, бағасын сұрайды',
                                      'Только количество, с вопросом о цене',
                                      'Quantities only, asking for prices',
                                      ky: 'Саны гана, баасын сурайт',
                                      uz: 'Faqat miqdor, narxini soʻraydi')),
                              who(
                                  'family',
                                  YIcons.image,
                                  tr3('家里人', 'Отбасыма', 'Семье', 'My family',
                                      ky: 'Үй-бүлөмө', uz: 'Oilamga'),
                                  tr3(
                                      '房子的图片和总价',
                                      'Үйдің суреті мен бағасы',
                                      'Картинка дома и цена',
                                      'A picture of the house and the total',
                                      ky: 'Үйдүн сүрөтү жана баасы',
                                      uz: 'Uy rasmi va narxi')),
                              who(
                                  'crew',
                                  YIcons.doc,
                                  tr3(
                                      '师傅或会计',
                                      'Шеберге не есепшіге',
                                      'Мастеру или бухгалтеру',
                                      'The builder or accountant',
                                      ky: 'Устага же эсепчиге',
                                      uz: 'Ustaga yoki hisobchiga'),
                                  tr3('Excel 表格', 'Excel кестесі',
                                      'Таблица Excel', 'An Excel sheet',
                                      ky: 'Excel таблицасы',
                                      uz: 'Excel jadvali')),
                            ]),
                            if (shop == null && item == null)
                              factRow(
                                  tr3(
                                      '请施工方报价、图纸和其他',
                                      'Құрылысшыдан баға сұрау, сызбалар',
                                      'Запрос цены строителю, чертежи',
                                      'Ask a builder, drawings and more',
                                      ky: 'Куруучудан баа суроо, чиймелер',
                                      uz: 'Quruvchidan narx soʻrash, chizmalar'),
                                  '',
                                  key: const Key('send-more'),
                                  onTap: () => Navigator.pop(context, 'more')),
                            if (to == 'seller') ...[
                              const SizedBox(height: 8),
                              if (only != null)
                                Seg<String?>(
                                    key: const Key('send-what'),
                                    fill: true,
                                    value: stage,
                                    items: [
                                      (only, costStageShort(only)),
                                      (
                                        null,
                                        tr3('整栋房子', 'Бүкіл үй', 'Весь дом',
                                            'Whole house',
                                            ky: 'Бүт үй', uz: 'Butun uy')
                                      ),
                                    ],
                                    onChanged: (v) => again(() => stage = v)),
                              const SizedBox(height: 10),
                              Container(
                                  constraints:
                                      const BoxConstraints(maxHeight: 180),
                                  decoration: BoxDecoration(
                                      color: softFill(t),
                                      borderRadius: BorderRadius.circular(14)),
                                  child: SingleChildScrollView(
                                      padding: const EdgeInsets.all(14),
                                      child: Text(
                                          sellerText(stage,
                                              shop: shop, item: item),
                                          key: const Key('send-preview'),
                                          style: TextStyle(
                                              fontSize: 15,
                                              height: 1.4,
                                              color: t.ink)))),
                            ],
                            const SizedBox(height: 14),
                            Row(children: [
                              if (to == 'seller') ...[
                                Expanded(
                                    child: OutlinedButton(
                                        key: const Key('send-copy'),
                                        style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(0, 50)),
                                        onPressed: () =>
                                            Navigator.pop(context, 'copy'),
                                        child: Text(tr3('复制', 'Көшіру',
                                            'Копировать', 'Copy',
                                            ky: 'Көчүрүү', uz: 'Nusxalash')))),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                  child: FilledButton(
                                      key: const Key('send-go'),
                                      style: FilledButton.styleFrom(
                                          minimumSize: const Size(0, 50)),
                                      onPressed: () =>
                                          Navigator.pop(context, to),
                                      child: Text(tr3(
                                          '发送', 'Жіберу', 'Отправить', 'Send',
                                          ky: 'Жөнөтүү', uz: 'Yuborish')))),
                            ]),
                          ])));
            }));
    if (done == null || !mounted) return;
    switch (done) {
      case 'copy':
        await Clipboard.setData(
            ClipboardData(text: sellerText(stage, shop: shop, item: item)));
        notify(tr3('已复制', 'Көшірілді', 'Скопировано', 'Copied',
            ky: 'Көчүрүлдү', uz: 'Nusxalandi'));
      case 'seller':
        await shareWords(sellerText(stage, shop: shop, item: item));
      case 'crew':
        await exportWorkbook();
      case 'more':
        await exportOptions();
      default:
        await sendToFamily();
    }
  }

  /// The house as it stands on the page, with what it comes to.
  Future<void> sendToFamily() async {
    if (costLens == 'list') {
      // The picture is of the house, so the page with it opens first.
      update(() {
        costLens = 'parts';
        costOpen = null;
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
    }
    final e = estimate;
    await shareSceneImage(
        text:
            '${history.present.meta.name.trim()}: ${costFigure(e)}\n${costForText(e)}. ${costLeftOutText()}.',
        suffix:
            tr3('造价', 'құны', 'стоимость', 'cost', ky: 'баасы', uz: 'narxi'));
  }
}
