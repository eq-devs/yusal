import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_analysis.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';
import 'package:yusal/features/editor/engine/core/checks/construction_checks.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

/// What the home page says about one design: what the house costs, which
/// parts of it take the money and how many findings wait in its issue
/// list. Worked out from the design the way the design tool does, with
/// the built-in example prices (a region's price list is read only once
/// the design is open).
class HouseFigures {
  const HouseFigures(
      {required this.estimate,
      required this.parts,
      required this.crit,
      required this.warn});
  final CostEstimate estimate;

  /// The parts that cost something, dearest first.
  final List<PartCost> parts;
  final int crit;
  final int warn;

  static HouseFigures? of(HouseDocument doc) {
    try {
      final derived = deriveHouse(doc);
      final estimate =
          estimateCost(doc, derived, currency: languageCurrency);
      final split = costBreakdown(doc, derived,
          currency: estimate.currency, estimate: estimate);
      var crit = 0;
      var warn = 0;
      void count(IssueLevel l) {
        if (l == IssueLevel.crit) crit++;
        if (l == IssueLevel.warn) warn++;
      }

      for (final i in doc.extras.issues) {
        count(i.level);
      }
      for (final r in runChecks(doc, derived)) {
        count(r.level == 'important' ? IssueLevel.crit : IssueLevel.warn);
      }
      for (final c in [
        ...constructionChecks(doc, derived),
        ...heatChecks(doc, heatLoss(doc, derived)),
        ...siteChecks(doc),
      ]) {
        count(c.level);
      }
      return HouseFigures(
          estimate: estimate,
          parts: [
            for (final p in split.parts)
              if (p.budget > 0) p
          ]..sort((a, b) => b.budget.compareTo(a.budget)),
          crit: crit,
          warn: warn);
    } catch (_) {
      // A design the engine cannot work out still opens from its tile.
      return null;
    }
  }
}

/// An amount in a few characters, as the design tool's budget chip writes
/// it: "18,4 млн", "1840 万", "18.4M".
String shortAmount(double v) => v < 1e6
    ? groupDigits((v / 1000).round() * 1000)
    : isKk || isRu || isKy
        ? '${dec((v / 1e6).toStringAsFixed(1))} млн'
        : isUz
            ? '${dec((v / 1e6).toStringAsFixed(1))} mln'
            : isEn
                ? '${(v / 1e6).toStringAsFixed(1)}M'
                : '${(v / 1e4).round()} 万';

/// My house at the top of the home page: its drawing and name, the button
/// that opens it to be changed, and the three things people open it for
/// (what it costs, which parts take the money, what is wrong with it).
/// With no house yet, the ways to start one.
class MyHouseCard extends StatefulWidget {
  const MyHouseCard({super.key, required this.list, required this.onAllHouses});
  final DesignList list;

  /// Opens My houses, where every design is.
  final VoidCallback onAllHouses;

  @override
  State<MyHouseCard> createState() => _MyHouseCardState();
}

class _MyHouseCardState extends State<MyHouseCard> {
  /// The figures of the house shown, kept while its design is the same.
  HouseDocument? _figuresOf;
  HouseFigures? _figures;

