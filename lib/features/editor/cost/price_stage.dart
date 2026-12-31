import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/cost/cost_structure.dart';
import 'package:yusal/features/editor/cost/stage_drawings.dart';
import 'package:yusal/features/editor/cost/stage_hero.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_quote.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render2d/structure_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/state/reply_reader.dart';
import 'package:yusal/features/voice/widgets/read_aloud_button.dart';
import 'package:yusal/features/voice/widgets/voice_overlay.dart';
import 'package:yusal/service/settings/settings.dart';

/// The things of a stage not shown yet: each part of the page takes from it
/// what it can draw, and what is left at the end is listed, so nothing is
/// missed and nothing is there twice.
class _Shelf {
  _Shelf(this.left);
  final List<StageItem> left;

  List<StageItem> take(bool Function(StageItem) wants) {
    final got = left.where(wants).toList();
    left.removeWhere(got.contains);
    return got;
  }

  List<StageItem> group(String g) => take((i) => i.group == g);
}

/// One stage on one page: what it builds, and everything it takes, by kind,
/// size, number and money. There is no page under it.
extension PriceStagePart on HouseEditorState {
  static final _walls = Expando<Map<String, HouseWallCost>>();

  HouseWallCost quoteWallCost(HouseWall w) =>
      (_walls[estimate] ??= {})[wallId(w.ref)] ??= houseWallCost(
          history.present, derived, w,
          estimate: estimate, book: priceBook);

  void openStop(String stage) => openCostPage('stage:$stage');

  /// Beside what is open rather than into it: the way back stays.
  void swapCost(String what) {
    final from = costTrail;
    if (what == costOpen) return;
    openCost(what);
    update(() => costTrail = from);
  }

