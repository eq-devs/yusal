import 'dart:math' as math;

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
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart'
    show costPartColors;
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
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

/// The top of the home page: my house and the four things it is opened
/// for (the design, its price, the cost of its parts, its issue list),
/// or, with no house yet, the ways to start one. Several houses add a row
/// to choose from; the page under it stays the same.
class HomeBoard extends StatefulWidget {
  const HomeBoard({super.key, required this.list, required this.onAllHouses});
  final DesignList list;

  /// Opens the full list of my houses, where they are renamed, exported
  /// and deleted.
  final VoidCallback onAllHouses;

  @override
  State<HomeBoard> createState() => _HomeBoardState();
}

class _HomeBoardState extends State<HomeBoard> {
  String? _chosen;

  /// The figures of the house shown, kept while its design is the same.
  HouseDocument? _figuresOf;
  HouseFigures? _figures;

  ProjectEntry? get _entry {
    final all = widget.list.projects;
    if (all.isEmpty) return null;
    return all.where((p) => p.id == _chosen).firstOrNull ?? all.first;
  }

  HouseFigures? _read(HouseDocument doc) {
    if (!identical(doc, _figuresOf)) {
      _figuresOf = doc;
      _figures = HouseFigures.of(doc);
    }
    return _figures;
  }

  static const _gap = 6.0;
  static const _edge = 8.0;

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final list = widget.list;
    // Large system text: two columns of taller tiles, and the words in
    // them stop growing where they would no longer fit.
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.25;
    return Center(
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(_edge, _edge, _edge, 0),
                child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.4,
                    child: LayoutBuilder(builder: (context, c) {
                      final cell = (c.maxWidth - _gap * 3) / 4;
                      final entry = _entry;
                      if (!list.loaded) {
                        return SizedBox(
                            height: cell * 3 + _gap * 2,
                            child: const _Tile(child: SizedBox.expand()));
                      }
                      if (entry == null) {
                        return _Start(list: list, height: cell * 3 + _gap * 2);
                      }
                      return _house(context, entry, cell, big);
                    })))));
  }

  Widget _house(
      BuildContext context, ProjectEntry entry, double cell, bool big) {
    final list = widget.list;
    final figures = _read(entry.document);
    final several = list.projects.length > 1;
    double span(int n) => cell * n + _gap * (n - 1);
    final tall = big ? span(2) + 24 : span(2);
    final price = _PriceTile(
        figures: figures, onTap: () => list.open(entry, tab: 'cost'));
    final parts = _PartsTile(
        figures: figures, onTap: () => list.open(entry, tab: 'cost'));
    final issues = _IssuesTile(
        figures: figures, onTap: () => list.open(entry, tab: 'iss'));
    final plan = _PictureTile(
        key: const Key('home-plan'),
        icon: YIcons.plan,
        label: tr3('平面', 'Жоспар', 'План', 'Plan', ky: 'План', uz: 'Reja'),
        onTap: () => list.open(entry, tab: 'plan'));
    final walk = _PictureTile(
        key: const Key('home-walk'),
        icon: YIcons.walk,
        // The design tool's own name for this view, shortened.
        label: tr3('室内漫游', 'Ішкі серуен', 'Прогулка', 'Walk through',
            ky: 'Ичин кыдыруу', uz: 'Ichini aylanish'),
        onTap: () => list.open(entry, tab: 'walk'));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
          height: span(3),
          child: _Hero(
              entry: entry,
              onOpen: () => list.open(entry),
              onAllHouses: widget.onAllHouses)),
      if (several) ...[
        const SizedBox(height: _gap),
        SizedBox(
            height: cell,
            child: _Houses(
                list: list,
                chosen: entry.id,
                size: cell,
                onChoose: (id) {
                  Haptic.tick();
                  setState(() => _chosen = id);
                })),
      ],
      const SizedBox(height: _gap),
      if (big) ...[
        SizedBox(height: tall, child: price),
        const SizedBox(height: _gap),
        SizedBox(height: tall, child: parts),
        const SizedBox(height: _gap),
        SizedBox(height: cell, child: issues),
        const SizedBox(height: _gap),
        SizedBox(
            height: cell,
            child: Row(children: [
              Expanded(child: plan),
              const SizedBox(width: _gap),
              Expanded(child: walk),
            ])),
      ] else ...[
        SizedBox(
            height: tall,
            child: Row(children: [
              Expanded(child: price),
              const SizedBox(width: _gap),
              Expanded(child: parts),
            ])),
        const SizedBox(height: _gap),
        SizedBox(
            height: cell,
            child: Row(children: [
              Expanded(flex: 2, child: issues),
              const SizedBox(width: _gap),
              SizedBox(width: cell, child: plan),
              const SizedBox(width: _gap),
              SizedBox(width: cell, child: walk),
            ])),
      ],
    ]);
  }
}

