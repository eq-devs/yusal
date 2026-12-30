import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/cost/cost_structure.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render2d/structure_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/service/settings/settings.dart';

/// The price of the house on one screen: what it comes to, the house taken
/// apart, and its stages, each with what there is most of in it.
extension PriceHomePart on HouseEditorState {
  /// A price page over the whole screen, behind the clock too.
  Widget priceFrame(StageLook look, Widget child) => StageScope(
      look: look,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: look.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: Material(
              color: look.bg,
              child: DefaultTextStyle.merge(
                  style: TextStyle(color: look.ink), child: child))));

  Widget priceButton(
          {required Key key,
          required String name,
          required IconData icon,
          required VoidCallback onTap,
          int turns = 0}) =>
      Builder(
          builder: (context) => IconButton(
              key: key,
              tooltip: name,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              padding: EdgeInsets.zero,
              onPressed: onTap,
              icon: RotatedBox(
                  quarterTurns: turns,
                  child: Icon(icon,
                      size: 22, color: StageLook.of(context).ink))));

  Widget priceBack() => priceButton(
      key: const Key('price-back'),
      name: MaterialLocalizations.of(context).backButtonTooltip,
      icon: YIcons.arrowLeft,
      onTap: () => Navigator.maybePop(context));

  /// Two storeys, 240 m².
  String get houseSize {
    final n = history.present.floors.length;
    final area = derived.floors.fold(
        0.0,
        (s, f) =>
            s + f.base.roomGeometry.fold(0.0, (a, r) => a + r.nominalArea));
    return [
      switch (n) {
        1 => tr3('单层', '1 қабат', '1 этаж', '1 storey',
            ky: '1 кабат', uz: '1 qavat'),
        2 => tr3('两层楼', '2 қабат', '2 этажа', '2 storeys',
            ky: '2 кабат', uz: '2 qavat'),
        _ => tr3('$n 层', '$n қабат', 'Этажей: $n', '$n storeys',
            ky: '$n кабат', uz: '$n qavat'),
      },
      '${(area / 1e6).round()}\u00a0$unitM2',
    ].join(' · ');
  }

  Widget priceHome() => priceFrame(
      StageLook.home,
      Builder(builder: (context) {
        final e = estimate;
        final k = StageLook.of(context);
        final j = journeyFor(0);
        final most = j.stops.fold(1.0, (m, s) => math.max(m, s.step.amount));
        final top = Column(children: [
          SizedBox(height: safeInsets.top),
          Row(children: [
            const SizedBox(width: 6),
            priceBack(),
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(houseSize,
                            key: const Key('price-size'),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600))))),
            priceButton(
                key: const Key('cost-lens-list'),
                name: marketListTitle,
                icon: YIcons.list,
                onTap: openList),
            priceButton(
                key: const Key('editor-more'),
                name: '更多操作'.trKey('Басқа әрекеттер', 'Другие действия',
                    'More actions', 'Дагы аракеттер', 'Boshqa amallar'),
                icon: YIcons.more,
                turns: 1,
                onTap: phoneMore),
            const VoiceSlot(),
            const SizedBox(width: 8),
          ]),
          ...priceHead(e, k),
        ]);
        final rows = Column(children: [
          for (final s in quoteOrder)
            if (j.of(s) case final stop?)
              _StageLine(
                  key: ValueKey('cost-stage-$s'),
                  number: stageNumber(s),
                  name: this.costStageName(s),
                  much: keyAmount(s),
                  price: stop.step.amount < 1 && !stop.complete
                      ? awaitingQuoteLabel
                      : stop.complete
                          ? groupDigits(stop.step.amount.round())
                          : atLeast(groupDigits(stop.step.amount.round())),
                  share: stop.step.amount / most,
                  onTap: () => openStop(s))
            else if (s != 'handover' && s != 'site')
              _StageLine(
                  key: ValueKey('cost-stage-$s'),
                  number: stageNumber(s),
                  name: this.costStageName(s),
                  price: leftOutName,
                  onTap: openScope),
          SizedBox(height: 6 + safeInsets.bottom),
        ]);
        return LayoutBuilder(
            builder: (context, box) => QuoteKeep(
                start: quoteRead[''] ?? 0,
                onRead: (v) => quoteRead[''] = v,
                child: _HomeFit(high: box.maxHeight, children: [
                  top,
                  DecoratedBox(
                      decoration: const BoxDecoration(
                          gradient: RadialGradient(
                              radius: 0.62,
                              colors: [Color(0xff3a2a1f), Color(0x003a2a1f)])),
                      child: LayoutBuilder(
                          builder: (context, room) => RepaintBoundary(
                              child: ValueListenableBuilder<int?>(
                                  valueListenable: costHeld,
                                  builder: (context, _, __) => priceHomeHouse(
                                      context, room.biggest))))),
                  rows,
                ])));
      }));

  /// What the house costs by [e], what that is for, and what there is to
  /// know of it.
  List<Widget> priceHead(CostEstimate e, StageLook k) {
    final sum = costCash(e.total.round(), e.currency);
    return [
      StageTap(
          key: const Key('cost-scope-open'),
          onTap: openScope,
          child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Column(children: [
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(e.complete ? sum : atLeast(sum),
                        key: const Key('cost-total'),
                        style: const TextStyle(
                            fontSize: 42,
                            height: 1.15,
                            letterSpacing: -1.2,
                            fontWeight: FontWeight.w700,
                            fontFeatures: stageFigures))),
                Text(
                    [
                      scopeName(history.present.extras.cost.details.scope),
                      if (e.complete && e.high > e.low) range(e),
                    ].join(' · '),
                    key: const Key('cost-scope-line'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 15,
                        color: k.soft,
                        fontFeatures: stageFigures)),
              ]))),
      ..._homeNotices(e),
    ];
  }

  /// What there is to know of the price, in sight with it.
  List<Widget> _homeNotices(CostEstimate e) {
    return [
      if (e.gaps.isNotEmpty)
        StageNotice(
            key: const Key('cost-structure-gaps'),
            icon: YIcons.warning,
            text: '$noDataName: ${gapNames(e.gaps)}',
            onTap: () => openCostPage('structure')),
      if (e.missing.isNotEmpty)
        StageNotice(
            key: const Key('cost-gaps'),
            icon: YIcons.warning,
            text: tr3(
                '${e.missing.length} 种材料没有价格',
                '${e.missing.length} материалдың бағасы жоқ',
                'Без цены материалов: ${e.missing.length}',
                'Materials without a price: ${e.missing.length}',
                ky: '${e.missing.length} материалдын баасы жок',
                uz: '${e.missing.length} ta material narxsiz'),
            onTap: () => openCostPage('gaps')),
      if (priceBookOld)
        StageNotice(
            key: const Key('cost-prices-old'),
            icon: YIcons.refresh,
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
        StageNotice(
            key: const Key('quote-changed'),
            icon: YIcons.swap,
            text: changeName,
            value: quoteSigned(e.total - was.estimate.total),
            onTap: () => openCostPage('change')),
      if (costHeld.value case final money?)
        StageNotice(
            key: const Key('quote-reach'),
            icon: YIcons.close,
            text:
                '${costShort(money, e.currency)}: ${costVerdict(journeyFor(money))}',
            onTap: () => update(() => costHeld.value = null)),
    ];
  }

  String get leftOutName => tr3(
      '不包含', 'Есепке кірмейді', 'Не входит', 'Not included',
      ky: 'Эсепке кирбейт', uz: 'Hisobga kirmaydi');

  /// What a stage has most of, in as few words as it takes. Empty where
  /// there is no one such thing.
  String keyAmount(String stage) {
    final e = estimate;
    final goods = quoteGoods(e, stage);
    String of(String name, double v, String unit, {bool about = false}) =>
        v <= 0 ? '' : '$name ${about ? '≈\u00a0' : ''}${quoteCount(v, unit)}';
    String line(String key) {
      final l = e.lines.where((l) => !l.custom && l.key == key).firstOrNull;
      return l == null
          ? ''
          : of(lineName(key), l.quantity.ceilToDouble(), l.unit,
              about: l.estimated);
    }

    String good(Iterable<String> keys) {
      final g = goods.where((g) => keys.contains(g.key)).firstOrNull;
      if (g == null) return '';
      final used = g.rows.fold(
          0.0,
          (s, c) => s + c.line.parts.values.fold(0.0, (a, v) => a + v));
      // The short name: beside it is little room.
      return of(buyName(g.key).replaceFirst(RegExp(r'\s*\([^)]*\)$'), ''),
          (used > 0 ? used : g.first.line.quantity)
          .roundToDouble(), g.first.line.unit);
    }

    switch (stage) {
      case 'prep':
        final l = e.lines
            .where((l) => !l.custom && l.key == 'delivery')
            .firstOrNull;
        if (l == null || l.quantity <= 0) return '';
        return '${lineName('delivery')} '
            '${l.estimated ? '≈\u00a0' : ''}${l.quantity.ceil()}\u00a0$tripsName';
      case 'found':
        final spec = history.present.extras.foundation;
        if (spec.type != FoundationType.strip) return good(const ['concrete']);
        final f = foundationTakeoff(history.present, derived);
        return of(stripName, (f.mainLength + f.partitionLength) / 1000, 'm');
      case 'walls':
        final n = goods.fold(0.0, (s, g) => s + (blocksOf(g) ?? 0));
        return of(
            tr3('砌块', 'Блок', 'Блоки', 'Blocks', ky: 'Блок', uz: 'Blok'),
            n.roundToDouble(),
            'pcs',
            about: true);
      case 'roof':
        // The covering is the dearest of what is spread over it.
        final over = {
          for (final i in stageItems('roof'))
            if (i.group == 'cover') i.id
        };
        final top = goods
            .where((g) => over.contains(g.id) && g.first.line.unit == 'm2')
            .fold<QuoteGood?>(
                null, (m, g) => m == null || g.total > m.total ? g : m);
        return top == null ? '' : good([top.key]);
      case 'openings':
        final n = [
          for (final f in history.present.floors)
            for (final o in f.openings)
              if (o.kind != OpeningKind.door) o
        ].length;
        return of(windowsName, n + 0.0, 'pcs');
      case 'mep':
        return line('radiator');
      case 'finish':
        return good(const ['laminate']);
    }
    return '';
  }

  /// A line of the estimate by its name alone, without its unit.
  String lineName(String key) =>
      costLineName(key).replaceFirst(RegExp(r'\s*\([^)]*\)$'), '');
  String get tripsName =>
      tr3('车', 'рейс', 'рейс.', 'trips', ky: 'рейс', uz: 'reys');

  String get stripName => tr3('条形基础', 'Таспалы іргетас', 'Лента',
      'Strip footing',
      ky: 'Тасма пайдубал', uz: 'Lentali poydevor');
  String get windowsName =>
      tr3('窗', 'Терезе', 'Окна', 'Windows', ky: 'Терезе', uz: 'Deraza');

  /// How many blocks or bricks [g] is, though it is sold by volume; null
  /// when it is not what a wall is laid from.
  double? blocksOf(QuoteGood g) {
    if (!MasonryUnit.values.any((u) => u.key == g.key)) return null;
    if (g.unit != 'm3') return g.count;
    final size = sizesOf(g.detail);
    if (size.length < 3) return null;
    return (g.count / (size[0] * size[1] * size[2] / 1e9)).roundToDouble();
  }
}

