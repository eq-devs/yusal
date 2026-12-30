import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/usual_wall.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The budget page: quantities from the model times unit prices, labour
/// and contingency, stage by stage. Every price, share and own line can be
/// edited; prices left alone use the examples of the chosen currency.
extension CostTabPart on HouseEditorState {
  CostEstimate get estimate {
    syncPrices();
    return houseEstimate(history.present,
        book: priceBook, currency: languageCurrency);
  }

  /// Reads the price list of the design's region when the region or the
  /// currency changes; the estimate uses the built-in examples until it
  /// arrives, and again when there is none.
  void syncPrices() {
    final spec = history.present.extras.cost;
    final region = spec.region;
    final currency = spec.currency ?? languageCurrency;
    final snapshot = spec.marketSnapshot;
    if (snapshot != null) {
      final key =
          'snapshot/${identityHashCode(snapshot)}/$region/${currency.name}';
      if (priceBookKey != key) {
        priceBookKey = key;
        priceBookOld = false;
        final book = snapshot['book'];
        final matches = snapshot['currency'] == currency.name &&
            snapshot['region'] == region &&
            snapshot['as_of'] != null;
        priceBook = matches && book is Map<String, dynamic>
            ? priceBookFromJson(book)
            : null;
      }
      return;
    }
    final key = region == null ? null : '${currency.name}/$region';
    final asked = priceBookAsked;
    final again = priceBookOld &&
        (asked == null ||
            DateTime.now().difference(asked) > const Duration(seconds: 30));
    if (key == priceBookKey && !again) return;
    if (key != priceBookKey) {
      priceBookKey = key;
      priceBook = null;
      priceBookOld = false;
    }
    if (region != null) _askPrices(region, currency);
  }

  void _askPrices(String region, Currency currency) {
    final at = priceBookAsked = DateTime.now();
    ref.read(priceRepositoryProvider).book(region, currency).then((book) {
      // Only the last thing asked may answer: another region, currency or
      // try may have been asked for meanwhile.
      if (!mounted || !identical(priceBookAsked, at)) return;
      if (book != null &&
          (book.region != region || book.currency != currency)) {
        return;
      }
      // The home page prices the same house from the same list.
      final home = regionPricesProvider((region, currency));
      if (book != null && ref.exists(home)) ref.invalidate(home);
      final old = book == null || book.cached;
      if (old == priceBookOld && old && priceBook != null) return;
      update(() {
        priceBook = book ?? priceBook;
        priceBookOld = old;
        costChipFor = null;
      });
      if (usualWallFor == region) {
        usualWallFor = null;
        layUsualWall(region, book);
      }
    }, onError: (Object e, StackTrace s) {
      FirebaseSetup.report(e, s, where: 'price_book.read');
      if (mounted && identical(priceBookAsked, at)) {
        update(() => priceBookOld = true);
      }
    });
  }

  /// Reads the price list again now, for a tap on "old prices".
  void retryPrices() {
    final spec = history.present.extras.cost;
    if (spec.region == null || spec.marketSnapshot != null) return;
    _askPrices(spec.region!, spec.currency ?? languageCurrency);
  }

  Future<void> editLabour(CostLine line, Currency currency) async {
    final suffix = '${currencySymbol(currency)}/${unitName(line.unit)}';
    final text = await promptText(context,
        title:
            '${costLineName(line.key)} · ${tr3('人工单价', 'Жұмыс бағасы', 'Цена работы', 'Labour rate', ky: 'Жумуштун баасы', uz: 'Ish narxi')} ($suffix)',
        initial: '${line.labourRate}',
        cancel: cancelText,
        ok: okText,
        number: true,
        reads: parseAmount,
        suffix: suffix);
    if (text == null) return;
    if (text.trim().isEmpty) {
      action('SetCost', {'labourKey': line.key, 'labourPrice': null});
      return;
    }
    final v = parseAmount(text);
    if (v != null) {
      action('SetCost', {'labourKey': line.key, 'labourPrice': v.round()});
    }
  }

