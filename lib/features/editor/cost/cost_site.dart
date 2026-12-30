import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/cost_form.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/budget_watch.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/market_list.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// The book of the building site: what was ordered, came and was used, what
/// was agreed and paid, and what the finished house will have cost. An
/// entry is never rewritten; a wrong one is taken back and stays to be
/// seen.
extension CostSitePart on HouseEditorState {
  String get siteTitle => tr3(
      '采购和付款', 'Сатып алу мен төлем', 'Закупки и оплата', 'Buying and paying',
      ky: 'Сатып алуу жана төлөм', uz: 'Xarid va toʻlov');

  /// Paid by stage: what was written down before the book, and the book.
  Map<String, int> get paidSoFar => paidByStage(history.present.extras);

  String siteKindName(SiteEventKind k) => switch (k) {
        SiteEventKind.order => tr3('下单', 'Тапсырыс', 'Заказ', 'Ordered',
            ky: 'Буйрутма', uz: 'Buyurtma'),
        SiteEventKind.receive =>
          tr3('到货', 'Келді', 'Приход', 'Received', ky: 'Келди', uz: 'Keldi'),
        SiteEventKind.sendBack => tr3(
            '退给卖家', 'Сатушыға қайтарылды', 'Возврат продавцу', 'Sent back',
            ky: 'Сатуучуга кайтарылды', uz: 'Sotuvchiga qaytarildi'),
        SiteEventKind.use => tr3('领用', 'Жұмсалды', 'Расход', 'Used',
            ky: 'Жумшалды', uz: 'Ishlatildi'),
        SiteEventKind.putBack => tr3(
            '没用完放回', 'Қоймаға қайтты', 'Вернули на склад', 'Put back',
            ky: 'Кампага кайтты', uz: 'Omborga qaytdi'),
        SiteEventKind.spoil => tr3('损坏', 'Бүлінді', 'Брак', 'Spoiled',
            ky: 'Бузулду', uz: 'Yaroqsiz'),
        SiteEventKind.leftover => tr3(
            '余料入库', 'Қалдық қоймаға', 'Остатки на склад', 'Offcuts kept',
            ky: 'Калдык кампага', uz: 'Qoldiq omborga'),
        SiteEventKind.contract => tr3('签合同', 'Шарт', 'Договор', 'Contract',
            ky: 'Келишим', uz: 'Shartnoma'),
        SiteEventKind.change => tr3(
            '合同增减', 'Шарт өзгерісі', 'Изменение договора', 'Contract change',
            ky: 'Келишим өзгөрүшү', uz: 'Shartnoma oʻzgarishi'),
        SiteEventKind.pay =>
          tr3('付款', 'Төлем', 'Оплата', 'Paid', ky: 'Төлөм', uz: 'Toʻlov'),
        SiteEventKind.refund => tr3(
            '收到退款', 'Қайтарылған ақша', 'Возврат денег', 'Refund',
            ky: 'Кайтарылган акча', uz: 'Qaytarilgan pul'),
        SiteEventKind.reverse => tr3(
            '撤回', 'Қайтарып алу', 'Отмена записи', 'Taken back',
            ky: 'Кайтарып алуу', uz: 'Bekor qilindi'),
      };