/// One tile of the board: a flat rounded surface that answers a press.
class _Tile extends StatelessWidget {
  const _Tile(
      {super.key,
      required this.child,
      this.color,
      this.onTap,
      this.label,
      this.padding = const EdgeInsets.all(10)});
  final Widget child;
  final Color? color;
  final VoidCallback? onTap;

  /// What a screen reader says for the whole tile.
  final String? label;
  final EdgeInsets padding;

  static const radius = YRadius.control;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final tile = Material(
        color: color ?? t.surface,
        borderRadius: BorderRadius.circular(radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child)));
    return label == null
        ? tile
        : Semantics(
            button: onTap != null,
            label: label,
            excludeSemantics: true,
            child: tile);
  }
}

/// My house: its drawing, name and size, and the button that opens it to
/// be changed.
class _Hero extends StatelessWidget {
  const _Hero(
      {required this.entry, required this.onOpen, required this.onAllHouses});
  final ProjectEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onAllHouses;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final doc = entry.document;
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
    return _Tile(
        key: Key('home-house-${entry.id}'),
        onTap: onOpen,
        padding: EdgeInsets.zero,
        child: Stack(children: [
          // The drawing has the middle: the name is above it, between the
          // floating profile and notices, and the buttons below.
          if (preview != null)
            PositionedDirectional(
                end: 10,
                bottom: 68,
                top: 64,
                start: 10,
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: Tokens.light.room,
                        borderRadius: BorderRadius.circular(YRadius.row)),
                    child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: Image.memory(imageBytes(preview),
                            fit: BoxFit.contain,
                            gaplessPlayback: true,
                            excludeFromSemantics: true))))
          else
            PositionedDirectional(
                end: 24,
                bottom: 24,
                child: Icon(YIcons.home, size: 96, color: t.faint)),
          PositionedDirectional(
              // Beside my picture, which floats at the top left, and
              // clear of the notices at the top right.
              start: 64,
              top: 10,
              end: 68,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(doc.meta.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YText.title.copyWith(color: t.ink)),
                    Text(size,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: YText.label.copyWith(
                            color: t.muted, fontFeatures: YText.tabular)),
                  ])),
          PositionedDirectional(
              start: 10,
              bottom: 10,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                FilledButton.icon(
                    key: const Key('home-edit'),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(_Tile.radius))),
                    onPressed: onOpen,
                    icon: const Icon(YIcons.edit, size: 20),
                    label: Text(tr3('改设计', 'Өзгерту', 'Изменить', 'Edit',
                        ky: 'Өзгөртүү', uz: 'Oʻzgartirish'))),
                const SizedBox(width: 4),
                // Said in words: three dots told nobody where they led.
                TextButton(
                    key: const Key('home-houses'),
                    style: TextButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: t.ink),
                    onPressed: onAllHouses,
                    child: Text(tr3('我的房子', 'Үйлерім', 'Мои дома', 'My houses',
                        ky: 'Үйлөрүм', uz: 'Uylarim'))),
              ])),
        ]));
  }
}