  /// Picks where the house is built, for that region's prices.
  Future<void> pickRegion() async {
    final t = Tokens.of(context);
    final current = history.present.extras.cost.region;
    final picked = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
                backgroundColor: t.panel,
                title: Text(tr3('房子建在哪里', 'Үй қай жерде салынады',
                    'Где строится дом', 'Where the house is built',
                    ky: 'Үй кайда курулат', uz: 'Uy qayerda quriladi')),
                children: [
                  for (final r in priceRegions)
                    SimpleDialogOption(
                        onPressed: () => Navigator.of(context).pop(r),
                        child: Text(priceRegionName(r),
                            style: TextStyle(
                                color: t.ink,
                                fontWeight: r == current
                                    ? FontWeight.w700
                                    : FontWeight.w400))),
                  if (current != null)
                    SimpleDialogOption(
                        onPressed: () => Navigator.of(context).pop(''),
                        child: Text(
                            tr3(
                                '不按地区，用示例价',
                                'Аймақсыз, мысал бағамен',
                                'Без региона, примерные цены',
                                'No region, approximate prices',
                                ky: 'Аймаксыз, болжолдуу баалар',
                                uz: 'Hududsiz, taxminiy narxlar'),
                            style: TextStyle(color: t.muted))),
                ]));
    if (picked == null) return;
    if (picked.isEmpty) {
      action('SetCost', {'region': null});
      return layUsualWall(null, null);
    }
    // The walls follow once the region's prices are here.
    if (picked != current) usualWallFor = picked;
    action('SetCost', {'region': picked});
  }

  /// Lays the walls from what is usual in [region] by its prices, and says
  /// so; an undo takes it back.
  void layUsualWall(String? region, PriceBook? book) {
    final spec = history.present.extras.cost;
    final usual = usualWall(history.present, derived, book);
    if (usual == null ||
        spec.region != region ||
        spec.marketSnapshot != null ||
        usual.unit == spec.outerUnit && usual.unit == spec.innerUnit) {
      return;
    }
    action('SetCost',
        {'outerUnit': usual.unit, 'innerUnit': usual.unit, 'usualUnit': true});
    final unit = masonryUnitName(usual.unit);
    if (usual.unit == commonUnit) {
      return notify(tr3('墙改回$unit', 'Қабырға қайтадан: $unit',
          'Стены снова: $unit', 'Walls back to: $unit',
          ky: 'Дубал кайра: $unit', uz: 'Devor yana: $unit'));
    }
    final city = priceRegionName(region!);
    notify([
      tr3(
          '$city：$unit更便宜，墙改用它',
          '$city: $unit арзанырақ, қабырға содан',
          '$city: $unit дешевле, стены теперь из него',
          '$city: $unit costs less, so the walls use it',
          ky: '$city: $unit арзаныраак, дубал ошондон',
          uz: '$city: $unit arzonroq, devor shundan'),
      if (usual.extra > 0)
        tr3(
            '保温要加厚约 ${usual.extra} mm',
            'Жылытқышты шамамен ${usual.extra} мм қалыңдату керек',
            'Утеплитель нужен толще примерно на ${usual.extra} мм',
            'The insulation needs about ${usual.extra} mm more',
            ky: 'Жылуулоочуну болжол менен ${usual.extra} мм калыңдатуу керек',
            uz: 'Izolyatsiyani taxminan ${usual.extra} mm qalinlashtirish kerak'),
    ].join('. '));
  }

  /// Sends the prices the user typed in to the region's price list.
  Future<void> sharePrices() async {
    final spec = history.present.extras.cost;
    final region = spec.region;
    if (region == null) return;
    final known =
        examplePrices(Currency.kzt).keys.toSet().difference(ownPriceKeys);
    // Brick and cinder block are listed apart from the default masonry.
    String bookKey(String key) {
      final unit = key == 'masonryExt'
          ? spec.outerUnit
          : key == 'masonryInt'
              ? spec.innerUnit
              : MasonryUnit.aerated;
      return unit == MasonryUnit.aerated ? key : 'masonry_${unit.name}';
    }

    try {
      await ref
          .read(priceRepositoryProvider)
          .report(region, spec.currency ?? languageCurrency, [
        for (final e in spec.prices.entries)
          if (known.contains(e.key) && e.value > 0)
            (key: bookKey(e.key), labour: false, price: e.value),
        for (final e in spec.labourPrices.entries)
          if (known.contains(e.key) && e.value > 0)
            (key: e.key, labour: true, price: e.value),
      ]);
      notify(tr3('已分享，谢谢', 'Жіберілді, рақмет', 'Отправлено, спасибо',
          'Sent, thank you',
          ky: 'Жөнөтүлдү, рахмат', uz: 'Yuborildi, rahmat'));
    } on ApiFailure {
      notify(tr3(
          '暂时无法分享，请登录后再试',
          'Қазір жіберу мүмкін емес, кіріп, қайталап көріңіз',
          'Сейчас не удалось отправить; войдите и попробуйте снова',
          "Couldn't send now; sign in and try again",
          ky: 'Азыр жөнөтүү мүмкүн болбоду; кирип, кайра аракет кылыңыз',
          uz: 'Hozir yuborib boʻlmadi; kirib, qayta urinib koʻring'));
    }
  }

  String materialQuantity(MaterialLine l) {
    final v = l.quantity;
    final text = l.unit == 'pcs'
        ? '${v.round()}'
        : dec(v >= 100
            ? v.toStringAsFixed(0)
            : v.toStringAsFixed(v >= 10 ? 1 : 2));
    return '$text ${unitName(l.unit)}';
  }

  String materialPacks(MaterialLine l) => [
        if (l.packs != null) '${l.packs} ${packName(l.pack)}',
        if (l.weight != null)
          '${dec(l.weight! >= 100 ? l.weight!.toStringAsFixed(0) : l.weight!.toStringAsFixed(1))} ${unitName('kg')}',
      ].join(' · ');

  /// The shopping list as plain text, to send to a supplier.
  String materialsText(List<MaterialLine> list) {
    final doc = history.present;
    final out = StringBuffer()
      ..writeln(
          '${doc.meta.name} · ${tr3('材料清单', 'Материалдар тізімі', 'Список материалов', 'Materials list', ky: 'Материалдардын тизмеси', uz: 'Materiallar roʻyxati')}');
    String? stage;
    for (final l in list) {
      if (l.stage != stage) {
        stage = l.stage;
        out
          ..writeln()
          ..writeln('${costStageName(l.stage)}:');
      }
      final packs = materialPacks(l);
      out.writeln(
          '- ${buyName(l.key)}${l.detail.isEmpty ? '' : ' ${l.detail}'}: ${materialQuantity(l)}${packs.isEmpty ? '' : ' ($packs)'}');
    }
    return out.toString();
  }

  Future<void> shareMaterials(List<MaterialLine> list) =>
      shareWords(materialsText(list));

  /// Hands [text] to the phone's share sheet, or copies it where there is
  /// none.
  Future<void> shareWords(String text) async {
    try {
      if (kIsWeb) {
        await Clipboard.setData(ClipboardData(text: text));
      } else {
        final box = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(ShareParams(
            text: text,
            sharePositionOrigin: box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size));
        return;
      }
    } catch (_) {
      // No share sheet here: the list is copied instead.
      await Clipboard.setData(ClipboardData(text: text));
    }
    notify(tr3('材料清单已复制', 'Тізім көшірілді', 'Список скопирован', 'List copied',
        ky: 'Тизме көчүрүлдү', uz: 'Roʻyxat nusxalandi'));
  }

  /// A number typed by the user; null when cancelled or not a number.
  /// Money, read as every price field reads it: `1,200` is 1200.
  Future<double?> askAmount(String title, num value) async {
    final text = await promptText(context,
        title: title,
        initial: '${value.round()}',
        cancel: cancelText,
        ok: okText,
        number: true,
        reads: parseAmount);
    return text == null ? null : parseAmount(text);
  }

  Future<double?> askNumber(String title, num value, {String? suffix}) async {
    final text = await promptText(context,
        title: title,
        initial: value == value.roundToDouble()
            ? '${value.round()}'
            : value.toStringAsFixed(2),
        cancel: cancelText,
        ok: okText,
        number: true,
        suffix: suffix);
    return parseNumber(text ?? '');
  }

  Future<void> editPrice(CostLine line, Currency currency) async {
    final text = await promptText(context,
        title:
            '${costLineName(line.key)} · ${tr3('单价', 'Бірлік бағасы', 'Цена за единицу', 'Unit price', ky: 'Бирдиктин баасы', uz: 'Birlik narxi')} (${currencySymbol(currency)}/${unitName(line.unit)})',
        initial: '${line.price}',
        cancel: cancelText,
        ok: okText,
        number: true,
        reads: parseAmount,
        suffix: '${currencySymbol(currency)}/${unitName(line.unit)}');
    if (text == null) return;
    if (text.trim().isEmpty) {
      action('SetCost', {'priceKey': line.key, 'price': null});
      return;
    }
    final v = parseAmount(text);
    if (v != null) {
      action('SetCost', {
        'priceKey': line.key,
        'price': v.round(),
        'includesLabour': line.service && !serviceLines.contains(line.key),
      });
    }
  }

  /// The price of a product of the shopping list, in the unit it is sold
  /// by; the user's price is kept under the product's key and also prices
  /// the estimate's lines made of it. While it is typed, the sheet says
  /// what it does to the material and to the house.
  Future<void> editMaterialPrice(MaterialCost c, Currency currency) async {
    final suffix = '${currencySymbol(currency)}/${unitName(c.unit)}';
    final key = ownPriceKey(estimate.purchases, c);
    final g = groupOf(c);
    final text = await promptText(context,
        title:
            '${productName(c)}: ${tr3('卖家报的价', 'сатушы айтқан баға', 'цена продавца', "the seller's price", ky: 'сатуучу айткан баа', uz: 'sotuvchi aytgan narx')}',
        note: c.price == null
            ? null
            : '${tr3('现在', 'Қазір', 'Сейчас', 'Now', ky: 'Азыр', uz: 'Hozir')}: ${costCash(c.price!, currency)}/${unitName(c.unit)} · ${costSourceName(c.source)}',
        initial: '${c.price ?? ''}',
        cancel: cancelText,
        ok: tr3('保存', 'Сақтау', 'Сохранить', 'Save',
            ky: 'Сактоо', uz: 'Saqlash'),
        number: true,
        reads: parseAmount,
        suffix: suffix,
        live: (v) => _priceEffect(g, key, v, currency));
    if (text == null) return;
    final v = parseAmount(text);
    if (text.trim().isEmpty) {
      action('SetCost', {'priceKey': key, 'price': null});
    } else if (v != null) {
      action('SetCost', {'priceKey': key, 'price': v.round()});
    }
  }

  /// What a price of [v] would make of the material and of the house.
  Widget _priceEffect(BuyGroup g, String key, double? v, Currency cur) {
    final t = Tokens.of(context);
    final e = estimate;
    final house = v == null || v < 0
        ? null
        : totalIf('SetCost', {'priceKey': key, 'price': v.round()});
    final goods = v == null
        ? null
        : g.rows.fold(
            0.0, (s, c) => s + (c.quantity * v.round() * (1 - c.covered)));
    final delta = house == null ? 0.0 : house - e.total;
    // A large text may put the arrow on its own line, never half a number.
    String whole(double v) => groupDigits(v).replaceAll(' ', '\u00a0');
    Widget row(String name, double was, double? now) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child:
            Wrap(alignment: WrapAlignment.spaceBetween, spacing: 12, children: [
          Text(name, style: TextStyle(fontSize: 15, color: t.ink)),
          Text(
              now == null || (now - was).abs() < 1
                  ? whole(was)
                  : '${whole(was)} → ${whole(now)}',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: t.ink,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ]));
    return Container(
        key: const Key('price-effect'),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(
            color: softFill(t), borderRadius: BorderRadius.circular(14)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          row(
              tr3('这种材料', 'Осы материал', 'Этот материал', 'This material',
                  ky: 'Ушул материал', uz: 'Shu material'),
              g.total,
              goods),
          row(
              tr3('整栋房子', 'Бүкіл үй', 'Весь дом', 'Whole house',
                  ky: 'Бүт үй', uz: 'Butun uy'),
              e.total,
              house),
          if (delta.abs() >= 1)
            Text(
                '${delta < 0 ? '−' : '+'}${costCash(delta.abs().round(), cur)}',
                key: const Key('price-effect-delta'),
                textAlign: TextAlign.end,
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: delta < 0 ? t.ok : t.warnText,
                    fontFeatures: const [FontFeature.tabularFigures()])),
        ]));
  }

  Future<void> editCostItem(CostItem? item) async {
    final name = await askText(
        tr3('名称', 'Атауы', 'Наименование', 'Name', ky: 'Аталышы', uz: 'Nomi'),
        item?.name ?? '');
    if (name == null || name.trim().isEmpty || !mounted) return;
    final unit = await askText(
        tr3('单位', 'Өлшем бірлігі', 'Единица измерения', 'Unit',
            ky: 'Бирдик', uz: 'Birlik'),
        item?.unit ?? tr3('项', 'дана', 'шт.', 'pcs', ky: 'даана', uz: 'dona'));
    if (unit == null || !mounted) return;
    final quantity = await askNumber(
        tr3('数量', 'Мөлшері', 'Количество', 'Quantity',
            ky: 'Саны', uz: 'Miqdori'),
        (item?.quantity ?? 100) / 100);
    if (quantity == null || !mounted) return;
    final c = history.present.extras.cost.currency ?? languageCurrency;
    final price = await askAmount(
        '${tr3('单价', 'Бірлік бағасы', 'Цена за единицу', 'Unit price', ky: 'Бирдиктин баасы', uz: 'Birlik narxi')} (${currencySymbol(c)})',
        item?.price ?? 0);
    if (price == null) return;
    final args = {
      'name': name,
      'unit': unit,
      'quantity': (quantity * 100).round(),
      'price': price.round()
    };
    item == null
        ? action('AddCostItem', args)
        : action('UpdateCostItem', {'itemId': item.id, ...args});
  }

  /// Counts in [c]; the prices are that currency's examples from then on.
  void setCostCurrency(Currency c) {
    if (c == estimate.currency) return;
    if (action('SetCost', {'currency': c}) is! Applied) return;
    notify(tr3(
        '已换成${currencyName(c)}，单价改用该货币的示例价格',
        '${currencyName(c)} таңдалды, бағалар осы валютадағы мысалға ауысты',
        'Выбрано: ${currencyName(c)}, цены заменены примерными в этой валюте',
        'Selected: ${currencyName(c)}; prices replaced with approximate ones in this currency',
        ky: 'Тандалды: ${currencyName(c)}; баалар ушул валютадагы болжолдуу бааларга алмаштырылды',
        uz: 'Tanlandi: ${currencyName(c)}; narxlar shu valyutadagi taxminiy narxlarga almashtirildi'));
  }

  Widget costTab(bool wide) {
    if (phone) return phoneCost();
    if (costPageTitle case final title?) {
      return Column(children: [
        Row(children: [
          BackButton(key: const Key('cost-page-back'), onPressed: costBackStep),
          Expanded(
              child:
                  Text(title, style: Theme.of(context).textTheme.titleMedium)),
        ]),
        Expanded(child: costPageBody()),
      ]);
    }
    Widget setting(String label, Widget control) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style:
                      TextStyle(fontSize: 12, color: Tokens.of(context).muted)),
              const SizedBox(height: 4),
              SingleChildScrollView(
                  scrollDirection: Axis.horizontal, child: control),
            ]);
    final t = Tokens.of(context);
    final e = estimate;
    final spec = history.present.extras.cost;
    final sym = currencySymbol(e.currency);
    String cash(num v) => '$sym ${groupDigits(v)}';
    String qty(double v) => dec(
        v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(v >= 10 ? 1 : 2));
    final stages = [
      for (final s in costStages)
        if (e.stageMaterials(s) > 0) s
    ];
    // Tenge is the one currency offered. A design that chose yuan before
    // keeps it until it is switched back, so only then is there a choice.
    final currency = e.currency == Currency.kzt
        ? null
        : Seg<Currency>(
            label: tr3('货币', 'Валюта', 'Валюта', 'Currency',
                ky: 'Валюта', uz: 'Valyuta'),
            value: e.currency,
            items: [
              for (final c in [Currency.kzt, e.currency]) (c, currencyName(c))
            ],
            onChanged: setCostCurrency);
    final summary = InfoCard(
        title:
            '${tr3('造价预算', 'Құрылыс сметасы', 'Смета строительства', 'Construction estimate', ky: 'Курулуш сметасы', uz: 'Qurilish smetasi')} · ${cash(e.total)}',
        // Prices are Kazakhstan's: said in words where ₸ is not known.
        subtitle: (e.currency == Currency.kzt &&
                    (appLang == AppLang.zh || appLang == AppLang.en)
                ? tr3('金额是坚戈（₸）。', 'Сомалар теңгемен (₸).',
                    'Суммы в тенге (₸).', 'Amounts are in tenge (₸). ',
                    ky: 'Суммалар теңге менен (₸).',
                    uz: 'Summalar tengeda (₸).')
                : '') +
            (spec.marketSnapshot != null
                ? '${tr3('整屋估算仍含示例价。已定价材料与服务小计', 'Үй сметасына үлгі бағалар кіреді. Бағаланған материалдар мен қызметтер', 'Смета дома включает примерные цены. Подытог по оценённым материалам и услугам', 'House estimate includes indicative prices. Priced materials and services', ky: 'Үй сметасында болжолдуу баалар бар. Бааланган материалдар жана кызматтар', uz: "Uy smetasida taxminiy narxlar bor. Narxlangan materiallar va xizmatlar")}: ${cash(e.marketSubtotal ?? 0)} · $pendingQuote ${e.marketMissingCount} · ${spec.marketSnapshot!['as_of']}'
                : tr3(
                    '单价是 2026 年乡村自建房的大致示例，请换成当地报价。',
                    'Бағалар 2026 жылғы ауыл үйінің шамамен алынған мысалы, жергілікті бағамен ауыстырыңыз.',
                    'Цены — примерные для сельского дома в 2026 году, замените их местными.',
                    'Prices are approximate for a rural house in 2026; replace them with local ones.',
                    ky: 'Баалар 2026-жылдагы айылдык үй үчүн болжолдуу; жергиликтүү бааларга алмаштырыңыз.',
                    uz: 'Narxlar 2026-yil uchun qishloq uyi boʻyicha taxminiy; mahalliy narxlarga almashtiring.')),
        trailing: wide ? currency : null,
        children: [
          if (!budgetDetailsOpen)
            Align(
                alignment: Alignment.centerLeft,
                child: Btn(
                    key: const Key('budget-view-model'),
                    label: modelCostsLabel,
                    icon: YIcons.layers,
                    onPressed: () => inspectBudgetPart(null))),
          if (!wide && currency != null)
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Align(alignment: Alignment.centerLeft, child: currency)),
          KvGrid([
            Kv(
                cash(e.total),
                tr3(
                    '合计 (含人工和预备费)',
                    'Барлығы (жұмыс пен резервпен)',
                    'Итого (с работой и резервом)',
                    'Total (with labour and contingency)',
                    ky: 'Бардыгы (жумуш жана күтүлбөгөн чыгымдар менен)',
                    uz: 'Jami (ish haqi va kutilmagan xarajatlar bilan)')),
            Kv(
                // Two whole figures: never broken inside a number.
                '${cash(e.low).replaceAll(' ', '\u00A0')} –\n'
                '${groupDigits(e.high).replaceAll(' ', '\u00A0')}',
                tr3(
                    '可能的区间 (±${(e.spreadShare * 100).round()}%)',
                    'Ықтимал аралық (±${(e.spreadShare * 100).round()}%)',
                    'Возможный диапазон (±${(e.spreadShare * 100).round()}%)',
                    'Likely range (±${(e.spreadShare * 100).round()}%)',
                    ky: 'Мүмкүн болгон аралык (±${(e.spreadShare * 100).round()}%)',
                    uz: 'Ehtimoliy oraliq (±${(e.spreadShare * 100).round()}%)')),
            Kv(
                '${cash(e.perArea)} / $unitM2',
                tr3('每平方米', 'Әр шаршы метрге', 'На квадратный метр',
                    'Per square metre',
                    ky: 'Бир чарчы метрге', uz: 'Bir kvadrat metrga')),
            Kv(
                cash(e.materials),
                tr3('材料', 'Материалдар', 'Материалы', 'Materials',
                    ky: 'Материалдар', uz: 'Materiallar')),
            Kv(
                cash(e.labour),
                tr3('人工', 'Жұмыс ақысы', 'Работа', 'Labour',
                    ky: 'Жумуш', uz: 'Ish haqi')),
            Kv(
                '${cash(e.contingency)} · ${e.contingencyPct}%',
                tr3('预备费', 'Күтпеген шығын резерві',
                    'Резерв на непредвиденные расходы', 'Contingency',
                    ky: 'Күтүлбөгөн чыгымдар',
                    uz: 'Kutilmagan xarajatlar'), onTap: () async {
              final v = await askNumber(
                  tr3('预备费百分比', 'Резерв, %', 'Резерв, %', 'Contingency, %',
                      ky: 'Күтүлбөгөн чыгымдар, %',
                      uz: 'Kutilmagan xarajatlar, %'),
                  e.contingencyPct,
                  suffix: '%');
              if (v != null) action('SetCost', {'contingencyPct': v.round()});
            }),
            Kv(
                '${dec(e.buildingArea.toStringAsFixed(1))} $unitM2',
                tr3('建筑面积 (各层合计)', 'Құрылыс ауданы (барлық қабат)',
                    'Общая площадь (все этажи)', 'Total area (all floors)',
                    ky: 'Жалпы аянт (бардык кабаттар)',
                    uz: 'Umumiy maydon (barcha qavatlar)')),
          ], minWidth: 150),
          sourceStrip(e),
          Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (e.currency == Currency.kzt)
                  Btn(
                      label: spec.region == null
                          ? tr3(
                              '选择地区，用当地价格',
                              'Аймақты таңдап, жергілікті баға алу',
                              'Выбрать регион и местные цены',
                              'Pick a region for local prices',
                              ky: 'Аймакты тандап, жергиликтүү бааларды алуу',
                              uz: 'Hududni tanlab, mahalliy narxlarni olish')
                          : '${tr3('地区', 'Аймақ', 'Регион', 'Region', ky: 'Аймак', uz: 'Hudud')}: ${priceRegionName(spec.region!)}',
                      icon: YIcons.location,
                      onPressed: pickRegion),
                if (e.currency == Currency.kzt)
                  Btn(
                      key: const Key('cost-check-prices'),
                      label: gapsTitle,
                      icon: YIcons.check,
                      onPressed: () => openCostPage('gaps')),
                Btn(
                    key: const Key('cost-open-site'),
                    label: siteTitle,
                    icon: YIcons.budget,
                    onPressed: () => openCostPage('site')),
                if (e.currency == Currency.kzt)
                  Btn(
                      key: const Key('budget-market-prices'),
                      label: marketTitle,
                      icon: YIcons.layers,
                      onPressed: reviewMarketPrices),
                costScopeRows(e, fill: false),
                setting(
                    tr3('外墙用什么砌', 'Сыртқы қабырға неден қаланады',
                        'Из чего наружные стены', 'Outer walls are built of',
                        ky: 'Сырткы дубал эмнеден тургузулат',
                        uz: 'Tashqi devor nimadan teriladi'),
                    Seg<MasonryUnit>(
                        value: spec.outerUnit,
                        items: [
                          for (final u in MasonryUnit.values)
                            (u, masonryUnitName(u))
                        ],
                        onChanged: (u) {
                          if (u != spec.outerUnit) {
                            action('SetCost', {'outerUnit': u});
                          }
                        })),
                setting(
                    tr3('内墙用什么砌', 'Ішкі қабырға неден қаланады',
                        'Из чего внутренние стены', 'Inner walls are built of',
                        ky: 'Ички дубал эмнеден тургузулат',
                        uz: 'Ichki devor nimadan teriladi'),
                    Seg<MasonryUnit>(
                        value: spec.innerUnit,
                        items: [
                          for (final u in MasonryUnit.values)
                            (u, masonryUnitName(u))
                        ],
                        onChanged: (u) {
                          if (u != spec.innerUnit) {
                            action('SetCost', {'innerUnit': u});
                          }
                        })),
                setting(
                    tr3('混凝土怎么来', 'Бетон қайдан', 'Откуда бетон',
                        'Where the concrete comes from',
                        ky: 'Бетон кайдан', uz: 'Beton qayerdan'),
                    Seg<bool>(
                        value: spec.concreteOnSite,
                        items: [
                          (
                            false,
                            tr3('买商品混凝土', 'Дайын бетон', 'Готовый бетон',
                                'Ready-mix',
                                ky: 'Даяр бетон', uz: 'Tayyor beton')
                          ),
                          (
                            true,
                            tr3('现场搅拌', 'Орнында араластыру', 'Мешать на месте',
                                'Mixed on site',
                                ky: 'Ордунда аралаштыруу',
                                uz: 'Joyida aralashtirish')
                          ),
                        ],
                        onChanged: (v) {
                          if (v != spec.concreteOnSite) {
                            action('SetCost', {'concreteOnSite': v});
                          }
                        })),
              ]),
          if (e.examplePrices > 0)
            Note(tr3(
                '还有 ${e.examplePrices} 项用的是示例价。点单价填入当地报价${e.currency == Currency.kzt && spec.region == null ? '，或先选择地区' : ''}，区间就会变窄。',
                'Әлі ${e.examplePrices} жол мысал бағамен есептелген. Бағаны басып, жергілікті бағаны енгізіңіз${e.currency == Currency.kzt && spec.region == null ? ' не аймақты таңдаңыз' : ''} — аралық тарылады.',
                'Ещё ${e.examplePrices} строк посчитаны по примерным ценам. Нажмите на цену и введите местную${e.currency == Currency.kzt && spec.region == null ? ' или выберите регион' : ''} — диапазон станет уже.',
                '${e.examplePrices} lines still use approximate prices. Tap a price to enter a local one${e.currency == Currency.kzt && spec.region == null ? ', or pick a region' : ''}, and the range narrows.',
                ky: 'Дагы ${e.examplePrices} сап болжолдуу баа менен эсептелген. Бааны басып, жергиликтүү бааны киргизиңиз${e.currency == Currency.kzt && spec.region == null ? ' же аймакты тандаңыз' : ''} — аралык тараят.',
                uz: 'Yana ${e.examplePrices} qator taxminiy narx bilan hisoblangan. Narxni bosib, mahalliy narxni kiriting${e.currency == Currency.kzt && spec.region == null ? ' yoki hududni tanlang' : ''} — oraliq torayadi.')),
          const SizedBox(height: 10),
          Text(
              tr3('各阶段花费 (含人工)', 'Кезеңдер бойынша (жұмыспен)',
                  'По этапам (с работой)', 'By stage (with labour)',
                  ky: 'Этаптар боюнча (жумуш менен)',
                  uz: 'Bosqichlar boʻyicha (ish haqi bilan)'),
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          ShareBars([
            for (final s in stages)
              (
                costStageName(s),
                e.stageTotal(s),
                '${cash(e.stageTotal(s))} · ${(e.stageTotal(s) / math.max(1, e.materials + e.labour) * 100).round()}%'
              )
          ]),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (proPages)
              Btn(
                  label: tr3('施工进度', 'Құрылыс кестесі', 'График строительства',
                      'Build schedule',
                      ky: 'Курулуш графиги', uz: 'Qurilish jadvali'),
                  icon: YIcons.calendar,
                  onPressed: () => showTab('build')),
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
        ]);
    final attic = history.present.roof.attic;
    const modeled = {
      'outerWalls',
      'innerWalls',
      'floors',
      'foundation',
      'roof',
      'openings'
    };
    final locateLabel = tr3(
        '在模型中查看', 'Модельде көру', 'Показать в модели', 'Show in model',
        ky: 'Моделден көрүү', uz: 'Modelda koʻrish');
    Widget stageCard(String stage) {
      final lines = e.lines.where((l) => l.stage == stage && !l.custom);
      final self = e.selfBuild.contains(stage);
      final parts = {for (final line in lines) partOfLine(line, attic: attic)}
          .where(modeled.contains);
      final hasLabour = lines.any((l) => !l.service);
      return InfoCard(
          title: '${costStageName(stage)} · ${cash(e.stageMaterials(stage))}',
          subtitle: !hasLabour
              ? null
              : self
                  ? tr3(
                      '自己干，不计人工',
                      'Өзіміз істейміз, жұмыс ақысы есептелмейді',
                      'Делаем сами, работа не начисляется',
                      'We build it ourselves; no labour charged',
                      ky: 'Өзүбүз жасайбыз, жумуш акысы эсептелбейт',
                      uz: 'Oʻzimiz qilamiz, ish haqi hisoblanmaydi')
                  : '${tr3('另加人工', 'Жұмыс ақысы қосымша', 'Работа дополнительно', 'Extra labour', ky: 'Кошумча жумуш', uz: 'Qoʻshimcha ish')} ${cash(e.stageLabour(stage))}',
          trailing: !hasLabour
              ? null
              : Btn(
                  label: self
                      ? tr3('✓ 自己干', '✓ Өзіміз', '✓ Сами', '✓ Self-build',
                          ky: '✓ Өзүбүз', uz: '✓ Oʻzimiz')
                      : tr3('自己干', 'Өзіміз', 'Сами', 'Self-build',
                          ky: 'Өзүбүз', uz: 'Oʻzimiz'),
                  onPressed: () =>
                      action('SetCost', {'selfStage': stage, 'self': !self})),
          children: [
            if (parts.isNotEmpty)
              Wrap(spacing: 6, runSpacing: 4, children: [
                for (final part in parts)
                  Btn(
                      key: ValueKey('budget-locate-$stage-$part'),
                      icon: YIcons.layers,
                      label: '$locateLabel · ${costPartName(part)}',
                      onPressed: () => inspectBudgetPart(part)),
              ]),
            const SizedBox(height: 6),
            PlainTable(header: [
              tr3('项目', 'Атауы', 'Наименование', 'Item',
                  ky: 'Аталышы', uz: 'Nomi'),
              tr3('数量', 'Мөлшері', 'Количество', 'Quantity',
                  ky: 'Саны', uz: 'Miqdori'),
              tr3('单价', 'Бағасы', 'Цена', 'Price', ky: 'Баасы', uz: 'Narxi'),
              if (!self)
                tr3('人工单价', 'Жұмыс', 'Работа', 'Labour',
                    ky: 'Жумуш', uz: 'Ish'),
              tr3('金额', 'Сомасы', 'Сумма', 'Amount',
                  ky: 'Суммасы', uz: 'Summa'),
            ], rows: [
              for (final l in lines)
                [
                  TableCellData(
                      '${costLineName(l.key)}${l.estimated ? tr3(' (估)', ' (шамамен)', ' (прибл.)', ' (approx.)', ky: ' (болжол менен)', uz: ' (taxminan)') : ''}',
                      muted: l.estimated),
                  TableCellData('${qty(l.quantity)} ${unitName(l.unit)}',
                      numeric: true),
                  TableCellData(
                      '${groupDigits(l.price)}${l.source == PriceSource.region ? ' ◆' : ''}',
                      numeric: true,
                      highlight: spec.prices.containsKey(l.key),
                      onTap: () => editPrice(l, e.currency)),
                  if (!self)
                    l.service
                        ? const TableCellData('—', numeric: true, muted: true)
                        : TableCellData(groupDigits(l.labourRate),
                            numeric: true,
                            highlight: l.ownLabour,
                            onTap: () => editLabour(l, e.currency)),
                  TableCellData(groupDigits(l.total + e.lineLabour(l)),
                      numeric: true),
                ]
            ]),
          ]);
    }

    final own = InfoCard(
        title:
            '${tr3('其他费用', 'Басқа шығындар', 'Прочие расходы', 'Other costs', ky: 'Башка чыгымдар', uz: 'Boshqa xarajatlar')} · ${cash(e.stageMaterials('other'))}',
        subtitle: tr3(
            '设计费、运输、手续费、家电等自己添加；不另加人工。',
            'Жобалау, тасымал, құжат, тұрмыстық техника т.б. өзіңіз қосасыз; жұмыс ақысы қосылмайды.',
            'Проектирование, доставку, оформление документов, бытовую технику и т. п. добавьте сами; работа на них не начисляется.',
            'Add design, delivery, paperwork, appliances and the like yourself; no labour is charged on them.',
            ky: 'Долбоорлоо, жеткирүү, документтер, техника сыяктууларды өзүңүз кошуңуз; аларга жумуш акысы кошулбайт.',
            uz: 'Loyihalash, yetkazib berish, hujjatlar, texnika kabilarni oʻzingiz qoʻshing; ularga ish haqi qoʻshilmaydi.'),
        children: [
          if (spec.items.isNotEmpty) ...[
            const SizedBox(height: 6),
            PlainTable(header: [
              tr3('项目', 'Атауы', 'Наименование', 'Item',
                  ky: 'Аталышы', uz: 'Nomi'),
              tr3('数量', 'Мөлшері', 'Количество', 'Quantity',
                  ky: 'Саны', uz: 'Miqdori'),
              tr3('单价', 'Бағасы', 'Цена', 'Price', ky: 'Баасы', uz: 'Narxi'),
              tr3('金额', 'Сомасы', 'Сумма', 'Amount',
                  ky: 'Суммасы', uz: 'Summa'),
              '',
            ], rows: [
              for (final item in spec.items)
                [
                  TableCellData(item.name, onTap: () => editCostItem(item)),
                  TableCellData(
                      '${dec((item.quantity / 100).toStringAsFixed(item.quantity % 100 == 0 ? 0 : 2))} ${item.unit}',
                      numeric: true),
                  TableCellData(groupDigits(item.price), numeric: true),
                  TableCellData(groupDigits(item.quantity / 100 * item.price),
                      numeric: true),
                  TableCellData('×',
                      color: t.crit,
                      onTap: () =>
                          action('DeleteCostItem', {'itemId': item.id})),
                ]
            ]),
          ],
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerLeft,
              child: Btn(
                  label: tr3(
                      '添加费用', 'Шығын қосу', 'Добавить расход', 'Add a cost',
                      ky: 'Чыгым кошуу', uz: 'Xarajat qoʻshish'),
                  icon: YIcons.add,
                  onPressed: () => editCostItem(null))),
        ]);
    final priced = e.purchases;
    final list = [for (final m in priced) m.line];
    final listTotal = priced.fold(0.0, (s, c) => s + c.total);
    final listStages = [
      for (final st in costStages)
        if (list.any((l) => l.stage == st)) st
    ];
    final regional = [
      ...e.lines
          .where((l) => l.source == PriceSource.region)
          .map((l) => l.quote),
      ...priced
          .where((c) => c.source == PriceSource.region)
          .map((c) => c.quote),
    ].whereType<PriceQuote>().toList();
    final materials = InfoCard(
        title:
            '${tr3('材料清单', 'Материалдар тізімі', 'Список материалов', 'Materials list', ky: 'Материалдардын тизмеси', uz: 'Materiallar roʻyxati')} · ${cash(listTotal)}',
        subtitle: tr3('不含人工。', 'Жұмыс ақысы кірмейді.', 'Без работы.',
            'Labour not included.',
            ky: 'Жумуш акысы кирбейт.', uz: 'Ish haqi kirmaydi.'),
        children: [
          const SizedBox(height: 8),
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: Btn(
                  label: kIsWeb
                      ? tr3('复制清单', 'Тізімді көшіру', 'Скопировать список',
                          'Copy the list',
                          ky: 'Тизмени көчүрүү', uz: 'Roʻyxatni nusxalash')
                      : tr3('分享清单', 'Тізіммен бөлісу', 'Поделиться списком',
                          'Share the list',
                          ky: 'Тизме менен бөлүшүү', uz: 'Roʻyxatni ulashish'),
                  icon: YIcons.share,
                  onPressed: () => shareMaterials(list))),
          for (final st in listStages) ...[
            Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 4),
                child: Text(costStageName(st),
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600))),
            PlainTable(header: [
              tr3('材料', 'Материал', 'Материал', 'Material',
                  ky: 'Материал', uz: 'Material'),
              tr3('要买', 'Сатып алу', 'Купить', 'To buy',
                  ky: 'Сатып алуу', uz: 'Sotib olish'),
              tr3('单价', 'Бағасы', 'Цена', 'Price', ky: 'Баасы', uz: 'Narxi'),
              tr3('金额', 'Сомасы', 'Сумма', 'Amount',
                  ky: 'Суммасы', uz: 'Summa'),
            ], rows: [
              for (final c in priced.where((c) => c.line.stage == st))
                [
                  TableCellData(
                      '${buyName(c.line.key)}${c.line.detail.isEmpty ? '' : ' ${c.line.detail}'}${c.line.estimated ? tr3(' (估)', ' (шамамен)', ' (прибл.)', ' (approx.)', ky: ' (болжол менен)', uz: ' (taxminan)') : ''}',
                      muted: c.line.estimated),
                  TableCellData(
                      [
                        '${materialQuantity(c.line)}${c.line.waste > 0 ? ' (+${c.line.waste}%)' : ''}',
                        if (materialPacks(c.line).isNotEmpty)
                          materialPacks(c.line),
                      ].join(' · '),
                      numeric: true),
                  c.price == null
                      ? const TableCellData('—', numeric: true, muted: true)
                      : TableCellData(
                          '${groupDigits(c.price!)}/${unitName(c.unit)}${c.source == PriceSource.region ? ' ◆' : ''}',
                          numeric: true,
                          highlight: c.source == PriceSource.own,
                          onTap: () => openCostPage(buyId(c))),
                  TableCellData(groupDigits(c.total), numeric: true),
                ]
            ]),
          ],
          Note(tr3(
              '结构配筋以工程师的设计为准，下单前请和施工队核对。',
              'Арматураны инженер жобасы анықтайды, тапсырыс алдында құрылысшымен тексеріңіз.',
              'Армирование определяет проект инженера; перед заказом сверьтесь с бригадой.',
              'Reinforcement is for an engineer to design; check with your builder before ordering.',
              ky: 'Арматураны инженердин долбоору аныктайт; буйрутма алдында бригада менен текшериңиз.',
              uz: 'Armaturani muhandis loyihasi belgilaydi; buyurtmadan oldin brigada bilan tekshiring.')),
        ]);
    final focus = budgetDetailsOpen && costStage == null ? costFocus : null;
    final selected = focus == null ? null : this.costParts().of(focus);
    return KeyedSubtree(
        key: PageStorageKey(
            'budget-${budgetDetailsOpen ? focus ?? 'all' : 'project'}'),
        child: page([
          if (selected != null && selected.lines.any((line) => !line.custom))
            InfoCard(
                key: const Key('budget-related-lines'),
                title: costPartName(selected.part),
                children: [
                  Material(
                      type: MaterialType.transparency,
                      child: Column(children: [
                        for (final line
                            in selected.lines.where((l) => !l.custom))
                          ListTile(
                              title: Text(costLineName(line.key)),
                              subtitle: Text(
                                  '${qty(line.quantity)} ${unitName(line.unit)} × ${cash(line.price)}/${unitName(line.unit)}'),
                              trailing: const Icon(YIcons.edit, size: 16),
                              onTap: () => editPrice(line, e.currency))
                      ]))
                ]),
          summary,
          grid2([
            for (final s in stages.where((s) => s != 'other')) stageCard(s),
            own
          ]),
          materials,
          if (regional.isNotEmpty)
            Note(tr3(
                '◆ 是${priceRegionName(spec.region ?? 'kz')}的地区价，来源：${regional.map((q) => priceSourceName(q.source)).toSet().join('、')}；最新日期 ${regional.map((q) => q.date).reduce((a, b) => a.compareTo(b) >= 0 ? a : b)}。',
                '◆ — ${priceRegionName(spec.region ?? 'kz')} аймағының бағасы, дереккөз: ${regional.map((q) => priceSourceName(q.source)).toSet().join(', ')}; соңғы күні ${regional.map((q) => q.date).reduce((a, b) => a.compareTo(b) >= 0 ? a : b)}.',
                '◆ — цена региона «${priceRegionName(spec.region ?? 'kz')}», источник: ${regional.map((q) => priceSourceName(q.source)).toSet().join(', ')}; последняя дата ${regional.map((q) => q.date).reduce((a, b) => a.compareTo(b) >= 0 ? a : b)}.',
                '◆ marks a price of the region “${priceRegionName(spec.region ?? 'kz')}”, source: ${regional.map((q) => priceSourceName(q.source)).toSet().join(', ')}; latest date ${regional.map((q) => q.date).reduce((a, b) => a.compareTo(b) >= 0 ? a : b)}.',
                ky: '◆ — «${priceRegionName(spec.region ?? 'kz')}» аймагынын баасы, булак: ${regional.map((q) => priceSourceName(q.source)).toSet().join(', ')}; акыркы күнү ${regional.map((q) => q.date).reduce((a, b) => a.compareTo(b) >= 0 ? a : b)}.',
                uz: '◆ — “${priceRegionName(spec.region ?? 'kz')}” hududi narxi, manba: ${regional.map((q) => priceSourceName(q.source)).toSet().join(', ')}; oxirgi sana ${regional.map((q) => q.date).reduce((a, b) => a.compareTo(b) >= 0 ? a : b)}.')),
          Note(tr3(
              '点单价可修改，清空恢复示例价。',
              'Бағаны басып өзгертіңіз, бос қалдырсаңыз мысал баға қайтады.',
              'Нажмите на цену, чтобы изменить её; очистите поле — вернётся примерная цена.',
              "Tap a price to change it; clear the field to get the approximate price back.",
              ky: 'Бааны өзгөртүү үчүн басыңыз; болжолдуу бааны кайтаруу үчүн талааны тазалаңыз.',
              uz: 'Narxni oʻzgartirish uchun bosing; taxminiy narxni qaytarish uchun maydonni tozalang.')),
        ]));
  }

  /// Every price of the estimate with, beside it, what the region's list
  /// or the examples say: mine is typed over it, and cleared by emptying it.
  Widget costPrices() {
    final t = Tokens.of(context);
    final e = estimate;
    final doc = history.present;
    final spec = doc.extras.cost;
    // The same house priced without my prices.
    final plain = spec.prices.isEmpty
        ? e
        : houseEstimate(
            withExtras(doc,
                doc.extras.copyWith(cost: spec.copyWith(prices: const {}))),
            currency: languageCurrency,
            book: priceBook);
    final reference = {
      for (final l in plain.lines)
        if (!l.custom) l.key: l
    };
    final seen = <String>{};
    final lines = [
      for (final l in e.lines)
        if (!l.custom && seen.add(l.key)) l
    ];
    final sym = currencySymbol(e.currency);
    const tabular = [FontFeature.tabularFigures()];
    return Padding(
        key: const Key('cost-prices'),
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, l) in lines.indexed) ...[
            if (i > 0) Divider(height: 1, color: t.line),
            InkWell(
                key: ValueKey('price-${l.key}'),
                onTap: () => editPrice(l, e.currency),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 60),
                    child: Row(children: [
                      Expanded(
                          child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(costLineName(l.key),
                                style: TextStyle(fontSize: 15, color: t.ink)),
                            if (reference[l.key] case final r?)
                              Text(
                                  '${costSourceName(r.source, recipe: r.recipe)} ${groupDigits(r.price).replaceAll(' ', '\u00A0')}',
                                  key: ValueKey('price-ref-${l.key}'),
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: t.muted,
                                      fontFeatures: tabular)),
                          ])),
                      const SizedBox(width: 8),
                      Text('$sym/${unitName(l.unit)}',
                          style: TextStyle(fontSize: 12, color: t.muted)),
                      const SizedBox(width: 8),
                      Container(
                          width: 104,
                          height: 40,
                          alignment: AlignmentDirectional.centerEnd,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                              color: t.panel,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: t.line)),
                          child: Text(
                              l.source == PriceSource.own
                                  ? groupDigits(l.price)
                                  : '',
                              key: ValueKey('price-mine-${l.key}'),
                              maxLines: 1,
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: t.ink,
                                  fontFeatures: tabular))),
                    ]))),
          ],
        ]));
  }

  /// An amount in a few characters, as the view switch writes the total.
  String shortCash(double v) => fewFigures(v);
}
