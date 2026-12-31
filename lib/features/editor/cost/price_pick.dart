import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/cost/stage_kit.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_draft.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_walls.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/source_ref.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/haptics/haptic.dart';
import 'package:yusal/service/settings/settings.dart';

/// What a part of the house is made of, and choosing another: the part is
/// tapped on the house, the materials come up under it, and the house
/// wears the one looked at. Nothing is changed by looking.
extension PricePickPart on HouseEditorState {
  static final _worn = Expando<Map<String, HouseDocument>>();

  /// What is picked on the page now open.
  WorkPick? get workPickNow =>
      workPick != null && workPick!.at == costOpen ? workPick : null;

  /// The storey the walls are read of, while the house has it.
  int? get workFloorNow {
    final f = workFloor;
    return f == null || f >= history.present.floors.length ? null : f;
  }

  bool get workPanelOpen => workPickNow != null || workShow;

  void closeWorkPanel() => update(() {
        workPick = null;
        workShow = false;
      });

  /// Whether another material of [group] makes any difference here.
  bool _hasChoice(String group) =>
      costChoiceList().any((c) => c.group == group);

  /// Opens the materials of what was tapped; false when it has none.
  bool pickPart(String part, SourceRef? source) {
    if (!priceWorkOn || !phone) return false;
    final group = switch (part) {
      'outerWalls' => 'outerUnit',
      'innerWalls' => 'innerUnit',
      'roof' || 'attic' => 'roof',
      _ => null,
    };
    if (group == null || !_hasChoice(group)) return false;
    Haptic.tick();
    openPick(group, wall: source is WallSource ? source.wall : null);
    return true;
  }

  void openPick(String group, {WallRef? wall}) => update(() {
        workShow = false;
        workPick = (
          group: group,
          value: choiceNow(priceDoc, group),
          at: costOpen,
          wall: wall
        );
      });

  /// The house as the price pages draw it: with what is tried, and what is
  /// looked at.
  HouseDocument get houseShown {
    final base = priceDoc;
    final pick = workPickNow;
    if (pick == null) return base;
    final bare = pick.group == 'outerUnit';
    if (!bare && pick.value == choiceNow(base, pick.group)) return base;
    return (_worn[base] ??= {})['${pick.group}/${pick.value.name}'] ??= () {
      final doc = withChoice(base, pick.group, pick.value);
      final x = doc.extras.exterior;
      return HouseDocument(
          meta: doc.meta,
          mainEntranceOpeningId: doc.mainEntranceOpeningId,
          defaults: doc.defaults,
          footprint: doc.footprint,
          axes: doc.axes,
          floors: doc.floors,
          roof: doc.roof,
          extras: doc.extras.copyWith(
              exterior: switch (pick.value) {
            // The wall before it is finished: in the colour of its block.
            final MasonryUnit u when bare =>
              x.copyWith(facadeColor: () => masonryColor(u)),
            FacadeFinish() => x.copyWith(facadeColor: () => null),
            RoofCovering() => x.copyWith(roofColor: () => null),
            _ => x,
          }));
    }();
  }

  /// The colour a wall of [u] has before it is finished.
  static int masonryColor(MasonryUnit u) => switch (u) {
        MasonryUnit.aerated => 0xE6E3DC,
        MasonryUnit.brick => 0xA8492F,
        MasonryUnit.cinder => 0x7D7A75,
        MasonryUnit.silicate => 0xE9E4D6,
        MasonryUnit.concreteBrick => 0x9A958D,
        MasonryUnit.foam => 0xD3D1CB,
        MasonryUnit.sandCement => 0xA6A198,
        MasonryUnit.claydite => 0x8B7F72,
        MasonryUnit.polystyrene => 0xBFC2C2,
        MasonryUnit.ceramicBlock => 0xBE6A45,
      };

  /// What the whole house would come to with [value] more than it does
  /// with what is tried now.
  double _more(String group, Enum value) {
    if (value == choiceNow(priceDoc, group)) return 0;
    final now = houseWith(priceDraft).estimate.total;
    if (priceDraft.isEmpty) {
      final c = costChoiceList()
          .where((c) => c.group == group && c.value == value)
          .firstOrNull;
      if (c != null) return shownGap(c.houseTotal, now);
    }
    return shownGap(
        houseWith(priceDraft.put(DraftChange.choice(group, value)))
            .estimate
            .total,
        now);
  }

