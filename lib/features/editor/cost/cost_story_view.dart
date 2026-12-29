import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/settings/settings.dart';

/// What the three cost pages share: the four things every sum is made of,
/// drawn the same way on each, and a product written the same way wherever
/// it stands. A figure on one page is found again on the next.
extension CostStoryPart on HouseEditorState {
  static const _figures = [FontFeature.tabularFigures()];

  /// What the house would come to with other choices, by house.
  static final _others = Expando<Map<String, double?>>();

  String get materialsName => tr3('材料', 'Материал', 'Материалы', 'Materials',
      ky: 'Материал', uz: 'Material');
  String get labourName =>
      tr3('人工', 'Еңбек', 'Работа', 'Labour', ky: 'Эмгек', uz: 'Mehnat');
  String get servicesName =>
      tr3('服务', 'Қызмет', 'Услуги', 'Services', ky: 'Кызмат', uz: 'Xizmat');
  String get reserveName =>
      tr3('预备费', 'Резерв', 'Резерв', 'Reserve', ky: 'Резерв', uz: 'Zaxira');

  /// The four, in the order they are drawn, each with its shade of ink:
  /// the darkest is what is bought, the lightest what may not be spent.
  List<(String, double, Color)> makeupPieces(CostMakeup m) {
    final t = Tokens.of(context);
    return [
      (materialsName, m.materials, t.ink),
      (labourName, m.labour, Tokens.mix(t.ink, 0.55, t.panel)),
      (servicesName, m.services, Tokens.mix(t.ink, 0.3, t.panel)),
      (reserveName, m.reserve, Tokens.mix(t.ink, 0.16, t.panel)),
    ];
  }

