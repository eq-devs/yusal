import 'dart:typed_data';

import 'package:yusal/features/editor/engine/render2d/structure_names.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart' show buy;
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/util/cut_list.dart';
import 'package:yusal/features/editor/util/safety_notes.dart';
import 'package:yusal/features/editor/util/xlsx.dart';
import 'package:yusal/features/editor/model/left_out.dart';
import 'package:yusal/service/settings/settings.dart';

/// Who a paper is for: the family sees everything; a shop gets quantities
/// and empty columns for its prices; the builders get what to make. Neither
/// of the last two holds a price, a supplier or a payment.
enum CostPaper { owner, inquiry, crew }

class WorkbookInput {
  const WorkbookInput(
      {required this.doc,
      required this.derived,
      required this.split,
      required this.date,
      required this.sourceName,
      required this.eventName});
  final HouseDocument doc;
  final DerivedHouse derived;
  final CostBreakdown split;
  final String date;
  final String Function(PriceSource s) sourceName;
  final String Function(SiteEventKind k) eventName;
}

Uint8List buildCostWorkbook(WorkbookInput input, CostPaper paper) =>
    writeXlsx(costSheets(input, paper), onEachPage: safetyWarning);

double _r(double v) => (v * 100).round() / 100;
double _exact(double v) => (v * 1e6).round() / 1e6;

String get _amount =>
    tr3('金额', 'Сомасы', 'Сумма', 'Amount', ky: 'Суммасы', uz: 'Summa');
String get _unit =>
    tr3('单位', 'Өлшем', 'Единица', 'Unit', ky: 'Бирдик', uz: 'Birlik');
String get _quantity =>
    tr3('数量', 'Мөлшері', 'Количество', 'Quantity', ky: 'Саны', uz: 'Miqdori');
String get _price =>
    tr3('单价', 'Бағасы', 'Цена', 'Price', ky: 'Баасы', uz: 'Narxi');
String get _total =>
    tr3('合计', 'Барлығы', 'Итого', 'Total', ky: 'Бардыгы', uz: 'Jami');
String get _stage =>
    tr3('阶段', 'Кезең', 'Этап', 'Stage', ky: 'Этап', uz: 'Bosqich');
String get _material =>
    tr3('材料', 'Материал', 'Материал', 'Material', ky: 'Материал', uz: 'Material');
String get _size =>
    tr3('规格', 'Өлшемі', 'Размер', 'Size', ky: 'Өлчөмү', uz: 'Oʻlchami');
String get _date => tr3('日期', 'Күні', 'Дата', 'Date', ky: 'Күнү', uz: 'Sana');
String get _vendor =>
    tr3('供应商', 'Жеткізуші', 'Поставщик', 'Supplier', ky: 'Жеткирүүчү', uz: 'Taʼminotchi');
String get _materials => tr3('材料与服务', 'Материалдар мен қызметтер',
    'Материалы и услуги', 'Materials and services',
    ky: 'Материалдар жана кызматтар', uz: 'Materiallar va xizmatlar');
String get _labour =>
    tr3('人工', 'Жұмыс ақысы', 'Работа', 'Labour', ky: 'Жумуш', uz: 'Ish haqi');
String get _reserve => tr3('预备费', 'Резерв', 'Резерв', 'Contingency',
    ky: 'Резерв', uz: 'Zaxira');

