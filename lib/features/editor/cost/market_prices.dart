import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_estimate.dart';
import 'package:yusal/features/editor/repository/price_repository.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/ui/scope.dart'
    show requireLogin;
import 'package:yusal/localization/l10n.dart' show failureText;
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/util/edits.dart';
import 'package:yusal/features/editor/cost/cost.dart';

String get marketTitle => tr3('材料与施工报价', 'Материалдар мен жұмыс бағасы',
    'Цены материалов и работ', 'Material and service quotes',
    ky: 'Материал жана жумуш баалары', uz: 'Material va ish narxlari');
String get pendingQuote =>
    tr3('待询价', 'Баға қажет', 'Нужна цена', 'Needs a quote',
        ky: 'Баа керек', uz: 'Narx kerak');
String get _deliveredLabel => tr3(
    '含税到场单价',
    'Салық пен жеткізуді қосқандағы баға',
    'Цена с налогом и доставкой',
    'Unit price including tax and delivery',
    ky: 'Салык жана жеткирүү менен баа',
    uz: 'Soliq va yetkazish bilan narx');
String _day(DateTime day) => day.toIso8601String().split('T').first;
DateTime _pricingToday() =>
    DateTime.now().toUtc().add(const Duration(hours: 5));

String marketPartName(MarketLine p) =>
    p.product == null ? costLineName(p.material) : buyName(p.material);

String _partTitle(MarketLine p) {
  final name = marketPartName(p);
  final spec = [
    if (p.material != 'concrete_pump') p.grade ?? _specPending,
    if (p.diameter != null) 'Ø${p.diameter}',
  ].join(' ');
  return '$name $spec · ${dec(p.quantity.toStringAsFixed(3))} ${unitName(p.unit)}';
}

String get _specPending => tr3('规格待确认', 'Сипаттамасы нақтыланбаған',
    'Спецификация не подтверждена', 'Spec to confirm',
    ky: 'Мүнөздөмө такталбаган', uz: 'Spetsifikatsiya tasdiqlanmagan');

String _partDetail(MarketLine p) {
  if (!p.priced) {
    if (p.reason == 'expired') {
      final label = tr3('报价过期', 'Мерзімі өткен', 'Срок истёк', 'Quote expired',
          ky: 'Мөөнөтү өткөн', uz: 'Muddati tugagan');
      return '$pendingQuote · $label ${p.validUntil}';
    }
    return [pendingQuote, if (p.reason != null) p.reason!].join(' · ');
  }
  final kind = switch (p.status) {
    'project' => tr3(
        '项目报价', 'Жоба ұсынысы', 'Предложение по проекту', 'Project quote',
        ky: 'Долбоор сунушу', uz: "Loyiha taklifi"),
    'supplier' => tr3(
        '供应商价', 'Жеткізуші бағасы', 'Цена поставщика', 'Supplier price',
        ky: 'Жеткирүүчүнүн баасы', uz: "Yetkazib beruvchi narxi"),
    _ => tr3('统计局参考价', 'Ұлттық статистика бюросы', 'Бюро статистики',
        'Statistics bureau',
        ky: 'Статистика бюросу', uz: "Statistika byurosi"),
  };
  return [
    '${groupDigits(p.price!)}\u00a0₸/${unitName(p.unit)} = ${groupDigits(p.amount!)}\u00a0₸',
    [kind, p.vendor, p.geography, p.date].whereType<String>().join(' · '),
    if (p.deliveryPending)
      tr3('配送待询价', 'Жеткізу бағасы қажет', 'Доставка: нужна цена',
          'Delivery needs a quote',
          ky: 'Жеткирүүгө баа керек', uz: "Yetkazish uchun narx kerak"),
    if (p.reason != null) p.reason!,
  ].join('\n');
}