  HouseFigures? _read(HouseDocument doc) {
    if (!identical(doc, _figuresOf)) {
      _figuresOf = doc;
      _figures = HouseFigures.of(doc);
    }
    return _figures;
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    final list = widget.list;
    if (!list.loaded) return const SizedBox.shrink();
    final entry = list.projects.firstOrNull;
    return Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                // Very large system text stops growing here where a line
                // of the card would no longer hold its figure.
                child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.6,
                    child: entry == null
                        ? _Start(list: list)
                        : Material(
                            key: Key('home-house-${entry.id}'),
                            color: t.surface,
                            borderRadius: BorderRadius.circular(YRadius.card),
                            clipBehavior: Clip.antiAlias,
                            child: Builder(
                                builder: (context) =>
                                    _house(context, entry)))))));
  }

  /// The card's three buttons are one size, so they sit in one row on
  /// most phones; only the first is filled with the accent.
  static ButtonStyle _button(Color? bg, Color? fg) => FilledButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
      minimumSize: const Size(0, yButton),
      padding: const EdgeInsets.symmetric(horizontal: 16));

  Widget _house(BuildContext context, ProjectEntry entry) {
    final t = YTokens.of(context);
    final list = widget.list;
    final doc = entry.document;
    final f = _read(doc);
    String m(int mm) => dec((mm / 1000)
        .toStringAsFixed(mm % 1000 == 0 ? 0 : (mm % 100 == 0 ? 1 : 2)));
    final floors = doc.floors.length;
    final size =
        '${m(doc.footprint.width)} × ${m(doc.footprint.depth)} $unitM · ${switch (floors) {
      1 => tr3('一层', 'бір қабат', '1 этаж', '1 floor',
          ky: '1 кабат', uz: '1 qavat'),
      2 => tr3('两层', 'екі қабат', '2 этажа', '2 floors',
          ky: '2 кабат', uz: '2 qavat'),
      final n => tr3('$n 层', '$n қабат', 'этажей: $n', 'floors: $n',
          ky: 'кабаттар: $n', uz: 'qavatlar: $n'),
    }}';
    final preview = entry.preview;
    final count = list.projects.length;
    final mine = tr3('我的房子', 'Менің үйім', 'Мой дом', 'My house',
        ky: 'Менин үйүм', uz: 'Mening uyim');
    final all = tr3('全部 $count 套', 'Барлығы: $count', 'Все: $count',
        'All $count',
        ky: 'Баары: $count', uz: 'Hammasi: $count');

    final e = f?.estimate;
    final total = e == null || e.total <= 0 ? null : e.total;
    final sym = e == null ? '' : currencySymbol(e.currency);
    final top = f == null || f.parts.isEmpty ? null : f.parts.first;
    final issues = f == null ? null : f.crit + f.warn;
    final crit = tr3('严重', 'Маңызды', 'Критично', 'Critical',
        ky: 'Олуттуу', uz: 'Jiddiy');
    final warn = tr3('建议改', 'Өзгерткен жөн', 'Стоит исправить',
        'Worth fixing',
        ky: 'Оңдоого татыктуу', uz: 'Tuzatish kerak');

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 4, 0),
          child: Row(children: [
            Expanded(
                child: Text(mine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: YText.labelStrong.copyWith(color: t.muted))),
            const SizedBox(width: 8),
            // More than one: the way to the others, said in words.
            if (count > 1)
              TextButton(
                  key: const Key('home-houses'),
                  onPressed: widget.onAllHouses,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(all),
                    const Icon(YIcons.chevronRight, size: 18),
                  ]))
            else
              const SizedBox(height: yTouch),
          ])),
      InkWell(
          onTap: () => list.open(entry),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (preview != null)
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: DecoratedBox(
                          decoration: BoxDecoration(
                              color: Tokens.light.room,
                              borderRadius:
                                  BorderRadius.circular(YRadius.control)),
                          child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: SizedBox(
                                  height: 140,
                                  child: Image.memory(imageBytes(preview),
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                      excludeFromSemantics: true))))),
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Text(doc.meta.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: YText.title.copyWith(color: t.ink))),
                Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: Text(size,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YText.label.copyWith(
                            color: t.muted, fontFeatures: YText.tabular))),
              ])),
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          // The one filled button is the main thing to do; the two beside
          // it open the same design on another view.
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton(
                key: const Key('home-edit'),
                style: _button(null, null),
                onPressed: () => list.open(entry),
                child: Text(tr3('改设计', 'Өзгерту', 'Изменить', 'Edit',
                    ky: 'Өзгөртүү', uz: 'Oʻzgartirish'))),
            FilledButton(
                key: const Key('home-plan'),
                style: _button(t.bg, t.ink),
                onPressed: () => list.open(entry, tab: 'plan'),
                child: Text(tr3('平面', 'Жоспар', 'План', 'Plan',
                    ky: 'План', uz: 'Reja'))),
            FilledButton(
                key: const Key('home-walk'),
                style: _button(t.bg, t.ink),
                onPressed: () => list.open(entry, tab: 'walk'),
                child: Text(tr3('室内漫游', 'Ішкі серуен', 'Прогулка',
                    'Walk through',
                    ky: 'Ичин кыдыруу', uz: 'Ichini aylanish'))),
          ])),
      Divider(height: 1, color: t.line),
      _Fact(
          key: const Key('home-price'),
          title: tr3('房子价格', 'Үй бағасы', 'Стоимость дома', 'House price',
              ky: 'Үйдүн баасы', uz: 'Uy narxi'),
          detail: e == null || total == null
              ? null
              : '${shortAmount(e.perArea)} $sym/$unitM2',
          value: total == null ? '—' : '${shortAmount(total)} $sym',
          onTap: () => list.open(entry, tab: 'cost')),
      Divider(height: 1, indent: 16, color: t.line),
      _Fact(
          key: const Key('home-parts'),
          title: tr3('构件造价', 'Бөліктер құны', 'Стоимость элементов',
              'Part costs',
              ky: 'Бөлүктөрдүн наркы', uz: 'Qismlar narxi'),
          // The dearest part, and its share of the whole.
          detail: top == null ? null : costPartName(top.part),
          value: top == null || total == null
              ? '—'
              : '${(top.budget / total * 100).round()}%',
          onTap: () => list.open(entry, tab: 'cost')),
      Divider(height: 1, indent: 16, color: t.line),
      _Fact(
          key: const Key('home-issues'),
          title: tr3('问题清单', 'Мәселелер тізімі', 'Список замечаний',
              'Issue list',
              ky: 'Маселелер тизмеси', uz: 'Muammolar roʻyxati'),
          detail: f == null || issues == 0
              ? null
              : f.crit == 0
                  ? warn
                  : f.warn == 0
                      ? crit
                      : '$crit ${f.crit} · $warn ${f.warn}',
          value: issues == null ? '—' : '$issues',
          hot: f != null && f.crit > 0,
          onTap: () => list.open(entry, tab: 'iss')),
    ]);
  }
}