/// The workbook's sheets. Money is whole units in a column of its own, the
/// currency said once on the first sheet and beside every heading.
List<XlsxSheet> costSheets(WorkbookInput input, CostPaper paper) {
  final doc = input.doc;
  final e = input.split.estimate;
  final cost = doc.extras.cost;
  final cur = e.currency.name.toUpperCase();
  final owner = paper == CostPaper.owner;
  final inquiry = paper == CostPaper.inquiry;
  final book = SiteLedger.of(cost.details.events);
  final toBuy = ownerOrders(e.purchases, book);
  String orderKey(MaterialCost c) => '${c.line.stage}:${c.line.id}';
  String money(String s) => '$s, $cur';

  final first = XlsxSheet(
      tr3('汇总', 'Жиынтық', 'Сводка', 'Summary', ky: 'Жыйынтык', uz: 'Xulosa'),
      [
        [doc.meta.name, null],
        [safetyWarning],
        [seismicNote(cost.region)],
        [_date, input.date],
        [
          tr3('建筑面积', 'Жалпы аудан', 'Общая площадь', 'Floor area',
              ky: 'Жалпы аянт', uz: 'Umumiy maydon'),
          _r(e.buildingArea),
          unitM2
        ],
        if (e.region != null)
          [
            tr3('地区', 'Аймақ', 'Регион', 'Region', ky: 'Аймак', uz: 'Hudud'),
            priceRegionName(e.region!)
          ],
        if (owner) ...[
          [
            tr3('币种', 'Валюта', 'Валюта', 'Currency',
                ky: 'Валюта', uz: 'Valyuta'),
            cur
          ],
          [_materials, e.materials.round()],
          [_labour, e.labour.round()],
          [_reserve, e.contingency.round()],
          [_total, e.total.round()],
          [leftOutText(doc, e)],
          [
            tr3('没有价格的材料', 'Бағасы жоқ материалдар', 'Материалы без цены',
                'Materials without a price',
                ky: 'Баасы жок материалдар', uz: 'Narxsiz materiallar'),
            e.missing.length
          ],
          for (final g in e.gaps.entries)
            [
              '$noDataName: ${costLineName(g.key)}',
              structureGapText(g.value)
            ],
          [
            tr3('用示例价的项目', 'Үлгі бағалы жолдар', 'Строк с примерной ценой',
                'Lines at example prices',
                ky: 'Үлгү баадагы саптар', uz: 'Namuna narxdagi qatorlar'),
            e.examplePrices
          ],
        ],
      ],
      // The warning stays in view with the name.
      head: 3);

  final parts = XlsxSheet(
      tr3('构件', 'Бөліктер', 'Конструкции', 'Parts',
          ky: 'Бөлүктөр', uz: 'Qismlar'),
      [
        [
          tr3('构件', 'Бөлік', 'Конструкция', 'Part', ky: 'Бөлүк', uz: 'Qism'),
          money(_materials),
          money(_labour),
          money(_total)
        ],
        for (final p in input.split.parts)
          [
            costPartName(p.part),
            _r(p.materials),
            _r(p.labour),
            _r(p.budget),
          ],
        [_reserve, null, null, _r(e.contingency)],
        [_total, _r(e.materials), _r(e.labour), _r(e.total)],
      ]);

  final bought = XlsxSheet(
      tr3('材料', 'Материалдар', 'Материалы', 'Materials',
          ky: 'Материалдар', uz: 'Materiallar'),
      [
        [
          _stage,
          _material,
          _size,
          tr3('要买', 'Сатып алу', 'Купить', 'To buy',
              ky: 'Сатып алуу', uz: 'Sotib olish'),
          _unit,
          tr3('整包数', 'Қаптама саны', 'Упаковок', 'Packs',
              ky: 'Таңгак саны', uz: 'Qadoqlar'),
          tr3('包装', 'Қаптама', 'Упаковка', 'Pack', ky: 'Таңгак', uz: 'Qadoq'),
          if (paper != CostPaper.crew) ...[
            money(_price),
            tr3('计价单位', 'Баға бірлігі', 'Единица цены', 'Priced per',
                ky: 'Баа бирдиги', uz: 'Narx birligi'),
          ],
          if (owner) ...[
            tr3('计价数量', 'Төленетін мөлшер', 'К оплате', 'Amount to pay for',
                ky: 'Төлөнүүчү саны', uz: 'Toʻlanadigan miqdor'),
            money(_amount),
            tr3('价格来源', 'Баға көзі', 'Источник цены', 'Price from',
                ky: 'Баа булагы', uz: 'Narx manbai'),
            tr3('价格日期', 'Баға күні', 'Дата цены', 'Price date',
                ky: 'Баа күнү', uz: 'Narx sanasi'),
          ],
          if (paper == CostPaper.inquiry) ...[
            tr3('计价数量', 'Төленетін мөлшер', 'К оплате', 'Amount to pay for',
                ky: 'Төлөнүүчү саны', uz: 'Toʻlanadigan miqdor'),
            money(_amount),
            tr3('含税', 'Салықпен', 'С налогом', 'Tax included',
                ky: 'Салык менен', uz: 'Soliq bilan'),
            tr3('含运费', 'Жеткізумен', 'С доставкой', 'Delivery included',
                ky: 'Жеткирүү менен', uz: 'Yetkazish bilan'),
            tr3('有效到', 'Жарамды күні', 'Действует до', 'Valid until',
                ky: 'Жарактуу күнү', uz: 'Amal qiladi'),
          ],
        ],
        for (final c in e.purchases)
          if (!inquiry || toBuy[orderKey(c)]!.quantity > 0) [
            costStageName(c.line.stage, seven: e.sevenStages),
            buyName(c.line.key),
            assumedLine(c.line.stage, c.line.key)
                ? [
                    if (c.line.detail.isNotEmpty) c.line.detail,
                    assumedNote
                  ].join(', ')
                : c.line.detail,
            _r(inquiry
                ? toBuy[orderKey(c)]!.quantity
                : owner
                    ? c.ownerNeed
                    : c.line.quantity),
            unitName(c.line.unit),
            // Sold loose, the full packs alone would be short of it.
            c.line.packs == null || c.divisible
                ? null
                : inquiry
                    ? toBuy[orderKey(c)]!.packs
                    : owner && c.covered > 0 && c.line.packSize != null
                        ? buy(c.ownerNeed, pack: c.line.packSize).packs ?? 0
                        : c.line.packs,
            c.line.packs == null ? null : packName(c.line.pack),
            if (inquiry) ...[
              null,
              unitName(c.unit),
              _exact(c.inPriceUnits(toBuy[orderKey(c)]!.quantity)),
            ],
            if (owner) ...[
              c.price,
              unitName(c.unit),
              // Exact, so price × quantity comes to the amount beside it.
              _exact(c.quantity * (1 - c.covered)),
              c.price == null ? null : c.total.round(),
              c.price == null
                  ? tr3('待询价', 'баға керек', 'нужна цена', 'needs a quote',
                      ky: 'баа керек', uz: 'narx kerak')
                  : input.sourceName(c.source),
              c.quote?.date,
            ],
          ],
        if (owner)
          [
            _total,
            for (var i = 0; i < 9; i++) null,
            e.purchases.fold(0.0, (s, c) => s + c.total).round()
          ],
      ]);

  final cuts = XlsxSheet(
      tr3('下料', 'Кесу', 'Раскрой', 'Cutting', ky: 'Кесүү', uz: 'Kesish'), [
    [
      tr3('部位', 'Орны', 'Где', 'Where', ky: 'Жери', uz: 'Joyi'),
      tr3('编号', 'Нөмірі', 'Номер', 'Number', ky: 'Номери', uz: 'Raqami'),
      _quantity,
      '${tr3('长度', 'Ұзындығы', 'Длина', 'Length', ky: 'Узундугу', uz: 'Uzunligi')}, $unitMm',
      '${tr3('切法', 'Кесу', 'Раскрой', 'Cuts', ky: 'Кесүү', uz: 'Kesish')}, $unitMm',
      '${tr3('余料', 'Қалдық', 'Остаток', 'Offcut', ky: 'Калдык', uz: 'Qoldiq')}, $unitMm',
    ],
    for (final r in cutList(doc, input.derived))
      [r.group, r.name, r.count, r.length, r.pieces, r.offcut],
  ]);

  final paid = paidByStage(doc.extras);
  final budgets = stageBudgets(e);
  final stages = XlsxSheet(
      tr3('阶段', 'Кезеңдер', 'Этапы', 'Stages', ky: 'Этаптар', uz: 'Bosqichlar'),
      [
        [
          _stage,
          tr3('开始', 'Басталуы', 'Начало', 'Start', ky: 'Башталышы', uz: 'Boshlanishi'),
          tr3('结束', 'Аяқталуы', 'Конец', 'End', ky: 'Аягы', uz: 'Tugashi'),
          tr3('天数', 'Күн', 'Дней', 'Days', ky: 'Күн', uz: 'Kun'),
          tr3('状态', 'Күйі', 'Состояние', 'Status', ky: 'Абалы', uz: 'Holati'),
          if (owner) ...[
            money(tr3('预算', 'Смета', 'Смета', 'Budget', ky: 'Смета', uz: 'Smeta')),
            money(tr3('已付', 'Төленді', 'Заплачено', 'Paid', ky: 'Төлөндү', uz: 'Toʻlandi')),
          ],
        ],
        for (final p in planStages(doc.extras.stages))
          [
            stageName(p.stage),
            p.start == null ? null : formatDay(p.start!),
            p.end == null ? null : formatDay(p.end!),
            p.stage.days,
            statusName(p.stage.status),
            if (owner) ...[
              budgets[p.stage.key]?.round(),
              paid[p.stage.key] ?? 0,
            ],
          ],
      ]);
  if (!owner) {
    // A full-project cutting list can include contractor-supplied stock.
    return [first, bought, if (!inquiry) ...[cuts, stages]];
  }

  final sources = XlsxSheet(
      tr3('来源', 'Дереккөз', 'Источники', 'Sources', ky: 'Булактар', uz: 'Manbalar'),
      [
        [
          tr3('价格来源', 'Баға көзі', 'Источник цены', 'Price from',
              ky: 'Баа булагы', uz: 'Narx manbai'),
          money(_amount)
        ],
        for (final s in PriceSource.values)
          [
            input.sourceName(s),
            e.lines.fold(0.0, (a, l) => a + l.from(s)).round()
          ],
      ]);
  final events = cost.details.events;
  String back(SiteEvent x) =>
      book.reversed.contains(x.id) ? input.eventName(SiteEventKind.reverse) : '';
  final orders = XlsxSheet(
      tr3('订单', 'Тапсырыстар', 'Заказы', 'Orders', ky: 'Буйрутмалар', uz: 'Buyurtmalar'),
      [
        [_date, tr3('事项', 'Не болды', 'Событие', 'What', ky: 'Окуя', uz: 'Voqea'), _material, _size, _quantity, _unit, _vendor, null],
        for (final x in events)
          if (goodsEvents.contains(x.kind))
            [
              x.date,
              input.eventName(x.kind),
              buyName(x.item),
              x.detail,
              x.quantity / 100,
              unitName(x.unit),
              x.vendor,
              back(x),
            ],
      ]);
  final spent = XlsxSheet(
      tr3('实际支出', 'Нақты шығын', 'Фактические расходы', 'Money spent',
          ky: 'Чыныгы чыгым', uz: 'Haqiqiy xarajat'),
      [
        [_date, tr3('事项', 'Не болды', 'Событие', 'What', ky: 'Окуя', uz: 'Voqea'), _stage, _vendor, money(tr3('合同', 'Шарт', 'Договор', 'Contract', ky: 'Келишим', uz: 'Shartnoma')), money(tr3('付款', 'Төлем', 'Оплата', 'Paid', ky: 'Төлөм', uz: 'Toʻlov')), tr3('备注', 'Ескерту', 'Примечание', 'Note', ky: 'Эскертүү', uz: 'Izoh'), null],
        for (final p in writtenAsPaid(doc.extras).entries)
          [null, input.eventName(SiteEventKind.pay), _scheduleStage(p.key), null, null, p.value, null, null],
        for (final x in events)
          if (!goodsEvents.contains(x.kind) && x.kind != SiteEventKind.reverse)
            [
              x.date,
              input.eventName(x.kind),
              x.stage.isEmpty ? null : _scheduleStage(x.stage),
              x.vendor,
              if (x.kind == SiteEventKind.contract ||
                  x.kind == SiteEventKind.change) ...[
                x.amount,
                null
              ] else ...[
                null,
                x.kind == SiteEventKind.refund ? -x.amount : x.amount
              ],
              x.note,
              back(x),
            ],
        [
          _total,
          null,
          null,
          null,
          null,
          paid.values.fold<int>(0, (s, v) => s + v),
          null,
          null
        ],
      ]);
  return [first, parts, bought, cuts, stages, sources, orders, spent];
}

String _scheduleStage(String key) =>
    stageNames.containsKey(key) ? tr(stageNames[key]!.$1, stageNames[key]!.$2) : key;