/// What saving would change on one part, against the result saved before;
/// null when nothing does.
String? _partChange(MarketLine now, MarketLine? was) {
  final label = tr3('原为', 'Бұрын', 'Было', 'Was', ky: 'Мурда', uz: 'Avval');
  if (was == null) {
    return '$label: —';
  }
  final parts = <String>[];
  if ((was.quantity - now.quantity).abs() > 1e-9) {
    parts.add('${dec(was.quantity.toStringAsFixed(3))} → '
        '${dec(now.quantity.toStringAsFixed(3))} ${unitName(now.unit)}');
  }
  if (was.price != now.price) {
    parts.add(
        '${was.price == null ? pendingQuote : groupDigits(was.price!)} → '
        '${now.price == null ? pendingQuote : groupDigits(now.price!)}\u00a0₸/${unitName(now.unit)}');
  }
  if (was.amount != now.amount && parts.isNotEmpty) {
    parts.add(
        '${groupDigits(was.amount ?? 0)} → ${groupDigits(now.amount ?? 0)}\u00a0₸');
  }
  return parts.isEmpty ? null : '$label: ${parts.join(' · ')}';
}

String get _recordPaid => tr3('记录实付价格', 'Төленген бағаны енгізу',
    'Записать оплаченные цены', 'Record what was paid',
    ky: 'Төлөнгөн бааны жазуу', uz: "To'langan narxni yozish");
String get _compareTitle => tr3('与实付对比', 'Төленгенмен салыстыру',
    'Сравнить с оплаченным', 'Compare with what was paid',
    ky: 'Төлөнгөн менен салыштыруу', uz: "To'langan bilan solishtirish");
String get _paidSaved =>
    tr3('已保存的实付行', 'Сақталған жолдар', 'Сохранено строк', 'Rows saved',
        ky: 'Сакталган саптар', uz: 'Saqlangan qatorlar');
String get _signInForPaid => tr3(
    '需要登录后才能记录或对比实付价格。',
    'Төленген бағаны енгізу үшін кіріңіз.',
    'Войдите, чтобы записывать и сравнивать оплаченные цены.',
    'Sign in to record and compare paid prices.',
    ky: 'Төлөнгөн бааларды жазуу үчүн кириңиз.',
    uz: "To'langan narxlar uchun tizimga kiring.");

/// Why recording or comparing failed: signed out says so, anything else
/// says what it was, and what was typed is kept for the next try.
String _paidFailure(Object e) =>
    e is ApiFailure && e.code == ApiCodes.notSignedIn
        ? _signInForPaid
        : failureText(e);

/// One invoice or delivery note: supplier, its number and date, and the
/// paid unit price of each product on it. Shared rows count towards a
/// public median only once several accounts have shared the same product.
class _PaidDialog extends StatefulWidget {
  const _PaidDialog({required this.parts, required this.form});
  final List<MarketLine> parts;

  /// What was typed, kept by the page so a send that fails loses nothing.
  final _PaidForm form;
  @override
  State<_PaidDialog> createState() => _PaidDialogState();
}

class _PaidForm {
  String vendor = '';
  String doc = '';
  bool shared = false;
  final prices = <String, int>{};
  final quantities = <String, double>{};
  final typed = <String, String>{};
  DateTime? paidOn;
  bool? vat;
  bool? delivered;
}

class _PaidDialogState extends State<_PaidDialog> {
  _PaidForm get f => widget.form;
  String get vendor => f.vendor;
  set vendor(String v) => f.vendor = v;
  String get doc => f.doc;
  set doc(String v) => f.doc = v;
  bool get shared => f.shared;
  set shared(bool v) => f.shared = v;
  Map<String, int> get prices => f.prices;
  Map<String, double> get quantities => f.quantities;
  DateTime? get paidOn => f.paidOn;
  set paidOn(DateTime? v) => f.paidOn = v;
  bool? get vat => f.vat;
  set vat(bool? v) => f.vat = v;
  bool? get delivered => f.delivered;
  set delivered(bool? v) => f.delivered = v;