/// One line of the card: what it is, the figure, and that it opens.
class _Fact extends StatelessWidget {
  const _Fact(
      {super.key,
      required this.title,
      required this.value,
      required this.onTap,
      this.detail,
      this.hot = false});
  final String title;
  final String? detail;
  final String value;
  final bool hot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return Semantics(
        button: true,
        label: '$title: $value${detail == null ? '' : ', $detail'}',
        excludeSemantics: true,
        child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 60),
                child: Padding(
                    padding:
                        const EdgeInsetsDirectional.fromSTEB(16, 8, 10, 8),
                    child: Row(children: [
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                            Text(title,
                                style:
                                    YText.bodyStrong.copyWith(color: t.ink)),
                            if (detail != null)
                              Text(detail!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: YText.caption
                                      .copyWith(color: t.muted)),
                          ])),
                      const SizedBox(width: 8),
                      // A long amount shrinks to fit rather than push the
                      // line apart.
                      ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(value,
                                  maxLines: 1,
                                  style: YText.heading.copyWith(
                                      color: hot ? t.crit : t.ink,
                                      fontFeatures: YText.tabular)))),
                      Icon(YIcons.chevronRight, size: 20, color: t.muted),
                    ])))));
  }
}

/// No house yet: what the app is for, and the two ways to begin.
class _Start extends StatelessWidget {
  const _Start({required this.list});
  final DesignList list;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    ButtonStyle style(Color bg, Color fg) => FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 12));
    return Material(
        key: const Key('home-start'),
        color: t.accent,
        borderRadius: BorderRadius.circular(YRadius.card),
        child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      tr3('还没有设计', 'Әзірге жоба жоқ', 'Проектов пока нет',
                          'No designs yet',
                          ky: 'Азырынча долбоор жок',
                          uz: 'Hozircha loyiha yoʻq'),
                      style: YText.title.copyWith(color: t.accentInk)),
                  const SizedBox(height: 4),
                  Text(
                      tr3(
                          '输入长宽就能开始；或者打开这栋哈萨克乡村住宅 10 × 13 米，每一处都可以改。',
                          'Ені мен ұзындығын енгізіп бастаңыз немесе 10 × 13 м қазақ ауыл үйінің үлгісін ашып, кез келген жерін өзгертіңіз.',
                          'Начните с ширины и длины — или откройте пример сельского дома 10 × 13 м и меняйте в нём что угодно.',
                          'Start with width and length, or open the 10 × 13 m village house example and change anything in it.',
                          ky: 'Туурасы менен узундугунан баштаңыз же 10 × 13 м айыл үйүнүн мисалын ачып, каалаганыңызды өзгөртүңүз.',
                          uz: 'Eni va uzunligidan boshlang yoki 10 × 13 m qishloq uyi namunasini ochib, xohlaganingizni oʻzgartiring.'),
                      style: YText.label.copyWith(color: t.accentInk)),
                  const SizedBox(height: 14),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(
                        key: const Key('home-new'),
                        style: style(t.bg, t.ink),
                        onPressed: list.createFromTemplate,
                        icon: const Icon(YIcons.add, size: 20),
                        label: Text(tr3('新建设计', 'Жаңа жоба', 'Новый проект',
                            'New design',
                            ky: 'Жаңы долбоор', uz: 'Yangi loyiha'))),
                    FilledButton.icon(
                        key: const Key('home-example'),
                        style: style(
                            t.accentInk.withValues(alpha: 0.12), t.accentInk),
                        onPressed: () => list.createFromTemplate('kz'),
                        icon: const Icon(YIcons.openExternal, size: 18),
                        label: Text(tr3('打开这个示例', 'Үлгіні ашу',
                            'Открыть пример', 'Open the example',
                            ky: 'Мисалды ачуу', uz: 'Namunani ochish'))),
                  ]),
                ])));
  }
}