/// Several houses: one row to choose from, and a place to start another.
class _Houses extends StatelessWidget {
  const _Houses(
      {required this.list,
      required this.chosen,
      required this.size,
      required this.onChoose});
  final DesignList list;
  final String chosen;
  final double size;
  final ValueChanged<String> onChoose;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final all = list.projects;
    return ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: all.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          if (i == all.length) {
            return SizedBox(
                width: size,
                child: _Tile(
                    key: const Key('home-new'),
                    label: tr3('新建设计', 'Жаңа жоба', 'Новый проект',
                        'New design',
                        ky: 'Жаңы долбоор', uz: 'Yangi loyiha'),
                    onTap: list.createFromTemplate,
                    child: Center(
                        child: Icon(YIcons.add, size: 28, color: t.ink))));
          }
          final e = all[i];
          final on = e.id == chosen;
          final preview = e.preview;
          return SizedBox(
              width: size,
              child: Semantics(
                  selected: on,
                  child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(_Tile.radius),
                          border: on
                              ? Border.all(color: t.ink, width: 2.5)
                              : null),
                      child: _Tile(
                          key: Key('home-pick-${e.id}'),
                          label: e.document.meta.name,
                          onTap: () => onChoose(e.id),
                          padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                          child: Column(children: [
                            Expanded(
                                child: preview == null
                                    ? Icon(YIcons.home, color: t.muted)
                                    : Image.memory(imageBytes(preview),
                                        cacheWidth: (size *
                                                MediaQuery.devicePixelRatioOf(
                                                    context))
                                            .round(),
                                        fit: BoxFit.contain,
                                        excludeFromSemantics: true)),
                            Text(e.document.meta.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: YText.caption.copyWith(
                                    color: t.ink,
                                    fontWeight: FontWeight.w600)),
                          ])))));
        });
  }
}

/// What the house costs: the budget total, per square metre, and how it
/// splits into materials, labour and contingency.
class _PriceTile extends StatelessWidget {
  const _PriceTile({required this.figures, required this.onTap});
  final HouseFigures? figures;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final e = figures?.estimate;
    final title = tr3('房子价格', 'Үй бағасы', 'Стоимость дома', 'House price',
        ky: 'Үйдүн баасы', uz: 'Uy narxi');
    final quiet = t.bg.withValues(alpha: 0.68);
    final total = e == null || e.total <= 0 ? null : e.total;
    final sym = e == null ? '₸' : currencySymbol(e.currency);
    Widget row(Color c, String name, double v) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Row(children: [
          Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: c, borderRadius: BorderRadius.circular(YRadius.pill))),
          const SizedBox(width: 6),
          Expanded(
              child: Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: YText.caption.copyWith(color: quiet))),
          Text(shortAmount(v),
              style: YText.caption
                  .copyWith(color: t.bg, fontFeatures: YText.tabular)),
        ]));
    final mid = t.bg.withValues(alpha: 0.6);
    final low = t.bg.withValues(alpha: 0.32);
    return _Tile(
        key: const Key('home-price'),
        color: t.ink,
        onTap: onTap,
        label: total == null ? title : '$title: ${shortAmount(total)} $sym',
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: YText.caption
                      .copyWith(color: quiet, fontWeight: FontWeight.w600)),
              Expanded(
                  child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                              total == null
                                  ? '—'
                                  : '${shortAmount(total)} $sym',
                              maxLines: 1,
                              style: display(
                                      size: 34,
                                      weight: FontWeight.w800,
                                      color: t.bg,
                                      height: 1.05)
                                  .copyWith(fontFeatures: YText.tabular))))),
              if (e != null && total != null) ...[
                Text(
                    '${shortAmount(e.perArea)} $sym/$unitM2',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: YText.caption.copyWith(
                        color: quiet, fontFeatures: YText.tabular)),
                const SizedBox(height: 6),
                ClipRRect(
                    borderRadius: BorderRadius.circular(YRadius.pill),
                    child: SizedBox(
                        height: 8,
                        child: Row(children: [
                          for (final (c, v) in [
                            (t.accent, e.materials),
                            (mid, e.labour),
                            (low, e.contingency),
                          ])
                            if (v > 0)
                              Expanded(
                                  flex: math.max(1, (v / total * 1000).round()),
                                  child: ColoredBox(color: c)),
                        ]))),
                const SizedBox(height: 2),
                row(
                    t.accent,
                    tr3('材料', 'Материал', 'Материал', 'Material',
                        ky: 'Материал', uz: 'Material'),
                    e.materials),
                row(
                    mid,
                    tr3('人工', 'Жұмыс ақысы', 'Оплата работ', 'Labour',
                        ky: 'Жумуш', uz: 'Ish haqi'),
                    e.labour),
                row(
                    low,
                    tr3('不可预见费', 'Күтпеген шығын', 'Непредвиденные',
                        'Contingency',
                        ky: 'Күтүлбөгөн чыгым', uz: 'Kutilmagan xarajat'),
                    e.contingency),
              ],
            ]));
  }
}