  @override
  Widget build(BuildContext context) {
    final ok = vendor.isNotEmpty &&
        doc.isNotEmpty &&
        paidOn != null &&
        prices.isNotEmpty &&
        prices.keys.every(quantities.containsKey) &&
        quantities.keys.every(prices.containsKey);
    return AlertDialog(
        title: Text(_recordPaid),
        scrollable: true,
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextFormField(
              initialValue: vendor,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                  labelText: tr3('供应商', 'Жеткізуші', 'Поставщик', 'Supplier',
                      ky: 'Жеткирүүчү', uz: 'Yetkazib beruvchi')),
              onChanged: (v) => setState(() => vendor = v.trim())),
          TextFormField(
              initialValue: doc,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                  labelText: tr3('单据号', 'Құжат нөмірі', 'Номер документа',
                      'Invoice or delivery note number',
                      ky: 'Документтин номери', uz: 'Hujjat raqami')),
              onChanged: (v) => setState(() => doc = v.trim())),
          TextButton(
              onPressed: () async {
                final today = _pricingToday();
                final day = await showDatePicker(
                    context: context,
                    firstDate: DateTime(2000),
                    initialDate: paidOn ?? today,
                    lastDate: today);
                if (mounted && day != null) setState(() => paidOn = day);
              },
              child: Text(paidOn == null
                  ? tr3('选择单据日期', 'Құжат күнін таңдаңыз', 'Дата документа',
                      'Choose invoice date',
                      ky: 'Документтин күнүн тандаңыз',
                      uz: 'Hujjat sanasini tanlang')
                  : _day(paidOn!))),
          for (final tax in [true, false])
            DropdownButtonFormField<bool>(
                initialValue: tax ? vat : delivered,
                decoration: InputDecoration(
                    labelText: tax
                        ? tr3('所填单价含税', 'Бағаға салық кіреді',
                            'Цена включает налог', 'Entered prices include tax',
                            ky: 'Баага салык кирет', uz: 'Narxga soliq kiradi')
                        : tr3(
                            '所填单价含配送',
                            'Бағаға жеткізу кіреді',
                            'Цена включает доставку',
                            'Entered prices include delivery',
                            ky: 'Баага жеткирүү кирет',
                            uz: 'Narxga yetkazish kiradi')),
                items: [
                  for (final term in [null, true, false])
                    DropdownMenuItem<bool>(
                        value: term,
                        child: Text(term == null
                            ? tr3('未说明', 'Көрсетілмеген', 'Не указано',
                                'Unspecified',
                                ky: 'Көрсөтүлгөн эмес', uz: "Koʻrsatilmagan")
                            : term
                                ? tr3('是', 'Иә', 'Да', 'Yes',
                                    ky: 'Ооба', uz: 'Ha')
                                : tr3('否', 'Жоқ', 'Нет', 'No',
                                    ky: 'Жок', uz: "Yoʻq")))
                ],
                onChanged: (v) => setState(() {
                      if (tax) {
                        vat = v;
                      } else {
                        delivered = v;
                      }
                    })),
          for (final p in widget.parts.where((p) =>
              (p.grade ?? '') != '' &&
              (p.material != 'rebar' || p.diameter != null))) ...[
            TextFormField(
                initialValue: f.typed['price:${p.id}'],
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                    labelText: _partTitle(p),
                    suffixText: '₸/${unitName(p.unit)}'),
                keyboardType: TextInputType.number,
                onChanged: (v) => setState(() {
                      f.typed['price:${p.id}'] = v;
                      final n = parseAmount(v)?.round();
                      if (n == null || n <= 0) {
                        prices.remove(p.id);
                      } else {
                        prices[p.id] = n;
                      }
                    })),
            TextFormField(
                initialValue: f.typed['qty:${p.id}'],
                decoration: InputDecoration(
                    labelText: tr3('实购数量', 'Сатып алынған мөлшер',
                        'Купленное количество', 'Quantity purchased',
                        ky: 'Сатып алынган саны', uz: 'Xarid miqdori'),
                    suffixText: unitName(p.unit)),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (v) => setState(() {
                      f.typed['qty:${p.id}'] = v;
                      final n = parseNumber(v);
                      if (n == null || n <= 0) {
                        quantities.remove(p.id);
                      } else {
                        quantities[p.id] = n;
                      }
                    })),
          ],
          CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: shared,
              onChanged: (v) => setState(() => shared = v ?? false),
              title: Text(tr3(
                  '匿名分享给同城用户（至少 3 个账户后才显示中位数）',
                  'Қаладағы басқаларға жасырын бөлісу (кемінде 3 есептік жазбадан кейін)',
                  'Анонимно поделиться (медиана видна от 3 аккаунтов)',
                  'Share anonymously (shown only as a median of 3+ accounts)',
                  ky: 'Жашыруун бөлүшүү (3+ аккаунттан кийин медиана)',
                  uz: "Anonim ulashish (3+ hisobdan keyin mediana)"))),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
          FilledButton(
              onPressed: !ok
                  ? null
                  : () => Navigator.pop(context, {
                        'vendor': vendor,
                        'document_no': doc,
                        'date': _day(paidOn!),
                        'shared': shared,
                        'rows': [
                          for (final p in widget.parts)
                            if (prices[p.id] != null)
                              {
                                'material': p.material,
                                'grade': p.grade,
                                'diameter_mm': p.diameter,
                                'unit': p.unit,
                                'price': prices[p.id],
                                'quantity': quantities[p.id],
                                'vat': vat == null
                                    ? 'unknown'
                                    : vat!
                                        ? 'yes'
                                        : 'no',
                                'delivery': delivered == null
                                    ? 'unknown'
                                    : delivered!
                                        ? 'yes'
                                        : 'no',
                              }
                        ],
                      }),
              child: Text(MaterialLocalizations.of(context).okButtonLabel)),
        ]);
  }
}

