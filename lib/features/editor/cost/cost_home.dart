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

  /// Whether the family asked how far its money goes. Until then the house
  /// stands whole and no sum is claimed to be theirs.
  bool get costTrying =>
      costHeld.value != null || (history.present.extras.cost.funds ?? 0) > 0;

  /// Something in it has no price, so it can only come to more.
  String atLeast(String sum) => tr3(
      '至少 $sum', 'кемінде $sum', 'от $sum', 'at least $sum',
      ky: 'кеминде $sum', uz: 'kamida $sum');

  /// The total as it is written away from this page: with something
  /// unpriced it can only be more.
  String costFigure(CostEstimate e, [num? v]) {
    final sum = costShort((v ?? e.total).round(), e.currency);
    return e.missing.isEmpty ? '≈ $sum' : atLeast(sum);
  }

  /// Everything but the reserve: what a part of the house is marked with,
  /// and what a stage is before its reserve.
  String get worksName => tr3('工程费用', 'Құрылыс шығыны', 'Сама стройка',
      'Building cost',
      ky: 'Курулуш чыгымы', uz: 'Qurilish xarajati');

  /// Under a sum without the reserve: that it is, and what it is with it.
  String withReserve(double works, CostEstimate e) {
    final all = shortCash(works * (1 + e.reserveShare));
    return tr3(
        '不含预备费，加上是 $all',
        'Резервсіз. Резервпен $all',
        'Без резерва. С резервом $all',
        'Without the reserve. With it, $all',
        ky: 'Резервсиз. Резерв менен $all',
        uz: 'Zaxirasiz. Zaxira bilan $all');
  }

  String get sumsWithoutReserve => tr3('价格不含预备费', 'Бағалар резервсіз',
      'Цены без резерва', 'Prices without the reserve',
      ky: 'Баалар резервсиз', uz: 'Narxlar zaxirasiz');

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
      // The house keeps a quarter of the page, so that the first stages
      // are on it too; with large text the words need the room more.
      final scene = apart
          ? h - dock
          : (h * (scale > 1.3 ? 0.2 : 0.25))
              .clamp(96.0, 240.0);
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
                if (apart && split.estimate.contingency >= 1)
                  PositionedDirectional(
                      start: 16,
                      end: 140,
                      bottom: 24,
                      child: Text(sumsWithoutReserve,
                          key: const Key('cost-apart-basis'),
                          style: TextStyle(fontSize: 13, color: t.muted))),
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
    // By day the house stands in daylight, taken apart too; in a dark app
    // all of it is light on a dark table.
    final t = Tokens.of(context);
    final night = t.dark;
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
                          foundation:
                              night || apart || part?.part == 'foundation',
                          hologram: night,
                          // On the page itself, so nothing is behind the
                          // hologram but paper.
                          backdrop: night ? null : t.bg),
                      walk: false,
                      still: sceneStill,
                      // What the assistant just changed.
                      selected:
                          part == null && stop == null ? scenePicked : null,
                      cost: CostLook(
                          render:
                              apart ? CostRender.exploded : CostRender.solid,
                          lift: apart ? 1 : 0,
                          natural: !night && !heat,
                          opaque: night || apart,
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
                                    night ? costPartColors[p.part]! : t.muted)
                      ],
                      tagStyle: night
                          ? const SceneTagStyle(
                              panel: Color(0xff151B26),
                              ink: Color(0xffFFFFFF),
                              muted: Color(0xffB8C0CC),
                              line: Color(0xff3A4352))
                          : SceneTagStyle(
                              panel: t.panel,
                              ink: t.ink,
                              muted: t.muted,
                              line: t.line),
                      // The corners the buttons stand in.
                      tagObstacles: [
                        Rect.fromLTWH(box.maxWidth - apartWidth - 12,
                            box.maxHeight - 64, apartWidth + 12, 64),
                        Rect.fromLTWH(0, box.maxHeight - 40, box.maxWidth, 40),
                        Rect.fromLTWH(box.maxWidth - 60, 8, 60, 52),
                        if (heat) const Rect.fromLTWH(0, 0, 210, 128),
                      ],
                      // The dearest four; nearer, the rest of them.
                      tagLeast: heat ? parts.length : 4,
                      onPick: costLens == 'parts' ? pickCostPart : null)));
        });
  }

  /// What stands for the money in hand: all of it before that is asked and
  /// once the house is paid for, whatever this state of the house leaves out.
  Set<String>? _standing(CostJourney j) =>
      j.done || !costTrying ? null : j.standing;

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
      TextStyle(fontSize: 14, fontWeight: FontWeight.w600);

  /// Takes the house apart, with the page to itself, and puts it back.
  Widget costApartButton(bool apart) {
    // Where the word would cover the house, the picture stands for it.
    final short = !apart &&
        (MediaQuery.sizeOf(context).width < 360 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.3);
    return Material(
        color: Tokens.mix(Tokens.of(context).ink, 0.07, Tokens.of(context).bg)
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
                          color: Tokens.of(context).ink),
                      if (!short) ...[
                        const SizedBox(width: 8),
                        Text(_apartLabel(apart),
                            style: _apartStyle.copyWith(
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
              padding: const EdgeInsets.fromLTRB(20, 8, 20, costFoot),
              children: [
                costHead(e),
                if (e.missing.isNotEmpty) costMissingBanner(e),
                const SizedBox(height: 10),
                if (j.stops.isNotEmpty) ...[
                  AnimatedSize(
                      key: costMoneyKey,
                      duration: Motion.reduced(context)
                          ? Duration.zero
                          : Motion.enter,
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: costTrying ? costMoneyBlock(j, e) : costAskMoney(j)),
                  const SizedBox(height: 14),
                  Semantics(
                      header: true,
                      child: Text(
                          tr3('盖房的路', 'Құрылыс жолы', 'Путь стройки',
                              'The way there',
                              ky: 'Курулуш жолу', uz: 'Qurilish yoʻli'),
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: t.ink))),
                  const SizedBox(height: 2),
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
      Text(
          e.missing.isEmpty
              ? _untilName(history.present.extras.cost.details.scope)
              : tr3('已经有价格的部分', 'Бағасы белгілі бөлігі',
                  'То, на что есть цена', 'The part that has a price',
                  ky: 'Баасы белгилүү бөлүгү', uz: 'Narxi maʼlum qismi'),
          style: small),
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
                          Text(
                              '${e.missing.isEmpty ? '≈ ' : ''}${costShort(e.total.round(), e.currency)}',
                              key: const Key('cost-total'),
                              style: TextStyle(
                                  fontSize: 36,
                                  height: 1.15,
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
                    '实际可能 ${shortCash(e.low)}–${shortCash(e.high)}',
                    '${range(e)} болуы мүмкін',
                    'может быть ${range(e)}',
                    'could be ${range(e)}',
                    ky: '${range(e)} болушу мүмкүн',
                    uz: '${range(e)} boʻlishi mumkin'),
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

  /// From the least to the most, the million said once.
  String range(CostEstimate e) {
    final (a, b) = (shortCash(e.low), shortCash(e.high));
    final (x, y) = (a.split(' '), b.split(' '));
    return x.length == 2 && y.length == 2 && x.last == y.last
        ? '${x.first}–$b'
        : '$a–$b';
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
                                    '等报价补上，总价会更高',
                                    'Бағасы қосылғанда жалпы сома өседі',
                                    'С их ценой сумма станет больше',
                                    'With their prices the total will grow',
                                    ky: 'Баасы кошулганда жалпы сумма өсөт',
                                    uz: 'Narxi qoʻshilsa, jami summa oshadi'),
                                style: TextStyle(fontSize: 14, color: t.ink)),
                          ])),
                      Icon(YIcons.chevronRight, size: 18, color: t.muted),
                    ])))));
  }

  /// The way in: nobody is told what money they have before they say it.
  Widget costAskMoney(CostJourney j) {
    final t = Tokens.of(context);
    return Material(
        color: Tokens.mix(t.ink, t.dark ? 0.1 : 0.05, t.bg),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Semantics(
            button: true,
            child: InkWell(
                key: const Key('cost-try'),
                onTap: () {
                  Haptic.tick();
                  // From the first stage that stands, so there is something to see.
                  var need = 0.0;
                  for (final s in j.stops) {
                    need += s.left;
                    if (s.step.parts.isNotEmpty) break;
                  }
                  final to = _roundFunds(need, j);
                  update(() {
                    costTrialStart = to;
                    costHeld.value = to;
                  });
                  // The slider, the house and the stages together: the
                  // total goes up, it stands in the bar as well.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    final at = costMoneyKey.currentContext;
                    if (at == null || !mounted) return;
                    Scrollable.ensureVisible(at,
                        duration: Motion.reduced(context)
                            ? Duration.zero
                            : Motion.enter,
                        curve: Curves.easeOutCubic);
                  });
                },
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                        child: Row(children: [
                          Expanded(
                              child: Text(
                                  tr3(
                                      '我的钱够建到哪里？',
                                      'Ақшам қай жерге жетеді?',
                                      'На что хватит моих денег?',
                                      'How far will my money go?',
                                      ky: 'Акчам кайсы жерге жетет?',
                                      uz: 'Pulim qayergacha yetadi?'),
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: t.ink))),
                          Icon(YIcons.chevronRight, size: 18, color: t.muted),
                        ]))))));
  }

  /// [v] as a finger can stop on it, never short of what it pays for.
  int _roundFunds(double v, CostJourney j) {
    final step = estimate.currency == Currency.kzt ? 100000 : 1000;
    return (math.min(v, math.max(1.0, j.toPay)) / step).ceil() * step;
  }

  /// Puts the trial of the money away: the house stands whole again.
  void clearFunds() {
    Haptic.tick();
    costTrialStart = null;
    costHeld.value = null;
    if ((history.present.extras.cost.funds ?? 0) > 0) {
      action('SetCost', {'funds': null});
    } else {
      update(() {});
    }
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
    final next = costVerdictNext(j);
    return Container(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 2, 4, 12),
        decoration: BoxDecoration(
            color: Tokens.mix(t.ink, t.dark ? 0.1 : 0.05, t.bg),
            borderRadius: BorderRadius.circular(16)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Semantics(
                    button: true,
                    child: InkWell(
                        key: const Key('cost-funds'),
                        onTap: editCostFunds,
                        child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 44),
                            child: Row(children: [
                              Expanded(
                                  child: Wrap(
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 12,
                                      children: [
                                    Text(
                                        tr3('可用资金', 'Ақша болса',
                                            'Если есть', 'With',
                                            ky: 'Акча болсо', uz: 'Pul boʻlsa'),
                                        style: TextStyle(
                                            fontSize: 15, color: t.ink)),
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
                            ]))))),
            IconButton(
                key: const Key('cost-funds-clear'),
                tooltip: tr3('清除试算', 'Есепті жабу', 'Убрать расчёт',
                    'Clear', ky: 'Эсепти жабуу', uz: 'Hisobni yopish'),
                onPressed: clearFunds,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Icon(YIcons.close, size: 18, color: t.muted)),
          ]),
          Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SliderTheme(
                        data: SliderThemeData(
                            trackHeight: 6,
                            activeTrackColor: t.accent,
                            inactiveTrackColor:
                                Tokens.mix(t.ink, 0.16, t.panel),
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
                                  if (journeyFor(to).last != j.last) {
                                    Haptic.tick();
                                  }
                                  costTrialStart = null;
                                  costHeld.value = to;
                                },
                                onChangeEnd: (_) => keepHeldFunds()))),
                    Semantics(
                        liveRegion: true,
                        child: Text(costVerdict(j),
                            key: const Key('cost-verdict'),
                            style: TextStyle(
                                fontSize: 16,
                                height: 1.3,
                                fontWeight: FontWeight.w600,
                                color: t.ink))),
                    if (next.isNotEmpty)
                      Text(next,
                          key: const Key('cost-verdict-next'),
                          style: TextStyle(
                              fontSize: 14,
                              height: 1.35,
                              color: t.ink,
                              fontFeatures: _figures)),
                  ])),
        ]));
  }

  /// Keeps the money the slider was let go at; the page's own start of a
  /// trial is no money of theirs and is let go of.
  void keepHeldFunds() {
    final to = costHeld.value;
    if (to == null) return;
    costHeld.value = null;
    if (to == costTrialStart) {
      costTrialStart = null;
      return;
    }
    if (to != (history.present.extras.cost.funds ?? 0)) {
      action('SetCost', {'funds': to == 0 ? null : to});
    }
  }

  /// How far the money goes, by the prices there are.
  String costVerdict(CostJourney j) {
    if (j.done) {
      return estimate.missing.isEmpty
          ? tr3('预计够把整栋房子盖完', 'Үйді аяқтауға жетуі керек',
              'Должно хватить на весь дом',
              'Should be enough for the whole house',
              ky: 'Үйдү бүтүрүүгө жетиши керек',
              uz: 'Uyni bitirishga yetishi kerak')
          : tr3('有价格的部分都够了', 'Бағасы белгілі бөлігіне жетеді',
              'Хватает на всё, у чего есть цена',
              'Enough for all that has a price',
              ky: 'Баасы белгилүү бөлүгүнө жетет',
              uz: 'Narxi maʼlum qismiga yetadi');
    }
    if (j.last < 0) {
      final next = this.costStageName(j.next!.stage);
      return tr3('还不够做完“$next”', '«$next» кезеңіне әлі жетпейді',
          'Пока не хватает на «$next»', 'Not yet enough for $next',
          ky: '«$next» этабына азырынча жетпейт',
          uz: '«$next» uchun hali yetmaydi');
    }
    final done = this.costStageName(j.stops[j.last].stage);
    return tr3('预计能盖完“$done”', 'Шамамен «$done» бітеді',
        'Примерно хватит по этап «$done»', 'Should pay through $done',
        ky: 'Болжол менен «$done» бүтөт', uz: 'Taxminan «$done» bitadi');
  }

  /// What is left after that and what the next stage still wants: the two
  /// together are what that stage costs.
  String costVerdictNext(CostJourney j) {
    final cur = estimate.currency;
    // About is about: no single tenge in it.
    final step = cur == Currency.kzt ? 10000 : 100;
    String cash(num v) => costShort((v / step).round() * step, cur)
        .replaceAll(' ', '\u00a0');
    final spent = [
      for (final (i, s) in j.stops.indexed)
        if (i <= j.last) s
    ];
    final left =
        costFunds - spent.fold(0.0, (sum, s) => sum + s.left);
    final next = j.next == null ? '' : this.costStageName(j.next!.stage);
    return [
      // Too little to be worth a word.
      if (j.last >= 0 && left >= 50000)
        tr3('还剩约 ${cash(left)}', 'Шамамен ${cash(left)} қалады',
            'Останется около ${cash(left)}', 'About ${cash(left)} left',
            ky: 'Болжол менен ${cash(left)} калат',
            uz: 'Taxminan ${cash(left)} qoladi'),
      if (!j.done)
        tr3(
            '做完“$next”还差约 ${cash(j.short)}',
            '«$next» үшін тағы ${cash(j.short)} керек',
            'На «$next» нужно ещё ${cash(j.short)}',
            '$next needs ${cash(j.short)} more',
            ky: '«$next» үчүн дагы ${cash(j.short)} керек',
            uz: '«$next» uchun yana ${cash(j.short)} kerak'),
      if (!j.done && spent.any((s) => s.missing.isNotEmpty))
        tr3('没有价格的材料没算', 'Бағасы жоқ материал қосылмады',
            'Материалы без цены не учтены',
            'Materials without a price are not counted',
            ky: 'Баасы жок материал кошулган жок',
            uz: 'Narxsiz material qoʻshilmadi'),
    ].join('\n');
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
    final reached = costTrying && s.funded;
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final name = Text(this.costStageName(s.stage),
        style:
            TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: t.ink));
    final sum = Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(
          s.missing.isNotEmpty && s.step.amount < 1
              ? awaitingQuoteLabel
              : s.missing.isEmpty
                  ? shortCash(s.step.amount)
                  : atLeast(shortCash(s.step.amount)),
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
                    constraints: const BoxConstraints(minHeight: 60),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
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
                above: i == 0 ? null : (reached ? paidInk : t.line),
                below: reached ? paidInk : t.line,
                dotTop: 16,
                dot: Semantics(
                    label: !costTrying
                        ? null
                        : reached
                        ? tr3('钱够', 'ақша жетеді', 'денег хватает', 'paid for',
                            ky: 'акча жетет', uz: 'pul yetadi')
                        : tr3('还没有钱盖', 'ақша жетпейді', 'пока не хватает',
                            'not paid for yet',
                            ky: 'акча жетпейт', uz: 'pul yetmaydi'),
                    child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                            color: reached ? t.ink : t.bg,
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: reached
                                    ? t.ink
                                    : costTrying
                                        ? _ghostInk
                                        : t.muted,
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
                    color: costTrying && j.done ? t.ink : t.muted))),
        above: t.line,
        dotTop: 12,
        dot: Icon(YIcons.home,
            size: 14,
            color: !costTrying
                ? t.muted
                : j.done
                    ? t.ink
                    : _ghostInk));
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
    // As many as a line holds.
    var room = appLang == AppLang.zh ? 14 : 28;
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

  /// What the last change did to the cost, sum by sum.
  Future<void> openChange() async {
    final was = changeWas;
    if (was == null) return;
    final now = estimate;
    final (a, b) = (costMakeup(was), costMakeup(now));
    final delta = now.total - was.total;
    final amount = costShort(delta.abs().round(), now.currency)
        .replaceAll(' ', '\u00a0');
    final undoAt = history.present;
    final back = await showMotionSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (context) {
          final t = Tokens.of(context);
          String signed(double v) =>
              '${v < 0 ? '−' : '+'}${costCash(v.abs().round(), now.currency)}';
          return SafeArea(
              child: SingleChildScrollView(
                  key: const Key('cost-change-sheet'),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                            delta < 0
                                ? tr3('大约省 $amount', 'Шамамен $amount арзан',
                                    'Дешевле примерно на $amount',
                                    'About $amount less',
                                    ky: 'Болжол менен $amount арзан',
                                    uz: 'Taxminan $amount arzon')
                                : tr3('大约多花 $amount', 'Шамамен $amount қымбат',
                                    'Дороже примерно на $amount',
                                    'About $amount more',
                                    ky: 'Болжол менен $amount кымбат',
                                    uz: 'Taxminan $amount qimmat'),
                            style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: delta < 0 ? t.ok : t.ink,
                                fontFeatures: _figures)),
                        const SizedBox(height: 8),
                        ...pageRows([
                          for (final (name, v) in [
                            (materialsName, b.materials - a.materials),
                            (labourName, b.labour - a.labour),
                            (servicesName, b.services - a.services),
                            (reserveName, b.reserve - a.reserve),
                          ])
                            if (v.abs() >= 0.5) factRow(name, signed(v)),
                          factRow(
                              tr3('整栋房子', 'Бүкіл үй', 'Весь дом',
                                  'Whole house',
                                  ky: 'Бүт үй', uz: 'Butun uy'),
                              '${shortCash(was.total)} → ${shortCash(now.total)}',
                              key: const Key('cost-change-total'),
                              strong: true),
                        ]),
                        if (history.canUndo) ...[
                          const SizedBox(height: 12),
                          OutlinedButton(
                              key: const Key('cost-change-undo'),
                              style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 50)),
                              onPressed: () => Navigator.pop(context, true),
                              child: Text(_undoText)),
                        ],
                      ])));
        });
    // Only that change, not one made since.
    if (back == true && mounted && identical(undoAt, history.present)) undo();
  }

  String get _undoText => tr3('撤销', 'Қайтару', 'Вернуть', 'Undo',
      ky: 'Кайтаруу', uz: 'Qaytarish');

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
              child: InkWell(
                  onTap: changeWas == null ? null : openChange,
                  child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 8, 16),
                  child: Semantics(
                      liveRegion: true,
                      child: Text(changeNote ?? '',
                          key: const Key('change-note'),
                          style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: ink,
                              fontFeatures: _figures)))))),
          if (changeWas != null) Icon(YIcons.chevronRight, size: 16, color: ink),
          if (history.canUndo)
            TextButton(
                key: const Key('phone-undo'),
                style: TextButton.styleFrom(
                    foregroundColor: ink,
                    minimumSize: const Size(64, 52),
                    padding: const EdgeInsets.symmetric(horizontal: 16)),
                onPressed: undo,
                child: Text(
                    _undoText,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700))),
        ]));
  }

  // ------------------------------------------------------------- the bar

  /// The budget and what to buy, and the assistant beside them.
  Widget costDock() {
    final t = Tokens.of(context);
    final names = [
      tr3('建房预算', 'Бюджет', 'Бюджет', 'Budget', ky: 'Бюджет', uz: 'Byudjet'),
      tr3('采购清单', 'Базар тізімі', 'Список покупок', 'Shopping list',
          ky: 'Базар тизмеси', uz: 'Bozor roʻyxati'),
    ];
    const keys = ['cost-lens-parts', 'cost-lens-list'];
    const icons = [YIcons.home, YIcons.list];
    final at = costLens == 'list' ? 1 : 0;
    void go(int i) {
      Haptic.tick();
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