  /// One bar of the four. With [only] set, that one alone keeps its ink:
  /// the page is about it, and the rest is what it is a part of.
  Widget makeupBar(CostMakeup m, {double height = 6, int? only}) {
    final t = Tokens.of(context);
    final pieces = makeupPieces(m);
    if (m.total <= 0) return SizedBox(height: height);
    return ExcludeSemantics(
        child: ClipRRect(
            borderRadius: BorderRadius.circular(height / 2),
            child: SizedBox(
                height: height,
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, p) in pieces.indexed)
                        if (p.$2 > 0) ...[
                          if (i > 0) const SizedBox(width: 2),
                          Expanded(
                              flex: (p.$2 / m.total * 1000).ceil(),
                              child: ColoredBox(
                                  color: only == null || only == i
                                      ? p.$3
                                      : t.line)),
                        ]
                    ]))));
  }

  /// The bar and, under it, each of the four with its sum.
  Widget costMadeUp(CostMakeup m, CostEstimate e,
      {Key? key, VoidCallback? onTap, bool small = false}) {
    final t = Tokens.of(context);
    final pieces = [
      for (final p in makeupPieces(m))
        if (p.$2 > 0) p
    ];
    Widget piece((String, double, Color) p) =>
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 8,
                height: 8,
                margin: const EdgeInsetsDirectional.only(end: 5),
                decoration: BoxDecoration(
                    color: p.$3, borderRadius: BorderRadius.circular(2))),
            Flexible(
                child: Text(p.$1,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.fade,
                    style: TextStyle(fontSize: 12, color: t.muted))),
          ]),
          Text(shortCash(p.$2),
              style: TextStyle(
                  fontSize: small ? 14 : 15,
                  fontWeight: FontWeight.w600,
                  color: t.ink,
                  fontFeatures: _figures)),
        ]);
    return Semantics(
        container: true,
        button: onTap != null,
        child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: LayoutBuilder(builder: (context, c) {
                  // Side by side where each has room for its name; two
                  // and two where the screen is narrow or the text large.
                  final scale = MediaQuery.textScalerOf(context).scale(1);
                  final across = c.maxWidth / pieces.length >= 78 * scale
                      ? pieces.length
                      : 2;
                  final width = (c.maxWidth - 8 * (across - 1)) / across;
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        makeupBar(m),
                        const SizedBox(height: 7),
                        Wrap(spacing: 8, runSpacing: 6, children: [
                          for (final p in pieces)
                            SizedBox(width: width, child: piece(p)),
                        ]),
                      ]);
                }))));
  }

  String scopeName(CostScope s) => switch (s) {
        CostScope.shell =>
          tr3('主体', 'Қорап', 'Коробка', 'Shell', ky: 'Коробка', uz: 'Korobka'),
        CostScope.rough => tr3('毛坯', 'Әрлеусіз', 'Без отделки', 'Unfinished',
            ky: 'Жасалгасыз', uz: 'Pardozsiz'),
        CostScope.simple => tr3('简装', 'Әрленген', 'С отделкой', 'Finished',
            ky: 'Жасалгаланган', uz: 'Pardozlangan'),
      };

  String whoName(bool? self) => switch (self) {
        false => tr3('请人', 'Жалдаймыз', 'Нанимаем', 'Hired',
            ky: 'Жалдайбыз', uz: 'Yollaymiz'),
        true => tr3('自家干', 'Өзіміз', 'Сами', 'Ourselves',
            ky: 'Өзүбүз', uz: 'Oʻzimiz'),
        null => tr3(
            '部分自家干', 'Бір бөлігін өзіміз', 'Частично сами', 'Partly ourselves',
            ky: 'Бир бөлүгүн өзүбүз', uz: 'Qisman oʻzimiz'),
      };

  /// What the house would come to with [command] done, on these walls and
  /// at these prices; worked out once for a house.
  double? totalIf(String command, Map<String, Object?> args) {
    final doc = history.present;
    final day = marketDay();
    final key =
        '$command $args ${identityHashCode(priceBook)} ${languageCurrency.name} $day';
    final known = _others[doc] ??= {};
    if (known.containsKey(key)) return known[key];
    return known[key] = totalAfter(doc, deriveHouse(doc), command, args,
        book: priceBook, currency: languageCurrency, today: day);
  }

  /// Each state the house can be built to, with what it comes to.
  List<String> scopeTotals(CostEstimate e) {
    final now = history.present.extras.cost.details.scope;
    double? of(CostScope s) => s == now
        ? e.total
        : totalIf('SetCostDetails', {
            'details': {'scope': s.name}
          });
    return [
      for (final s in CostScope.values)
        if (of(s) case final v?) shortCash(v) else ''
    ];
  }

  /// Hired and by the family itself, each with what it comes to.
  List<String> whoTotals(CostEstimate e) {
    double? of(bool self) =>
        e.allSelf == self ? e.total : totalIf('SetCost', {'selfAll': self});
    return [
      for (final self in const [false, true])
        if (of(self) case final v?) shortCash(v) else ''
    ];
  }

  /// What the total is for, in a line: how far the house is built and by
  /// whom.
  String costForText(CostEstimate e) => [
        scopeName(history.present.extras.cost.details.scope),
        whoName(e.allSelf),
      ].join(' · ');

  /// What is not in the total: the stages this state of the house leaves
  /// for later, and what no estimate of a house counts.
  String costLeftOutText() {
    final out = [
      for (final s in stagesLeftOut(history.present.extras.cost.details.scope))
        costStageShort(s).toLowerCase(),
      tr3('家具', 'жиһаз', 'мебель', 'furniture', ky: 'эмерек', uz: 'mebel'),
    ];
    final sep = appLang == AppLang.zh ? '、' : ', ';
    return '${tr3('不含', 'Кірмейді', 'Не входит', 'Not included', ky: 'Кирбейт', uz: 'Kirmaydi')}${appLang == AppLang.zh ? '' : ':'} ${out.join(sep)}'
        .replaceFirst('不含 ', '不含');
  }

  /// The sum priced from each source, those that price something.
  List<(PriceSource, double)> sourceSums(CostEstimate e) => [
        for (final s in PriceSource.values)
          if (e.lines.fold(0.0, (a, l) => a + l.from(s)) case final v
              when v > 0)
            (s, v)
      ];

  /// Whose prices the page stands on. One source is said once, here, and
  /// no amount carries a mark; several are each named with their sum, and
  /// then every amount says which it is. A tap lists what to price first.
  Widget sourceLine(CostEstimate e,
      {Key? key = const Key('cost-sources'), VoidCallback? onTap}) {
    final t = Tokens.of(context);
    final sums = sourceSums(e);
    if (sums.isEmpty) return const SizedBox.shrink();
    final region = history.present.extras.cost.region;
    final month = [
      for (final l in e.lines)
        if (l.source == PriceSource.region && l.quote != null) l.quote!.date
    ].fold('', (a, b) => b.compareTo(a) > 0 ? b : a);
    final style =
        TextStyle(fontSize: 13, color: t.muted, fontFeatures: _figures);
    final Widget said;
    if (!pricesMixed(e)) {
      said = Text(
          switch (sums.single.$1) {
            PriceSource.example => tr3('全部按示例价', 'Бәрі үлгі бағамен',
                'Все цены примерные', 'All at example prices',
                ky: 'Баары үлгү баа менен', uz: 'Hammasi namuna narxda'),
            PriceSource.region => [
                tr3('地区价', 'Аймақ бағасы', 'Цены региона', 'Regional prices',
                    ky: 'Аймак баасы', uz: 'Hudud narxi'),
                if (region != null) priceRegionName(region),
                if (month.length >= 7) month.substring(0, 7),
              ].join(' · '),
            PriceSource.own => tr3('全部是你的报价', 'Бәрі өз бағаңыз',
                'Все цены ваши', 'All your own prices',
                ky: 'Баары өз бааңыз', uz: 'Hammasi oʻz narxingiz'),
          },
          style: style);
    } else {
      said = Wrap(spacing: 12, runSpacing: 2, children: [
        for (final (s, v) in sums)
          Row(mainAxisSize: MainAxisSize.min, children: [
            ExcludeSemantics(child: priceMark(s)),
            const SizedBox(width: 4),
            Flexible(
                child:
                    Text('${costSourceName(s)} ${shortCash(v)}', style: style)),
          ]),
      ]);
    }
    return InkWell(
        key: key,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap ?? () => openCostPage('gaps'),
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(child: said),
              Icon(YIcons.chevronRight, size: 16, color: t.muted),
            ])));
  }

  /// The mark of [source] where amounts need one: only when the prices of
  /// the estimate come from more than one place.
  PriceSource? markOf(CostEstimate e, PriceSource? source) =>
      source != null && pricesMixed(e) ? source : null;

  /// A product as every page writes it: its name with its size or grade.
  String productName(MaterialCost c) => c.line.detail.isEmpty
      ? buyName(c.line.key)
      : '${buyName(c.line.key)} ${c.line.detail}';

  /// What is bought more of for waste, said the same way on every page.
  String wasteNote(int pct) => pct <= 0
      ? ''
      : tr3('含损耗 $pct%', 'қалдығы $pct%', 'с запасом $pct%', '$pct% spare',
          ky: 'запасы $pct%', uz: 'zaxirasi $pct%');

  /// An amount of a product in the unit it is paid by.
  String productQuantity(double quantity, MaterialCost c) {
    final v = quantity;
    final text = dec(
        v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(v >= 10 ? 1 : 2));
    return '$text ${unitName(c.unit)}';
  }

  /// That amount and at what price: the waste is in the amount, the price
  /// is the shop's.
  String productSum(double quantity, MaterialCost c) => c.price == null
      ? productQuantity(quantity, c)
      : '${productQuantity(quantity, c)} × ${groupDigits(c.price!)} ${currencySymbol(estimate.currency)}';
}