extension MarketPriceEditorPart on HouseEditorState {
  Future<void> reviewMarketPrices() async {
    // Prices belong to a place, so the place comes first; none is assumed.
    if (history.present.extras.cost.region == null) {
      await pickRegion();
      if (!mounted) return;
    }
    final doc = history.present;
    final spec = doc.extras.cost;
    final current = spec.marketSnapshot;
    final region = spec.region;
    if (region == null) return;
    final resolved = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => _MarketReview(
            region: region,
            api: ref.read(marketPriceResolverProvider),
            projectId: widget.entry.id,
            saved: current,
            siteMix: spec.concreteOnSite,
            requests: (steel, concrete) => buildMarketRequestLines(doc, derived,
                rebarGrade: steel, concreteGrade: concrete),
            resolve: (requests, date) => ref
                .read(marketPriceResolverProvider)
                .resolve(
                    region: region,
                    asOf: date,
                    lines: requests,
                    projectId: widget.entry.id),
            book: priceBook?.region == region &&
                    priceBook?.currency == Currency.kzt
                ? freezePriceBook(priceBook!)
                : current?['book'],
            preview: (snapshot) {
              final next = withExtras(
                  doc,
                  doc.extras.copyWith(
                      cost: spec.copyWith(
                          region: () => region,
                          currency: Currency.kzt,
                          marketSnapshot: () => snapshot)));
              // The answer brings its own price list.
              return houseEstimate(next, book: null, currency: Currency.kzt);
            }));
    if (!mounted || resolved == null || !identical(doc, history.present)) {
      return;
    }
    action('SetCost', {
      'currency': Currency.kzt,
      'region': region,
      'marketSnapshot': resolved,
    });
  }
}

class _MarketReview extends StatefulWidget {
  const _MarketReview(
      {required this.region,
      required this.api,
      required this.projectId,
      required this.saved,
      required this.siteMix,
      required this.requests,
      required this.resolve,
      required this.book,
      required this.preview});
  final String region;
  final MarketPriceResolver api;
  final String projectId;
  final Map<String, dynamic>? saved;
  final Map<String, dynamic>? book;
  final bool siteMix;
  final List<Map<String, dynamic>> Function(String, String) requests;
  final Future<Map<String, dynamic>> Function(
      List<Map<String, dynamic>>, String) resolve;
  final CostEstimate Function(Map<String, dynamic>) preview;
  @override
  State<_MarketReview> createState() => _MarketReviewState();
}

class _MarketReviewState extends State<_MarketReview> {
  String? steel;
  String? concrete;
  String? error;
  String? notice;

  /// What was typed last; kept until it is saved.
  _PaidForm paidForm = _PaidForm();