/// A stage on the first page: its number, what there is of it, what it
/// costs, and how much of the whole that is.
class _StageLine extends StatelessWidget {
  const _StageLine(
      {super.key,
      required this.number,
      required this.name,
      this.much = '',
      required this.price,
      this.share,
      required this.onTap});
  final int number;
  final String name;
  final String much;
  final String price;
  final double? share;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    final out = share == null;
    final nameStyle = TextStyle(
        fontSize: 16,
        height: 1.2,
        fontWeight: FontWeight.w600,
        color: out ? k.soft : k.ink);
    final muchStyle =
        TextStyle(fontSize: 13.5, color: k.soft, fontFeatures: stageFigures);
    final priceStyle = TextStyle(
        fontSize: out ? 14 : 16,
        fontWeight: out ? FontWeight.w400 : FontWeight.w600,
        color: out ? k.soft : k.ink,
        fontFeatures: stageFigures);
    final scaler = MediaQuery.textScalerOf(context);
    double wide(String s, TextStyle style) {
      final p = TextPainter(
          text: TextSpan(
              text: s, style: DefaultTextStyle.of(context).style.merge(style)),
          textScaler: scaler,
          textDirection: TextDirection.ltr)
        ..layout();
      return p.width;
    }

    final room = MediaQuery.sizeOf(context).width - 40 - 24 * scaler.scale(1);
    final both = wide(name, nameStyle) + wide(price, priceStyle) + 12;
    // Half a word helps nobody: it is said whole or not at all.
    final fits = much.isNotEmpty && both + wide(much, muchStyle) + 12 <= room;
    return StageTap(
        onTap: onTap,
        radius: 0,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(children: [
              ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(children: [
                    SizedBox(
                        width: 24 * scaler.scale(1),
                        child: Text('$number',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: out ? k.soft : StageLook.point,
                                fontFeatures: stageFigures))),
                    Expanded(
                        child: both > room
                            ? Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 12,
                                children: [
                                    Text(name, style: nameStyle),
                                    Text(price, style: priceStyle),
                                  ])
                            : Row(children: [
                                Text(name, style: nameStyle),
                                if (fits) ...[
                                  const SizedBox(width: 9),
                                  Text(much, style: muchStyle),
                                ],
                                const Spacer(),
                                Text(price, style: priceStyle),
                              ])),
                  ])),
              SizedBox(
                  height: 2,
                  child: ColoredBox(
                      color: Color.lerp(k.bg, k.ink, 0.12)!,
                      child: out
                          ? const SizedBox.expand()
                          : Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FractionallySizedBox(
                                  widthFactor: share!.clamp(0.01, 1.0),
                                  child: const ColoredBox(
                                      color: StageLook.point,
                                      child: SizedBox.expand()))))),
            ])));
  }
}