/// Which parts of the house take the money: the dearest ones, each with
/// its amount and its share of the total.
class _PartsTile extends StatelessWidget {
  const _PartsTile({required this.figures, required this.onTap});
  final HouseFigures? figures;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final title = tr3('构件造价', 'Бөліктер құны', 'Стоимость элементов',
        'Part costs',
        ky: 'Бөлүктөрдүн наркы', uz: 'Qismlar narxi');
    final f = figures;
    final total = f == null ? 0.0 : f.estimate.total;
    final shown = f == null ? const <PartCost>[] : f.parts.take(5).toList();
    final most = shown.isEmpty ? 0.0 : shown.first.budget;
    return _Tile(
        key: const Key('home-parts'),
        onTap: onTap,
        label: title,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: YText.caption.copyWith(
                      color: t.muted, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              if (shown.isEmpty)
                Expanded(
                    child: Center(
                        child: Icon(YIcons.layers, size: 40, color: t.faint)))
              else
                // As many parts as the tile has room for at this text
                // size, the dearest first.
                Expanded(child: LayoutBuilder(builder: (context, c) {
                  final row = MediaQuery.textScalerOf(context)
                              .scale(YFont.caption) *
                          YText.caption.height! +
                      2 +
                      5;
                  final fits =
                      (c.maxHeight / row).floor().clamp(1, shown.length);
                  return Column(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                      for (final p in shown.take(fits))
                        Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(children: [
                                Expanded(
                                    child: Text(costPartName(p.part),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: YText.caption.copyWith(
                                            color: t.ink,
                                            fontWeight: FontWeight.w600))),
                                Text(
                                    total <= 0
                                        ? shortAmount(p.budget)
                                        : '${(p.budget / total * 100).round()}%',
                                    style: YText.caption.copyWith(
                                        color: t.muted,
                                        fontFeatures: YText.tabular)),
                              ]),
                              const SizedBox(height: 2),
                              // The bar is the part's own colour in the
                              // design tool's cost view.
                              Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: FractionallySizedBox(
                                      widthFactor: most <= 0
                                          ? 0
                                          : (p.budget / most).clamp(0.04, 1.0),
                                      child: Container(
                                          height: 5,
                                          decoration: BoxDecoration(
                                              color: costPartColors[p.part] ??
                                                  t.muted,
                                              borderRadius:
                                                  BorderRadius.circular(YRadius.pill))))),
                            ]),
                    ]);
                })),
            ]));
  }
}