  Widget priceStage(String s) => priceFrame(
      StageLook.stages[s]!,
      Builder(builder: (context) {
        final j = journeyFor(0);
        final stop = j.of(s)!;
        final e = estimate;
        final made = costMakeup(e, stageCosts[s] ?? const []);
        final k = StageLook.of(context);
        final amount = itemMoney(stop.step.amount);
        return Column(children: [
          SizedBox(height: safeInsets.top),
          _numbers(k, s, j),
          Expanded(
              child: QuoteKeep(
                    key: ValueKey('stage-page-$s'),
                    start: quoteRead['stage:$s'] ?? 0,
                    onRead: (v) => quoteRead['stage:$s'] = v,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                              child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.end,
                                  spacing: 12,
                                  children: [
                                    Semantics(
                                        header: true,
                                        child: Text(this.costStageName(s),
                                            key: const Key('cost-inside-name'),
                                            style: const TextStyle(
                                                fontSize: 26,
                                                height: 1.2,
                                                letterSpacing: -0.3,
                                                fontWeight: FontWeight.w700))),
                                    Text(
                                        stop.complete
                                            ? amount
                                            : atLeast(amount),
                                        key: const Key('cost-inside-amount'),
                                        style: const TextStyle(
                                            fontSize: 23,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: stageFigures)),
                                  ])),
                          if (stop.gaps.isNotEmpty)
                            StageNotice(
                                key: const Key('cost-stage-structure'),
                                icon: YIcons.warning,
                                text: '$noDataName: ${gapNames(stop.gaps)}',
                                onTap: () => openCostPage('structure')),
                          if (stop.missing.isNotEmpty)
                            StageNotice(
                                key: const Key('cost-stage-gaps'),
                                icon: YIcons.warning,
                                text: tr3(
                                    '${buyNames(stop.missing)}没有价格',
                                    'Бағасы жоқ: ${buyNames(stop.missing)}',
                                    'Без цены: ${buyNames(stop.missing)}',
                                    'No price: ${buyNames(stop.missing)}',
                                    ky: 'Баасы жок: ${buyNames(stop.missing)}',
                                    uz: 'Narxsiz: ${buyNames(stop.missing)}'),
                                onTap: () => openCostPage('gaps')),
                          ...stageBody(s),
                          _end(s, stop, made, j),
                          SizedBox(height: safeInsets.bottom + 28),
                        ]))),
        ]);
      }));

  /// What ends the page of stage [s]: who builds it, what it is made up
  /// of, and the way on.
  Widget stageEnd(String s) {
    final j = journeyFor(0);
    return _end(s, j.of(s)!, costMakeup(estimate, stageCosts[s] ?? const []), j);
  }

  /// The way back and the numbers of all the stages: one tap to any other.
  Widget _numbers(StageLook k, String s, CostJourney j) => Row(children: [
        const SizedBox(width: 6),
        priceBack(),
        for (final o in j.stops)
          Expanded(
              child: Semantics(
                  button: true,
                  selected: o.stage == s,
                  label:
                      '${stageNumber(o.stage)}. ${this.costStageName(o.stage)}',
                  excludeSemantics: true,
                  child: InkResponse(
                      key: ValueKey('stage-number-${o.stage}'),
                      radius: 24,
                      onTap: () {
                        if (o.stage == s) return;
                        Haptic.tick();
                        swapCost('stage:${o.stage}');
                      },
                      child: SizedBox(
                          height: 44,
                          child: Center(
                              child: AnimatedContainer(
                                  duration: Motion.reduced(context)
                                      ? Duration.zero
                                      : Motion.fast,
                                  width: 30,
                                  height: 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: o.stage == s
                                          ? k.ink
                                          : k.ink.withValues(alpha: 0)),
                                  child: Text('${stageNumber(o.stage)}',
                                      textScaler: TextScaler.noScaling,
                                      style: TextStyle(
                                          fontSize: 15,
                                          height: 1.2,
                                          fontWeight: o.stage == s
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                          color: o.stage == s
                                              ? k.bg
                                              : k.soft))))))))
        ,
        // Here and not at the foot, where it stood on the sums.
        const VoiceSlot(),
        SizedBox(width: VoiceSlot.wanted() ? 4 : 10),
      ]);

  // -------------------------------------------------------- what it takes

  double _sum(Iterable<StageItem> items) =>
      items.fold(0.0, (s, i) => s + i.amount);

  List<Widget> _part(String name, List<StageItem> items,
          [List<Widget> Function(List<StageItem> items)? as]) =>
      items.isEmpty
          ? const []
          : [
              StageHead(name, sum: itemMoney(_sum(items))),
              ...as?.call(items) ?? _mixed(items),
            ];

  /// Three beside each other as long as they fill the line, the rest in
  /// rows.
  List<Widget> _mixed(List<StageItem> items) {
    final full = items.length - items.length % 3;
    return [
      if (full > 0) StageThree(items.sublist(0, full)),
      if (full > 0 && full < items.length) const SizedBox(height: 10),
      for (final i in items.skip(full)) StageRow(i),
    ];
  }

  List<Widget> _rows(List<StageItem> items) =>
      [for (final i in items) StageRow(i)];

  String get _others => tr3('其他', 'Басқасы', 'Остальное', 'The rest',
      ky: 'Башкасы', uz: 'Qolganlari');

  List<Widget> stageBody(String s) {
    final shelf = _Shelf(stageItems(s));
    return [
      ...switch (s) {
        'prep' => _prep(shelf),
        'found' => _found(shelf),
        'walls' => _wallsBody(shelf),
        'roof' => _roof(shelf),
        'openings' => _openings(shelf),
        'mep' => _services(shelf),
        'finish' => _finish(shelf),
        _ => [stageHero(s, const [])],
      },
      if (shelf.left.isNotEmpty) ..._part(_others, shelf.left),
    ];
  }

  String _of(StageItem i) => '${i.count}\u00a0${i.unit}';

  List<Widget> _prep(_Shelf shelf) {
    final all = shelf.take((_) => true);
    StageItem? of(String id) =>
        all.where((i) => i.id == 'line-$id').firstOrNull;
    final (dig, trips) = (of('excavation'), of('delivery'));
    return [
      stageHero('prep', [
        if (dig != null)
          HeroNote(Alignment.bottomLeft, dig.name,
              more: _of(dig), place: placeOf('foundation', along: 0.8)),
        if (trips != null)
          HeroNote(Alignment.bottomRight, trips.name, more: _of(trips)),
      ]),
      const SizedBox(height: 14),
      for (final i in all) _Big(i),
    ];
  }

  List<Widget> _found(_Shelf shelf) {
    final spec = history.present.extras.foundation;
    final f = foundationTakeoff(history.present, derived);
    final strip = spec.type == FoundationType.strip;
    final (long, inner) = (f.mainLength / 1000, f.partitionLength / 1000);
    final outerName = tr3('承重墙下', 'Тірек қабырға асты', 'Под несущими',
        'Under bearing walls',
        ky: 'Көтөрүүчү дубал асты', uz: 'Yuk koʻtaruvchi devor osti');
    final innerName = tr3('隔墙下', 'Ішкі қабырға асты', 'Под перегородками',
        'Under partitions',
        ky: 'Ички дубал асты', uz: 'Ichki devor osti');
    final bars = tr3('钢筋笼', 'Арматура қаңқасы', 'Каркас', 'Rebar cage',
        ky: 'Арматура каркасы', uz: 'Armatura karkasi');
    final concrete =
        shelf.take((i) => i.product == 'concrete' && i.group == 'strip');
    final steel = shelf.take((i) => i.product == 'rebar');
    final ground = shelf.group('ground');
    final order = StageLayers.order('ground');
    ground.sort((a, b) =>
        order.indexOf(a.product).compareTo(order.indexOf(b.product)));
    Widget cut(String name, double length, int bars, int dia, bool main) =>
        Expanded(
            // Its size is tried from its drawing.
            child: StageTap(
                key: main ? const Key('footing-size') : null,
                onTap: main && priceWorkOn
                    ? () => openCostPage('beside:footing')
                    : null,
                radius: 12,
                child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StripSection(
                          width: main ? spec.width : spec.partitionWidth,
                          height: main ? spec.height : spec.partitionHeight,
                          cushion: spec.cushion,
                          cover: spec.cover,
                          top: main ? spec.topBars : bars ~/ 2,
                          bottom: main ? spec.bottomBars : bars - bars ~/ 2,
                          dia: dia,
                          tallest: math.max(spec.height, spec.partitionHeight)),
                      const SizedBox(height: 6),
                      StageWords(name,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w600)),
                      Text(quoteCount(length, 'm'),
                          style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              fontFeatures: stageFigures)),
                      Text('$bars × Ø$dia', style: const TextStyle(fontSize: 14)),
                    ]))));
    return [
      stageHero('found', [
        if (strip)
          HeroNote(Alignment.topLeft, stripName,
              more: quoteCount(long + inner, 'm'),
              place: barsAt(left: true)),
        if (steel.isNotEmpty)
          HeroNote(Alignment.bottomRight, bars,
              more: strip ? '${spec.topBars} + ${spec.bottomBars} Ø${spec.barDia}' : '',
              place: barsAt(left: false)),
      ], height: 350),
      if (strip)
        Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              cut(outerName, long, spec.topBars + spec.bottomBars, spec.barDia,
                  true),
              if (spec.partitions && inner > 0)
                cut(innerName, inner, spec.partitionBars, spec.partitionBarDia,
                    false),
            ])),
      ..._part(
          tr3('基础混凝土', 'Іргетас бетоны', 'Бетон фундамента',
              'Foundation concrete',
              ky: 'Пайдубал бетону', uz: 'Poydevor betoni'),
          concrete,
          _rows),
      ..._part(_steelName, steel, (all) => [_Bars(all)]),
      ..._part(
          tr3('一层地坪，从上到下', 'Бірінші қабат едені, үстінен', 'Пол по грунту, сверху вниз',
              'Ground floor, from the top',
              ky: 'Биринчи кабат полу, үстүнөн', uz: 'Birinchi qavat poli, ustidan'),
          ground,
          (all) => [StageLayers(all, picture: 'ground')]),
    ];
  }

  String get _steelName => tr3('钢筋', 'Арматура', 'Арматура', 'Rebar',
      ky: 'Арматура', uz: 'Armatura');

  List<Widget> _wallsBody(_Shelf shelf) {
    final blocks = shelf.take((i) => MasonryUnit.values
        .any((u) => u.key == i.product));
    final laying = shelf.group('laying');
    final belt = shelf.group('belt');
    final t = structureTakeoff(history.present, derived);
    final lintels = <int, int>{};
    for (final v in t.lintelByOpening.values) {
      final long = (v / 100).round() * 100;
      if (long > 0) lintels[long] = (lintels[long] ?? 0) + 1;
    }
    final many = lintels.values.fold(0, (a, b) => a + b);
    StageItem? laid(String line) =>
        blocks.where((i) => i.uses.contains(line)).firstOrNull;
    final (outer, inner) = (laid('masonryExt'), laid('masonryInt'));
    final lintelName = tr3('过梁', 'Перемычка', 'Перемычки', 'Lintels',
        ky: 'Перемычка', uz: 'Peremichka');
    return [
      stageHero('walls', [
        if (inner != null)
          HeroNote(Alignment.topLeft, costPartName('innerWalls'),
              more: _of(inner), place: placeOf('innerWalls',
                  sources: sourcesOf('innerWalls'), left: true, top: true)),
        if (outer != null)
          HeroNote(Alignment.bottomRight, costPartName('outerWalls'),
              more: _of(outer),
              place: placeOf('outerWalls', sources: sourcesOf('outerWalls'))),
        if (many > 0)
          HeroNote(Alignment.bottomLeft, lintelName,
              more: '$many\u00a0${packName('piece')}', place: _aLintel),
      ], height: 420),
      const SizedBox(height: 12),
      StageTiles(blocks),
      for (final (part, i) in [('outerWalls', outer), ('innerWalls', inner)])
        if (i != null && i.uses.length == 1)
          if (_blocksWhere(part, i) case final split?) split,
      if (many > 0) ...[
        StageHead(lintelName, sum: '$many\u00a0${packName('piece')}'),
        _Lintels(lintels),
      ],
      ..._part(
          tr3('过梁和圈梁', 'Перемычка мен белдеу', 'Перемычки и пояс',
              'Lintels and ring beam',
              ky: 'Перемычка жана кур', uz: 'Peremichka va belbogʻ'),
          belt),
      ..._part(
          tr3('砌墙', 'Қалау', 'Кладка', 'Laying', ky: 'Калоо', uz: 'Terish'),
          laying,
          (all) => [StageTiles(all, size: 120)]),
    ];
  }

  /// The lintel nearest the eye, over an opening of an outside wall.
  Offset? _aLintel(SceneShot s) {
    final by = structureTakeoff(history.present, derived).lintelByOpening;
    return placeOf('openings', sources: [
      for (final f in derived.floors.take(1))
        for (final o in f.openings)
          if (by.containsKey(o.opening.id)) OpeningSource(o.opening.id)
    ], left: true, top: true)(s);
  }

  /// On which storey the blocks of a part go, and what is over: gables and
  /// the spare.
  Widget? _blocksWhere(String part, StageItem item) {
    final g = quoteGoods(estimate, 'walls')
        .where((g) => g.id == item.id)
        .firstOrNull;
    final all = g == null ? null : blocksOf(g);
    if (all == null) return null;
    final doc = history.present;
    final by = List<int>.filled(doc.floors.length, 0);
    for (final w in houseWalls(doc, derived, inner: part == 'innerWalls')) {
      by[w.floor] += quoteWallCost(w).blocks;
    }
    final rest = all.round() - by.fold<int>(0, (a, b) => a + b);
    if (rest < 0) return null;
    return _Split(
        name: part == 'outerWalls'
            ? tr3('外墙的块用在哪', 'Сыртқы блок қайда кетеді',
                'Куда идут наружные', 'Where the outside ones go',
                ky: 'Сырткы блок кайда кетет', uz: 'Tashqi blok qayerga ketadi')
            : tr3('内墙的块用在哪', 'Ішкі блок қайда кетеді',
                'Куда идут внутренние', 'Where the inside ones go',
                ky: 'Ички блок кайда кетет', uz: 'Ichki blok qayerga ketadi'),
        parts: [
          for (final (i, f) in doc.floors.indexed)
            if (by[i] > 0) (displayFloorName(f.name), by[i], true),
          if (rest > 0)
            (
              part == 'outerWalls' && doc.roof.pitched
                  ? tr3('山墙和余量', 'Маңдай, қор', 'Фронтоны, запас',
                      'Gables, spare',
                      ky: 'Маңдай, запас', uz: 'Peshtoq, zaxira')
                  : part == 'outerWalls'
                      ? tr3('女儿墙和余量', 'Парапет, қор', 'Парапет, запас',
                          'Parapet, spare',
                          ky: 'Парапет, запас', uz: 'Parapet, zaxira')
                  : tr3('余量', 'Қор', 'Запас', 'Spare',
                      ky: 'Запас', uz: 'Zaxira'),
              rest,
              false
            ),
        ]);
  }

  List<Widget> _roof(_Shelf shelf) {
    final slab = shelf.group('slab');
    final timber = shelf.group('timber');
    final cover = shelf.group('cover');
    final ins = shelf.group('ins');
    final main = {
      for (final i in [...slab, ...cover])
        if (const {'concrete', 'rebar', 'roofMembrane'}.contains(i.product) ||
            i.product.endsWith('Sheet') && i.group == 'cover')
          i
    };
    final layers = {for (final l in roofLayersNow) l.line};
    final sheet = cover
            .where((i) => i.product != 'roofMembrane' && i.unit == unitM2)
            .firstOrNull ??
        cover.where((i) => i.product == 'roofMembrane').firstOrNull;
    String? layer(List<String> of) => of.where(layers.contains).firstOrNull;
    final wool = ins
        .where((i) => i.product == 'wool' || i.product == 'insulation')
        .firstOrNull;
    final wood = timber.fold(0.0, (s, i) => s + _number(i.count));
    final stairs = slab.any((i) => i.product == 'stair');
    final flat = history.present.floors.length > 1 ? 'floorSlab' : 'roofSlab';
    // Under a pitched roof the slab is seen lower and more to the right than
    // the wool, so their lines do not cross.
    final low = !layers.contains('roofSlab');
    return [
      stageHero('roof', [
        if (sheet != null)
          HeroNote(Alignment.topLeft, sheet.name,
              more: _of(sheet),
              place: switch (layer(const ['roofCover', 'roofMembrane'])) {
                null => placeOf('roof', along: 0.4),
                final l => layerPlace(l),
              }),
        if (wood > 0)
          HeroNote(
              Alignment.topRight,
              tr3('木架', 'Ағаш қаңқа', 'Каркас', 'Timber frame',
                  ky: 'Жыгач каркас', uz: 'Yogʻoch karkas'),
              more: '≈${quoteCount(wood, 'm3')}',
              place: layers.contains('roofFrame')
                  ? layerPlace('roofFrame')
                  : null),
        if (wool != null)
          HeroNote(low ? Alignment.bottomLeft : Alignment.bottomRight,
              wool.name,
              more: _of(wool),
              place: switch (layer(const ['roofIns', 'atticIns'])) {
                null => null,
                final l => layerPlace(l, along: 0.85),
              }),
        if (slab.isNotEmpty)
          HeroNote(low ? Alignment.bottomRight : Alignment.bottomLeft,
              lineName(flat),
              more: slab
                  .where((i) => i.product == 'concrete')
                  .map(_of)
                  .take(1)
                  .join(),
              place: low
                  ? placeOf('floors', along: 0.3)
                  : layerPlace('roofSlab', along: 0.25)),
      ], height: 430),
      ..._part(
          stairs
              ? tr3('楼板和楼梯', 'Аражабын мен баспалдақ', 'Перекрытие и лестница',
                  'Slab and stairs',
                  ky: 'Аралык жабуу жана тепкич', uz: 'Yopma va zina')
              : tr3('楼板', 'Аражабын', 'Перекрытие', 'Slab',
                  ky: 'Аралык жабуу', uz: 'Yopma'),
          slab,
          (all) => _tilesFirst(all, main)),
      ..._part(
          tr3('屋面', 'Шатыр жабыны', 'Кровля', 'Roofing',
              ky: 'Чатыр жабуусу', uz: 'Tom yopmasi'),
          cover,
          (all) => _tilesFirst(all, main)),
      ..._part(
          tr3('木料', 'Ағаш', 'Пиломатериал', 'Timber',
              ky: 'Жыгач', uz: 'Yogʻoch'),
          timber,
          (all) => [_Timber(all)]),
      ..._part(
          tr3('保温和连接', 'Жылытқыш пен бекіткіш', 'Утепление и крепёж',
              'Insulation and fixings',
              ky: 'Жылуулагыч жана бекиткич', uz: 'Issiqlik va mahkamlash'),
          ins),
    ];
  }

  static double _number(String s) =>
      double.tryParse(s
          .replaceAll(RegExp(r'[^\d.,]'), '')
          .replaceAll(',', '.')) ??
      0;

  List<Widget> _tilesFirst(List<StageItem> all, Set<StageItem> main) {
    final big = all.where(main.contains).toList();
    final two = big.length < 2 ? const <StageItem>[] : big.take(2).toList();
    return [
      if (two.isNotEmpty) ...[StageTiles(two), const SizedBox(height: 16)],
      ..._mixed(all.where((i) => !two.contains(i)).toList()),
    ];
  }

  List<Widget> _openings(_Shelf shelf) {
    final windows = shelf.group('window');
    final doors = shelf.group('door');
    final facade = shelf.group('facade');
    final order = StageLayers.order('wallout');
    int place(StageItem i) => switch (order.indexOf(i.product)) {
          < 0 => 99,
          final n => n,
        };
    facade.sort((a, b) => place(a).compareTo(place(b)));
    final floors = history.present.floors;
    final by = {
      for (final i in windows)
        i.id: [
          for (final f in floors)
            f.openings
                .where((o) =>
                    o.kind != OpeningKind.door &&
                    i.detail.startsWith('${o.width}×${o.height}'))
                .length
        ]
    };
    final n = by.values.expand((v) => v).fold(0, (a, b) => a + b);
    final entry =
        doors.where((i) => i.product != 'foam').firstOrNull;
    final skin = facade.where((i) => i.product == 'insulation').firstOrNull;
    final pieces = countOf(0, 'pcs').$2;
    return [
      stageHero('openings', [
        if (n > 0)
          HeroNote(Alignment.bottomRight, windowsName,
              more: '$n\u00a0$pieces',
              place: placeOf('openings', sources: [
                for (final f in floors)
                  for (final o in f.openings)
                    if (o.kind != OpeningKind.door) OpeningSource(o.id)
              ])),
        if (entry != null)
          HeroNote(Alignment.bottomLeft, entry.name,
              more: _of(entry),
              place: placeOf('openings', sources: [
                if (history.present.mainEntranceOpeningId case final id?)
                  OpeningSource(id)
              ])),
        if (skin != null)
          HeroNote(
              Alignment.topRight,
              tr3('外墙面', 'Қасбет', 'Фасад', 'Facade',
                  ky: 'Фасад', uz: 'Fasad'),
              more: _of(skin),
              place: placeOf('outerWalls', sources: sourcesOf('outerWalls'))),
      ]),
      ..._part(windowsName, windows, (all) => [
            _Windows([
              for (final i in all)
                (
                  item: i,
                  count: by[i.id]!.fold(0, (a, b) => a + b),
                  where: floors.length < 2
                      ? ''
                      : [
                          for (final (f, c) in by[i.id]!.indexed)
                            if (c > 0) '${displayFloorName(floors[f].name)} $c'
                        ].join(', ')
                )
            ], pieces)
          ]),
      ..._part(
          tr3('门', 'Есік', 'Двери', 'Doors', ky: 'Эшик', uz: 'Eshik'),
          doors,
          _rows),
      ..._part(
          tr3('外墙面，从里到外', 'Қасбет, ішінен сыртқа', 'Фасад, изнутри наружу',
              'Facade, from the wall out',
              ky: 'Фасад, ичинен сыртка', uz: 'Fasad, ichdan tashqariga'),
          facade,
          (all) => [StageLayers(all, picture: 'wallout')]),
    ];
  }

  List<Widget> _services(_Shelf shelf) {
    StageItem? one(String id) =>
        shelf.left.where((i) => i.product == id).firstOrNull;
    final cable = shelf.left.where((i) => i.product == 'cable').toList();
    final kit = [
      one('boiler'),
      one('radiator'),
      cable.firstOrNull,
      one('sanitary'),
      one('elecPoint')
    ];
    // The still life is of these five things; without one of them, or with
    // words too large for it, they are rows like the rest.
    final drawn = kit.every((i) => i != null) && !stageLarge(context);
    final coils = cable.fold(0.0, (s, i) => s + _number(i.count));
    if (drawn) {
      shelf.take((i) => i == kit[0] || i == kit[1] || i == kit[3] || i == kit[4]);
    }
    return [
      if (drawn)
        _StillLife(kit: [
          for (final (n, i) in kit.nonNulls.indexed)
            (
              name: i.name,
              much: n == 2 && cable.length > 1
                  ? '≈${quoteCount(coils, 'coil')}'
                  : _of(i),
              money: n == 2 ? itemMoney(_sum(cable)) : i.money,
              onTap: n == 2 ? null : i.onTap,
              id: i.id,
            )
        ])
      else
        const SizedBox(height: 10),
      ..._part(
          tr3('锅炉、暖气和洁具', 'Қазан, радиатор, сантехника',
              'Котёл, радиаторы, сантехника', 'Boiler, radiators, bathroom',
              ky: 'Казан, радиатор, сантехника',
              uz: 'Qozon, radiator, santexnika'),
          shelf.group('device'),
          _rows),
      ..._part(
          tr3('地面找平', 'Еденді тегістеу', 'Стяжка', 'Floor screed',
              ky: 'Полду тегиздөө', uz: 'Pol tekislash'),
          shelf.group('screed'),
          _rows),
      ..._part(
          tr3('电线', 'Электр сымы', 'Кабель', 'Cable',
              ky: 'Электр зымы', uz: 'Elektr simi'),
          shelf.group('cable'),
          (all) => [StageTiles(all, size: 130)]),
      ..._part(
          tr3('管子', 'Құбыр', 'Трубы', 'Pipes', ky: 'Түтүк', uz: 'Quvur'),
          shelf.group('pipes')),
    ];
  }

  List<Widget> _finish(_Shelf shelf) {
    final floor = [...shelf.group('floor'), ...shelf.group('screed')];
    final wall = shelf.group('wall');
    final order = StageLayers.order('wallin');
    wall.sort((a, b) =>
        order.indexOf(a.product).compareTo(order.indexOf(b.product)));
    final main = {
      for (final i in floor)
        if (i.product == 'laminate' || i.product == 'tile') i
    };
    final doc = history.present;
    return [
      for (final (i, f) in doc.floors.indexed.toList().reversed) ...[
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: doc.floors.length < 2
                ? const SizedBox.shrink()
                : Text(displayFloorName(f.name),
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700))),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Semantics(
                image: true,
                label: displayFloorName(f.name),
                child: FloorSheet(
                    key: ValueKey('stage-floor-$i'),
                    floor: derived.floors[i],
                    rooms: f.rooms,
                    wet: (r) => usesTileFinish(r.type),
                    name: displayRoomName,
                    width: derived.width,
                    depth: derived.depth))),
      ],
      ..._part(
          tr3('地面', 'Еден', 'Полы', 'Floors', ky: 'Пол', uz: 'Pol'),
          floor,
          (all) => _tilesFirst(all, main)),
      ..._part(
          tr3('墙面，从里到外', 'Қабырға, ішінен сыртқа', 'Стены, слой за слоем',
              'Walls, layer by layer',
              ky: 'Дубал, ичинен сыртка', uz: 'Devor, qatlamma-qatlam'),
          wall,
          (all) => [StageLayers(all, picture: 'wallin')]),
      ..._part(
          tr3('室内门', 'Ішкі есік', 'Межкомнатные двери', 'Inside doors',
              ky: 'Ички эшик', uz: 'Ichki eshik'),
          shelf.group('door'),
          _rows),
    ];
  }

  // -------------------------------------------------------------- the end

  Widget _end(String s, JourneyStop stop, CostMakeup made, CostJourney j) {
    final e = estimate;
    final stages = stageCosts[s] ?? const <String>[];
    final self = stages.any(e.selfBuild.contains);
    final paid = paidSoFar[s] ?? 0;
    final ways = waysOf(s);
    final at = j.stops.indexWhere((o) => o.stage == s);
    final next = at + 1 < j.stops.length ? j.stops[at + 1] : null;
    return Builder(builder: (context) {
      final k = StageLook.of(context);
      final reader = ReplyReader.current;
      final link = TextStyle(
          fontSize: 15,
          color: k.ink,
          decoration: TextDecoration.underline,
          decorationColor: k.ink);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
            margin: const EdgeInsets.fromLTRB(20, 38, 20, 0),
            padding: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(
                border: Border(top: BorderSide(color: k.ink, width: 2))),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (made.materials > 0)
                StageFact(materialsName, itemMoney(made.materials),
                    key: const Key('cost-stage-materials'),
                    onTap: () => openList(s)),
              if (made.services > 0)
                StageFact(servicesName, itemMoney(made.services),
                    key: const Key('cost-stage-services')),
              if (made.labour > 0 || self)
                StageFact(labourName, itemMoney(made.labour),
                    key: const Key('cost-stage-labour'),
                    action: TextButton(
                        key: const Key('cost-self'),
                        style: TextButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 4)),
                        onPressed: () {
                          Haptic.tick();
                          for (final c in stages) {
                            action('SetCost', {'selfStage': c, 'self': !self});
                          }
                        },
                        child: Text(
                            self
                                ? tr3('改成请人', 'Маман жалдау', 'Нанять бригаду',
                                    'Hire a crew',
                                    ky: 'Уста жалдоо', uz: 'Usta yollash')
                                : tr3('自己干', 'Өзіміз', 'Сделаем сами',
                                    'Do it ourselves',
                                    ky: 'Өзүбүз', uz: 'Oʻzimiz'),
                            style: link))),
              if (made.reserve > 0)
                StageFact(
                    e.reserveOnMaterials
                        ? reserveName
                        : '$reserveName ${e.contingencyPct}%',
                    itemMoney(made.reserve),
                    key: const Key('cost-stage-reserve')),
              if (paid > 0)
                StageFact(
                    tr3('已付', 'Төленді', 'Оплачено', 'Paid',
                        ky: 'Төлөндү', uz: 'Toʻlandi'),
                    itemMoney(paid.toDouble()),
                    key: const Key('cost-stage-paid')),
              StageFact(
                  tr3('合计', 'Барлығы', 'Итого', 'In all',
                      ky: 'Баары', uz: 'Jami'),
                  stop.complete
                      ? itemMoney(stop.step.amount)
                      : atLeast(itemMoney(stop.step.amount)),
                  key: const Key('cost-stage-total'),
                  strong: true,
                  action: reader == null || !reader.available
                      ? null
                      : ReadAloudButton(
                          reader: reader, text: _aloud(stop, made))),
              Text(
                  tr3('≈ 是估算，下单前再核对。', '≈ шамамен, алар алдында тексеріңіз.',
                      '≈ примерно, проверьте перед заказом.',
                      '≈ is an estimate. Check before ordering.',
                      ky: '≈ болжолдуу, аларда текшериңиз.',
                      uz: '≈ taxminiy, olishdan oldin tekshiring.'),
                  style: TextStyle(fontSize: 14, color: k.soft)),
              const SizedBox(height: 12),
              // On the one page they stand first in the stage.
              if (ways.isNotEmpty && !(priceWorkOn && phone))
                StageFact(anotherWay, '',
                    key: const Key('cost-stage-ways'),
                    onTap: () => openWays(ways)),
              if (s == 'walls')
                StageFact(structureTitle, structureNow,
                    key: const Key('cost-structure'),
                    onTap: () => openCostPage('structure')),
              StageFact(worksTitle, '',
                  key: const Key('cost-stage-more'),
                  onTap: () => openCostPage('works:$s')),
            ])),
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: FilledButton(
                key: const Key('stage-next'),
                style: FilledButton.styleFrom(
                    backgroundColor: k.ink,
                    foregroundColor: k.bg,
                    minimumSize: const Size(0, 56),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16))),
                onPressed: () {
                  Haptic.tick();
                  if (next == null) {
                    openCost(null);
                    quoteRead.remove('');
                    update(() => quoteBack = true);
                  } else {
                    quoteRead.remove('stage:${next.stage}');
                    swapCost('stage:${next.stage}');
                  }
                },
                child: SizedBox(
                    width: double.infinity,
                    child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          Text(
                              next == null
                                  ? tr3('看总价', 'Жалпы баға', 'К общей цене',
                                      'To the whole price',
                                      ky: 'Жалпы баа', uz: 'Umumiy narx')
                                  : '${stageNumber(next.stage)}\u2002${this.costStageName(next.stage)}',
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w600)),
                          Text(
                              next == null
                                  ? itemMoney(e.total)
                                  : itemMoney(next.step.amount),
                              style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: stageFigures)),
                        ])))),
      ]);
    });
  }

  String get worksTitle => tr3(
      '付款和工钱', 'Төлем мен жұмыс', 'Оплата и работы', 'Payments and works',
      ky: 'Төлөм жана иштер', uz: 'Toʻlov va ishlar');

  /// The stage in words: its name, its sum and what that is made of.
  String _aloud(JourneyStop stop, CostMakeup made) => [
        '${this.costStageName(stop.stage)}: ${shortCash(stop.step.amount)}.',
        if (made.materials > 0) '$materialsName ${shortCash(made.materials)}.',
        if (made.labour > 0) '$labourName ${shortCash(made.labour)}.',
        if (made.services > 0) '$servicesName ${shortCash(made.services)}.',
        if (made.reserve > 0) '$reserveName ${shortCash(made.reserve)}.',
      ].join(' ');

  /// A stage's works one by one and what was paid for them.
  Widget worksPage(String stage) {
    final steps = [for (final s in journeyFor(0).stops) s.step];
    final step = steps.where((s) => s.stage == stage).firstOrNull;
    return costPageList(
        'works-$stage', step == null ? const [] : stageRows(steps, step));
  }

  /// The other ways of building what [stage] builds, the cheapest first.
  List<CostChoice> waysOf(String stage) => [
        for (final c in costChoiceList())
          if (!c.current && quotePlace('part:${c.part}') == 'stage:$stage') c
      ]..sort((a, b) => a.delta.compareTo(b.delta));
}

