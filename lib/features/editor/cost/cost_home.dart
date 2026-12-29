import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/service/settings/settings.dart';

/// The cost on a phone: the money as a road from the first papers to the
/// keys. The house over it stands as far as the money in hand goes, and
/// the rest of it is a hologram. A stop of the road opens under the same
/// house; what to buy is beside it.
extension CostHomePart on HouseEditorState {
  static const _figures = [FontFeature.tabularFigures()];

  /// The parts that stand in the model; the rest of the money (finishing,
  /// services, papers) is in no one place of the house.
  static const _unseen = {'finish', 'mep', 'general', 'site', 'other'};

  /// The money in hand, as the finger holds it or as it is kept.
  int get costFunds => costHeld.value ?? history.present.extras.cost.funds ?? 0;

  CostJourney journeyFor(num funds) =>
      costJourney(estimate, funds: funds, paid: paidSoFar);

  /// The total as this page writes it: with something unpriced it can only
  /// be more.
  String costFigure(CostEstimate e, [num? v]) =>
      '${e.missing.isEmpty ? '≈' : '≥'} ${costShort((v ?? e.total).round(), e.currency)}';

  Widget costMain() {
    final t = Tokens.of(context);
    final split = this.costParts();
    final open = costOpen ?? '';
    final list = costLens == 'list';
    final part = costLens == 'parts' && open.startsWith('part:')
        ? split.of(open.substring(5))
        : null;
    final stop = costLens != 'stage' || costStep == null
        ? null
        : journeyFor(costFunds).of(costStep!);
    final trial = part != null &&
            heldCostChoice?.part == part.part &&
            costChoiceList().contains(heldCostChoice)
        ? heldCostChoice
        : null;
    final home = !list && part == null && stop == null;
    final apart = home && costApart;
    return LayoutBuilder(builder: (context, box) {
      final h = box.maxHeight;
      final scale = MediaQuery.textScalerOf(context).scale(1);
      const rest = PhoneLayoutPart.dockGap;
      const dock = 12 + 56 + rest;
      // The house keeps a third of the page; with large text the words
      // need the room more.
      final scene = apart
          ? h - dock
          : (h * (scale > 1.3 ? 0.24 : 0.34)).clamp(100.0, 260.0);
      final time = Motion.reduced(context) ? Duration.zero : Motion.enter;
      final Widget body = list
          ? shoppingPage()
          : part != null
              ? costPartBody(split, part)
              : stop != null
                  ? costStopBody(split, stop)
                  : costRoadBody(split);
      return Stack(children: [
        AnimatedPositioned(
            duration: time,
            curve: Curves.easeOutCubic,
            left: 0,
            right: 0,
            top: list ? 0 : scene,
            height: math.max(
                0,
                h -
                    (list
                        ? 0
                        : apart
                            ? h * 0.34
                            : scene)),
            child: IgnorePointer(
                ignoring: apart,
                child: ExcludeSemantics(
                    excluding: apart,
                    child: AnimatedOpacity(
                        duration: time,
                        opacity: apart ? 0 : 1,
                        child: costSlide(
                            page: list
                                ? 'list'
                                : part != null
                                    ? open
                                    : stop != null
                                        ? 'stage-${stop.stage}'
                                        : 'home',
                            deep: part != null || stop != null,
                            child: body))))),
        if (!list)
          AnimatedPositioned(
              duration: time,
              curve: Curves.easeOutCubic,
              left: 0,
              right: 0,
              top: 0,
              height: scene,
              child: Stack(children: [
                Positioned.fill(child: costModel(split, part, stop, apart)),
                if (trial != null)
                  PositionedDirectional(
                      start: 12,
                      end: 12,
                      bottom: 12,
                      child: IgnorePointer(
                          child: Material(
                              borderRadius: BorderRadius.circular(16),
                              child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  child: trialTotal(
                                      trial, split.estimate.currency))))),
                if (home)
                  PositionedDirectional(
                      bottom: 10, end: 12, child: costApartButton(apart)),
                if (apart)
                  PositionedDirectional(top: 12, end: 12, child: heatButton()),
                if (apart && costHeatOn)
                  PositionedDirectional(
                      top: 12,
                      start: 12,
                      end: 68,
                      child: Align(
                          alignment: AlignmentDirectional.topStart,
                          child: heatLegend())),
              ])),
        // The page fades out over the bar, so no row is cut by it.
        if (!apart)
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
      ]);
    });
  }

  /// The house over the page. On the road it stands as far as the money
  /// goes and the rest is a hologram; at a stop, up to that stop, with
  /// what it builds pointed out; with a part open, that part; taken apart,
  /// every part with its name and sum.
  Widget costModel(
      CostBreakdown split, PartCost? part, JourneyStop? stop, bool apart) {
    final trial = heldCostChoice;
    final modelDoc = trial != null &&
            part?.part == trial.part &&
            costChoiceList().contains(trial)
        ? withChoice(history.present, trial.group, trial.value)
        : history.present;
    final parts = [
      for (final p in split.parts)
        if (p.budget > 0 && costPartColors.containsKey(p.part)) p
    ]..sort((a, b) => b.budget.compareTo(a.budget));
    final heat = costHeatOn && apart;
    final focus =
        part != null && !_unseen.contains(part.part) ? part.part : null;
    final label = TextPainter(
        text: TextSpan(text: _apartLabel(true), style: _apartStyle),
        textScaler: MediaQuery.textScalerOf(context),
        textDirection: TextDirection.ltr,
        maxLines: 1)
      ..layout();
    final apartWidth = math.max(112.0, label.width + 54);
    label.dispose();
    // By day the house stands in daylight; in a dark app, and taken apart,
    // all of it is light on a dark table.
    final night = Tokens.of(context).dark || apart;
    return ValueListenableBuilder<int?>(
        valueListenable: costHeld,
        builder: (context, _, __) {
          final standing = apart || part != null
              ? null
              : stop != null
                  ? stop.step.parts
                  : _standing(journeyFor(costFunds));
          return LayoutBuilder(
              builder: (context, box) => Semantics(
                  image: true,
                  label: tr3('房子的 3D 画面', 'Үйдің 3D көрінісі', '3D-вид дома',
                      '3D view of the house',
                      ky: 'Үйдүн 3D көрүнүшү', uz: 'Uyning 3D koʻrinishi'),
                  child: SceneView(
                      key: const Key('cost-model'),
                      doc: modelDoc,
                      derived: derived,
                      roomName: displayRoomName,
                      settings: SceneSettings(
                          hour: 11,
                          site: false,
                          furniture: false,
                          foundation: night || part?.part == 'foundation',
                          hologram: night,
                          // On the page itself, so nothing is behind the
                          // hologram but paper.
                          backdrop: night ? null : Tokens.of(context).bg),
                      walk: false,
                      still: sceneStill,
                      // What the assistant just changed.
                      selected:
                          part == null && stop == null ? scenePicked : null,
                      cost: CostLook(
                          render:
                              apart ? CostRender.exploded : CostRender.solid,
                          lift: apart ? 1 : 0,
                          natural: !night,
                          opaque: night,
                          ghosts: !apart,
                          colors: heat ? costHeatColors() : null,
                          focus: focus,
                          lit: stop?.fresh ?? const {},
                          built: standing),
                      tags: [
                        if (apart)
                          for (final p in parts)
                            heat
                                ? heatTag(p.part)
                                : SceneTag(
                                    p.part,
                                    costPartName(p.part),
                                    shortCash(p.budget),
                                    costPartColors[p.part]!)
                      ],
                      tagStyle: const SceneTagStyle(
                          panel: Color(0xff151B26),
                          ink: Color(0xffFFFFFF),
                          muted: Color(0xffB8C0CC),
                          line: Color(0xff3A4352)),
                      // The corners the buttons stand in.
                      tagObstacles: [
                        Rect.fromLTWH(box.maxWidth - apartWidth - 12,
                            box.maxHeight - 64, apartWidth + 12, 64),
                        Rect.fromLTWH(box.maxWidth - 60, 8, 60, 52),
                        if (heat) const Rect.fromLTWH(0, 0, 210, 128),
                      ],
                      tagEvery: true,
                      onPick: costLens == 'parts' ? pickCostPart : null)));
        });
  }

  /// What stands for the money in hand: all of it once the house is paid
  /// for, whatever this state of the house leaves out.
  Set<String>? _standing(CostJourney j) => j.done ? null : j.standing;

  /// A tap on the house: the part under the finger opens, and a tap on
  /// nothing goes back.
  void pickCostPart(SourceRef? source) {
    scenePicked = source;
    final part = costFocus;
    final has = part != null && (this.costParts().of(part)?.budget ?? 0) > 0;
    if (!has && costOpen == null) {
      scenePicked = null;
      return;
    }
    Haptic.tick();
    if (has && openTappedWall(source, part)) return;
    openCost(has ? 'part:$part' : null);
  }

  String _apartLabel(bool apart) => apart
      ? tr3('合上', 'Жинау', 'Собрать', 'Put back', ky: 'Жыйноо', uz: 'Yigʻish')
      : tr3('拆开看', 'Бөлшектеу', 'Разобрать', 'Take apart',
          ky: 'Ажыратуу', uz: 'Ajratish');

  static const _apartStyle =
      TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white);

  /// Takes the house apart, with the page to itself, and puts it back.
  Widget costApartButton(bool apart) {
    // Where the word would cover the house, the picture stands for it.
    final short = !apart &&
        (MediaQuery.sizeOf(context).width < 360 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.3);
    return Material(
        color: apart
            ? Colors.white.withValues(alpha: 0.14)
            : Tokens.mix(Tokens.of(context).ink, 0.07, Tokens.of(context).bg)
                .withValues(alpha: 0.9),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            key: const Key('cost-apart'),
            onTap: () {
              Haptic.tick();
              update(() {
                scenePicked = null;
                costApart = !apart;
              });
            },
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                child: Padding(
                    padding: short
                        ? const EdgeInsets.all(12)
                        : const EdgeInsetsDirectional.only(start: 12, end: 16),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(YIcons.layers,
                          size: short ? 20 : 18,
                          semanticLabel: short ? _apartLabel(apart) : null,
                          color: apart ? Colors.white : Tokens.of(context).ink),
                      if (!short) ...[
                        const SizedBox(width: 8),
                        Text(_apartLabel(apart),
                            style: apart
                                ? _apartStyle
                                : _apartStyle.copyWith(
                                    color: Tokens.of(context).ink)),
                      ],
                    ])))));
  }

  // ------------------------------------------------------------ the road

  /// Room under the last row for the bar and the change over it.
  static const costFoot = 160.0;

  /// The total, the money in hand and the road, one under the other.
  Widget costRoadBody(CostBreakdown split) {
    final e = split.estimate;
    return ValueListenableBuilder<int?>(
        valueListenable: costHeld,
        builder: (context, _, __) {
          final t = Tokens.of(context);
          final j = journeyFor(costFunds);
          return ListView(
              key: const PageStorageKey('cost-road'),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, costFoot),
              children: [
                costHead(e),
                if (e.missing.isNotEmpty) costMissingBanner(e),
                const SizedBox(height: 14),
                if (j.stops.isNotEmpty) ...[
                  costMoneyBlock(j, e),
                  const SizedBox(height: 22),
                  Semantics(
                      header: true,
                      child: Text(
                          tr3('盖房的路', 'Құрылыс жолы', 'Путь стройки',
                              'The way there',
                              ky: 'Курулуш жолу', uz: 'Qurilish yoʻli'),
                          style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: t.ink))),
                  const SizedBox(height: 6),
                  if (costFunds > 0 && j.last < 0) costReach(),
                  for (var i = 0; i < j.stops.length; i++) ...[
                    costStopRow(j, i, e),
                    if (costFunds > 0 && !j.done && i == j.last) costReach(),
                    if (i == j.stops.length - 1) costRoadEnd(j),
                  ],
                  const SizedBox(height: 18),
                ],
                ...pageRows([
                  ...budgetRows(),
                  factRow(siteTitle, '',
                      key: const Key('cost-open-site'),
                      onTap: () => openCostPage('site')),
                ]),
              ]);
        });
  }

  /// What the house comes to, for what, and how sure that is. A tap on the
  /// figure shows what it is made of.
  Widget costHead(CostEstimate e) {
    final t = Tokens.of(context);
    final small =
        TextStyle(fontSize: 13, color: t.muted, fontFeatures: _figures);
    final was = costWas;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(_untilName(history.present.extras.cost.details.scope), style: small),
      Semantics(
          button: true,
          child: InkWell(
              key: const Key('cost-makeup'),
              borderRadius: BorderRadius.circular(8),
              onTap: openMakeup,
              child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  children: [
                    // Smaller rather than broken between its figures.
                    FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(costFigure(e),
                              key: const Key('cost-total'),
                              style: TextStyle(
                                  fontSize: 40,
                                  height: 1.2,
                                  letterSpacing: -0.5,
                                  fontWeight: FontWeight.w700,
                                  color: t.ink,
                                  fontFeatures: _figures)),
                          const SizedBox(width: 4),
                          Icon(YIcons.chevronRight, size: 20, color: t.muted),
                        ])),
                    if (was != null)
                      Text(costShort(was.total.round(), e.currency),
                          key: const Key('cost-total-was'),
                          style: TextStyle(
                              fontSize: 17,
                              color: t.muted,
                              decoration: TextDecoration.lineThrough,
                              fontFeatures: _figures)),
                  ]))),
      Align(
          alignment: AlignmentDirectional.centerStart,
          child: Semantics(
              button: true,
              child: InkWell(
                  key: const Key('cost-for'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: openPlanSheet,
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(
                            child: Text(costForText(e),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: t.ink))),
                        const SizedBox(width: 2),
                        Icon(YIcons.chevronDown, size: 18, color: t.muted),
                      ]))))),
      if (priceBookOld)
        InkWell(
            key: const Key('cost-prices-old'),
            onTap: retryPrices,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Align(
                    widthFactor: 1,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                        priceBook == null
                            ? tr3(
                                '没连上地区价格，点此重试',
                                'Аймақ бағасы жүктелмеді, қайталау',
                                'Цены региона не загрузились, повторить',
                                'Regional prices did not load. Try again',
                                ky: 'Аймак баасы жүктөлгөн жок, кайталоо',
                                uz: 'Hudud narxi yuklanmadi, qaytarish')
                            : tr3(
                                '地区价格是上次存的，点此更新',
                                'Аймақ бағасы бұрынғы, жаңарту',
                                'Цены региона с прошлого раза, обновить',
                                'Regional prices are from last time. Update',
                                ky: 'Аймак баасы мурунку, жаңыртуу',
                                uz: 'Hudud narxi avvalgi, yangilash'),
                        style: TextStyle(fontSize: 13, color: t.warnText)))))
      else
        Wrap(spacing: 12, children: [
          Text(costTrustText(e), key: const Key('cost-total-is'), style: small),
          if (e.missing.isEmpty && e.high > e.low)
            Text(
                tr3(
                    '多半在 ${shortCash(e.low)}–${shortCash(e.high)}',
                    '${shortCash(e.low)} – ${shortCash(e.high)} аралығы',
                    'от ${shortCash(e.low)} до ${shortCash(e.high)}',
                    '${shortCash(e.low)} to ${shortCash(e.high)}',
                    ky: '${shortCash(e.low)} – ${shortCash(e.high)} аралыгы',
                    uz: '${shortCash(e.low)} – ${shortCash(e.high)} oraligʻida'),
                key: const Key('cost-range'),
                style: small),
        ]),
      if (houseRoom case final room?)
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(roomText(room),
                key: const Key('cost-room'),
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: room.over ? t.warnText : t.ok,
                    fontFeatures: _figures))),
    ]);
  }

  /// How far the total takes the house.
  String _untilName(CostScope s) => switch (s) {
        CostScope.shell => tr3('盖好主体大约要', 'Қорабы тұрғанша шамамен',
            'Коробка дома, примерно', 'To build the shell, about',
            ky: 'Коробкасы тургуча болжол менен',
            uz: 'Korobka tayyor boʻlguncha taxminan'),
        CostScope.rough => tr3('盖到毛坯大约要', 'Әрлеуге дейін шамамен',
            'Дом до отделки, примерно', 'To build it unfinished, about',
            ky: 'Жасалгага чейин болжол менен', uz: 'Pardozgacha taxminan'),
        CostScope.simple => tr3('盖好整栋房子大约要', 'Үй дайын болғанша шамамен',
            'Готовый дом, примерно', 'To finish the house, about',
            ky: 'Үй даяр болгуча болжол менен',
            uz: 'Uy tayyor boʻlguncha taxminan'),
      };

  /// Whose prices the total stands on, in a sentence.
  String costTrustText(CostEstimate e) {
    if (e.missing.isNotEmpty) {
      return tr3('只算了有价格的', 'Бағасы барлары ғана', 'Только то, что с ценой',
          'Only what has a price',
          ky: 'Баасы барлары гана', uz: 'Faqat narxi borlari');
    }
    final sums = sourceSums(e);
    if (sums.length != 1) {
      return tr3('一部分是示例价', 'Бір бөлігі үлгі бағамен', 'Часть цен примерные',
          'Some prices are examples',
          ky: 'Бир бөлүгү үлгү баа менен', uz: 'Bir qismi namuna narxda');
    }
    return switch (sums.single.$1) {
      PriceSource.example => tr3('按示例价算的', 'Үлгі бағамен есептелді',
          'По примерным ценам', 'At example prices',
          ky: 'Үлгү баа менен эсептелди', uz: 'Namuna narxda hisoblangan'),
      PriceSource.region => tr3('按地区价算的', 'Аймақ бағасымен есептелді',
          'По ценам региона', 'At regional prices',
          ky: 'Аймак баасы менен эсептелди', uz: 'Hudud narxida hisoblangan'),
      PriceSource.own => tr3('按你的报价算的', 'Өз бағаңызбен есептелді',
          'По вашим ценам', 'At your own prices',
          ky: 'Өз бааңыз менен эсептелди', uz: 'Oʻz narxingizda hisoblangan'),
    };
  }

  /// Something has no price, so the total is short of it.
  Widget costMissingBanner(CostEstimate e) {
    final t = Tokens.of(context);
    final n = e.missing.length;
    return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Material(
            color: Tokens.mix(t.warn, t.dark ? 0.2 : 0.14, t.bg),
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                key: const Key('cost-gaps'),
                onTap: () => openCostPage('gaps'),
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    child: Row(children: [
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(
                                tr3(
                                    '$n 种材料没有价格',
                                    '$n материалдың бағасы жоқ',
                                    'Без цены материалов: $n',
                                    'Materials without a price: $n',
                                    ky: '$n материалдын баасы жок',
                                    uz: '$n ta material narxsiz'),
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: t.ink)),
                            Text(
                                tr3(
                                    '没算进去，实际会更贵',
                                    'Олар қосылмады. Нақты баға бұдан жоғары',
                                    'Они не посчитаны. Выйдет дороже',
                                    'They are not counted. It will cost more',
                                    ky: 'Алар кошулган жок. Чыныгы баа мындан жогору',
                                    uz: 'Ular qoʻshilmadi. Aslida qimmatroq'),
                                style: TextStyle(fontSize: 14, color: t.ink)),
                          ])),
                      Icon(YIcons.chevronRight, size: 18, color: t.muted),
                    ])))));
  }

  /// The money in hand: how much, and what it does.
  Widget costMoneyBlock(CostJourney j, CostEstimate e) {
    final t = Tokens.of(context);
    final funds = costFunds;
    final top = math.max(1.0, j.toPay);
    // A step a finger can stop on: a hundredth of the road, rounded.
    final step = e.currency == Currency.kzt ? 100000 : 1000;
    int round(double v) => v >= top
        ? (top / step).ceil() * step
        : math.max(0, (v / step).round() * step);
    final verdict = costVerdict(j);
    return Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        decoration: BoxDecoration(
            color: Tokens.mix(t.ink, t.dark ? 0.1 : 0.05, t.bg),
            borderRadius: BorderRadius.circular(18)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
              button: true,
              child: InkWell(
                  key: const Key('cost-funds'),
                  onTap: () async {
                    costHeld.value = null;
                    await editCostFunds();
                  },
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(children: [
                        Expanded(
                            child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                children: [
                              Text(
                                  tr3('手里的钱', 'Қолымда бар ақша',
                                      'Деньги на руках', 'Money in hand',
                                      ky: 'Колумдагы акча',
                                      uz: 'Qoʻlimdagi pul'),
                                  style: TextStyle(fontSize: 15, color: t.ink)),
                              Text(costShort(funds, e.currency),
                                  key: const Key('cost-funds-value'),
                                  style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: t.ink,
                                      fontFeatures: _figures)),
                            ])),
                        const SizedBox(width: 6),
                        Icon(YIcons.edit, size: 16, color: t.muted),
                      ])))),
          SliderTheme(
              data: SliderThemeData(
                  trackHeight: 6,
                  activeTrackColor: t.accent,
                  inactiveTrackColor: Tokens.mix(t.ink, 0.16, t.panel),
                  thumbColor: Colors.white,
                  overlayColor: t.accent.withValues(alpha: 0.12),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 13, elevation: 3)),
              child: SizedBox(
                  height: 44,
                  child: Slider(
                      key: const Key('cost-funds-slider'),
                      max: top,
                      value: funds.clamp(0, top).toDouble(),
                      semanticFormatterCallback: (v) =>
                          '${costShort(round(v), e.currency)}. ${costVerdict(journeyFor(round(v)))}',
                      onChanged: (v) {
                        final to = round(v);
                        if (to == costFunds) return;
                        if (journeyFor(to).last != j.last) Haptic.tick();
                        costHeld.value = to;
                      },
                      onChangeEnd: (_) => keepHeldFunds()))),
          const SizedBox(height: 2),
          Semantics(
              liveRegion: true,
              child: Text(verdict,
                  key: const Key('cost-verdict'),
                  style: TextStyle(
                      fontSize: 15,
                      height: 1.35,
                      color: t.ink,
                      fontFeatures: _figures))),
        ]));
  }

  /// Keeps the money the slider was let go at.
  void keepHeldFunds() {
    final to = costHeld.value;
    if (to == null) return;
    costHeld.value = null;
    if (to != (history.present.extras.cost.funds ?? 0)) {
      action('SetCost', {'funds': to == 0 ? null : to});
    }
  }

  /// How far the money goes and what the next stop wants.
  String costVerdict(CostJourney j) {
    final cur = estimate.currency;
    String cash(double v) => costShort(v.round(), cur);
    if (j.done) {
      final all = tr3('够把整栋房子盖完。', 'Ақшаңыз үйді аяқтауға жетеді.',
          'Хватает на весь дом.', 'Enough for the whole house.',
          ky: 'Акчаңыз үйдү бүтүрүүгө жетет.', uz: 'Uyni bitirishga yetadi.');
      // Too little to be worth a word.
      return j.over < 50000
          ? all
          : '$all ${tr3('还剩 ${cash(j.over)}。', '${cash(j.over)} артылады.', 'Останется ${cash(j.over)}.', '${cash(j.over)} left over.', ky: '${cash(j.over)} артат.', uz: '${cash(j.over)} ortadi.')}';
    }
    final next = this.costStageName(j.next!.stage);
    if (costFunds <= 0 && j.last < 0) {
      return tr3(
          '拖一拖，看钱能盖到哪里。',
          'Жылжытыңыз: ақша қай жерге жететінін көресіз.',
          'Подвиньте и увидите, до какого места хватит.',
          'Slide to see how far your money builds.',
          ky: 'Жылдырыңыз: акча кайсы жерге жетерин көрөсүз.',
          uz: 'Suring: pul qayergacha yetishini koʻrasiz.');
    }
    if (j.last < 0) {
      return tr3(
          '开始“$next”还差 ${cash(j.short)}。',
          '«$next» үшін тағы ${cash(j.short)} керек.',
          'На этап «$next» не хватает ${cash(j.short)}.',
          '$next needs ${cash(j.short)} more.',
          ky: '«$next» үчүн дагы ${cash(j.short)} керек.',
          uz: '«$next» uchun yana ${cash(j.short)} kerak.');
    }
    final done = this.costStageName(j.stops[j.last].stage);
    return tr3(
        '能盖完“$done”。“$next”还差 ${cash(j.short)}。',
        '«$done» бітеді. «$next» үшін тағы ${cash(j.short)} керек.',
        'Хватает по этап «$done». На «$next» не хватает ${cash(j.short)}.',
        'Pays through $done. $next needs ${cash(j.short)} more.',
        ky: '«$done» бүтөт. «$next» үчүн дагы ${cash(j.short)} керек.',
        uz: '«$done» bitadi. «$next» uchun yana ${cash(j.short)} kerak.');
  }

  /// The colour of what is not built yet, here and on the house.
  Color get _ghostInk => Tokens.of(context).dark
      ? const Color(0xff8FE6FF)
      : const Color(0xff0A86A8);

  /// The line down the road beside a row of it.
  Widget _railed(Widget child,
      {Color? above, Color? below, Widget? dot, double dotTop = 24}) {
    return Stack(children: [
      if (above != null)
        PositionedDirectional(
            start: 5,
            top: 0,
            width: 2,
            height: dotTop + 6,
            child: ColoredBox(color: above)),
      if (below != null)
        PositionedDirectional(
            start: 5,
            top: dotTop + 6,
            width: 2,
            bottom: 0,
            child: ColoredBox(color: below)),
      if (dot != null) PositionedDirectional(start: 0, top: dotTop, child: dot),
      Padding(
          padding: const EdgeInsetsDirectional.only(start: 26), child: child),
    ]);
  }

  /// One stop: its name, what is done there and what it costs. A filled
  /// dot is paid for; a ring in the hologram's colour is not yet.
  Widget costStopRow(CostJourney j, int i, CostEstimate e) {
    final t = Tokens.of(context);
    final s = j.stops[i];
    final note = [
      if (s.paid > 0)
        tr3(
            '已付 ${shortCash(s.paid.toDouble())}',
            'төленді ${shortCash(s.paid.toDouble())}',
            'оплачено ${shortCash(s.paid.toDouble())}',
            'paid ${shortCash(s.paid.toDouble())}',
            ky: 'төлөндү ${shortCash(s.paid.toDouble())}',
            uz: 'toʻlandi ${shortCash(s.paid.toDouble())}'),
      if (s.missing.isNotEmpty)
        tr3(
            '${buyNames(s.missing)}没有价格',
            'Бағасы жоқ: ${buyNames(s.missing)}',
            'Без цены: ${buyNames(s.missing)}',
            'No price: ${buyNames(s.missing)}',
            ky: 'Баасы жок: ${buyNames(s.missing)}',
            uz: 'Narxsiz: ${buyNames(s.missing)}')
      else
        stopNote(s),
    ].where((x) => x.isNotEmpty).join(' · ');
    final was = costWas;
    final delta = was == null
        ? 0.0
        : s.step.amount - (costJourney(was).of(s.stage)?.step.amount ?? 0);
    final paidInk = Tokens.mix(t.ink, 0.75, t.bg);
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final name = Text(this.costStageName(s.stage),
        style:
            TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.ink));
    final sum = Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(
          s.missing.isNotEmpty && s.step.amount < 1
              ? awaitingQuoteLabel
              : '${s.missing.isEmpty ? '' : '≥ '}${shortCash(s.step.amount)}',
          style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: t.ink,
              fontFeatures: _figures)),
      if (delta.abs() >= 1000)
        Text('${delta < 0 ? '−' : '+'}${shortCash(delta.abs())}',
            key: ValueKey('cost-delta-${s.stage}'),
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: delta < 0 ? t.ok : t.warnText,
                fontFeatures: _figures)),
    ]);
    return Semantics(
        button: true,
        child: InkWell(
            key: ValueKey('cost-stage-${s.stage}'),
            onTap: () => openStop(s.stage),
            child: _railed(
                ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 64),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(children: [
                          Expanded(
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                name,
                                if (big) sum,
                                if (note.isNotEmpty)
                                  Text(note,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 13,
                                          color: s.missing.isEmpty
                                              ? t.muted
                                              : t.warnText,
                                          fontFeatures: _figures)),
                              ])),
                          if (!big) ...[const SizedBox(width: 12), sum],
                          const SizedBox(width: 4),
                          Icon(YIcons.chevronRight, size: 18, color: t.muted),
                        ]))),
                above: i == 0 ? null : (s.funded ? paidInk : t.line),
                below: s.funded ? paidInk : t.line,
                dotTop: 16,
                dot: Semantics(
                    label: s.funded
                        ? tr3('钱够', 'ақша жетеді', 'денег хватает', 'paid for',
                            ky: 'акча жетет', uz: 'pul yetadi')
                        : tr3('还没有钱盖', 'ақша жетпейді', 'пока не хватает',
                            'not paid for yet',
                            ky: 'акча жетпейт', uz: 'pul yetmaydi'),
                    child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                            color: s.funded ? t.ink : t.bg,
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: s.funded ? t.ink : _ghostInk,
                                width: 2)))))));
  }

  /// Where on the road the money runs out.
  Widget costReach() {
    final t = Tokens.of(context);
    return _railed(
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
                tr3('你的钱到这里', 'Ақшаңыз осы жерге жетеді',
                    'Ваших денег хватает досюда', 'Your money reaches here',
                    ky: 'Акчаңыз ушул жерге жетет',
                    uz: 'Pulingiz shu yergacha'),
                key: const Key('cost-reach'),
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: t.dark ? t.accent : const Color(0xffB24705)))),
        above: journeyFor(costFunds).last < 0
            ? null
            : Tokens.mix(t.ink, 0.75, t.bg),
        below: t.line,
        dotTop: 11,
        dot: Container(
            width: 12,
            height: 12,
            decoration:
                BoxDecoration(color: t.accent, shape: BoxShape.circle)));
  }

  Widget costRoadEnd(CostJourney j) {
    final t = Tokens.of(context);
    return _railed(
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
                switch (history.present.extras.cost.details.scope) {
                  CostScope.shell => tr3('主体盖好了', 'Қорабы дайын',
                      'Коробка готова', 'The shell stands',
                      ky: 'Коробкасы даяр', uz: 'Korobka tayyor'),
                  CostScope.rough => tr3('可以开始装修了', 'Әрлеуге дайын',
                      'Можно начинать отделку', 'Ready for finishing',
                      ky: 'Жасалгага даяр', uz: 'Pardozga tayyor'),
                  CostScope.simple => tr3(
                      '房子盖好，拿钥匙',
                      'Үй дайын · кілтін алыңыз',
                      'Дом готов, ключи ваши',
                      'The house is done, keys in hand',
                      ky: 'Үй даяр · ачкычын алыңыз',
                      uz: 'Uy tayyor · kalitini oling'),
                },
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: j.done ? t.ink : t.muted))),
        above: t.line,
        dotTop: 12,
        dot: Icon(YIcons.home, size: 14, color: j.done ? t.ink : _ghostInk));
  }

  /// Two names at most, and how many more there are.
  String buyNames(Set<String> keys) => [
        for (final k in keys.take(2)) buyName(k),
        if (keys.length > 2) '+${keys.length - 2}',
      ].join(appLang == AppLang.zh ? '、' : ', ');

  /// What is done at a stop, in the things that cost most there.
  String stopNote(JourneyStop s) {
    final e = estimate;
    final stages = stageCosts[s.stage] ?? const <String>[];
    if (s.stage == 'openings') {
      var windows = 0;
      var doors = 0;
      for (final f in history.present.floors) {
        for (final o in f.openings) {
          o.kind == OpeningKind.door ? doors++ : windows++;
        }
      }
      return [
        if (windows > 0)
          tr3('$windows 扇窗', '$windows терезе', 'окон: $windows',
              '$windows windows',
              ky: '$windows терезе', uz: '$windows ta deraza'),
        if (doors > 0)
          tr3('$doors 扇门', '$doors есік', 'дверей: $doors', '$doors doors',
              ky: '$doors эшик', uz: '$doors ta eshik'),
      ].join(', ');
    }
    final sums = <String, double>{};
    for (final c in e.purchases) {
      if (!stages.contains(c.line.stage)) continue;
      final n = buyName(c.line.key);
      sums[n] = (sums[n] ?? 0) + c.total;
    }
    for (final l in e.lines) {
      if (!stages.contains(l.stage) || l.kit.isNotEmpty) continue;
      final n = l.name ?? costLineName(l.key);
      sums[n] = (sums[n] ?? 0) + l.total + e.lineLabour(l);
    }
    final names = sums.keys.toList()
      ..sort((a, b) => sums[b]!.compareTo(sums[a]!));
    if (names.isEmpty) return '';
    // As many as a line and a half holds.
    var room = 44;
    final out = [
      for (final (i, n)
          in names.take(3).takeWhile((n) => (room -= n.length) > 0).indexed)
        // Not a word in capitals like ОСП, only the first of a name.
        i == 0 || n.length < 2 || n[1] == n[1].toUpperCase()
            ? n
            : n[0].toLowerCase() + n.substring(1)
    ];
    return out.isEmpty
        ? names.first
        : out.join(appLang == AppLang.zh ? '、' : ', ');
  }

  // ---------------------------------------------------------- the sheets

  /// What the total is made of, on one sheet.
  Future<void> openMakeup() async {
    final e = estimate;
    final m = costMakeup(e);
    final to = await showMotionSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (context) {
          final t = Tokens.of(context);
          Widget piece((String, double, Color) p) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(children: [
                Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                        color: p.$3, borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 12),
                // With large text the sum goes under the name.
                Expanded(
                    child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                      Text(p.$1, style: TextStyle(fontSize: 16, color: t.ink)),
                      Text(costCash(p.$2.round(), e.currency),
                          style: TextStyle(
                              fontSize: 16,
                              color: t.ink,
                              fontFeatures: _figures)),
                    ])),
              ]));
          return SafeArea(
              child: SingleChildScrollView(
                  key: const Key('cost-makeup-sheet'),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                            tr3(
                                '${shortCash(e.total)}由什么组成',
                                '${shortCash(e.total)} неден тұрады',
                                'Из чего складываются ${shortCash(e.total)}',
                                'What makes up ${shortCash(e.total)}',
                                ky: '${shortCash(e.total)} эмнеден турат',
                                uz: '${shortCash(e.total)} nimadan iborat'),
                            style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: t.ink)),
                        const SizedBox(height: 14),
                        makeupBar(m, height: 10),
                        const SizedBox(height: 6),
                        for (final p in makeupPieces(m))
                          if (p.$2 > 0) piece(p),
                        Divider(height: 13, color: t.line),
                        factRow(
                            tr3('一共', 'Барлығы', 'Всего', 'In all',
                                ky: 'Баары', uz: 'Jami'),
                            costCash(e.total.round(), e.currency),
                            key: const Key('cost-makeup-total'),
                            strong: true),
                        Text(
                            [
                              costLeftOutText(),
                              if (e.missing.isEmpty)
                                '${shortCash(e.perArea)} / $unitM2',
                            ].join('\n'),
                            key: const Key('cost-left-out'),
                            style: TextStyle(
                                fontSize: 13,
                                height: 1.4,
                                color: t.muted,
                                fontFeatures: _figures)),
                        const SizedBox(height: 10),
                        sourceLine(e,
                            onTap: () => Navigator.pop(context, 'gaps')),
                        ...pageRows([
                          factRow(heatTitle, '',
                              key: const Key('cost-open-heat'),
                              onTap: () => Navigator.pop(context, 'heat')),
                          factRow(costBasisTitle, '',
                              key: const Key('cost-basis'),
                              onTap: () => Navigator.pop(context, 'basis')),
                        ]),
                      ])));
        });
    if (to != null && mounted) openCostPage(to);
  }

  /// How far to build and who does it, each choice with what the house
  /// comes to; the page behind follows at once.
  Future<void> openPlanSheet() async {
    final to = await showMotionSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(builder: (context, again) {
              final t = Tokens.of(context);
              final e = estimate;
              return SafeArea(
                  child: SingleChildScrollView(
                      key: const Key('cost-plan-sheet'),
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                children: [
                                  Text(
                                      tr3('怎么盖？', 'Қалай саламыз?',
                                          'Как строим?', 'How do we build?',
                                          ky: 'Кантип курабыз?',
                                          uz: 'Qanday quramiz?'),
                                      style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                          color: t.ink)),
                                  Text(costFigure(e),
                                      key: const Key('cost-plan-total'),
                                      style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                          color: t.ink,
                                          fontFeatures: _figures)),
                                ]),
                            costScopeRows(e, after: () => again(() {})),
                            const SizedBox(height: 4),
                            factRow(
                                tr3(
                                    '换便宜的材料',
                                    'Материалды арзанына ауыстыру',
                                    'Взять материалы дешевле',
                                    'Choose cheaper materials',
                                    ky: 'Материалды арзанына алмаштыруу',
                                    uz: 'Arzonroq material tanlash'),
                                '',
                                key: const Key('cost-plan-savings'),
                                onTap: () => Navigator.pop(context, 'savings')),
                          ])));
            }));
    if (to != null && mounted) openCostPage(to);
  }

  /// What the last change did to the total, and the way back.
  Widget costChangeBar() {
    final t = Tokens.of(context);
    final back = t.dark ? const Color(0xffF5EFE8) : const Color(0xff26211D);
    final ink = t.dark ? const Color(0xff26211D) : Colors.white;
    return Material(
        color: back,
        elevation: 4,
        shadowColor: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Row(children: [
          Expanded(
              child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
                  child: Semantics(
                      liveRegion: true,
                      child: Text(changeNote ?? '',
                          key: const Key('change-note'),
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: ink,
                              fontFeatures: _figures))))),
          if (history.canUndo)
            TextButton(
                key: const Key('phone-undo'),
                style: TextButton.styleFrom(
                    foregroundColor: ink,
                    minimumSize: const Size(64, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 16)),
                onPressed: undo,
                child: Text(
                    tr3('撤销', 'Қайтару', 'Вернуть', 'Undo',
                        ky: 'Кайтаруу', uz: 'Qaytarish'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700))),
        ]));
  }

  // ------------------------------------------------------------- the bar

  /// The road, what to buy and sending it on, and the assistant beside
  /// them.
  Widget costDock() {
    final t = Tokens.of(context);
    final names = [
      tr3('造价', 'Жол', 'Путь', 'Costs', ky: 'Жол', uz: 'Yoʻl'),
      tr3('清单', 'Базар тізімі', 'Список', 'List', ky: 'Базар', uz: 'Bozor'),
      tr3('发送', 'Жіберу', 'Отправить', 'Send', ky: 'Жөнөтүү', uz: 'Yuborish'),
    ];
    const keys = ['cost-lens-parts', 'cost-lens-list', 'cost-send'];
    const icons = [YIcons.home, YIcons.list, YIcons.send];
    final at = costLens == 'list' ? 1 : 0;
    void go(int i) {
      Haptic.tick();
      if (i == 2) {
        sendCost();
        return;
      }
      final again = at == i;
      keepHeldFunds();
      update(() {
        clearCostTrial();
        costOpen = null;
        costTrail = const [];
        costStep = null;
        costApart = false;
        scenePicked = null;
        if (i == 0) {
          costLens = 'parts';
        } else {
          costLens = 'list';
          // The first stop with something still to buy; a second tap
          // shows the whole house.
          shoppingStage = again ? null : nextStageToBuy();
          goodsSearch = null;
        }
      });
    }

    return Row(children: [
      Expanded(
          child: Material(
              color: Tokens.mix(t.ink, t.dark ? 0.16 : 0.09, t.panel),
              shape: const StadiumBorder(),
              child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: LayoutBuilder(builder: (context, c) {
                    final w = c.maxWidth / names.length;
                    return ThumbRow(
                        selected: at,
                        color: t.panel,
                        radius: 999,
                        shadow:
                            Colors.black.withValues(alpha: t.dark ? 0.3 : 0.08),
                        children: [
                          for (final (i, name) in names.indexed)
                            Semantics(
                                button: true,
                                selected: at == i,
                                label: name,
                                excludeSemantics: true,
                                child: Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                        key: ValueKey(keys[i]),
                                        customBorder: const StadiumBorder(),
                                        onTap: () => go(i),
                                        child: SizedBox(
                                            width: w,
                                            height: 48,
                                            child: Column(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Icon(icons[i],
                                                      size: 18,
                                                      color: at == i
                                                          ? t.ink
                                                          : t.muted),
                                                  const SizedBox(height: 1),
                                                  Padding(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                          horizontal: 6),
                                                      child: FittedBox(
                                                          fit: BoxFit.scaleDown,
                                                          child: Text(name,
                                                              maxLines: 1,
                                                              textScaler: MediaQuery
                                                                      .textScalerOf(
                                                                          context)
                                                                  .clamp(
                                                                      maxScaleFactor:
                                                                          1.2),
                                                              style: TextStyle(
                                                                  fontSize: 12,
                                                                  height: 1.2,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color: at == i
                                                                      ? t.ink
                                                                      : t.muted)))),
                                                ]))))),
                        ]);
                  })))),
      // A gap away when the assistant shows, as beside every bar.
      ValueListenableBuilder<int>(
          valueListenable: VoiceSlot.revision,
          builder: (context, _, slot) => Padding(
              padding: EdgeInsetsDirectional.only(
                  start: VoiceSlot.wanted() ? 12 : 0),
              child: slot),
          child: const VoiceSlot(size: 52, beside: true)),
    ]);
  }
}