  /// Says on the house which part is looked at, and in what.
  Widget pickMark(SceneShot shot) {
    final pick = workPickNow;
    if (pick == null) return const SizedBox.shrink();
    final wall = pick.wall;
    final at = switch (pick.group) {
      'roof' => placeOf('roof', along: 0.5)(shot),
      'innerUnit' =>
        placeOf('innerWalls', sources: sourcesOf('innerWalls'), top: true)(
            shot),
      _ => placeOf('outerWalls',
          sources: wall == null || pick.group != 'outerUnit'
              ? sourcesOf('outerWalls')
              : [WallSource(wall)])(shot),
    };
    if (at == null) return const SizedBox.shrink();
    return IgnorePointer(
        child: CustomSingleChildLayout(
            delegate: _At(at),
            child: DecoratedBox(
                decoration: BoxDecoration(
                    color: StageLook.point,
                    borderRadius: BorderRadius.circular(14)),
                child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Text(costChoiceValueName(pick.group, pick.value.name),
                        key: const Key('pick-mark'),
                        textScaler: MediaQuery.textScalerOf(context)
                            .clamp(maxScaleFactor: 1.3),
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xff1b0e05)))))));
  }

  /// The materials the part can have, each with what it does to the price.
  Widget pickPanel(WorkPick pick) => Builder(builder: (context) {
        final t = Tokens.of(context);
        final group = pick.group;
        final now = choiceNow(priceDoc, group);
        final values = [
          for (final c in costChoiceList())
            if (c.group == group) c.value
        ];
        final masonry = group == 'outerUnit' || group == 'innerUnit';
        final wall = pick.wall;
        final both = (group == 'outerUnit' || group == 'facade') &&
            _hasChoice('outerUnit') &&
            _hasChoice('facade');
        void look(Enum v) {
          if (v == pick.value) return;
          Haptic.tick();
          update(() => workPick =
              (group: group, value: v, at: pick.at, wall: pick.wall));
        }

        final rows = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Of an outside wall there are two things to choose: the
              // switch between them is the name of the panel.
              if (!both)
                _panelHead(costGroupName(group))
              else
                  Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                      child: Seg<String>(
                          key: const Key('pick-group'),
                          label: costPartName('outerWalls'),
                          fill: true,
                          value: group,
                          items: [
                            ('outerUnit', _blockName),
                            ('facade', _finishName),
                          ],
                          onChanged: (g) => openPick(g, wall: pick.wall))),
              SingleChildScrollView(
                  key: ValueKey('pick-row-$group'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: IntrinsicHeight(
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                        for (final v in values)
                          Padding(
                              padding:
                                  const EdgeInsetsDirectional.only(end: 8),
                              child: _Sample(
                                  key: ValueKey('pick-${v.name}'),
                                  name: costChoiceValueName(group, v.name),
                                  picture: ColourSample(v),
                                  on: v == pick.value,
                                  caution:
                                      costCautionTexts(group, v).isNotEmpty,
                                  more: v == now
                                      ? _nowName
                                      : _short(_more(group, v)),
                                  less: _more(group, v) < 0,
                                  onTap: () => look(v))),
                        // Blocks without a price are behind the last.
                        if (masonry)
                          _Sample(
                              key: const Key('pick-others'),
                              name: tr3('更多材料', 'Басқа материал',
                                  'Другие материалы', 'More materials',
                                  ky: 'Башка материалдар',
                                  uz: 'Boshqa materiallar'),
                              picture: Icon(YIcons.chevronRight,
                                  size: 24, color: t.muted),
                              on: false,
                              more: '',
                              onTap: () => openCostPage('beside:$group')),
                      ]))),
              for (final c in costCautionTexts(group, pick.value))
                Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                    child: Text(c,
                        key: const Key('pick-caution'),
                        style: TextStyle(
                            fontSize: 14, height: 1.35, color: t.warnText))),
              if (wall != null && group != 'facade')
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: factRow(_thisWall, '',
                        key: const Key('pick-wall'),
                        onTap: () => openWall(wall))),
            ]);
        return Column(
            key: const Key('work-pick'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The two ways on stay in sight whatever is said above.
              Flexible(child: SingleChildScrollView(child: rows)),
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                  child: Row(children: [
                    OutlinedButton(
                        key: const Key('pick-keep'),
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(96, 50)),
                        onPressed: closeWorkPanel,
                        child: Text(tr3('保留', 'Қалдыру', 'Оставить', 'Keep',
                            ky: 'Калтыруу', uz: 'Qoldirish'))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: FilledButton(
                            key: const Key('pick-compare'),
                            style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 50)),
                            onPressed: pick.value == now
                                ? null
                                : () => openCostPage(
                                    'beside:$group/${pick.value.name}'),
                            child: Text(_compareName,
                                textAlign: TextAlign.center))),
                  ])),
            ]);
      });

  /// The name of a panel and the way out of it.
  Widget _panelHead(String name) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 8, 4),
      child: Row(children: [
        Expanded(
            child: Semantics(
                header: true,
                child: Text(name,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w700)))),
        IconButton(
            key: const Key('work-panel-close'),
            tooltip: closeText,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            onPressed: closeWorkPanel,
            icon: const Icon(YIcons.close, size: 20)),
      ]));

  /// How the house is shown: taken apart, looked through.
  Widget showWorkPanel({required bool apart}) => Builder(builder: (context) {
        final t = Tokens.of(context);
        final small = TextStyle(fontSize: 13, color: t.muted);
        return Column(
            key: const Key('work-show-panel'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _panelHead(sceneShowName),
              if (apart)
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(_apartName,
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                          ValueListenableBuilder<double>(
                              valueListenable: workLift,
                              builder: (context, v, _) => Slider(
                                  key: const Key('work-lift'),
                                  value: v,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  inactiveColor: softFill(t),
                                  semanticFormatterCallback: (v) =>
                                      '$_apartName ${(v * 100).round()} %',
                                  onChanged: (v) => workLift.value = v)),
                          Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                    tr3('合起来', 'Жинақы', 'Собран', 'Together',
                                        ky: 'Чогуу', uz: 'Yigʻilgan'),
                                    style: small),
                                Text(
                                    tr3('全拆开', 'Бөлшектелген', 'Разобран',
                                        'Apart',
                                        ky: 'Ачылган', uz: 'Ochilgan'),
                                    style: small),
                              ]),
                        ])),
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                  child: ValueListenableBuilder<bool>(
                      valueListenable: workGlass,
                      builder: (context, on, _) => switchRow(
                          tr3('看里面', 'Ішін көру', 'Заглянуть внутрь',
                              'See inside',
                              ky: 'Ичин көрүү', uz: 'Ichini koʻrish'), on,
                          (v) {
                        Haptic.tick();
                        workGlass.value = v;
                      }, key: const Key('work-glass')))),
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: factRow(
                      tr3('恢复原来的样子', 'Көріністі қалпына келтіру',
                          'Вернуть вид', 'Put the view back',
                          ky: 'Көрүнүштү калыбына келтирүү',
                          uz: 'Koʻrinishni tiklash'),
                      '',
                      key: const Key('work-view-home'), onTap: () {
                    Haptic.tick();
                    workLift.value = 1;
                    workGlass.value = false;
                    refitScene();
                  })),
            ]);
      });

  String get _apartName => tr3('拆开', 'Бөлшектеу', 'Разобрать', 'Take apart',
      ky: 'Ачуу', uz: 'Ochish');
  String get _compareName => tr3('对比', 'Салыстыру', 'Сравнить', 'Compare',
      ky: 'Салыштыруу', uz: 'Solishtirish');
  String get _nowName =>
      tr3('现在', 'Қазір', 'Сейчас', 'Now', ky: 'Азыр', uz: 'Hozir');
  String get _blockName => tr3('墙体', 'Қабырға', 'Стена', 'Wall',
      ky: 'Дубал', uz: 'Devor');
  String get _finishName => tr3('外饰面', 'Қасбет', 'Фасад', 'Facade',
      ky: 'Фасад', uz: 'Fasad');
  String get _thisWall => tr3('只看这面墙', 'Осы қабырға', 'Только эта стена',
      'This wall alone', ky: 'Ушул дубал', uz: 'Faqat shu devor');
  String get changeWord => tr3('更换', 'Ауыстыру', 'Заменить', 'Change',
      ky: 'Алмаштыруу', uz: 'Almashtirish');

  String _short(double v) =>
      v.abs() < 1 ? '±0' : costSigned(v, estimate.currency);

  // --------------------------------------------- what a stage is made of

  /// What stage [s] is made of, each with the way to change it.
  List<Widget> madeOf(String s) {
    final doc = priceDoc;
    final of = stageCosts[s] ?? const <String>[];
    // Each stands in the stage whose sum it changes.
    bool priced(String line) => estimate.lines
        .any((l) => l.key.startsWith(line) && of.contains(l.stage));
    final groups = {
      for (final c in costChoiceList())
        if (c.group == 'facade'
            ? priced('facade')
            : quotePlace('part:${c.part}') == 'stage:$s')
          c.group
    };
    final ins = doc.extras.wallLayers
        .where((l) => l.material == LayerMaterial.ins)
        .firstOrNull;
    final strip = doc.extras.foundation.type == FoundationType.strip;
    final f = doc.extras.foundation;
    bool tried(String slot) =>
        priceDraft.changes.any((c) => c.slot.startsWith(slot));
    return [
      if (s == 'found' && strip)
        _Made(
            key: const Key('made-footing'),
            name: footingName,
            now: '${f.width} × ${f.height} mm',
            changed: tried('footing'),
            way: resizeWord,
            onTap: () => openCostPage('beside:footing')),
      for (final g in choiceGroups.keys)
        if (groups.contains(g))
          _Made(
              key: ValueKey('made-$g'),
              name: costGroupName(g),
              now: costChoiceValueName(g, choiceNow(doc, g).name),
              changed: tried(g),
              way: changeWord,
              onTap: () => openPick(g)),
      if (ins != null && priced('wallIns'))
        _Made(
            key: const Key('made-insulation'),
            name: insulationName,
            now: '${ins.thickness} mm',
            changed: tried(DraftChange.insulationSlot),
            way: resizeWord,
            onTap: () => openCostPage('beside:insulation')),
    ];
  }

  String get resizeWord => tr3('修改', 'Өзгерту', 'Изменить', 'Resize',
      ky: 'Өзгөртүү', uz: 'Oʻzgartirish');

  // ------------------------------------------------- storey by storey

  /// What stands on [storey], for the rest to go faint.
  Set<SourceRef> storeySources(int storey) {
    final f = derived.floors[storey];
    return {
      for (final w in f.base.wallSegments) WallSource(w.ref),
      for (final o in f.openings) OpeningSource(o.opening.id),
    };
  }

  /// The whole of the walls, or those of one storey.
  Widget storeySwitch() => Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
      child: Seg<int?>(
          key: const Key('work-floors'),
          fill: true,
          value: workFloorNow,
          items: [
            (
              null,
              tr3('整栋', 'Бүкіл үй', 'Весь дом', 'Whole house',
                  ky: 'Бүт үй', uz: 'Butun uy')
            ),
            for (final (i, f) in history.present.floors.indexed)
              (i, displayFloorName(f.name)),
          ],
          onChanged: (v) => update(() => workFloor = v)));

  /// What the walls of [storey] take, and each of them to be opened.
  List<Widget> storeyWalls(int storey) {
    final t = structureTakeoff(history.present, derived).lintelByOpening;
    final lintels = derived.floors[storey].openings
        .where((o) => t.containsKey(o.opening.id))
        .length;
    String pcs(int n) => quoteCount(n + 0.0, 'pcs');
    List<Widget> kind(bool inner) {
      final walls = [
        for (final w in houseWalls(history.present, derived, inner: inner))
          if (w.floor == storey) w
      ];
      if (walls.isEmpty) return const [];
      return [
        StageHead(costPartName(inner ? 'innerWalls' : 'outerWalls'),
            sum: '≈${pcs(walls.fold(0, (s, w) => s + quoteWallCost(w).blocks))}'),
        for (final w in walls)
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: factRow(wallName(w).split(' · ').last,
                  '≈${pcs(quoteWallCost(w).blocks)}',
                  key: ValueKey('storey-wall-${wallPageOf(w.ref)}'),
                  onTap: () => openWall(w.ref))),
      ];
    }

    return [
      ...kind(false),
      ...kind(true),
      if (lintels > 0)
        StageHead(
            tr3('过梁', 'Перемычка', 'Перемычки', 'Lintels',
                ky: 'Перемычка', uz: 'Peremichka'),
            sum: pcs(lintels)),
    ];
  }
}