/// A thing of which only the number matters.
class _Big extends StatelessWidget {
  const _Big(this.item);
  final StageItem item;

  @override
  Widget build(BuildContext context) {
    if (stageLarge(context) || MediaQuery.sizeOf(context).width < 360) {
      return StageRow(item, picture: false);
    }
    return StageTap(
        key: ValueKey('stage-item-${item.id}'),
        onTap: item.onTap,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(children: [
              if (item.count.isNotEmpty) ...[
                SizedBox(
                    width: 136,
                    child: StageCount(item, size: 34, unitSize: 16)),
                const SizedBox(width: 8),
              ],
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    StageWords(item.name,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    if (item.note.isNotEmpty)
                      Text(item.note,
                          style: TextStyle(
                              fontSize: 14,
                              color: StageLook.of(context).soft)),
                  ])),
              const SizedBox(width: 8),
              Text(item.money,
                  style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      fontFeatures: stageFigures)),
            ])));
  }
}

/// Drawings beside each other, each with how many and for how much.
class _Drawn extends StatelessWidget {
  const _Drawn(this.items,
      {required this.across, required this.draw, required this.under});
  final List<StageItem> items;
  final int across;
  final Widget Function(StageItem) draw;
  final String Function(StageItem) under;

  @override
  Widget build(BuildContext context) {
    if (stageLarge(context)) {
      return Column(children: [for (final i in items) StageRow(i)]);
    }
    final k = StageLook.of(context);
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: LayoutBuilder(
            builder: (context, box) => Wrap(runSpacing: 16, children: [
                  for (final i in items)
                    SizedBox(
                        width: box.maxWidth / math.min(across, items.length),
                        child: StageTap(
                            key: ValueKey('stage-item-${i.id}'),
                            onTap: i.onTap,
                            child: Column(children: [
                              draw(i),
                              const SizedBox(height: 2),
                              Text(under(i),
                                  style:
                                      TextStyle(fontSize: 14, color: k.soft)),
                              StageCount(i),
                              FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(i.money,
                                      style: TextStyle(
                                          fontSize: 14,
                                          color: k.soft,
                                          fontFeatures: stageFigures))),
                            ])))
                ])));
  }
}

