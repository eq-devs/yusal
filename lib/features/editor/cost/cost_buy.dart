import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/features/editor/cost/masonry_picker.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/cost_form.dart';
import 'package:yusal/features/editor/cost/goods_picture.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/market_list.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/offers.dart';
import 'package:yusal/features/editor/engine/core/analysis/savings.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/haptics/haptic.dart';
import 'package:yusal/service/settings/settings.dart';

const _roofSheets = {'roofSheet', 'profiledSheet', 'seamSheet'};

/// One product to buy: how many, what for, at whose price, how it is laid
/// or cut, and who sells it cheaper on the site.
extension CostBuyPart on HouseEditorState {
  String _q(double v) => dec(
      v == v.roundToDouble() || v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(v >= 10 ? 1 : 2));

  /// To a tenth: what whole bars come to is not rounded to what is needed.
  String _one(double v) =>
      dec(v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1));

  Widget buyPage(String id) {
    final t = Tokens.of(context);
    final c = purchaseOf(id);
    if (c == null) {
      return Center(
          child: Text(
              tr3('现在的房子用不到它了', 'Қазіргі үйге керек емес',
                  'Этому дому он больше не нужен',
                  'The house no longer needs it',
                  ky: 'Азыркы үйгө керек эмес',
                  uz: 'Hozirgi uyga kerak emas'),
              style: TextStyle(color: t.muted)));
    }
    final e = estimate;
    final cur = e.currency;
    final l = c.line;
    final details = history.present.extras.cost.details;
    final book = SiteLedger.of(details.events);
    final item = book.items[l.id];
    final price = c.price;
    final g = groupOf(c);
    // The product as the whole house takes it, whatever stage it was
    // opened from; the stages are the rows under it.
    final need = g.rows.fold(0.0, (s, r) => s + r.line.quantity);
    final used = g.rows.fold(
        0.0, (s, r) => s + r.line.parts.values.fold(0.0, (a, v) => a + v));
    final packs = g.rows.fold(0, (s, r) => s + (r.line.packs ?? 0));
    final (count, same) = goodsCount(g);
    final plain = goodsQuantity(need, l.unit);
    final places = {for (final r in g.rows) ...r.line.parts.keys};
    // Under the ground there is nothing to see by day.
    final at = (buyFocus ?? '').startsWith('$id|')
        ? buyFocus!.substring(id.length + 1)
        : null;
    final dark = t.dark ||
        at == 'foundation' ||
        places
            .where(costPartColors.containsKey)
            .every((p) => p == 'foundation');
    // What the packs hold in all, a little over what is needed.
    final whole = l.packSize == null ? 0.0 : packs * l.packSize!;
    return costPageList(id, [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          GoodsPicture(l.key, size: 56),
          const SizedBox(width: 14),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                if ([
                  if (l.detail.isNotEmpty) l.detail,
                  if (packs > 0 && l.packSize != null)
                    '1 ${packName(l.pack)} = ${_q(l.packSize!)} ${unitName(l.unit)}',
                ].join(' · ')
                    case final spec when spec.isNotEmpty)
                  Text(spec, style: TextStyle(fontSize: 15, color: t.muted)),
                Text(
                    tr3('整栋房子要买', 'Бүкіл үйге алу керек', 'На весь дом купить',
                        'To buy for the whole house',
                        ky: 'Бүт үйгө алуу керек',
                        uz: 'Butun uyga olish kerak'),
                    style: TextStyle(fontSize: 15, color: t.muted)),
              ])),
        ]),
        const SizedBox(height: 6),
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(count,
                    key: const Key('buy-count'),
                    style: TextStyle(
                        fontSize: 44,
                        height: 1.15,
                        letterSpacing: -0.5,
                        fontWeight: FontWeight.w700,
                        color: t.ink,
                        fontFeatures: const [FontFeature.tabularFigures()])))),
        if (same.isNotEmpty && same != plain)
          Text(same.startsWith('≈') || same.startsWith('约') ? same : '≈ $same',
              key: const Key('buy-same'),
              style: TextStyle(fontSize: 17, color: t.muted)),
        const SizedBox(height: 4),
        Text(price == null ? awaitingQuoteLabel : costCash(g.total, cur),
            key: const Key('buy-amount'),
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: price == null ? t.warnText : t.ink,
                fontFeatures: const [FontFeature.tabularFigures()])),
        ...pageRows([
          factRow(
              tr3('已经买了', 'Алынғаны', 'Уже куплено', 'Bought so far',
                  ky: 'Алынганы', uz: 'Olingani'),
              boughtText(g, goodsGot),
              key: const Key('buy-bought'),
              onTap: () => recordBought(g)),
        ]),
        if (l.parts.isNotEmpty) ...[
          pageHeading(tr3('用在哪里', 'Қайда кетеді', 'Куда идёт', 'Where it goes',
              ky: 'Кайда кетет', uz: 'Qayerga ketadi')),
          if (places.any(costPartColors.containsKey))
            Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: SizedBox(
                        height: 150,
                        // To look at: a drag on it scrolls the page.
                        child: IgnorePointer(
                            child: SceneView(
                                key: const Key('buy-model'),
                                doc: history.present,
                                derived: derived,
                                roomName: displayRoomName,
                                settings: SceneSettings(
                                    hour: 11,
                                    site: false,
                                    furniture: false,
                                    foundation: dark,
                                    hologram: dark,
                                    backdrop: dark
                                        ? null
                                        : Tokens.mix(t.ink, 0.05, t.bg)),
                                walk: false,
                                cost: CostLook(
                                    opaque: true,
                                    ghosts: true,
                                    natural: !dark,
                                    focus: at,
                                    built: places)))))),
          ...pageRows([
            for (final r in g.rows)
              for (final p in r.line.parts.entries)
                if (p.value > 0)
                  factRow(
                      costPartName(p.key).toLowerCase() ==
                              costStageShort(r.line.stage).toLowerCase()
                          ? costPartName(p.key)
                          : '${costStageShort(r.line.stage)} · ${costPartName(p.key).toLowerCase()}',
                      goodsQuantity(p.value, l.unit),
                      strong: at == p.key,
                      onTap: !costPartColors.containsKey(p.key)
                          ? null
                          : () {
                              Haptic.tick();
                              update(() => buyFocus =
                                  at == p.key ? null : '$id|${p.key}');
                            },
                      key: ValueKey('buy-for-${r.line.stage}-${p.key}')),
          ]),
          if (l.key == 'rebar')
            Text(
                tr3(
                    '按部位估算，配筋以工程师的设计为准。',
                    'Бұл есеп шамамен. Арматураны инженер жобасы анықтайды.',
                    'Это оценка. Армирование определяет проект инженера.',
                    'An estimate. Reinforcement is for an engineer to design.',
                    ky: 'Бул болжол. Арматураны инженердин долбоору аныктайт.',
                    uz: 'Bu taxmin. Armaturani muhandis loyihasi belgilaydi.'),
                style: TextStyle(fontSize: 13, color: t.muted)),
        ],
        pageHeading(tr3(
            '怎么算的', 'Қалай есептелді', 'Как посчитано', 'How it is worked out',
            ky: 'Кантип эсептелди', uz: 'Qanday hisoblandi')),
        ...pageRows([
          if (used > 0 && (used - need).abs() > 1e-6)
            factRow(
                tr3('图纸净用量', 'Сызба бойынша таза', 'По чертежу',
                    'By the drawings',
                    ky: 'Чийме боюнча таза', uz: 'Chizma boʻyicha sof'),
                '${_q(used)} ${unitName(l.unit)}'),
          if (l.waste > 0)
            factRow(
                '${tr3('损耗预留', 'Қосымша қор', 'Запас на отходы', 'Spare for waste', ky: 'Кошумча запас', uz: 'Chiqindi uchun zaxira')} ${l.waste}%',
                need - used > 0.005
                    // As the two around it are written, so they add up.
                    ? '+ ${_q(need >= 100 && used >= 100 ? (need.round() - used.round()).toDouble() : need - used)} ${unitName(l.unit)}'
                    : ''),
          factRow(
              tr3('一共需要', 'Барлығы керек', 'Всего нужно', 'Needed in all',
                  ky: 'Баары керек', uz: 'Jami kerak'),
              '${_q(need)} ${unitName(l.unit)}',
              key: const Key('buy-need')),
          if (packs > 0 && l.packSize != null)
            factRow(
                tr3('按整${packName(l.pack)}买', 'Бүтіндей алу', 'Целыми', 'In whole ones',
                    ky: 'Бүтүн алуу', uz: 'Butun olish'),
                '${groupDigits(packs)} ${packName(l.pack)} × ${_q(l.packSize!)} = ${_one(whole)} ${unitName(l.unit)}',
                key: const Key('buy-whole')),
          if (loadOf(g).mixers > 0)
            factRow(
                tr3('一车罐车按', 'Бір миксер', 'Один миксер', 'One mixer',
                    ky: 'Бир миксер', uz: 'Bitta mikser'),
                '≈ ${_q(mixerLoad)} ${unitName('m3')}'),
          if (price != null && c.unit != l.unit)
            factRow(
                tr3('要付钱的量', 'Төленетін мөлшер', 'К оплате', 'Amount to pay for',
                    ky: 'Төлөнүүчү саны', uz: 'Toʻlanadigan miqdor'),
                '${_q(g.quantity)} ${unitName(c.unit)}'),
          if (c.covered > 0)
            factRow(
                tr3('施工队带来的', 'Мердігер әкеледі', 'Привезёт подрядчик',
                    'The contractor brings',
                    ky: 'Подрядчик алып келет', uz: 'Pudratchi olib keladi'),
                '${(c.covered * 100).round()}%'),
        ]),
        pageHeading(tr3('价格', 'Баға', 'Цена', 'Price', ky: 'Баа', uz: 'Narx')),
        ...pageRows([
          factRow(
              tr3('单价', 'Бірлік бағасы', 'Цена', 'Unit price',
                  ky: 'Бирдиктин баасы', uz: 'Birlik narxi'),
              price == null
                  ? awaitingQuoteLabel
                  : '${costCash(price, cur)}/${unitName(c.unit)}',
              key: const Key('buy-price'),
              onTap: () => editMaterialPrice(c, cur)),
          if (price != null)
            factRow(
                tr3('谁的价格', 'Кімнің бағасы', 'Чья цена', 'Whose price',
                    ky: 'Кимдин баасы', uz: 'Kimning narxi'),
                [
                  costSourceName(c.source),
                  if (c.source == PriceSource.region && e.region != null)
                    priceRegionName(e.region!),
                  if (c.quote?.date.isNotEmpty ?? false) c.quote!.date,
                ].join(' · ')),
        ]),
        ..._stockRows(c, item, book),
        if (_roofSheets.contains(l.key)) ...[
          ...sheetLayout(),
          ..._sheetSpec(),
        ],
        if (l.key == 'timber') ...[...timberLayout(), ..._timberSpec()],
        if (masonryUnitOf[l.key] case final unit?) ...[
          ...blockLayout(l.key),
          ..._blockSpec(unit),
        ],
        if (l.key == 'tile') ..._floorSpec(true),
        if (l.key == 'laminate') ..._floorSpec(false),
        ..._offerRows(c, book),
        pageHeading(tr3('怎么卖', 'Қалай сатылады', 'Как продаётся', 'How it is sold',
            ky: 'Кантип сатылат', uz: 'Qanday sotiladi')),
        if (l.packSize != null)
          switchRow(
              tr3('可以拆包零买', 'Ашып, данамен алуға болады',
                  'Можно не целыми упаковками', 'Packs can be split',
                  ky: 'Ачып, даана менен алса болот',
                  uz: 'Donalab olish mumkin'),
              details.loose.contains(l.key),
              (v) => patchCost({
                    'loose': [
                      for (final k in details.loose)
                        if (k != l.key) k,
                      if (v) l.key
                    ]
                  }),
              key: const Key('buy-loose')),
        switchRow(
            tr3('单价已含送货', 'Бағаға жеткізу кіреді',
                'Доставка уже в цене', 'The price includes delivery',
                ky: 'Баага жеткирүү кирет', uz: 'Narxga yetkazish kiradi'),
            details.delivered.contains(l.key),
            (v) => patchCost({
                  'delivered': [
                    for (final k in details.delivered)
                      if (k != l.key) k,
                    if (v) l.key
                  ]
                }),
            key: const Key('buy-delivered')),
      ]),
    ]);
  }

  List<Widget> _stockRows(MaterialCost c, StoreItem? item, SiteLedger book) {
    final l = c.line;
    String hundredths(int v) => '${_q(v / 100)} ${unitName(l.unit)}';
    return [
      if (item != null) ...[
        pageHeading(tr3('工地上', 'Құрылыста', 'На стройке', 'On the site',
            ky: 'Курулушта', uz: 'Qurilishda')),
        ...pageRows([
          factRow(tr3('库里', 'Қоймада', 'На складе', 'In the store', ky: 'Кампада', uz: 'Omborda'),
              hundredths(item.onHand)),
          if (item.onTheWay > 0)
            factRow(tr3('在路上', 'Жолда', 'В пути', 'On the way', ky: 'Жолдо', uz: 'Yoʻlda'),
                hundredths(item.onTheWay)),
          if (item.spent > 0)
            factRow(tr3('用掉', 'Жұмсалды', 'Израсходовано', 'Used', ky: 'Жумшалды', uz: 'Ishlatildi'),
                hundredths(item.spent)),
          factRow(
              tr3('还要买', 'Әлі алу керек', 'Ещё купить', 'Still to buy',
                  ky: 'Дагы алуу керек', uz: 'Yana olish kerak'),
              '${_q(_stillToBuy(c, book))} ${unitName(l.unit)}',
              key: const Key('buy-still'),
              strong: true),
        ]),
      ],
      const SizedBox(height: 12),
      Align(
          alignment: AlignmentDirectional.centerStart,
          child: Btn(
              key: const Key('buy-record'),
              icon: YIcons.add,
              label: tr3('记下单、到货或领用', 'Тапсырыс, келу, жұмсау жазу',
                  'Записать заказ, приход или расход',
                  'Record an order, a delivery or use',
                  ky: 'Буйрутма, келүү, жумшоо жазуу',
                  uz: 'Buyurtma, kelish, sarfni yozish'),
              onPressed: () => recordGoods(c))),
    ];
  }

  List<Widget> _specRows(List<(String, String, int, String, String)> rows,
          Map<String, Object?> Function(String field, int v) patch) =>
      pageRows([
        for (final (key, name, now, suffix, _) in rows)
          factRow(name, '$now $suffix',
              key: ValueKey('spec-$key'),
              onTap: () =>
                  askSpec(name, now, suffix, (v) => patchCost(patch(key, v)))),
      ]);

  Widget get _specHeading => pageHeading(tr3('规格', 'Сипаты', 'Характеристики', 'Specification',
      ky: 'Мүнөздөмөсү', uz: 'Xususiyatlari'));
  String get _mm => unitMm;

  /// One quality as a seller would say it.
  String qualityName(String q) => [
        for (final w in q.split(' '))
          switch (w) {
            'PE' => tr3('聚酯涂层', 'полиэстер', 'полиэстер', 'polyester', ky: 'полиэстер', uz: 'poliester'),
            'PEMA' => tr3('哑光聚酯', 'күңгірт полиэстер', 'матовый полиэстер', 'matt polyester', ky: 'күңүрт полиэстер', uz: 'mat poliester'),
            'PUR' => tr3('聚氨酯涂层', 'полиуретан', 'полиуретан', 'polyurethane', ky: 'полиуретан', uz: 'poliuretan'),
            'Zn' => tr3('只镀锌', 'мырышталған', 'оцинковка', 'zinc only', ky: 'цинктелген', uz: 'ruxlangan'),
            'dry' => tr3('烘干', 'кептірілген', 'сухая', 'dried', ky: 'кургатылган', uz: 'quritilgan'),
            'wet' => tr3('未烘干', 'кептірілмеген', 'естественной влажности', 'not dried', ky: 'кургатылбаган', uz: 'quritilmagan'),
            'solid' => tr3('实心', 'толық денелі', 'полнотелый', 'solid', ky: 'толук', uz: 'toʻliq'),
            'hollow' => tr3('空心', 'қуыс', 'пустотелый', 'hollow', ky: 'көңдөй', uz: 'kovak'),
            '1' || '2' || '3' => tr3('$w 级', '$w сұрып', '$w сорт', 'grade $w', ky: '$w сорт', uz: '$w-nav'),
            _ when w.startsWith('0.') => '${dec(w)} $unitMm',
            _ => w,
          }
      ].join(' · ');

  Widget _qualityRow(
      String now, List<String> all, Map<String, Object?> Function(String) patch) {
    final title = tr3('等级', 'Сапасы', 'Марка', 'Quality', ky: 'Сапаты', uz: 'Sifati');
    return factRow(
        title,
        now.isEmpty
            ? tr3('没选', 'таңдалмаған', 'не выбрана', 'not chosen', ky: 'тандалган эмес', uz: 'tanlanmagan')
            : qualityName(now),
        key: const Key('spec-quality'), onTap: () async {
      final v = await askCostForm(context, title: title, ok: okText, fields: [
        CostField('quality', title,
            initial: now.isEmpty ? all.first : now,
            choices: [
              for (final q in {...all, if (now.isNotEmpty) now})
                (q, qualityName(q))
            ])
      ]);
      if (v != null) patchCost(patch(v['quality']!));
    });
  }

  List<Widget> _sheetSpec() {
    final doc = history.present;
    final s = doc.extras.cost.details.sheet ??
        SheetSpec.usual(doc.extras.exterior.roof);
    return [
      _specHeading,
      _qualityRow(s.quality, sheetQualities, (v) => {'sheet': {...s.toJson(), 'quality': v}}),
      ..._specRows([
        ('cover', tr3('有效宽', 'Пайдалы ені', 'Полезная ширина', 'Cover width', ky: 'Пайдалуу туурасы', uz: 'Foydali eni'), s.cover, _mm, ''),
        ('total', tr3('总宽', 'Толық ені', 'Полная ширина', 'Overall width', ky: 'Толук туурасы', uz: 'Toʻliq eni'), s.total, _mm, ''),
        ('longest', tr3('最长能做', 'Ең ұзыны', 'Наибольшая длина', 'Longest made', ky: 'Эң узуну', uz: 'Eng uzuni'), s.longest, _mm, ''),
        ('lap', tr3('上下搭接', 'Ұзына бойы айқасу', 'Нахлёст по длине', 'End lap', ky: 'Узунунан кайчылаш', uz: 'Boʻylama ustma-ust'), s.lap, _mm, ''),
      ], (k, v) => {'sheet': {...s.toJson(), k: v}}),
      switchRow(
          tr3('按有效宽计价', 'Бағасы пайдалы енмен', 'Цена по полезной ширине',
              'Priced by cover width',
              ky: 'Баасы пайдалуу туурасы менен', uz: 'Narxi foydali eni boʻyicha'),
          s.byCover,
          (v) => patchCost({'sheet': {...s.toJson(), 'byCover': v}}),
          key: const Key('spec-byCover')),
    ];
  }

  List<Widget> _timberSpec() {
    final s = history.present.extras.cost.details.timber;
    return [
      _specHeading,
      _qualityRow(s.quality, timberQualities, (v) => {'timber': {...s.toJson(), 'quality': v}}),
      ..._specRows([
        ('stock', tr3('买来的长度', 'Сатып алу ұзындығы', 'Длина доски', 'Stock length', ky: 'Сатып алуу узундугу', uz: 'Sotib olish uzunligi'), s.stock, _mm, ''),
        ('rafterWidth', tr3('椽子宽', 'Сырғауыл ені', 'Ширина стропила', 'Rafter width', ky: 'Устун туурасы', uz: 'Stropila eni'), s.rafterWidth, _mm, ''),
        ('rafterDepth', tr3('椽子高', 'Сырғауыл биіктігі', 'Высота стропила', 'Rafter depth', ky: 'Устун бийиктиги', uz: 'Stropila balandligi'), s.rafterDepth, _mm, ''),
        ('rafterStep', tr3('椽子间距', 'Сырғауыл аралығы', 'Шаг стропил', 'Rafter spacing', ky: 'Устун аралыгы', uz: 'Stropila oraligʻi'), s.rafterStep, _mm, ''),
        ('battenStep', tr3('挂瓦条间距', 'Обрешётка аралығы', 'Шаг обрешётки', 'Batten spacing', ky: 'Обрешётка аралыгы', uz: 'Obreshyotka oraligʻi'), s.battenStep, _mm, ''),
        ('kerf', tr3('锯缝', 'Ара ізі', 'Пропил', 'Saw cut', ky: 'Араа изи', uz: 'Arra izi'), s.kerf, _mm, ''),
      ], (k, v) => {'timber': {...s.toJson(), k: v}}),
      switchRow(
          tr3('设计师允许椽子接长', 'Жобалаушы жалғауға рұқсат етті',
              'Проектировщик разрешил стык стропил',
              'The designer allows joined rafters',
              ky: 'Долбоорчу улоого уруксат берди',
              uz: 'Loyihachi ulashga ruxsat berdi'),
          s.joinRafters,
          (v) => patchCost({'timber': {...s.toJson(), 'joinRafters': v}}),
          key: const Key('spec-joinRafters')),
    ];
  }

  List<Widget> _floorSpec(bool tile) {
    final s = history.present.extras.cost.details.floor;
    final length = tr3('长', 'Ұзындығы', 'Длина', 'Length', ky: 'Узундугу', uz: 'Uzunligi');
    final width = tr3('宽', 'Ені', 'Ширина', 'Width', ky: 'Туурасы', uz: 'Eni');
    final box = tr3('一盒几块', 'Қорапта нешеу', 'Штук в упаковке', 'In a box', ky: 'Кутуда канча', uz: 'Qutida nechta');
    return [
      _specHeading,
      ..._specRows([
        if (tile) ...[
          ('tileLength', length, s.tileLength, _mm, ''),
          ('tileWidth', width, s.tileWidth, _mm, ''),
          ('joint', tr3('砖缝', 'Жік', 'Шов', 'Joint', ky: 'Жик', uz: 'Chok'), s.joint, _mm, ''),
          ('tileBox', box, s.tileBox, unitName('pcs'), ''),
        ] else ...[
          ('boardLength', length, s.boardLength, _mm, ''),
          ('boardWidth', width, s.boardWidth, _mm, ''),
          ('boardBox', box, s.boardBox, unitName('pcs'), ''),
        ],
        ('spare', tr3('多买的损耗', 'Қосымша қор', 'Запас', 'Spare', ky: 'Кошумча запас', uz: 'Zaxira'), s.spare, '%', ''),
      ], (k, v) => {'floor': {...s.toJson(), k: v}}),
    ];
  }

  List<Widget> _blockSpec(MasonryUnit unit) {
    final s = history.present.extras.cost.details.block(unit);
    return [
      _specHeading,
      if (unit.kind.sizes.length > 1)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final z in unit.kind.sizes)
                ChoiceChip(
                    key: ValueKey('size-${sizeText(z)}'),
                    label: Text(sizeText(z)),
                    selected: sizeText(z) == sizeText(s),
                    onSelected: (_) => patchCost({
                          'blocks': {
                            unit.name: {
                              ...s.toJson(),
                              'length': z.length,
                              'width': z.width,
                              'height': z.height,
                            }
                          }
                        })),
            ])),
      _qualityRow(s.quality, blockQualities[unit]!, (v) => {'blocks': {unit.name: {...s.toJson(), 'quality': v}}}),
      ..._specRows([
        ('length', tr3('长', 'Ұзындығы', 'Длина', 'Length', ky: 'Узундугу', uz: 'Uzunligi'), s.length, _mm, ''),
        if (s.width > 0)
          ('width', tr3('宽', 'Ені', 'Ширина', 'Width', ky: 'Туурасы', uz: 'Eni'), s.width, _mm, ''),
        ('height', tr3('高', 'Биіктігі', 'Высота', 'Height', ky: 'Бийиктиги', uz: 'Balandligi'), s.height, _mm, ''),
        ('joint', tr3('灰缝', 'Жік', 'Шов', 'Joint', ky: 'Жик', uz: 'Chok'), s.joint, _mm, ''),
        ('spare', tr3('多买的损耗', 'Қосымша қор', 'Запас', 'Spare', ky: 'Кошумча запас', uz: 'Zaxira'), s.spare, '%', ''),
        ('pallet', tr3('一托几块', 'Паллетте нешеу', 'Штук на поддоне', 'On a pallet', ky: 'Паллетте канча', uz: 'Palletda nechta'), s.pallet, unitName('pcs'), ''),
      ], (k, v) => {'blocks': {unit.name: {...s.toJson(), k: v}}}),
      if (s.pallet > 0)
        switchRow(
            tr3('只卖整托', 'Тек бүтін паллетпен', 'Только целыми поддонами',
                'Whole pallets only',
                ky: 'Бүтүн паллет менен гана', uz: 'Faqat butun palletda'),
            s.wholePallets,
            (v) => patchCost({
                  'blocks': {
                    unit.name: {...s.toJson(), 'wholePallets': v}
                  }
                }),
            key: const Key('spec-wholePallets')),
      ...pageRows([
        factRow(
            _passportName,
            [
              s.passport.maker,
              s.passport.strength,
              s.passport.frost,
              if (s.passport.density > 0) 'D${s.passport.density}',
            ].where((x) => x.isNotEmpty).join(' · '),
            key: const Key('spec-passport'),
            onTap: () => _askPassport(unit, s)),
      ]),
    ];
  }

  String get _passportName => tr3('厂家资料', 'Өндіруші паспорты',
      'Паспорт производителя', "The maker's papers",
      ky: 'Өндүрүүчүнүн паспорту', uz: 'Ishlab chiqaruvchi pasporti');

  /// What the maker's papers say; it only describes the product.
  Future<void> _askPassport(MasonryUnit unit, BlockSpec s) async {
    final p = s.passport;
    CostField n(String key, String label, int now, String suffix) =>
        CostField(key, label,
            initial: now == 0 ? '' : '$now', suffix: suffix, number: true);
    ProductPassport made(Map<String, String> v) {
      int of(String k) => (parseAmount(v[k] ?? '') ?? 0).round();
      return ProductPassport(
          maker: v['maker']!.trim(),
          strength: v['strength']!.trim(),
          frost: v['frost']!.trim(),
          density: of('density'),
          voids: of('voids'),
          lambda: ((parseAmount(v['lambda'] ?? '') ?? 0) * 1000).round(),
          glue: of('glue'));
    }

    final v = await askCostForm(context,
        title: '${masonryUnitName(unit)} · $_passportName',
        ok: okText,
        problem: (v) => made(v).problem == null
            ? null
            : tr3('数字不对，请对照资料', 'Сандарды паспортпен салыстырыңыз',
                'Проверьте числа по паспорту', 'Check the figures',
                ky: 'Сандарды паспорт менен салыштырыңыз',
                uz: 'Raqamlarni pasport bilan solishtiring'),
        fields: [
          CostField(
              'maker',
              tr3('厂家', 'Өндіруші', 'Производитель', 'Maker',
                  ky: 'Өндүрүүчү', uz: 'Ishlab chiqaruvchi'),
              initial: p.maker),
          CostField(
              'strength',
              tr3('抗压，如 B2.5 或 M100', 'Беріктігі, мысалы B2.5 не M100',
                  'Прочность, например B2.5 или M100',
                  'Strength, such as B2.5 or M100',
                  ky: 'Бекемдиги, мисалы B2.5 же M100',
                  uz: 'Mustahkamligi, masalan B2.5 yoki M100'),
              initial: p.strength),
          CostField(
              'frost',
              tr3('抗冻，如 F50', 'Аязға төзімділігі, мысалы F50',
                  'Морозостойкость, например F50',
                  'Frost resistance, such as F50',
                  ky: 'Суукка чыдамдуулугу, мисалы F50',
                  uz: 'Sovuqqa chidamliligi, masalan F50'),
              initial: p.frost),
          n(
              'density',
              tr3('密度', 'Тығыздығы', 'Плотность', 'Density',
                  ky: 'Тыгыздыгы', uz: 'Zichligi'),
              p.density,
              'kg/m³'),
          n(
              'voids',
              tr3('孔洞率', 'Қуыстылығы', 'Пустотность', 'Voids',
                  ky: 'Көңдөйлүүлүгү', uz: 'Boʻshliqligi'),
              p.voids,
              '%'),
          CostField(
              'lambda',
              tr3('导热系数', 'Жылу өткізгіштігі', 'Теплопроводность',
                  'Heat conductivity',
                  ky: 'Жылуулук өткөрүмдүүлүгү', uz: 'Issiqlik oʻtkazuvchanligi'),
              initial: p.lambda == 0 ? '' : '${p.lambda / 1000}',
              suffix: 'W/(m·K)',
              number: true),
          n(
              'glue',
              tr3('每立方米墙用胶', 'Қабырғаның 1 m³-іне желім',
                  'Клея на 1 m³ кладки', 'Glue to 1 m³ of wall',
                  ky: 'Дубалдын 1 m³үнө желим', uz: '1 m³ devorga yelim'),
              p.glue,
              'kg'),
        ]);
    if (v == null || !mounted) return;
    final next = made(v);
    patchCost({
      'blocks': {
        unit.name: {...s.toJson(), 'passport': next.isEmpty ? null : next.toJson()}
      }
    });
  }

  /// The same product may be needed in several stages; the store serves
  /// them in the order they are built.
  double _stillToBuy(MaterialCost c, SiteLedger book) {
    final orders = ownerOrders(estimate.purchases, book);
    return orders['${c.line.stage}:${c.line.id}']?.quantity ?? 0;
  }

  /// The seller's tier applies to the entire remaining order of this SKU.
  double needInUnit(MaterialCost c, SiteLedger book) =>
      offerNeed(c, estimate.purchases, book);

  List<Widget> _offerRows(MaterialCost c, SiteLedger book) {
    final t = Tokens.of(context);
    final cur = estimate.currency;
    final mine = [
      for (final o in history.present.extras.cost.details.offers)
        if (o.item == c.line.key && o.detail == c.line.detail) o
    ];
    final landed =
        compareOffers(needInUnit(c, book), mine, marketDay(),
            defaultPack: c.defaultPack);
    String gap(OfferGap g) => switch (g) {
          OfferGap.delivery => tr3('运费没说', 'жеткізу айтылмаған',
              'доставка не указана', 'delivery not said',
              ky: 'жеткирүү айтылган эмес', uz: 'yetkazish aytilmagan'),
          OfferGap.tax => tr3('不含税或没说', 'салықсыз не айтылмаған',
              'без налога или не указано', 'tax not included or not said',
              ky: 'салыксыз же айтылган эмес', uz: 'soliqsiz yoki aytilmagan'),
          OfferGap.expired => tr3('报价过期', 'мерзімі өткен', 'срок истёк',
              'expired', ky: 'мөөнөтү өткөн', uz: 'muddati oʻtgan'),
        };
    return [
      pageHeading(tr3('比价', 'Бағаларды салыстыру', 'Сравнить предложения',
          'Compare suppliers',
          ky: 'Бааларды салыштыруу', uz: 'Takliflarni solishtirish')),
      ...pageRows([
        for (final (i, o) in landed.indexed)
          moneyRow(
              key: ValueKey('offer-${o.offer.id}'),
              name: o.offer.vendor,
              about: [
                if (i == 0 && o.complete && landed.length > 1)
                  tr3('到工地最便宜', 'құрылысқа дейін ең арзаны',
                      'дешевле всего с доставкой', 'cheapest on the site',
                      ky: 'курулушка чейин эң арзаны',
                      uz: 'qurilishgacha eng arzoni'),
                if (o.offer.days > 0)
                  tr3('${o.offer.days} 天送到', '${o.offer.days} күнде жеткізеді',
                      'доставка за ${o.offer.days} дн.',
                      'brought in ${o.offer.days} days',
                      ky: '${o.offer.days} күндө жеткирет',
                      uz: '${o.offer.days} kunda yetkazadi'),
                for (final g in o.gaps) gap(g),
              ].join(' · '),
              amount: costCash(o.total, cur),
              sum:
                  '${_q(o.quantity)} ${unitName(o.offer.unit)} × ${costCash(o.price, cur)}',
              onTap: () => editOffer(c, o.offer, o),
              trailing: Icon(YIcons.chevronRight, size: 18, color: t.muted)),
      ]),
      const SizedBox(height: 8),
      Align(
          alignment: AlignmentDirectional.centerStart,
          child: Btn(
              key: const Key('offer-add'),
              icon: YIcons.add,
              label: tr3('加一家报价', 'Ұсыныс қосу', 'Добавить предложение',
                  'Add a quote',
                  ky: 'Сунуш кошуу', uz: 'Taklif qoʻshish'),
              onPressed: () => editOffer(c, null, null))),
    ];
  }

  Future<void> editOffer(MaterialCost c, Offer? o, LandedOffer? landed) async {
    final cur = estimate.currency;
    final sym = currencySymbol(cur);
    final unit = unitName(c.unit);
    String n(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';
    final steps = (o?.prices.keys.toList() ?? [])..sort();
    final base = steps.firstOrNull ?? 0;
    final bulk = steps.skip(1).toList();
    // One empty step follows the last filled one, so more can be added.
    final rows = bulk.length + 5;
    bool filled(Map<String, String> v, int i) =>
        v['from$i']!.isNotEmpty || v['bulk$i']!.isNotEmpty;
    bool Function(Map<String, String>) shown(int i) =>
        (v) => i == 0 || filled(v, i) || filled(v, i - 1);
    int hundredths(String s) =>
        ((parseAmount(s) ?? 0) * 100).round().clamp(0, 1 << 40);
    final v = await askCostForm(context,
        title: buyName(c.line.key),
        ok: okText,
        remove: o == null ? null : deleteText,
        fields: [
          CostField('vendor', tr3('哪家', 'Кім', 'Поставщик', 'Supplier', ky: 'Ким', uz: 'Kim'),
              initial: o?.vendor ?? ''),
          CostField('price', tr3('单价', 'Бірлік бағасы', 'Цена', 'Unit price', ky: 'Бирдиктин баасы', uz: 'Birlik narxi'),
              number: true,
              suffix: '$sym/$unit',
              initial: o == null ? '' : '${o.prices[steps.first]}'),
          for (var i = 0; i < rows; i++) ...[
            CostField('from$i', tr3('买多少起有优惠', 'Қанша алса жеңілдік', 'Скидка от количества', 'Better price from', ky: 'Канча алса арзандатуу', uz: 'Chegirma miqdoridan'),
                more: true, number: true, suffix: unit, when: shown(i), initial: i < bulk.length ? n(bulk[i] / 100) : ''),
            CostField('bulk$i', tr3('优惠价', 'Жеңілдік бағасы', 'Цена со скидкой', 'That price', ky: 'Арзандатылган баа', uz: 'Chegirma narxi'),
                more: true, number: true, suffix: '$sym/$unit', when: shown(i), initial: i < bulk.length ? '${o!.prices[bulk[i]]}' : ''),
          ],
          CostField('pack', tr3('整包多少', 'Бір қаптамада', 'В упаковке', 'Whole pack', ky: 'Бир таңгакта', uz: 'Bir qadoqda'),
              more: true, number: true, suffix: unit, initial: o == null || o.pack == 0 ? '' : n(o.pack / 100)),
          CostField('minimum', tr3('最少买', 'Ең аз алу', 'Минимум', 'Least sold', ky: 'Эң аз алуу', uz: 'Eng kam'),
              more: true, number: true, suffix: unit, initial: o == null || o.minimum == 0 ? '' : n(o.minimum / 100)),
          CostField('delivery', tr3('送到工地，含在单价里填 0', 'Жеткізу, бағада болса 0', 'Доставка, 0 если в цене', 'Delivery, 0 if included', ky: 'Жеткирүү, баада болсо 0', uz: 'Yetkazish, narxda boʻlsa 0'),
              number: true, suffix: sym, initial: o?.delivery == null ? '' : '${o!.delivery}'),
          CostField('tax', tr3('单价含税', 'Бағаға салық кіреді', 'Налог в цене', 'Tax included', ky: 'Баага салык кирет', uz: 'Narxga soliq kiradi'),
              initial: o?.taxIncluded == null ? '' : o!.taxIncluded! ? 'yes' : 'no',
              choices: [
                ('', notSaid),
                ('yes', tr3('含', 'иә', 'да', 'yes', ky: 'ооба', uz: 'ha')),
                ('no', tr3('不含', 'жоқ', 'нет', 'no', ky: 'жок', uz: 'yoʻq')),
              ]),
          CostField('days', tr3('几天送到', 'Неше күнде жеткізеді', 'Срок доставки', 'Days to bring', ky: 'Канча күндө жеткирет', uz: 'Necha kunda yetkazadi'),
              more: true, number: true, suffix: tr3('天', 'күн', 'дн.', 'days', ky: 'күн', uz: 'kun'), initial: o == null || o.days == 0 ? '' : '${o.days}'),
          CostField('until', tr3('有效到', 'Жарамды күні', 'Действует до', 'Valid until', ky: 'Жарактуу күнү', uz: 'Amal qiladi'),
              day: true, initial: o?.validUntil ?? ''),
        ],
        problem: (v) {
          if (v['vendor']!.isEmpty) {
            return tr3('写上是哪家', 'Кім екенін жазыңыз', 'Укажите поставщика',
                'Say who sells it', ky: 'Ким экенин жазыңыз', uz: 'Kimligini yozing');
          }
          if ((parseAmount(v['price']!) ?? 0) <= 0) {
            return tr3('写上单价', 'Бағасын жазыңыз', 'Укажите цену',
                'Put in the price', ky: 'Баасын жазыңыз', uz: 'Narxini yozing');
          }
          final from = {base};
          for (var i = 0; i < rows; i++) {
            if (!filled(v, i)) continue;
            final step = hundredths(v['from$i']!);
            if (step <= 0 || (parseAmount(v['bulk$i']!) ?? 0) <= 0) {
              return tr3('优惠要同时写数量和价格', 'Жеңілдіктің мөлшері мен бағасын жазыңыз',
                  'Для скидки нужны и количество, и цена',
                  'A better price needs both its quantity and price',
                  ky: 'Арзандатуунун саны менен баасын жазыңыз',
                  uz: 'Chegirmaning miqdori va narxini yozing');
            }
            if (!from.add(step)) {
              return tr3('同一个数量写了两个价', 'Бір мөлшерге екі баға жазылған',
                  'Для одного количества две цены',
                  'One quantity has two prices',
                  ky: 'Бир санга эки баа жазылган',
                  uz: 'Bitta miqdorga ikki narx yozilgan');
            }
          }
          return null;
        });
    if (v == null) return;
    final id = o?.id ?? const Uuid().v4();
    final rest = [
      for (final x in history.present.extras.cost.details.offers)
        if (x.id != id) x.toJson()
    ];
    if (v['remove'] != null) return patchCost({'offers': rest});
    final next = Offer(
        id: id,
        vendor: v['vendor']!,
        item: c.line.key,
        detail: c.line.detail,
        unit: c.unit,
        prices: {
          base: parseAmount(v['price']!)!.round(),
          for (var i = 0; i < rows; i++)
            if (filled(v, i))
              hundredths(v['from$i']!): parseAmount(v['bulk$i']!)!.round()
        },
        pack: hundredths(v['pack']!),
        minimum: hundredths(v['minimum']!),
        delivery: v['delivery']!.isEmpty
            ? null
            : parseAmount(v['delivery']!)?.round(),
        taxIncluded: v['tax']!.isEmpty ? null : v['tax'] == 'yes',
        validUntil: v['until']!,
        days: (parseAmount(v['days']!) ?? 0).round().clamp(0, 3650));
    patchCost({
      'offers': [...rest, next.toJson()]
    });
    if (!mounted) return;
    // The estimate goes on with the price it has until told otherwise.
    final now = compareOffers(
            needInUnit(
                c, SiteLedger.of(history.present.extras.cost.details.events)),
            [next],
            marketDay(), defaultPack: c.defaultPack)
        .firstOrNull;
    if (now != null &&
        !now.gaps.contains(OfferGap.expired) &&
        now.price != c.price) {
      offerToUse(c, now);
    }
  }

  /// Says what the quote changes and waits for a yes.
  Future<void> offerToUse(MaterialCost c, LandedOffer o) async {
    final cur = estimate.currency;
    final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: Text(tr3('预算用这个价吗？', 'Смета осы бағамен есептелсін бе?',
                    'Считать смету по этой цене?', 'Use this price in the estimate?',
                    ky: 'Смета ушул баа менен эсептелсинби?',
                    uz: 'Smeta shu narxda hisoblansinmi?')),
                content: Text(
                    '${o.offer.vendor}\n${c.price == null ? '' : '${costCash(c.price!, cur)} → '}${costCash(o.price, cur)}/${unitName(c.unit)}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(cancelText)),
                  FilledButton(
                      key: const Key('offer-use'),
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(tr3('用这个价', 'Осы баға', 'По этой цене',
                          'Use it', ky: 'Ушул баа', uz: 'Shu narx'))),
                ]));
    if (yes != true) return;
    applyTogether(offerCommands(history.present, estimate, c, o));
  }
}