/// How many findings wait in the issue list, the serious ones first.
class _IssuesTile extends StatelessWidget {
  const _IssuesTile({required this.figures, required this.onTap});
  final HouseFigures? figures;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final title = tr3('问题清单', 'Мәселелер тізімі', 'Список замечаний',
        'Issue list',
        ky: 'Маселелер тизмеси', uz: 'Muammolar roʻyxati');
    final f = figures;
    final n = f == null ? null : f.crit + f.warn;
    final crit = tr3('严重', 'Маңызды', 'Критично', 'Critical',
        ky: 'Олуттуу', uz: 'Jiddiy');
    final warn = tr3('建议改', 'Өзгерткен жөн', 'Стоит исправить',
        'Worth fixing',
        ky: 'Оңдоого татыктуу', uz: 'Tuzatish kerak');
    final detail = f == null || n == 0
        ? null
        // One kind: the big number already counts it.
        : f.crit == 0
            ? warn
            : f.warn == 0
                ? crit
                : '$crit ${f.crit} · $warn ${f.warn}';
    final hot = f != null && f.crit > 0;
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.25;
    return _Tile(
        key: const Key('home-issues'),
        color: n != null && n > 0 ? t.accentSoft : null,
        onTap: onTap,
        label: n == null ? title : '$title: $n',
        child: Row(children: [
          FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(n == null ? '—' : '$n',
                  style: display(
                          size: 38,
                          weight: FontWeight.w800,
                          color: hot ? t.crit : t.ink,
                          height: 1)
                      .copyWith(fontFeatures: YText.tabular))),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(title,
                    // Two lines while they fit beside the counts.
                    maxLines: detail != null && large ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: YText.labelStrong.copyWith(color: t.ink)),
                if (detail != null)
                  Text(detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: YText.caption.copyWith(color: t.muted)),
              ])),
        ]));
  }
}

/// A square way into one view of the house.
class _PictureTile extends StatelessWidget {
  const _PictureTile(
      {super.key,
      required this.icon,
      required this.label,
      required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    return _Tile(
        label: label,
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
        child: Column(children: [
          Expanded(child: Center(child: Icon(icon, size: 30, color: t.ink))),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: YText.caption
                  .copyWith(color: t.ink, fontWeight: FontWeight.w600)),
        ]));
  }
}

/// No house yet: the one thing to do is start one.
class _Start extends StatelessWidget {
  const _Start({required this.list, required this.height});
  final DesignList list;
  final double height;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    ButtonStyle style(Color bg, Color fg) => FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(_Tile.radius)));
    return ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: _Tile(
            key: const Key('home-start'),
            color: t.accent,
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Padding(
                      // Room for the floating notices and profile.
                      padding: const EdgeInsetsDirectional.only(end: 120),
                      child: Text(
                          tr3('还没有设计', 'Әзірге жоба жоқ', 'Проектов пока нет',
                              'No designs yet',
                              ky: 'Азырынча долбоор жок',
                              uz: 'Hozircha loyiha yoʻq'),
                          style: YText.title.copyWith(color: t.accentInk))),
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
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                        child: FilledButton.icon(
                            key: const Key('home-new'),
                            style: style(t.bg, t.ink),
                            onPressed: list.createFromTemplate,
                            icon: const Icon(YIcons.add, size: 20),
                            label: Text(
                                tr3('新建设计', 'Жаңа жоба', 'Новый проект',
                                    'New design',
                                    ky: 'Жаңы долбоор', uz: 'Yangi loyiha'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis))),
                    const SizedBox(width: 6),
                    Expanded(
                        child: FilledButton.icon(
                            key: const Key('home-example'),
                            style: style(t.accentInk.withValues(alpha: 0.12),
                                t.accentInk),
                            onPressed: () => list.createFromTemplate('kz'),
                            icon: const Icon(YIcons.openExternal, size: 18),
                            label: Text(
                                tr3('打开这个示例', 'Үлгіні ашу', 'Открыть пример',
                                    'Open the example',
                                    ky: 'Мисалды ачуу', uz: 'Namunani ochish'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis))),
                  ]),
                ])));
  }
}