class _Bars extends StatelessWidget {
  const _Bars(this.items);
  final List<StageItem> items;

  @override
  Widget build(BuildContext context) {
    int dia(StageItem i) => sizesOf(i.detail).firstOrNull ?? 8;
    return _Drawn([...items]..sort((a, b) => dia(b).compareTo(dia(a))),
        across: 4, draw: (i) => BarEnd(dia(i)), under: (i) => i.detail);
  }
}

class _Timber extends StatelessWidget {
  const _Timber(this.items);
  final List<StageItem> items;

  @override
  Widget build(BuildContext context) {
    final sized = items.where((i) => sizesOf(i.detail).length > 1).toList();
    return Column(children: [
      _Drawn(sized,
          across: 3,
          draw: (i) => TimberEnd(sizesOf(i.detail)[0], sizesOf(i.detail)[1]),
          under: (i) => i.detail.replaceAll('×', ' × ')),
      for (final i in items)
        if (!sized.contains(i)) StageRow(i),
    ]);
  }
}

typedef _Lit = ({StageItem item, int count, String where});

/// The windows beside each other, all to one scale, with the light on.
class _Windows extends StatelessWidget {
  const _Windows(this.items, this.pieces);
  final List<_Lit> items;
  final String pieces;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    if (stageLarge(context) ||
        items.any((i) => sizesOf(i.item.detail).length < 2)) {
      return Column(children: [for (final i in items) StageRow(i.item)]);
    }
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: LayoutBuilder(builder: (context, box) {
          final widest = items.fold(
              1, (m, i) => math.max(m, sizesOf(i.item.detail)[0]));
          final scale = math.min(0.066, (box.maxWidth - 8) / widest);
          return Wrap(spacing: 26, runSpacing: 20, children: [
            for (final (:item, :count, :where) in items)
              StageTap(
                  key: ValueKey('stage-item-${item.id}'),
                  onTap: item.onTap,
                  radius: 4,
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LitWindow(sizesOf(item.detail)[0],
                            sizesOf(item.detail)[1], scale),
                        const SizedBox(height: 6),
                        Text.rich(TextSpan(children: [
                          TextSpan(
                              text: count > 0 ? '$count' : item.count,
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.w700)),
                          TextSpan(
                              text:
                                  '\u00a0${count > 0 ? pieces : item.unit}',
                              style: const TextStyle(fontSize: 14)),
                        ])),
                        Text(item.detail.replaceAll('×', ' × '),
                            style: TextStyle(fontSize: 14, color: k.soft)),
                        if (where.isNotEmpty)
                          Text(where,
                              style: TextStyle(fontSize: 14, color: k.soft)),
                        Text(item.money,
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: k.ink,
                                fontFeatures: stageFigures)),
                      ])),
          ]);
        }));
  }
}