  Future<void> recordPaid(List<MarketLine> parts) async {
    // Sign in before typing an invoice, not after.
    if (widget.api.api.accessToken == null &&
        !(await requireLogin(context) && mounted)) {
      return;
    }
    if (!mounted) return;
    final paid = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) => _PaidDialog(parts: parts, form: paidForm));
    if (paid == null || !mounted) return;
    setState(() {
      busy = true;
      error = notice = null;
    });
    try {
      final res = await widget.api.submitInvoice(
          region: widget.region,
          projectId: widget.projectId,
          vendor: paid['vendor'] as String,
          documentNo: paid['document_no'] as String,
          date: paid['date'] as String,
          shared: paid['shared'] as bool,
          rows: (paid['rows'] as List).cast<Map<String, dynamic>>());
      paidForm = _PaidForm();
      if (mounted) setState(() => notice = '$_paidSaved: ${res['added']}');
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'market_prices.paid');
      if (mounted) setState(() => error = _paidFailure(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> comparePaid(List<MarketLine> parts) async {
    final lines = [
      for (final p in parts.where((p) => p.priced))
        {
          'id': p.id,
          'material': p.material,
          'grade': p.grade ?? '',
          'diameter_mm': p.diameter,
          'quantity': p.quantity,
          'unit': p.unit,
          'delivery': p.delivery,
          'delivery_required': p.delivery == 'yes',
          'price': p.price,
        }
    ];
    setState(() {
      busy = true;
      error = notice = null;
    });
    try {
      final rows = await widget.api.comparePaid(widget.projectId, lines);
      if (!mounted) return;
      await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: Text(_compareTitle),
                  scrollable: true,
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final r in rows)
                      ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(_partTitle(
                              parts.firstWhere((p) => p.id == r['id']))),
                          subtitle: Text((r['samples'] as num) == 0
                              ? '${groupDigits(r['budget'] as num)}\u00a0₸ · ${r['reason']}'
                              : '${groupDigits(r['budget'] as num)} → ${groupDigits(r['paid'] as num)}\u00a0₸ '
                                  '(${(r['diff_percent'] as num).toStringAsFixed(1)}%) · ${r['reason']}')),
                    if (rows.isEmpty) Text(pendingQuote),
                  ]),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: Text(
                            MaterialLocalizations.of(ctx).closeButtonLabel))
                  ]));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'market_prices.compare');
      if (mounted) setState(() => error = _paidFailure(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Map<String, dynamic>? draft;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    steel = widget.saved?['rebar_grade'] as String?;
    concrete = widget.saved?['concrete_grade'] as String?;
    draft = widget.saved;
  }

  Future<void> lookup() async {
    setState(() {
      busy = true;
      error = null;
    });
    final asOf = _day(_pricingToday());
    final requests = widget.requests(steel!, concrete ?? '');
    try {
      if (requests.isEmpty) throw const FormatException('No quantities');
      final result = await widget.resolve(requests, asOf);
      if (!mounted) return;
      final saved = widget.saved;
      final oldRequests = (saved?['requests'] as List? ?? []).whereType<Map>();
      final oldLines = (saved?['lines'] as List? ?? []).whereType<Map>();
      final rows = [
        for (final row in result['lines'] as List)
          Map<String, dynamic>.from(row as Map)
      ];
      // A still-applicable project quote stays selected when public prices refresh.
      for (final request in requests) {
        if (!oldRequests.any((r) => mapEquals(r, request))) continue;
        final project = oldLines
            .where((r) =>
                r['id'] == request['id'] &&
                r['status'] == 'project' &&
                r['source'] != 'project' &&
                r['valid_until'] is String &&
                (r['valid_until'] as String).compareTo(asOf) >= 0)
            .firstOrNull;
        if (project != null) {
          rows[rows.indexWhere((r) => r['id'] == request['id'])] =
              Map.from(project);
        }
      }
      setState(() => draft = {
            ...result,
            'lines': rows,
            'as_of': asOf,
            'region': widget.region,
            'currency': 'kzt',
            'rebar_grade': steel,
            'concrete_grade': concrete ?? '',
            'requests': requests,
            'book': widget.book
          });
    } catch (_) {
      // No quantities, offline or an odd answer: the message offers a retry.
      if (mounted) {
        setState(() => error = tr3(
            '无法获取最新报价，可重试或录入项目报价。',
            'Баға жүктелмеді. Қайталаңыз немесе ұсыныс енгізіңіз.',
            'Не удалось загрузить цены. Повторите или введите предложение.',
            'Price lookup failed. Retry or enter a project quote.',
            ky: 'Баалар жүктөлгөн жок. Кайталаңыз же сунуш киргизиңиз.',
            uz: "Narxlar yuklanmadi. Qayta urining yoki taklif kiriting."));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void startManual() {
    final requests = widget.requests(steel!, concrete ?? '');
    setState(() => draft = {
          'version': 'project',
          'as_of': _day(_pricingToday()),
          'region': widget.region,
          'currency': 'kzt',
          'rebar_grade': steel,
          'concrete_grade': concrete ?? '',
          'requests': requests,
          'book': widget.book,
          'lines': [
            for (final r in requests)
              {'id': r['id'], 'status': 'missing', 'unit': r['unit']}
          ]
        });
  }

  Future<void> enterQuote(Map request) async {
    final snap = draft!;
    final row = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (ctx) =>
            _ProjectQuoteDialog(request: request, asOf: snap['as_of']));
    if (row == null || !mounted) return;
    setState(() => draft = {
          ...snap,
          'lines': [
            for (final old in snap['lines'])
              if (old['id'] == row['id']) row else old
          ]
        });
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = draft;
    final ready = steel != null && (concrete != null || widget.siteMix);
    final preview = snapshot == null ? null : widget.preview(snapshot);
    final requests = (snapshot?['requests'] as List? ?? []).whereType<Map>();
    final today = _day(_pricingToday());
    // The saved result priced on its own quantities, to show what changes.
    final saved = widget.saved;
    final savedRequests = [
      for (final r in (saved?['requests'] as List? ?? const []))
        if (r is Map) Map<String, dynamic>.from(r)
    ];
    final before = {
      for (final l in saved == null || savedRequests.isEmpty
          ? const <MarketLine>[]
          : priceMarketRequests(
              saved, widget.region, Currency.kzt, savedRequests))
        l.id: l
    };
    Widget grades(String label, List<String> values, String? value,
            void Function(String?) change) =>
        DropdownButtonFormField<String>(
            initialValue: values.contains(value) ? value : null,
            decoration: InputDecoration(labelText: label),
            items: [
              for (final v in values) DropdownMenuItem(value: v, child: Text(v))
            ],
            onChanged: busy ? null : change);
    return AlertDialog(
        title: Text('${priceRegionName(widget.region)} · $marketTitle'),
        scrollable: true,
        content: SizedBox(
            width: 440,
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  grades(
                      tr3('钢筋等级（所列直径）', 'Арматура класы', 'Класс арматуры',
                          'Rebar grade (listed diameters)',
                          ky: 'Арматура классы', uz: "Armatura sinfi"),
                      ['A-I', 'A-III', 'A400', 'A500C'],
                      steel,
                      (v) => setState(() {
                            steel = v;
                            draft = null;
                            error = null;
                          })),
                  if (!widget.siteMix)
                    grades(
                        tr3('混凝土强度等级', 'Бетон класы', 'Класс бетона',
                            'Concrete strength class',
                            ky: 'Бетондун классы', uz: "Beton sinfi"),
                        ['B15', 'B20', 'B22.5', 'B25', 'B30'],
                        concrete,
                        (v) => setState(() {
                              concrete = v;
                              draft = null;
                              error = null;
                            })),
                  const SizedBox(height: 12),
                  TextButton(
                      onPressed: ready && !busy ? lookup : null,
                      child: Text(busy
                          ? tr3('正在查价…', 'Баға ізделуде…', 'Поиск цен…',
                              'Looking up prices…',
                              ky: 'Баалар изделүүдө…',
                              uz: "Narxlar qidirilmoqda…")
                          : tr3('查询当前价格', 'Бағаны тексеру', 'Проверить цены',
                              'Check latest prices',
                              ky: 'Бааларды текшерүү',
                              uz: "Narxlarni tekshirish"))),
                  if (error != null) Text(error!),
                  if (ready && !busy && draft == null)
                    TextButton(
                        onPressed: startManual,
                        child: Text(tr3(
                            '使用项目报价',
                            'Жоба ұсынысын енгізу',
                            'Ввести предложение по проекту',
                            'Enter project quotes',
                            ky: 'Долбоор сунушун киргизүү',
                            uz: "Loyiha takliflarini kiritish"))),
                  if (snapshot != null && preview != null) ...[
                    Text(
                        '${snapshot['as_of']} · ${groupDigits(preview.marketSubtotal ?? 0)}\u00a0₸ · $pendingQuote ${preview.marketMissingCount}'),
                    if (widget.saved != null &&
                        !identical(snapshot, widget.saved))
                      Text(
                          '${tr3('上次采用', 'Алдыңғы баға', 'Ранее принято', 'Previously accepted', ky: 'Мурда кабыл алынган', uz: "Avval qabul qilingan")}: ${groupDigits(widget.preview(widget.saved!).marketSubtotal ?? 0)}\u00a0₸'),
                    if (notice != null) Text(notice!),
                    Wrap(spacing: 8, children: [
                      TextButton(
                          key: const Key('market-record-paid'),
                          onPressed: busy
                              ? null
                              : () => recordPaid(preview.marketLines),
                          child: Text(_recordPaid)),
                      TextButton(
                          key: const Key('market-compare-paid'),
                          onPressed: busy
                              ? null
                              : () => comparePaid(preview.marketLines),
                          child: Text(_compareTitle)),
                    ]),
                    for (final part in preview.marketLines)
                      ListTile(
                          key: Key('market-line-${part.id}'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(_partTitle(part)),
                          subtitle: Text([
                            _partDetail(part),
                            if (!identical(snapshot, widget.saved))
                              _partChange(part, before[part.id]),
                          ].whereType<String>().join('\n')),
                          onTap: !busy &&
                                  snapshot['as_of'] == today &&
                                  (part.grade ?? '') != '' &&
                                  (part.material != 'rebar' ||
                                      part.diameter != null)
                              ? () => enterQuote(requests
                                  .firstWhere((r) => r['id'] == part.id))
                              : null),
                  ],
                ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
          FilledButton(
              onPressed: snapshot == null ||
                      busy ||
                      identical(snapshot, widget.saved) ||
                      requests.isEmpty
                  ? null
                  : () => Navigator.pop(context, snapshot),
              child: Text(tr3(
                  '采用并保存', 'Сақтау', 'Применить и сохранить', 'Apply and save',
                  ky: 'Колдонуу жана сактоо', uz: "Qo'llash va saqlash"))),
        ]);
  }
}

class _ProjectQuoteDialog extends StatefulWidget {
  const _ProjectQuoteDialog({required this.request, required this.asOf});
  final Map request;
  final String asOf;
  @override
  State<_ProjectQuoteDialog> createState() => _ProjectQuoteDialogState();
}

class _ProjectQuoteDialogState extends State<_ProjectQuoteDialog> {
  String source = '';
  String value = '';
  DateTime? expiry;
  @override
  Widget build(BuildContext context) {
    final price = parseAmount(value)?.round();
    return AlertDialog(
        scrollable: true,
        title: Text(tr3('项目正式报价', 'Жобаға баға ұсынысы',
            'Предложение для проекта', 'Project quote',
            ky: 'Долбоор сунушу', uz: "Loyiha taklifi")),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                  labelText: tr3(
                      '供应商及报价单编号',
                      'Жеткізуші және ұсыныс нөмірі',
                      'Поставщик и номер предложения',
                      'Supplier and quote reference',
                      ky: 'Жеткирүүчү жана сунуштун номери',
                      uz: "Yetkazib beruvchi va taklif raqami")),
              onChanged: (v) => setState(() => source = v.trim())),
          TextField(
              decoration: InputDecoration(
                  labelText: _deliveredLabel,
                  suffixText: '₸/${unitName(widget.request['unit'])}'),
              keyboardType: TextInputType.number,
              onChanged: (v) => setState(() => value = v.trim())),
          TextButton(
              onPressed: () async {
                final date = DateTime.parse(widget.asOf);
                final until = await showDatePicker(
                    context: context,
                    firstDate: date,
                    initialDate: expiry ?? date,
                    lastDate: DateTime(date.year + 5, 12, 31));
                if (mounted && until != null) setState(() => expiry = until);
              },
              child: Text(expiry == null
                  ? tr3('选择有效期', 'Жарамдылық мерзімі', 'Срок действия',
                      'Choose validity date',
                      ky: 'Жарактуулук мөөнөтү', uz: "Amal qilish muddati")
                  : _day(expiry!))),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
          FilledButton(
              onPressed: source.isEmpty ||
                      price == null ||
                      price <= 0 ||
                      price > 1000000000 ||
                      expiry == null
                  ? null
                  : () => Navigator.pop(context, {
                        'id': widget.request['id'],
                        'unit': widget.request['unit'],
                        'price': price,
                        'status': 'project',
                        'source': source,
                        'date': widget.asOf,
                        'valid_until': _day(expiry!),
                        'vat_included': true,
                        'delivery_included': true,
                        'source_count': 1
                      }),
              child: Text(MaterialLocalizations.of(context).okButtonLabel))
        ]);
  }
}