  String entryProblemText(EntryProblem p) => switch (p) {
        EntryProblem.repeated => tr3('这一笔已经记过', 'Бұл жазылған',
            'Это уже записано', 'Already in the book',
            ky: 'Бул жазылган', uz: 'Bu yozilgan'),
        EntryProblem.nothing => tr3('写上数量或金额', 'Мөлшерін не сомасын жазыңыз',
            'Укажите количество или сумму', 'Put in how much',
            ky: 'Санын же суммасын жазыңыз', uz: 'Miqdor yoki summani yozing'),
        EntryProblem.noDate => tr3(
            '选一个日期', 'Күнін таңдаңыз', 'Выберите дату', 'Choose a day',
            ky: 'Күнүн тандаңыз', uz: 'Sanani tanlang'),
        EntryProblem.notInStore => tr3('库里没有这么多', 'Қоймада мұнша жоқ',
            'На складе столько нет', 'The store does not have that much',
            ky: 'Кампада мынча жок', uz: 'Omborda buncha yoʻq'),
        EntryProblem.tooMuchBack => tr3('比付过的还多', 'Төленгеннен көп',
            'Больше, чем заплачено', 'More than was paid',
            ky: 'Төлөнгөндөн көп', uz: 'Toʻlanganidan koʻp'),
        EntryProblem.noSuchEntry => tr3(
            '原来那笔已经撤回',
            'Бастапқы жазба қайтарылған',
            'Исходная запись отменена',
            'The entry it belongs to was taken back',
            ky: 'Баштапкы жазуу кайтарылган',
            uz: 'Asl yozuv bekor qilingan'),
        EntryProblem.needed => tr3(
            '后面的记录还用着它，先撤后面的',
            'Кейінгі жазбалар соған сүйенеді, алдымен соларды қайтарыңыз',
            'На ней держатся более поздние записи; сначала отмените их',
            'Later entries rest on it; take those back first',
            ky: 'Кийинки жазуулар ага таянат, адегенде аларды кайтарыңыз',
            uz: 'Keyingi yozuvlar unga tayanadi, avval ularni bekor qiling'),
      };