/// The lintels by their length, drawn to one scale.
class _Lintels extends StatelessWidget {
  const _Lintels(this.by);
  final Map<int, int> by;

  @override
  Widget build(BuildContext context) {
    final longest = by.keys.reduce(math.max);
    final k = StageLook.of(context);
    return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final l in by.keys.toList()..sort())
                ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 34),
                    child: Row(children: [
                      SizedBox(
                          width: 60 *
                              MediaQuery.textScalerOf(context).scale(1),
                          child: Text(
                              '${dec((l / 1000).toStringAsFixed(1))}\u00a0$unitM',
                              style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: stageFigures))),
                      Expanded(
                          child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FractionallySizedBox(
                                  widthFactor: l / longest,
                                  child: const SizedBox(
                                      height: 14,
                                      child: ColoredBox(
                                          color: Color(0xffc2410c)))))),
                      const SizedBox(width: 14),
                      Text('× ${by[l]}',
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              fontFeatures: stageFigures)),
                    ])),
              const SizedBox(height: 6),
              Text(
                  tr3('高 200 mm，材料算在下面。', 'Биіктігі 200 mm, материалы төменде.',
                      'Высота 200 мм, материалы ниже.',
                      '200 mm high. Materials are below.',
                      ky: 'Бийиктиги 200 mm, материалы төмөндө.',
                      uz: 'Balandligi 200 mm, materiali pastda.'),
                  style: TextStyle(fontSize: 14, color: k.soft)),
            ]));
  }
}

