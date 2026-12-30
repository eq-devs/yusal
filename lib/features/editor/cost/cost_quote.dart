import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/cost/cost_structure.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/quote_column.dart';
import 'package:yusal/features/editor/cost/quote_parts.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// The house as its own quotation. One thing is looked at at a time, which
/// [HouseEditorState.costOpen] names; the house and the rows under it both
/// follow it:
///
/// - null, the whole house taken apart, by stage or by material;
/// - `stage:roof`, the house built up to that stage;
/// - `part:outerWalls`, the walls one by one, and `wall:…`, one of them;
/// - `line:roof/roofIns`, one thing a stage is made of;
/// - `mat:/rebar/Ø12`, a product over the house, `mat:found/rebar/Ø12` in
///   one stage of it;
/// - `try:roof/profiled`, another way of building, before it is chosen;
/// - `change`, what the plan came to since it was last looked at.
extension CostQuotePart on HouseEditorState {
  String? _open(String kind) => (costOpen ?? '').startsWith('$kind:')
      ? costOpen!.substring(kind.length + 1)
      : null;

  /// The stage looked at, while the estimate has it.
  String? get quoteStage {
    final s = _open('stage');
    return s != null && journeyFor(0).of(s) != null ? s : null;
  }

  String? get quoteWalls {
    final p = _open('part');
    return p == 'outerWalls' || p == 'innerWalls' ? p : null;
  }

  HouseWall? get quoteWall => _open('wall') == null ? null : wallAt(costOpen!);

  /// The whole wall any of whose pieces the page [what] names.
  HouseWall? wallAt(String what) {
    for (final inner in const [false, true]) {
      for (final w in houseWalls(history.present, derived, inner: inner)) {
        if (w.refs.any((r) => wallPageOf(r) == what)) return w;
      }
    }
    return null;
  }

  /// The product looked at and the stage it is narrowed to.
  ({QuoteGood good, String? stage})? get quoteGood {
    final id = _open('mat');
    if (id == null) return null;
    final cut = id.indexOf('/');
    if (cut < 0) return null;
    final g = quoteGoods(estimate)
        .where((g) => g.id == id.substring(cut + 1))
        .firstOrNull;
    if (g == null) return null;
    final s = id.substring(0, cut);
    return (good: g, stage: g.stages.contains(s) ? s : null);
  }

  CostChoice? get quoteTrial {
    final id = _open('try');
    if (id == null) return null;
    return costChoiceList()
        .where((c) => '${c.group}/${c.value.name}' == id && !c.current)
        .firstOrNull;
  }

  /// The page says itself what the change came to.
  bool get quoteSaysChange =>
      costLens == 'parts' &&
      (quoteChanging ||
          quoteTrial != null ||
          quoteHome && quoteWas != null && !quoteWasBrief);

  bool get quoteChanging => costOpen == 'change' && quoteWas != null;

  /// What the page is about; the whole house when what was open is gone.
  bool get quoteHome =>
      quoteStage == null &&
      quoteWalls == null &&
      quoteWall == null &&
      quoteLine == null &&
      quoteGood == null &&
      quoteTrial == null &&
      !quoteChanging;

  /// Where a page asked for by an older name is now: on a phone a part of
  /// the house is seen at the stage it is built in.
  String? quotePlace(String? what) {
    if (!phone || what == null || !what.startsWith('part:')) return what;
    final part = what.substring(5);
    if (part == 'outerWalls' || part == 'innerWalls') return what;
    final attic = history.present.roof.attic;
    final s =
        stageOfPart(estimate, part, (l) => partOfLine(l, attic: attic));
    return s == null ? null : 'stage:$s';
  }

  /// The name of what is open on the house, for the way back to it.
  String quoteName(String? what) {
    if (what == null) return priceName;
    if (costPageName(what) case final name?) return name;
    final at = what.indexOf(':') + 1;
    final id = what.substring(at);
    return switch (at == 0 ? what : what.substring(0, at - 1)) {
      'stage' => this.costStageName(id),
      'part' => costPartName(id),
      'wall' => wallAt(what) == null ? priceName : wallName(wallAt(what)!),
      'mat' => buyName(id.split('/').elementAtOrNull(1) ?? ''),
      'line' => costLineName(id.split('/').elementAtOrNull(1) ?? ''),
      'change' => changeName,
      _ => priceName,
    };
  }