/// A page read from where it was left.
class QuoteKeep extends StatefulWidget {
  const QuoteKeep(
      {super.key,
      required this.start,
      required this.onRead,
      required this.child});
  final double start;
  final ValueChanged<double> onRead;
  final Widget child;

  @override
  State<QuoteKeep> createState() => _QuoteKeepState();
}

class _QuoteKeepState extends State<QuoteKeep> {
  late final ScrollController _at = ScrollController(
      initialScrollOffset: widget.start, keepScrollOffset: false)
    ..addListener(() => widget.onRead(_at.offset));

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
      key: const PageStorageKey('quote-rows'),
      controller: _at,
      child: widget.child);
}

/// What is over the house, the house, and what is under it: the house takes
/// the height the others leave, and no less than it can be read at.
class _HomeFit extends MultiChildRenderObjectWidget {
  const _HomeFit({required this.high, required super.children});
  final double high;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFit(high);
  @override
  void updateRenderObject(BuildContext context, _RenderFit r) => r.high = high;
}

class _FitData extends ContainerBoxParentData<RenderBox> {}

class _RenderFit extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FitData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FitData> {
  _RenderFit(this._high);
  static const least = 250.0;
  double _high;
  double get high => _high;
  set high(double v) {
    if (v == _high) return;
    _high = v;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FitData) child.parentData = _FitData();
  }

  @override
  void performLayout() {
    final top = firstChild!;
    final house = childAfter(top)!;
    final rows = childAfter(house)!;
    final wide = BoxConstraints.tightFor(width: constraints.maxWidth);
    top.layout(wide, parentUsesSize: true);
    rows.layout(wide, parentUsesSize: true);
    final h = math.max(least, _high - top.size.height - rows.size.height);
    house.layout(BoxConstraints.tight(Size(constraints.maxWidth, h)));
    (top.parentData! as _FitData).offset = Offset.zero;
    (house.parentData! as _FitData).offset = Offset(0, top.size.height);
    (rows.parentData! as _FitData).offset = Offset(0, top.size.height + h);
    size = Size(constraints.maxWidth, top.size.height + h + rows.size.height);
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
