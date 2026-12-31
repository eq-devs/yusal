import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/cost_structure.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/analysis/market_list.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// What opens over a stage when a thing of it is tapped: its price, another
/// way, that it is bought. The stage stays where it was under it.
extension PriceSheetPart on HouseEditorState {
  String get anotherWay => tr3(
      '换一种做法', 'Басқаша салу', 'Сделать иначе', 'Build it another way',
      ky: 'Башкача куруу', uz: 'Boshqacha qurish');

  /// Over the page; [build] is called again once something in it changed.
  Future<void> _sheet(
          Widget Function(BuildContext context, VoidCallback again) build) =>
      showMotionSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (context) => StatefulBuilder(
              builder: (context, again) => SafeArea(
                  child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: build(context, () {
                        if (context.mounted) again(() {});
                      })))));

  Future<void> openGood(String stage, String id) =>
      _sheet((context, again) {
        final t = Tokens.of(context);
        final g = quoteGoods(estimate, stage)
            .where((g) => g.id == id)
            .firstOrNull;
        final item =
            stageItems(stage).where((i) => i.id == id).firstOrNull;
        if (g == null || item == null) return const SizedBox(height: 40);
        final c = g.first;
        final l = c.line;
        final cur = estimate.currency;
        final got = goodsGot;
        final need = g.rows.fold(0.0, (s, r) => s + r.line.quantity);
        final used = g.rows.fold(0.0,
            (s, r) => s + r.line.parts.values.fold(0.0, (a, v) => a + v));
        final begun = g.rows.any((r) => (got[r] ?? 0) > 0);
        final done = boughtAll(g.group, got);
        final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
        final masonry = MasonryUnit.values.any((u) => u.key == g.key);
        final ways = [
          for (final w in waysOf(stage))
            if (g.parts.contains(w.part)) w
        ];
        Future<void> after(Future<void> Function() what) async {
          await what();
          again();
        }

        final buttons = [
          if (masonry || ways.isNotEmpty)
            _button(context,
                key: const Key('good-ways'),
                name: masonry
                    ? tr3('换一种砖', 'Басқа блок', 'Другой блок', 'Another block',
                        ky: 'Башка блок', uz: 'Boshqa blok')
                    : anotherWay, onTap: () async {
              final inner = !item.uses.contains('masonryExt');
              if (masonry && priceWorkOn) {
                // Set beside what the house has before anything changes.
                Navigator.pop(context);
                openCostPage('beside:${inner ? 'innerUnit' : 'outerUnit'}');
              } else if (masonry) {
                await after(() => pickHouseMasonry(inner: inner));
              } else {
                Navigator.pop(context);
                await openWays(ways);
              }
            }),
          _button(context,
              key: const Key('good-bought'),
              main: !done,
              name: done
                  ? tr3('取消已买', 'Алынбады деу', 'Ещё не куплено',
                      'Not bought yet',
                      ky: 'Алына элек', uz: 'Hali olinmagan')
                  : tr3('买好了', 'Алдым', 'Куплено', 'Bought',
                      ky: 'Алдым', uz: 'Oldim'),
              onTap: () => after(() => tickGoods(g.group, got))),
        ];
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                StagePhoto(g.key, detail: g.detail, size: large ? 84 : 124),
                const SizedBox(width: 8),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(item.name,
                          key: const Key('good-name'),
                          style: TextStyle(
                              fontSize: 20,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: t.ink)),
                      if (item.note.isNotEmpty)
                        Text(item.note,
                            style: TextStyle(fontSize: 15, color: t.muted)),
                      const SizedBox(height: 6),
                      Text.rich(
                          key: const Key('good-count'),
                          TextSpan(children: [
                            TextSpan(
                                text: item.count,
                                style: const TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w700)),
                            TextSpan(
                                text: '\u00a0${item.unit}',
                                style: const TextStyle(fontSize: 15)),
                          ]),
                          style: TextStyle(
                              color: t.ink, fontFeatures: quoteFigures)),
                    ])),
              ]),
              const SizedBox(height: 10),
              // Where the number comes from, where it is more than is seen.
              if (used > 0 && need - used > 0.005) ...[
                factRow(
                    tr3('图纸上要用', 'Сызба бойынша', 'По чертежу',
                        'By the drawings',
                        ky: 'Чийме боюнча', uz: 'Chizma boʻyicha'),
                    quoteCount(used, l.unit)),
                factRow(
                    '${tr3('损耗', 'Қосымша қор', 'Запас', 'Spare', ky: 'Кошумча запас', uz: 'Zaxira')} ${l.waste}%',
                    '+${quoteCount(need - used, l.unit)}'),
              ],
              if (l.packs != null && l.packSize != null)
                factRow(
                    '1 ${packName(l.pack)}',
                    quoteCount(l.packSize!, l.unit)),
              Divider(height: 1, color: t.line),
              Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      children: [
                        Text(
                            tr3(
                                '1 ${unitName(c.unit)}的价格',
                                '1 ${unitName(c.unit)} бағасы',
                                'Цена за 1 ${unitName(c.unit)}',
                                'Price of 1 ${unitName(c.unit)}',
                                ky: '1 ${unitName(c.unit)} баасы',
                                uz: '1 ${unitName(c.unit)} narxi'),
                            style: TextStyle(fontSize: 16, color: t.ink)),
                    Material(
                        color: softFill(t),
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                            key: const Key('quote-price'),
                            onTap: () =>
                                after(() => editMaterialPrice(c, cur)),
                            child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 48),
                                child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16),
                                    child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(child: Text(
                                              c.price == null
                                                  ? awaitingQuoteLabel
                                                  : costCash(c.price!, cur),
                                              style: TextStyle(
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w700,
                                                  color: t.ink,
                                                  fontFeatures: quoteFigures))),
                                          const SizedBox(width: 10),
                                          Icon(YIcons.edit,
                                              size: 18, color: t.ink),
                                        ]))))),
                  ])),
              if (c.price != null)
                Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(costSourceName(c.source),
                        style: TextStyle(fontSize: 13, color: t.muted))),
              if (g.priced)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      children: [
                        Text(
                              tr3('总共', 'Барлығы', 'Всего', 'In all',
                                  ky: 'Баары', uz: 'Jami'),
                              style: TextStyle(fontSize: 16, color: t.ink)),
                      Text(item.money,
                          key: const Key('good-amount'),
                          style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: t.ink,
                              fontFeatures: quoteFigures)),
                    ])),
              if (begun || done)
                factRow(
                    tr3('已买', 'Алынды', 'Куплено', 'Bought',
                        ky: 'Алынды', uz: 'Olindi'),
                    boughtText(g.group, got),
                    key: const Key('good-got'),
                    color: done ? t.ok : null,
                    onTap: () => after(() => recordBought(g.group))),
              const SizedBox(height: 14),
              large
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                          for (final b in buttons) ...[
                            b,
                            const SizedBox(height: 10)
                          ]
                        ])
                  : Row(children: [
                      for (final (i, b) in buttons.indexed) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(child: b),
                      ]
                    ]),
            ]);
      });

  Widget _button(BuildContext context,
      {required Key key,
      required String name,
      required VoidCallback onTap,
      bool main = false}) {
    final t = Tokens.of(context);
    return FilledButton(
        key: key,
        style: FilledButton.styleFrom(
            backgroundColor: main ? t.ink : softFill(t),
            foregroundColor: main ? t.bg : t.ink,
            minimumSize: const Size(0, 54),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16))),
        onPressed: () {
          Haptic.tick();
          onTap();
        },
        child: Text(name,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)));
  }

  /// The other ways, each with what it does to the whole house. A tap
  /// tries one; nothing changes yet.
  Future<void> openWays(List<CostChoice> ways) async {
    final to = await showMotionSheet<CostChoice>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
            child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.8),
                child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(anotherWay,
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          for (final c in ways)
                            QuoteRow(
                                key: ValueKey('try-${c.group}-${c.value.name}'),
                                name: costChoiceName(c),
                                note: costGroupName(c.group),
                                value: c.delta.abs() < 500
                                    ? '0'
                                    : quoteSigned(c.delta),
                                less: c.delta < -500,
                                icon: costCautionTexts(c.group, c.value).isEmpty
                                    ? null
                                    : YIcons.warning,
                                onTap: () => Navigator.pop(context, c)),
                        ])))));
    if (to != null && mounted) {
      openCostPage(
          '${priceWorkOn ? 'beside' : 'try'}:${to.group}/${to.value.name}');
    }
  }

  /// One wall: how long and high, what it is laid from and what it takes.
  Future<void> openWall(WallRef ref) => _sheet((context, again) {
        final t = Tokens.of(context);
        final w = [
          for (final inner in const [false, true])
            ...houseWalls(history.present, derived, inner: inner)
        ].where((w) => w.refs.contains(ref)).firstOrNull;
        if (w == null) return const SizedBox(height: 40);
        final cost = quoteWallCost(w);
        return Column(
            key: const Key('wall-sheet'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(wallName(w),
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: t.ink)),
              Text(
                  '${quoteCount(w.length / 1000, 'm')} × ${quoteCount(w.height / 1000, 'm')}, '
                  '${quoteCount(w.net, 'm2')}',
                  style: TextStyle(
                      fontSize: 15,
                      color: t.muted,
                      fontFeatures: quoteFigures)),
              const SizedBox(height: 6),
              Text.rich(
                  key: const Key('wall-blocks'),
                  TextSpan(children: [
                    TextSpan(
                        text: '≈${countOf(cost.blocks + 0.0, 'pcs').$1}',
                        style: const TextStyle(
                            fontSize: 28, fontWeight: FontWeight.w700)),
                    TextSpan(
                        text: '\u00a0${countOf(0, 'pcs').$2}',
                        style: const TextStyle(fontSize: 15)),
                  ]),
                  style: TextStyle(color: t.ink, fontFeatures: quoteFigures)),
              const SizedBox(height: 8),
              ...wallMasonryRows(w, after: again),
              Divider(height: 1, color: t.line),
              factRow(
                  tr3('在平面图上看', 'Жоспарда көру', 'Показать на плане',
                      'Show on the plan',
                      ky: 'Планда көрүү', uz: 'Rejada koʻrish'),
                  '',
                  key: const Key('cost-wall-plan'), onTap: () {
                Navigator.pop(context);
                wallToPlan(w);
              }),
            ]);
      });
}