  String get priceName =>
      tr3('价格', 'Баға', 'Цена', 'Price', ky: 'Баа', uz: 'Narx');
  String get changeName => tr3(
      '设计改了', 'Жоспар өзгерді', 'План изменился', 'The plan has changed',
      ky: 'План өзгөрдү', uz: 'Reja oʻzgardi');

  String wallName(HouseWall w) {
    final name = switch (w.side) {
      null => wallCostName(w.pieces.first),
      WallSide.front => tr3(
          '正面墙', 'Алдыңғы қабырға', 'Передняя стена', 'Front wall',
          ky: 'Алдыңкы дубал', uz: 'Old devor'),
      WallSide.back => tr3(
          '背面墙', 'Артқы қабырға', 'Задняя стена', 'Back wall',
          ky: 'Арткы дубал', uz: 'Orqa devor'),
      WallSide.left => tr3(
          '左侧墙', 'Сол жақ қабырға', 'Левая стена', 'Left wall',
          ky: 'Сол дубал', uz: 'Chap devor'),
      WallSide.right => tr3(
          '右侧墙', 'Оң жақ қабырға', 'Правая стена', 'Right wall',
          ky: 'Оң дубал', uz: 'Oʻng devor'),
    };
    final floors = history.present.floors;
    return [
      if (floors.length > 1) displayFloorName(floors[w.floor].name),
      w.number == null ? name : '$name ${w.number}',
    ].join(' · ');
  }

  // ------------------------------------------------------------- figures

  /// A sum in the rows: three figures from a million up, so that what
  /// stands under one another can be told apart and added up.
  String quoteSum(double v) => appLang == AppLang.zh && v >= 1e4 && v < 999500
      ? '${(v / 1e4).toStringAsFixed(1)}\u00a0万'
      : v < 999500 || appLang == AppLang.zh
      ? shortCash(v)
      : isEn
          ? '${(v / 1e6).toStringAsFixed(2)}M'
          : '${dec((v / 1e6).toStringAsFixed(2))} ${isUz ? 'mln' : 'млн'}'
              .replaceAll(' ', '\u00a0');

  String quoteCash(double v) =>
      '${currencySymbol(estimate.currency)}\u00a0${quoteSum(v)}';

  String quoteSigned(double v) =>
      '${v < 0 ? '−' : '+'}${quoteSum(v.abs())}';

  /// How many, as they are counted out: 355 bars, 8,5 m³.
  String quoteCount(double v, String unit) {
    final whole = (v - v.roundToDouble()).abs() < 0.005;
    final text = whole || v >= 100
        ? groupDigits(v.round())
        : dec(v.toStringAsFixed(v >= 10 ? 1 : 2));
    return '$text\u00a0${_countUnit(unit)}';
  }

  String _countUnit(String unit) =>
      const {'pcs', 'm', 'm2', 'm3', 'kg', 't', 'l', 'set'}.contains(unit)
          ? unitName(unit)
          : packName(unit);

  // -------------------------------------------------------------- the page