/// One thing the stage is made of: what it is, what of, and the way to
/// change it said in a word.
class _Made extends StatelessWidget {
  const _Made(
      {super.key,
      required this.name,
      required this.now,
      required this.way,
      this.changed = false,
      required this.onTap});
  final String name;
  final String now;
  final String way;

  /// Another than the house has is tried.
  final bool changed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return StageTap(
        onTap: onTap,
        radius: 0,
        child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: DecoratedBox(
                decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: t.line))),
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 58),
                    child: Row(children: [
                      Expanded(
                          child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                        changed
                                            ? '$name · ${tr3('已改', 'Өзгертілді', 'Изменено', 'Changed', ky: 'Өзгөртүлдү', uz: 'Oʻzgartirildi')}'
                                            : name,
                                        style: TextStyle(
                                            fontSize: 13,
                                            color: changed
                                                ? t.warnText
                                                : t.muted)),
                                    Text(now,
                                        style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            color: t.ink)),
                                  ]))),
                      const SizedBox(width: 10),
                      DecoratedBox(
                          decoration: ShapeDecoration(
                              shape: StadiumBorder(
                                  side: BorderSide(color: t.line))),
                          child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              child: Text(way,
                                  style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: t.ink)))),
                    ])))));
  }
}

/// A material to look at: what it looks like, its name, and what the whole
/// house costs more or less with it.
class _Sample extends StatelessWidget {
  const _Sample(
      {super.key,
      required this.name,
      required this.picture,
      required this.on,
      required this.more,
      this.less = false,
      this.caution = false,
      required this.onTap});
  final String name;
  final Widget picture;
  final bool on;
  final String more;
  final bool less;
  final bool caution;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    return Semantics(
        button: true,
        selected: on,
        child: Material(
            color: softFill(t),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                    width: 2, color: on ? t.ink : Colors.transparent)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: onTap,
                child: SizedBox(
                    width: 128,
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                  height: 48,
                                  width: double.infinity,
                                  child: Center(child: picture)),
                              const SizedBox(height: 6),
                              Text(name,
                                  style: TextStyle(
                                      fontSize: 14,
                                      height: 1.2,
                                      fontWeight: FontWeight.w600,
                                      color: t.ink)),
                              const SizedBox(height: 2),
                              Row(children: [
                                if (caution) ...[
                                  Icon(YIcons.warning,
                                      size: 14, color: t.warnText),
                                  const SizedBox(width: 4),
                                ],
                                Expanded(
                                    child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: Text(more,
                                            style: TextStyle(
                                                fontSize: 14,
                                                color: less ? t.ok : t.muted,
                                                fontFeatures: stageFigures)))),
                              ]),
                            ]))))));
  }
}