  Widget sitePage() {
    final t = Tokens.of(context);
    final cost = history.present.extras.cost;
    final e = estimate;
    final cur = e.currency;
    final events = cost.details.events;
    final book = SiteLedger.of(events);
    final done = atCompletion(
        book,
        {
          for (final s in stageCosts.entries)
            s.key: s.value.fold(0.0, (a, k) => a + e.stageTotal(k)) +
                (s.key == 'finish' ? e.stageTotal('other') : 0)
        },
        e.contingency.round(),
        before: writtenAsPaid(history.present.extras));
    final deals = [
      for (final c in book.contracts.entries)
        if (c.value.agreed > 0) c
    ];
    // One row a product, whatever number of stages needs it.
    final known = <String>{};
    final goods = [
      for (final c in e.purchases)
        if (book.items[c.line.id] case final i? when known.add(c.line.id))
          (c, i)
    ];
    // Bought for a house that has changed since: still in the store.
    final odd = [
      for (final i in book.items.entries)
        if (!known.contains(i.key) &&
            (i.value.onHand > 0 || i.value.onTheWay > 0))
          i
    ];
    String count(int v, String unit) =>
        '${dec((v / 100).toStringAsFixed(v % 100 == 0 ? 0 : 1))} ${unitName(unit)}';
    String unitOf(String item) =>
        events.firstWhere((x) => itemOf(x) == item).unit;
    return costPageList('site', [
      for (final i in book.items.entries)
        if (i.value.needsReview)
          ListTile(
              leading: const Icon(YIcons.warning),
              title: Text(i.key),
              subtitle: Text(tr3(
                  '请核对到货记录，暂不计入在途数量',
                  'Жеткізуді тексеріңіз. Жолдағысы есептелмеді',
                  'Проверьте приход. В пути пока не учтено',
                  'Check receipts. Pending orders are excluded for now.',
                  ky: 'Келген товарды текшериңиз. Жолдогу товар эсептелген жок',
                  uz: 'Kirimni tekshiring. Yoʻldagi mahsulot hisoblanmadi'))),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
            tr3('盖完预计', 'Біткенде шамамен', 'К концу стройки', 'When finished',
                ky: 'Бүткөндө болжол менен', uz: 'Tugaganda taxminan'),
            style: TextStyle(fontSize: 15, color: t.muted)),
        Text(costCash(done.total, cur),
            key: const Key('site-total'),
            style: TextStyle(
                fontSize: 28,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: t.ink,
                fontFeatures: const [FontFeature.tabularFigures()])),
        ...pageRows([
          factRow(
              tr3('已经付了', 'Төленді', 'Заплачено', 'Paid',
                  ky: 'Төлөндү', uz: 'Toʻlandi'),
              costCash(done.spent, cur),
              key: const Key('site-paid')),
          if (done.committed > 0)
            factRow(
                tr3('签了还没付', 'Шарт бар, төленбеген', 'По договорам осталось',
                    'Agreed, not paid',
                    ky: 'Келишилген, төлөнө элек',
                    uz: 'Kelishilgan, toʻlanmagan'),
                costCash(done.committed, cur),
                key: const Key('site-owed')),
          factRow(
              tr3('按预算还要花', 'Смета бойынша қалды', 'Ещё по смете',
                  'Still by the estimate',
                  ky: 'Смета боюнча калды', uz: 'Smeta boʻyicha qoldi'),
              costCash(done.forecast, cur)),
          factRow(
              tr3('预备费还剩', 'Резервте қалды', 'Осталось в резерве',
                  'Reserve left',
                  ky: 'Резервде калды', uz: 'Zaxirada qoldi'),
              costCash(done.reserve, cur)),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          Btn(
              key: const Key('site-pay'),
              icon: YIcons.add,
              label: tr3('记付款或合同', 'Төлем не шарт жазу',
                  'Записать оплату или договор', 'Record money or a contract',
                  ky: 'Төлөм же келишим жазуу',
                  uz: 'Toʻlov yoki shartnoma yozish'),
              onPressed: recordMoney),
          Btn(
              key: const Key('site-goods'),
              icon: YIcons.list,
              label: tr3('从清单记材料', 'Тізімнен материал жазу',
                  'Записать материал из списка', 'Record goods from the list',
                  ky: 'Тизмеден материал жазуу',
                  uz: 'Roʻyxatdan material yozish'),
              onPressed: () {
                openCost(null);
                update(() => costLens = 'list');
              }),
        ]),
        if (deals.isNotEmpty) ...[
          pageHeading(tr3('合同', 'Шарттар', 'Договоры', 'Contracts',
              ky: 'Келишимдер', uz: 'Shartnomalar')),
          ...pageRows([
            for (final c in deals)
              moneyRow(
                  key: ValueKey('deal-${c.key}'),
                  name: c.value.vendor.isEmpty
                      ? this.costStageName(c.value.stage)
                      : c.value.vendor,
                  about: c.value.vendor.isEmpty
                      ? ''
                      : this.costStageName(c.value.stage),
                  amount: costCash(c.value.agreed, cur),
                  sum: c.value.overpaid > 0
                      ? '${tr3('多付', 'артық төленді', 'переплата', 'overpaid', ky: 'ашык төлөндү', uz: 'ortiqcha toʻlandi')} ${costCash(c.value.overpaid, cur)}'
                      : '${tr3('还欠', 'қалды', 'осталось', 'to pay', ky: 'калды', uz: 'qoldi')} ${costCash(c.value.outstanding, cur)}',
                  onTap: () => recordMoney(contract: c.key)),
          ]),
        ],
        if (goods.isNotEmpty || odd.isNotEmpty) ...[
          pageHeading(tr3('材料', 'Материалдар', 'Материалы', 'Materials',
              ky: 'Материалдар', uz: 'Materiallar')),
          ...pageRows([
            for (final (c, i) in goods)
              factRow(
                  [buyName(c.line.key), c.line.detail]
                      .where((s) => s.isNotEmpty)
                      .join(' '),
                  '${tr3('库里', 'қоймада', 'на складе', 'in store', ky: 'кампада', uz: 'omborda')} ${count(i.onHand, c.line.unit)}'
                  '${i.onTheWay > 0 ? ' · ${tr3('在路上', 'жолда', 'в пути', 'on the way', ky: 'жолдо', uz: 'yoʻlda')} ${count(i.onTheWay, c.line.unit)}' : ''}',
                  key: ValueKey('store-${c.line.id}'),
                  onTap: () => openCostPage(buyId(c))),
            for (final i in odd)
              factRow(buyName(i.key.split('/').first),
                  '${count(i.value.onHand, unitOf(i.key))} · ${tr3('现在用不到', 'қазір керек емес', 'сейчас не нужен', 'not needed now', ky: 'азыр керек эмес', uz: 'hozir kerak emas')}'),
          ]),
        ],
        if (events.isNotEmpty) ...[
          pageHeading(tr3('记录', 'Жазбалар', 'Записи', 'Entries',
              ky: 'Жазуулар', uz: 'Yozuvlar')),
          ...pageRows([
            for (final x in events.reversed)
              if (x.kind != SiteEventKind.reverse) _entryRow(x, book, cur),
          ]),
        ],
      ]),
    ]);
  }

  Widget _entryRow(SiteEvent x, SiteLedger book, Currency cur) {
    final t = Tokens.of(context);
    final off = book.reversed.contains(x.id);
    final goods = goodsEvents.contains(x.kind);
    return Padding(
        key: ValueKey('entry-${x.id}'),
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                    [
                      siteKindName(x.kind),
                      goods
                          ? '${buyName(x.item)} ${dec((x.quantity / 100).toStringAsFixed(x.quantity % 100 == 0 ? 0 : 2))} ${unitName(x.unit)}'
                          : costCash(x.amount, cur),
                    ].join(' '),
                    style: TextStyle(
                        fontSize: 16,
                        color: off ? t.muted : t.ink,
                        decoration: off ? TextDecoration.lineThrough : null,
                        fontFeatures: const [FontFeature.tabularFigures()])),
                Text(
                    [
                      x.date,
                      if (x.vendor.isNotEmpty) x.vendor,
                      if (x.stage.isNotEmpty) this.costStageName(x.stage),
                      if (x.note.isNotEmpty) x.note,
                      if (off) siteKindName(SiteEventKind.reverse),
                    ].join(' · '),
                    style: TextStyle(fontSize: 14, color: t.muted)),
              ])),
          if (!off)
            TextButton(
                key: ValueKey('entry-back-${x.id}'),
                onPressed: () => takeBack(x),
                child: Text(tr3('撤回', 'Қайтару', 'Отменить', 'Take back',
                    ky: 'Кайтаруу', uz: 'Bekor qilish'))),
        ]));
  }

  /// Writes [e] in the book and on disk; the answer is why it is not there.
  Future<String?> _write(SiteEvent e) async {
    final problem = entryProblem(history.present.extras.cost.details.events, e);
    if (problem != null) return entryProblemText(problem);
    action('RecordSite', {
      'events': [e.toJson()]
    });
    if (await editor.keepEntry(e.id)) return null;
    if (mounted) update(() {});
    return tr3(
        '没记上，请检查存储空间后再试',
        'Жазылмады. Жадты тексеріп, қайталаңыз',
        'Не записано. Проверьте место и повторите',
        'Not recorded. Check storage space and try again',
        ky: 'Жазылган жок. Эстутумду текшерип, кайталаңыз',
        uz: 'Yozilmadi. Xotirani tekshirib, qayta urining');
  }

  /// Ticks [g] off the list as bought: what is still missing of it is
  /// written down as delivered. Ticked already, those entries are taken
  /// back; goods written down another way are for its own page to change.
  Future<void> tickGoods(BuyGroup g, Map<MaterialCost, double> got) async {
    Haptic.tick();
    final events = history.present.extras.cost.details.events;
    final day = dayText(DateTime.now());
    final List<SiteEvent> write;
    if (boughtAll(g, got)) {
      write = [
        for (final e in tickedEvents(g, events))
          SiteEvent(
              id: const Uuid().v4(),
              kind: SiteEventKind.reverse,
              date: day,
              ref: e.id)
      ];
      if (write.isEmpty) return openCostPage(buyId(g.first));
    } else {
      final open = SiteLedger.of(events).openOrders.keys.toSet();
      // Which order it came from is the family's to say.
      if (events
          .any((e) => open.contains(e.id) && itemOf(e) == g.first.line.id)) {
        return recordGoods(g.first);
      }
      write = boughtEvents(g, got, date: day, id: const Uuid().v4);
    }
    for (final e in write) {
      final why = await _write(e);
      if (!mounted) return;
      if (why != null) return notify(why);
    }
  }

  /// Asks how much of [g] is bought by now and at what price: twenty bars
  /// of thirty-three is as good an answer as all of them.
  Future<void> recordBought(BuyGroup g) async {
    final events = history.present.extras.cost.details.events;
    final open = SiteLedger.of(events).openOrders.keys.toSet();
    // Which order it came from is the family's to say.
    if (events
        .any((e) => open.contains(e.id) && itemOf(e) == g.first.line.id)) {
      return recordGoods(g.first);
    }
    final got = goodsGot;
    final c = g.first;
    final l = c.line;
    final cur = estimate.currency;
    final now = leftToBuy(g, got);
    final size = now.packs ? l.packSize! : 1.0;
    final unit = now.packs ? packName(l.pack) : unitName(l.unit);
    String n(double v) =>
        v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(2);
    final had = now.all - now.left;
    double? read(String s) => s.isEmpty ? null : parseAmount(s);
    List<SiteEvent>? entries(double v) => boughtInAll(
        g, got, history.present.extras.cost.details.events, v * size,
        date: dayText(DateTime.now()), id: const Uuid().v4);
    var shown = true;
    final v = await askCostForm(context,
        title: productName(c),
        ok: tr3('记下', 'Жазу', 'Записать', 'Record', ky: 'Жазуу', uz: 'Yozish'),
        fields: [
          CostField(
              'quantity',
              tr3(
                  '一共买了多少（要 ${n(now.all)}）',
                  'Барлығы қанша алдыңыз (${n(now.all)} керек)',
                  'Сколько куплено всего (нужно ${n(now.all)})',
                  'Bought in all (${n(now.all)} needed)',
                  ky: 'Баары канча алдыңыз (${n(now.all)} керек)',
                  uz: 'Jami qancha oldingiz (${n(now.all)} kerak)'),
              number: true,
              suffix: unit,
              initial: had > 0 ? n(had) : ''),
          CostField(
              'price',
              tr3('成交单价（可不填）', 'Алған баға (міндетті емес)',
                  'Цена покупки (не обязательно)', 'Price paid (optional)',
                  ky: 'Алган баа (милдеттүү эмес)',
                  uz: 'Olingan narx (ixtiyoriy)'),
              number: true,
              suffix: '${currencySymbol(cur)}/${unitName(c.unit)}'),
        ],
        problem: (v) => read(v['quantity']!) == null
            ? tr3('写上数量', 'Мөлшерін жазыңыз', 'Укажите количество',
                'Put in how much',
                ky: 'Санын жазыңыз', uz: 'Miqdorini yozing')
            : null,
        submit: (v) async {
          final write = entries(read(v['quantity']!)!);
          if (write == null) {
            return tr3(
                '有些是按订单或供应商记的，请在工地账本里改',
                'Бір бөлігі тапсырыспен жазылған, құрылыс дәптерінен түзетіңіз',
                'Часть записана по заказу, исправьте в журнале стройки',
                'Some came by an order. Change it in the site book',
                ky: 'Бир бөлүгү заказ менен жазылган, курулуш дептеринен оңдоңуз',
                uz: 'Bir qismi buyurtma bilan yozilgan, qurilish daftarida tuzating');
          }
          for (final e in write) {
            final why = await _write(e);
            if (why != null) {
              if (!shown && mounted) notify(why);
              return why;
            }
          }
          return null;
        });
    shown = false;
    if (v == null || !mounted) return;
    final price = read(v['price']!);
    if (price != null && price > 0) {
      action('SetCost', {
        'priceKey': ownPriceKey(estimate.purchases, c),
        'price': price.round()
      });
    }
  }

  Future<void> takeBack(SiteEvent x) async {
    final why = await _write(SiteEvent(
        id: const Uuid().v4(),
        kind: SiteEventKind.reverse,
        date: dayText(DateTime.now()),
        ref: x.id));
    if (why != null && mounted) notify(why);
  }

  /// Writes down something that happened to the goods of [c].
  Future<void> recordGoods(MaterialCost c) async {
    final l = c.line;
    final events = history.present.extras.cost.details.events;
    final book = SiteLedger.of(events);
    final choose = tr3('选择订单或未关联订单', 'Тапсырысты таңдаңыз',
        'Выберите заказ или «Без заказа»', 'Choose an order or No order',
        ky: 'Заказды тандаңыз', uz: 'Buyurtmani tanlang');
    final open = [
      for (final x in events)
        if (x.kind == SiteEventKind.order &&
            itemOf(x) == l.id &&
            book.openOrders.containsKey(x.id) &&
            x.unit == l.unit)
          x
    ];
    final packed = l.packSize != null && l.packs != null;
    final unit = packed ? packName(l.pack) : unitName(l.unit);
    final id = const Uuid().v4();
    int hundredths(String text) =>
        ((parseAmount(text) ?? 0) * (packed ? l.packSize! : 1) * 100).round();
    SiteEvent entry(Map<String, String> v) {
      final kind = SiteEventKind.values.byName(v['kind']!);
      final ref = kind == SiteEventKind.receive ? v['order'] ?? '' : '';
      final vendor = open.where((x) => x.id == ref).firstOrNull?.vendor;
      return SiteEvent(
          id: id,
          kind: kind,
          date: v['date']!,
          item: l.key,
          detail: l.detail,
          unit: l.unit,
          quantity: hundredths(v['quantity']!),
          vendor: v['vendor']!.isEmpty ? vendor ?? '' : v['vendor']!,
          ref: ref);
    }

    // Put away while it was being written, the form can't say it failed.
    var shown = true;
    await askCostForm(context,
        title: buyName(l.key),
        ok: tr3('记下', 'Жазу', 'Записать', 'Record', ky: 'Жазуу', uz: 'Yozish'),
        fields: [
          CostField(
              'kind',
              tr3('发生了什么', 'Не болды', 'Что произошло', 'What happened',
                  ky: 'Эмне болду', uz: 'Nima boʻldi'),
              initial:
                  (open.isEmpty ? SiteEventKind.order : SiteEventKind.receive)
                      .name,
              choices: [
                for (final k in SiteEventKind.values)
                  if (goodsEvents.contains(k)) (k.name, siteKindName(k))
              ]),
          if (open.isNotEmpty)
            CostField(
                'order',
                tr3('到货对应订单', 'Қабылдау тапсырысы', 'Заказ поставки',
                    'Order for receipt',
                    ky: 'Заказ', uz: 'Buyurtma'),
                initial: open.length == 1 ? open.single.id : '@choose',
                choices: [
                  if (open.length > 1) ('@choose', choose),
                  (
                    '',
                    tr3('未关联订单', 'Тапсырыссыз', 'Без заказа', 'No order',
                        ky: 'Заказсыз', uz: 'Buyurtmasiz')
                  ),
                  for (final (index, order) in open.indexed)
                    (
                      order.id,
                      '#${index + 1} ${order.date} · ${book.openOrders[order.id]! / 100} ${unitName(order.unit)} · ${order.vendor}'
                    )
                ]),
          CostField(
              'quantity',
              tr3('数量', 'Мөлшері', 'Количество', 'How much',
                  ky: 'Саны', uz: 'Miqdori'),
              number: true,
              suffix: unit),
          CostField('vendor',
              tr3('哪家', 'Кім', 'Поставщик', 'Supplier', ky: 'Ким', uz: 'Kim')),
          CostField(
              'date', tr3('日期', 'Күні', 'Дата', 'Day', ky: 'Күнү', uz: 'Sana'),
              day: true, initial: dayText(DateTime.now())),
        ], submit: (v) async {
      final why = await _write(entry(v));
      if (why != null && !shown && mounted) notify(why);
      return why;
    }, problem: (v) {
      if (v['kind'] == SiteEventKind.receive.name && v['order'] == '@choose') {
        return choose;
      }
      final receipt = entry(v);
      final p =
          entryProblem(history.present.extras.cost.details.events, receipt);
      if (receipt.kind == SiteEventKind.receive &&
          p == EntryProblem.noSuchEntry) {
        return tr3(
            '请核对订单、供应商和未收数量',
            'Тапсырысты, сатушыны және қалдықты тексеріңіз',
            'Проверьте заказ, поставщика и остаток',
            'Check order, supplier and remaining quantity',
            ky: 'Заказды, сатуучуну жана калдыкты текшериңиз',
            uz: 'Buyurtma, yetkazib beruvchi va qoldiqni tekshiring');
      }
      return p == null ? null : entryProblemText(p);
    });
    shown = false;
  }

  /// Writes down a contract, a payment or a refund; [contract] is the one
  /// it belongs to, [stage] the stage it is for.
  Future<void> recordMoney({String? contract, String? stage}) async {
    final cur = estimate.currency;
    final deal = contract == null
        ? null
        : SiteLedger.of(history.present.extras.cost.details.events)
            .contracts[contract];
    final id = const Uuid().v4();
    SiteEvent entry(Map<String, String> v) => SiteEvent(
        id: id,
        kind: SiteEventKind.values.byName(v['kind']!),
        date: v['date']!,
        amount: parseAmount(v['amount']!)?.round() ?? 0,
        stage: deal?.stage ?? v['stage']!,
        vendor: deal?.vendor ?? v['vendor']!,
        ref: contract ?? '',
        note: v['note']!);
    // Put away while it was being written, the form can't say it failed.
    var open = true;
    await askCostForm(context,
        title: deal == null
            ? stage == null
                ? siteTitle
                : this.costStageName(stage)
            : deal.vendor.isEmpty
                ? this.costStageName(deal.stage)
                : deal.vendor,
        ok: tr3('记下', 'Жазу', 'Записать', 'Record', ky: 'Жазуу', uz: 'Yozish'),
        fields: [
          CostField(
              'kind',
              tr3('记什么', 'Не жазамыз', 'Что записать', 'What it is',
                  ky: 'Эмне жазабыз', uz: 'Nima yoziladi'),
              initial: SiteEventKind.pay.name,
              choices: [
                for (final k in [
                  SiteEventKind.pay,
                  if (deal == null)
                    SiteEventKind.contract
                  else
                    SiteEventKind.change,
                  SiteEventKind.refund,
                ])
                  (k.name, siteKindName(k))
              ]),
          CostField(
              'amount',
              tr3('金额', 'Сомасы', 'Сумма', 'Amount',
                  ky: 'Суммасы', uz: 'Summa'),
              number: true,
              suffix: currencySymbol(cur)),
          if (deal == null) ...[
            CostField(
                'stage',
                tr3('哪个阶段', 'Қай кезең', 'Какой этап', 'Which stage',
                    ky: 'Кайсы этап', uz: 'Qaysi bosqich'),
                initial: stage ?? stageCosts.keys.first,
                choices: [
                  for (final s in stageCosts.keys) (s, this.costStageName(s))
                ]),
            CostField(
                'vendor',
                tr3('付给谁', 'Кімге', 'Кому', 'To whom',
                    ky: 'Кимге', uz: 'Kimga')),
          ],
          CostField(
              'date', tr3('日期', 'Күні', 'Дата', 'Day', ky: 'Күнү', uz: 'Sana'),
              day: true, initial: dayText(DateTime.now())),
          CostField(
              'note',
              tr3('备注', 'Ескерту', 'Примечание', 'Note',
                  ky: 'Эскертүү', uz: 'Izoh')),
        ], submit: (v) async {
      final why = await _write(entry(v));
      if (why != null && !open && mounted) notify(why);
      return why;
    }, problem: (v) {
      final p =
          entryProblem(history.present.extras.cost.details.events, entry(v));
      return p == null ? null : entryProblemText(p);
    });
    open = false;
  }

  /// A stage under a contractor, and the most the family means to spend on
  /// it: both sit with the stage they are about.
  List<Widget> stageDealRows(BuildStep step) {
    final t = Tokens.of(context);
    final e = estimate;
    final cur = e.currency;
    final details = history.present.extras.cost.details;
    final key = stageCosts[step.stage]!.first;
    final sum = details.contracts[key];
    final limit = details.limits[key];
    final room = stageRooms(e, details.limits)[key];
    Future<int?> ask(String title, int? now) async {
      final v = await askAmount(title, now ?? step.amount.round());
      return v == null || v < 0 ? null : v.round();
    }

    final whole = tr3('整段包给施工队', 'Кезең мердігерге түгел беріледі',
        'Этап целиком подрядчику', 'A contractor does all of it',
        ky: 'Этап толугу менен подрядчикке', uz: 'Bosqich toʻliq pudratchiga');
    final most = tr3('这一段最多花', 'Осы кезеңге ең көбі', 'Не больше на этап',
        'Most to spend on it',
        ky: 'Ушул этапка эң көбү', uz: 'Shu bosqichga koʻpi bilan');
    return pageRows([
      factRow(
          whole,
          sum == null
              ? tr3('没有', 'жоқ', 'нет', 'no', ky: 'жок', uz: 'yoʻq')
              : costCash(sum, cur),
          key: const Key('stage-contract'), onTap: () async {
        if (sum != null) {
          // Back to the lines it is made of; the sum is on the undo.
          return patchCost({
            'contracts': {key: null}
          });
        }
        final v = await ask(whole, null);
        if (v != null && v > 0) {
          patchCost({
            'contracts': {key: v}
          });
        }
      }),
      factRow(
          most,
          limit == null
              ? tr3('没定', 'белгісіз', 'не задано', 'not set',
                  ky: 'коюлган эмес', uz: 'belgilanmagan')
              : room == null
                  ? costCash(limit, cur)
                  : room.over
                      ? '${tr3('超出', 'асты', 'превышение', 'over by', ky: 'ашты', uz: 'oshdi')} ${costCash(-room.room, cur)}'
                      : '${tr3('还剩', 'қалды', 'осталось', 'left', ky: 'калды', uz: 'qoldi')} ${costCash(room.room, cur)}',
          color: room?.over ?? false ? t.warnText : null,
          key: const Key('stage-limit'), onTap: () async {
        final v = await ask(most, limit);
        if (v != null) {
          patchCost({
            'limits': {key: v == 0 ? null : v}
          });
        }
      }),
      if (room != null && room.missing > 0)
        warnLine(tr3(
            '还有 ${room.missing} 种材料没价格，余额只算已知的。',
            '${room.missing} материалдың бағасы жоқ, қалдық тек белгілісінен.',
            'Без цены материалов: ${room.missing}. Остаток посчитан по известным.',
            '${room.missing} materials have no price; this counts what is known.',
            ky: '${room.missing} материалдын баасы жок, калдык белгилүүсүнөн гана.',
            uz: '${room.missing} material narxsiz; qoldiq maʼlumidan hisoblangan.')),
    ]);
  }
}