/// Of so many, how many go where: as wide as they are many.
class _Split extends StatelessWidget {
  const _Split({required this.name, required this.parts});
  final String name;
  final List<(String, int, bool)> parts;

  @override
  Widget build(BuildContext context) {
    final k = StageLook.of(context);
    final all = parts.fold(0, (s, p) => s + p.$2);
    Widget box((String, int, bool) p) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
            color: p.$3 ? const Color(0xfffffdf8) : null,
            border: p.$3 ? null : Border.all(color: k.line, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          StageWords(p.$1, style: TextStyle(fontSize: 14, color: k.soft)),
          Text(groupDigits(p.$2),
              style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFeatures: stageFigures)),
        ]));
    return Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 7),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, p) in parts.indexed) ...[
              if (i > 0) const SizedBox(width: 3),
              Expanded(
                  flex: math.max(p.$2, (all * 0.38).round()), child: box(p)),
            ]
          ]),
        ]));
  }
}

typedef _KitPiece = ({
  String name,
  String much,
  String money,
  VoidCallback? onTap,
  String id
});

/// The boiler, a radiator, the wires, the bathroom and the sockets in one
/// picture, each with how many the house takes and for how much.
class _StillLife extends StatelessWidget {
  const _StillLife({required this.kit});

  /// In this order: boiler, radiator, cable, bathroom, sockets.
  final List<_KitPiece> kit;