  Widget costMain() {
    final t = Tokens.of(context);
    final split = this.costParts();
    final list = costLens == 'list';
    final home = quoteHome;
    final stage = quoteStage;
    final walls = quoteWalls;
    final deciding = !list && (quoteTrial != null || quoteChanging);
    final line = quoteLine;
    // One wall is seen whole, with its sizes on it; everything else with
    // its prices beside it.
    final labels = list ? const <HouseLabel>[] : quoteLabels();
    final beside = labels.isNotEmpty;
    // What there is to know of the price is in sight with it.
    final notices = !home
        ? 0
        : [
            !split.estimate.complete,
            priceBookOld,
            quoteNews,
            costHeld.value != null,
          ].where((n) => n).length;
    return LayoutBuilder(builder: (context, box) {
      final h = box.maxHeight;
      final scale = MediaQuery.textScalerOf(context).scale(1);
      const rest = PhoneLayoutPart.dockGap;
      const dock = 12 + 56 + rest;
      final onRoad = home || stage != null || walls != null || line != null;
      final rail = onRoad ? QuoteRail.height : 0.0;
      // At the whole house all the room but the total under it; deeper, half
      // of the page, for there the rows are read with it.
      final scene = home
          ? math.max(
              190.0,
              h -
                  dock -
                  rail -
                  (92 + 60 * math.min(2, notices)) * math.max(1, scale))
          : (h * (beside ? 0.5 : 0.36) - (math.max(1, scale) - 1) * 70)
              .clamp(130.0, 460.0);
      final column = beside ? quoteColumn(context, box.maxWidth).width : 0.0;
      final page = list
          ? 'list'
          : home
              ? 'home'
              : stage != null
                  ? 'stage'
                  : line != null
                      ? 'line:${line.stage}'
                      : quoteTrial != null
                          ? 'change'
                          : quoteGood != null
                              ? 'mat:${quoteGood!.good.id}'
                              : costOpen!;
      final size = Size(box.maxWidth + column, scene);
      return Stack(children: [
        Positioned.fill(
            child: quoteSlide(
                page: page,
                child: list
                    ? shoppingPage()
                    : QuotePage(
                        key: ValueKey('quote-$page'),
                        start: quoteRead[costOpen ?? ''] ?? 0,
                        onRead: _read,
                        goTo: quoteGoTo,
                        padding: EdgeInsets.fromLTRB(
                            20,
                            scene + rail,
                            20,
                            deciding
                                ? 24
                                : dock + 28 + (changeNote == null ? 0 : 64)),
                        children: home
                            ? quoteHomeRows(split)
                            : quoteRows(split)))),
        if (!list)
          ValueListenableBuilder<double>(
              valueListenable: quoteScroll,
              builder: (context, read, house) {
                // The house gives way to the rows down to a part of its
                // height and stays there: what the sums are of is always in
                // sight.
                final least = math.min(scene / 2, 190.0);
                final top = scene - read.clamp(0.0, scene - least);
                return Stack(children: [
                  Positioned(
                      left: 0,
                      right: 0,
                      top: 0,
                      height: top,
                      child: ClipRect(
                          child: ColoredBox(
                              // As it is behind the house, so that made
                              // small it has no edges.
                              color: t.dark ? ScenePainter.skyHologram : t.bg,
                              child: OverflowBox(
                                  alignment: Alignment.topCenter,
                                  minHeight: scene,
                                  maxHeight: scene,
                                  // Without its prices it stands in the
                                  // middle.
                                  child: Transform.translate(
                                      offset: Offset(
                                          column /
                                              2 *
                                              (read / 60).clamp(0.0, 1.0) *
                                              (top / scene),
                                          0),
                                      child: Transform.scale(
                                          scale: top / scene,
                                          alignment: Alignment.topCenter,
                                          child: house)))))),
                  if (rail > 0)
                    Positioned(
                        left: 0,
                        right: 0,
                        top: top,
                        height: rail,
                        child: _rail(
                            stage ?? line?.stage ?? (home ? null : 'walls'))),
                ]);
              },
              // As much wider than the page at its start as the column takes
              // at its end: the middle of the view is then the middle of
              // what the column leaves.
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(
                    key: const Key('quote-house'),
                    left: -column,
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: RepaintBoundary(
                        child: ValueListenableBuilder<double>(
                            valueListenable: quoteOpen,
                            builder: (context, open, _) =>
                                quoteHouse(size, column, open, labels)))),
                if (home && !quoteTucked && costHeld.value == null)
                  Positioned(
                      left: 2,
                      top: math.max(0, (scene - QuotePull.size.height) / 2),
                      child: ValueListenableBuilder<double>(
                          valueListenable: quoteOpen,
                          builder: (context, open, _) => QuotePull(
                              key: const Key('quote-pull'),
                              open: open,
                              label: tr3('拆开房子', 'Үйді бөлшектеу',
                                  'Разобрать дом', 'Take the house apart',
                                  ky: 'Үйдү ажыратуу', uz: 'Uyni ajratish'),
                              onPull: (v) {
                                quotePulling = true;
                                quoteOpen.value = v;
                              },
                              onEnd: () {
                                if (quotePulling) {
                                  update(() => quotePulling = false);
                                }
                              },
                              onTap: () =>
                                  quoteOpen.value = open > 0.5 ? 0 : 1))),
              ])),
        // The page fades out over the bar, so no row is cut by it.
        if (!deciding) ...[
          Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: dock + 20,
              child: IgnorePointer(
                  child: DecoratedBox(
                      decoration: BoxDecoration(
                          gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              stops: const [0, 0.3],
                              colors: [t.bg.withValues(alpha: 0), t.bg]))))),
          Positioned(
              left: PhoneLayoutPart.sideGap,
              right: PhoneLayoutPart.sideGap,
              bottom: rest,
              height: 56,
              child: costDock()),
        ],
      ]);
    });
  }

  /// Up to where the rows begin: what the house had no room for is there.
  void quoteToRows() => quoteGoTo.value++;

  void _read(double at) {
    quoteScroll.value = at;
    // The numbers on the house go once it is made small.
    if (quoteTucked != at > 24) update(() => quoteTucked = at > 24);
  }

  Widget _rail(String? stage) {
    final j = journeyFor(0);
    return QuoteRail(
        key: const Key('quote-rail'),
        stops: [
          for (final s in j.stops)
            (
              id: s.stage,
              number: stageNumber(s.stage),
              name: this.costStageName(s.stage),
              amount: s.step.amount,
              said: quoteCash(s.step.amount)
            )
        ],
        at: j.stops.indexWhere((s) => s.stage == stage),
        label: tr3('建造阶段', 'Құрылыс кезеңі', 'Этап стройки', 'Building stage',
            ky: 'Курулуш баскычы', uz: 'Qurilish bosqichi'),
        whole: costFigure(estimate),
        // Along the building, not deeper: back goes where it went before.
        onChanged: (i) => stage == null
            ? openStop(j.stops[i].stage)
            : swapCost('stage:${j.stops[i].stage}'));
  }

  /// What is opened comes in from the right, what is gone back to from the
  /// left.
  Widget quoteSlide({required String page, required Widget child}) {
    final from = quoteBack ? -1.0 : 1.0;
    final now = ValueKey('quote-slide-$page');
    return ClipRect(
        child: AnimatedSwitcher(
            duration: Motion.reduced(context) ? Duration.zero : Motion.enter,
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                    position: a.drive(Tween(
                        begin: Offset(child.key == now ? from * 0.25 : -from * 0.25, 0),
                        end: Offset.zero)),
                    child: child)),
            child: KeyedSubtree(key: now, child: child)));
  }

  // -------------------------------------------------------------- the home

  List<Widget> quoteHomeRows(CostBreakdown split) {
    final t = Tokens.of(context);
    final e = split.estimate;
    return [
      Semantics(
          button: true,
          child: InkWell(
              key: const Key('cost-scope-open'),
              borderRadius: BorderRadius.circular(8),
              onTap: openScope,
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      children: [
                        // Smaller rather than broken between its figures.
                        FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                                costFigure(e).replaceAll(' ', '\u00a0'),
                                key: const Key('cost-total'),
                                style: TextStyle(
                                    fontSize: 32,
                                    height: 1.2,
                                    letterSpacing: -0.5,
                                    fontWeight: FontWeight.w700,
                                    color: t.ink,
                                    fontFeatures: quoteFigures))),
                        ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 32),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Flexible(
                                  child: Text(
                                      [
                                        scopeName(history.present.extras.cost
                                            .details.scope),
                                        if (e.complete && e.high > e.low)
                                          range(e),
                                      ].join(', '),
                                      key: const Key('cost-scope-line'),
                                      style: TextStyle(
                                          fontSize: 14,
                                          color: t.muted,
                                          fontFeatures: quoteFigures))),
                              Icon(YIcons.chevronRight,
                                  size: 16, color: t.muted),
                            ])),
                      ])))),
      if (e.gaps.isNotEmpty)
        structureNotice(e.gaps, key: const Key('cost-structure-gaps')),
      if (e.missing.isNotEmpty)
        QuoteNotice(
            key: const Key('cost-gaps'),
            icon: YIcons.warning,
            warn: true,
            text: tr3(
                '${e.missing.length} 种材料没有价格',
                '${e.missing.length} материалдың бағасы жоқ',
                'Без цены материалов: ${e.missing.length}',
                'Materials without a price: ${e.missing.length}',
                ky: '${e.missing.length} материалдын баасы жок',
                uz: '${e.missing.length} ta material narxsiz'),
            onTap: () => openCostPage('gaps')),
      if (priceBookOld)
        QuoteNotice(
            key: const Key('cost-prices-old'),
            icon: YIcons.refresh,
            warn: true,
            text: priceBook == null
                ? tr3('没连上地区价格，点此重试', 'Аймақ бағасы жүктелмеді, қайталау',
                    'Цены региона не загрузились, повторить',
                    'Regional prices did not load. Try again',
                    ky: 'Аймак баасы жүктөлгөн жок, кайталоо',
                    uz: 'Hudud narxi yuklanmadi, qaytarish')
                : tr3('地区价格是上次存的，点此更新', 'Аймақ бағасы бұрынғы, жаңарту',
                    'Цены региона с прошлого раза, обновить',
                    'Regional prices are from last time. Update',
                    ky: 'Аймак баасы мурунку, жаңыртуу',
                    uz: 'Hudud narxi avvalgi, yangilash'),
            onTap: retryPrices),
      if (quoteWas case final was? when quoteNews)
        QuoteNotice(
            key: const Key('quote-changed'),
            icon: YIcons.swap,
            text: changeName,
            value: quoteSigned(e.total - was.estimate.total),
            less: e.total < was.estimate.total,
            onTap: () => openCostPage('change')),
      if (costHeld.value case final money?) _reach(money),
      QuoteTabs(
          at: quoteByGoods ? 1 : 0,
          names: [
            tr3('按工程', 'Құрылысы', 'Что строим', 'By stage',
                ky: 'Курулушу', uz: 'Qurilishi'),
            tr3('按材料', 'Материалы', 'Из чего', 'By material',
                ky: 'Материалы', uz: 'Materiali'),
          ],
          keys: const ['quote-by-stage', 'quote-by-goods'],
          onChanged: (i) => update(() => quoteByGoods = i == 1)),
      ...quoteByGoods ? _byGoods(e) : _byStage(e),
    ];
  }

  /// How far the money the assistant was told of goes; the house shows it.
  Widget _reach(int money) {
    final j = journeyFor(money);
    final cash = costShort(money, estimate.currency);
    return QuoteNotice(
        key: const Key('quote-reach'),
        icon: YIcons.close,
        text: '$cash: ${costVerdict(j)}',
        onTap: () => update(() => costHeld.value = null));
  }

  /// The plan has changed the price and nobody has looked at it yet.
  bool get quoteNews {
    final was = quoteWas;
    return was != null &&
        !quoteWasBrief &&
        (estimate.total - was.estimate.total).abs() >= 1000;
  }

  String get leftOutName => tr3(
      '不包含', 'Есепке кірмейді', 'Не входит', 'Not included',
      ky: 'Эсепке кирбейт', uz: 'Hisobga kirmaydi');

  List<Widget> _byStage(CostEstimate e) {
    final j = journeyFor(0);
    final top = j.stops.fold(1.0, (m, s) => math.max(m, s.step.amount));
    return [
      for (final s in quoteOrder)
        if (j.of(s) case final stop?)
          QuoteRow(
              key: ValueKey('cost-stage-$s'),
              number: stageNumber(s),
              name: this.costStageName(s),
              share: stop.step.amount / top,
              value: stop.complete
                  ? shortCash(stop.step.amount)
                  : stop.step.amount < 1
                      ? awaitingQuoteLabel
                      : atLeast(shortCash(stop.step.amount)),
              onTap: () => openStop(s))
        else
          QuoteRow(
              key: ValueKey('cost-stage-$s'),
              number: stageNumber(s),
              name: s == 'handover'
                  ? tr3('验收入住', 'Қабылдау, кіру', 'Приёмка и въезд',
                      'Handover and moving in',
                      ky: 'Кабыл алуу, кирүү', uz: 'Qabul qilish, koʻchish')
                  : this.costStageName(s),
              value: s == 'handover' ? '' : leftOutName,
              faint: true,
              onTap: s == 'handover' ? null : openScope),
    ];
  }

  List<Widget> _byGoods(CostEstimate e) {
    final made = costMakeup(e);
    return [
      ...goodsRows(quoteGoods(e), first: 9),
      ...makeupRows(made, e),
    ];
  }

  /// Products with how many and for how much, the first of them until the
  /// rest is asked for.
  List<Widget> goodsRows(List<QuoteGood> goods,
      {String? stage, required int first}) {
    final here = costOpen ?? '';
    final all = quoteMore.contains(here) || goods.length <= first + 1;
    final shown = all ? goods : goods.take(first).toList();
    final rest = goods.skip(shown.length).toList();
    final names = <String, int>{};
    for (final g in goods) {
      names[g.key] = (names[g.key] ?? 0) + 1;
    }
    return [
      for (final g in shown)
        QuoteRow(
            key: ValueKey('quote-good-${g.id}'),
            name: buyName(g.key),
            // Two of a name are told apart by their size, or by where
            // they go.
            note: g.detail.isNotEmpty
                ? g.detail
                : names[g.key]! > 1
                    ? g.stages.map(costStageShort).join(', ')
                    : '',
            amount: quoteCount(g.count, g.unit),
            value: g.priced ? quoteSum(g.total) : awaitingQuoteLabel,
            warn: !g.priced,
            onTap: () => openCostPage('mat:${stage ?? ''}/${g.id}')),
      if (rest.isNotEmpty)
        QuoteRow(
            key: const Key('quote-goods-rest'),
            name: tr3(
                '还有 ${rest.length} 样材料',
                'Тағы ${rest.length} материал',
                'Ещё материалов: ${rest.length}',
                '${rest.length} more materials',
                ky: 'Дагы ${rest.length} материал',
                uz: 'Yana ${rest.length} ta material'),
            value: quoteSum(rest.fold(0.0, (s, g) => s + g.total)),
            more: true,
            onTap: () => update(() => quoteMore.add(here))),
    ];
  }

  /// What is not bought: the hands, the services and the reserve.
  List<Widget> makeupRows(CostMakeup made, CostEstimate e) => [
        const SizedBox(height: 8),
        if (made.labour > 0)
          QuoteRow(
              key: const Key('cost-stage-labour'),
              name: labourName,
              value: quoteSum(made.labour),
              low: true),
        if (made.services > 0)
          QuoteRow(
              key: const Key('cost-stage-services'),
              name: servicesName,
              value: quoteSum(made.services),
              low: true),
        if (made.reserve > 0)
          QuoteRow(
              key: const Key('cost-stage-reserve'),
              name: e.reserveOnMaterials
                  ? reserveName
                  : '$reserveName ${e.contingencyPct}%',
              value: quoteSum(made.reserve),
              low: true),
      ];

  // --------------------------------------------------- a tap on the house

  /// The house and its list are one: a tap on either opens the same page,
  /// and a tap beside the house goes back.
  void pickOnHouse(SourceRef? source) {
    if (source == null) {
      if (costOpen != null) {
        Haptic.tick();
        costBackStep();
      }
      return;
    }
    final part =
        source is RoomSource || source is StairSource ? 'floors' : partOfSource(source);
    if (part == null) return;
    final at = costOpen;
    void go(String what) {
      if (what == costOpen) return;
      Haptic.tick();
      openCostPage(what);
    }

    if (source is OpeningSource && at != null) {
      final o = [
        for (final f in history.present.floors)
          for (final o in f.openings)
            if (o.id == source.openingId) o
      ].firstOrNull;
      final g = o == null
          ? null
          : quoteGoods(estimate, 'openings')
              .where((g) => g.detail.startsWith('${o.width}×${o.height}'))
              .firstOrNull;
      if (g != null) return go('mat:/${g.id}');
    }
    final place = quotePlace('part:$part');
    if (place == null) return;
    final stage = place.startsWith('stage:') ? place.substring(6) : 'walls';
    // At a product, the part asks how much of it goes there.
    if (quoteGood case (:final good, stage: final only)
        when only != stage &&
            good.stages.length > 1 &&
            good.stages.contains(stage)) {
      return swapCost('mat:$stage/${good.id}');
    }
    if (source is WallSource &&
        (quoteWall != null || quoteWalls != null || quoteStage == 'walls') &&
        wallAt(wallPageOf(source.wall)) != null) {
      final to = wallPageOf(wallAt(wallPageOf(source.wall))!.ref);
      return quoteWall != null ? swapCost(to) : go(to);
    }
    go('stage:$stage');
  }

}