/// A material in the colour it has on the house, laid the way it is laid.
class ColourSample extends StatelessWidget {
  const ColourSample(this.value, {super.key});
  final Enum value;
  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: CustomPaint(size: Size.infinite, painter: _Laid(value)));
}

class _Laid extends CustomPainter {
  const _Laid(this.value);
  final Enum value;

  @override
  void paint(Canvas canvas, Size size) {
    final v = value;
    final ground = Color(0xff000000 |
        switch (v) {
          RoofCovering() => roofColors[v]!,
          MasonryUnit() => PricePickPart.masonryColor(v),
          _ => facadeColors[v as FacadeFinish]!,
        });
    canvas.drawRect(Offset.zero & size, Paint()..color = ground);
    final dark = Paint()
      ..color = Colors.black.withValues(alpha: 0.26)
      ..strokeWidth = 1.2;
    void across(double step) {
      for (var y = step; y < size.height; y += step) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), dark);
      }
    }

    void down(double step) {
      for (var x = step; x < size.width; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), dark);
      }
    }

    // Rows, every other one moved by half a piece.
    void bonded(double high, double wide) {
      across(high);
      for (var (n, y) = (0, 0.0); y < size.height; n++, y += high) {
        for (var x = n.isEven ? wide : wide / 2; x < size.width; x += wide) {
          canvas.drawLine(
              Offset(x, y), Offset(x, math.min(size.height, y + high)), dark);
        }
      }
    }

    switch (v) {
      case RoofCovering.metalTile:
        across(18);
        down(12);
      case RoofCovering.profiled:
        down(8);
      case RoofCovering.seam:
        down(26);
      case RoofCovering.shingle:
        bonded(11, 18);
      case RoofCovering.clayTile:
        bonded(14, 14);
      case FacadeFinish.brickTile:
        bonded(9, 24);
      case FacadeFinish.stone:
        bonded(18, 34);
      case FacadeFinish.wood:
        across(12);
      case FacadeFinish.siding:
        across(9);
      case MasonryUnit.brick || MasonryUnit.silicate || MasonryUnit.concreteBrick:
        bonded(9, 24);
      case MasonryUnit():
        bonded(19, 48);
      default:
        break;
    }
  }

  @override
  bool shouldRepaint(_Laid old) => old.value != value;
}

/// Over the point it is about, and whole inside the picture.
class _At extends SingleChildLayoutDelegate {
  const _At(this.at);
  final Offset at;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => c.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) => Offset(
      (at.dx - child.width / 2)
          .clamp(8.0, math.max(8.0, size.width - child.width - 8)),
      (at.dy - child.height / 2)
          .clamp(0.0, math.max(0.0, size.height - child.height)));

  @override
  bool shouldRelayout(_At old) => old.at != at;
}