  /// On the picture, 390 across.
  static const _at = [
    Offset(32, 101),
    Offset(203, 114),
    Offset(290, 143),
    Offset(149, 161),
    Offset(290, 221)
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final k = StageLook.of(context);
        final s = box.maxWidth / 390;
        const over = 78.0;
        final high = 330 * s;
        Widget words(int i, {required bool end}) {
          final p = kit[i];
          return StageTap(
              key: ValueKey('stage-item-${p.id}-kit'),
              onTap: p.onTap,
              radius: 8,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment:
                      end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    Text(p.name,
                        textAlign: end ? TextAlign.end : TextAlign.start,
                        style: const TextStyle(
                            fontSize: 15,
                            height: 1.2,
                            fontWeight: FontWeight.w700)),
                    Text(p.much,
                        style: const TextStyle(
                            fontSize: 15, fontFeatures: stageFigures)),
                    Text(p.money,
                        style: TextStyle(
                            fontSize: 13,
                            color: k.soft,
                            fontFeatures: stageFigures)),
                  ]));
        }

        final third = (box.maxWidth - 40) / 3;
        final half = (box.maxWidth - 40) / 2;
        return SizedBox(
            height: high + 2 * over + 12,
            child: Stack(children: [
              Positioned(
                  left: 0,
                  right: 0,
                  top: over,
                  height: high,
                  child: Image.asset('assets/goods/kit.webp',
                      excludeFromSemantics: true)),
              Positioned.fill(
                  child: CustomPaint(
                      painter: _Leads([
                for (final (i, p) in _at.indexed)
                  (
                    Offset(p.dx * s, p.dy * s + over),
                    Offset(
                        switch (i) {
                          0 => 38.0,
                          1 => 20 + third + 24,
                          2 => box.maxWidth - 38,
                          3 => 60.0,
                          _ => box.maxWidth - 48,
                        },
                        i < 3 ? over + 2 : over + high - 2)
                  )
              ], k))),
              for (var i = 0; i < 3; i++)
                Positioned(
                    left: 20 + third * i,
                    width: third,
                    top: 0,
                    height: over,
                    child: Align(
                        alignment: i == 2
                            ? Alignment.bottomRight
                            : Alignment.bottomLeft,
                        child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: ConstrainedBox(
                                constraints:
                                    BoxConstraints(maxWidth: third - 4),
                                child: words(i, end: i == 2))))),
              for (var i = 3; i < 5; i++)
                Positioned(
                    left: 20 + half * (i - 3),
                    width: half,
                    top: over + high + 2,
                    child: Align(
                        alignment:
                            i == 4 ? Alignment.topRight : Alignment.topLeft,
                        child: words(i, end: i == 4))),
            ]));
      });
}

class _Leads extends CustomPainter {
  const _Leads(this.lines, this.look);
  final List<(Offset, Offset)> lines;
  final StageLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = look.ink
      ..strokeWidth = 1.2;
    for (final (at, to) in lines) {
      canvas
        ..drawLine(at, to, ink)
        ..drawCircle(at, 5, Paint()..color = look.bg)
        ..drawCircle(at, 3.5, ink);
    }
  }

  @override
  bool shouldRepaint(_Leads old) => old.look != look || old.lines != lines;
}
