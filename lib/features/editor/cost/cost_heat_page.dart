import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_heat.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/engine/render3d/scene_cost.dart';
import 'package:yusal/features/editor/engine/render3d/scene_tags.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/service/settings/settings.dart';

/// The colour of a level of dearness, 1 to 3; grey where nothing is known.
Color heatColor(int level) => switch (level) {
      1 => costHeat(0.12),
      2 => costHeat(0.5),
      3 => costHeat(1),
      _ => const Color(0xff9AA0A8),
    };

/// Said by a sign as well as by colour.
String heatMarks(int level) => level == 0 ? '?' : '●' * level;

/// Where the money goes: the house coloured by it, the same as a list, and
/// what the colours mean.
extension CostHeatPart on HouseEditorState {
  String get heatTitle => tr3('钱花在哪里', 'Ақша қайда кетеді',
      'На что уходят деньги', 'Where the money goes',
      ky: 'Акча кайда кетет', uz: 'Pul qayerga ketadi');

  List<PartHeat> heatParts() {
    final split = costParts();
    final cached = heatCache;
    if (cached != null &&
        identical(cached.$1, split) &&
        cached.$2 == costHeatBy) {
      return cached.$3;
    }
    final heat = partHeat(split,
        by: costHeatBy,
        areas: costHeatBy == HeatBy.area
            ? partAreas(history.present, derived, split)
            : const {});
    heatCache = (split, costHeatBy, heat);
    return heat;
  }

  String heatValue(double v) => costHeatBy == HeatBy.amount
      ? shortCash(v)
      : '${shortCash(v)} / $unitM2';

  String heatName(HeatBy by) => by == HeatBy.amount
      ? tr3('总金额', 'Жалпы сома', 'Вся сумма', 'Whole sum',
          ky: 'Жалпы сумма', uz: 'Jami summa')
      : tr3('每平方米', 'Шаршы метрі', 'За м²', 'Per m²',
          ky: 'Чарчы метри', uz: 'Har m² ga');

  SceneTag heatTag(String part) {
    final h = heatParts().where((h) => h.part == part).firstOrNull;
    return SceneTag(
        part,
        '${costPartName(part)} ${heatMarks(h?.level ?? 0)}',
        h?.value == null ? '–' : heatValue(h!.value!),
        heatColor(h?.level ?? 0));
  }

  /// Turns the colours on and off; the camera and what is open stay.
  Widget heatButton() => Material(
      color: costHeatOn
          ? Tokens.of(context).ink
          : Tokens.mix(Tokens.of(context).ink, 0.07, Tokens.of(context).bg)
              .withValues(alpha: 0.9),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
          key: const ValueKey('cost-heat'),
          isSelected: costHeatOn,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          tooltip: tr3('按花费深浅上色', 'Шығынға қарай бояу',
              'Окрасить по затратам', 'Colour by cost',
              ky: 'Чыгымга жараша боёо', uz: 'Xarajatga qarab boʻyash'),
          onPressed: () {
            Haptic.tick();
            update(() => costHeatOn = !costHeatOn);
          },
          icon: Icon(YIcons.palette,
              size: 22,
              color: costHeatOn
                  ? Tokens.of(context).bg
                  : Tokens.of(context).ink)));

  /// What each colour stands for, over the house; a tap opens the list.
  Widget heatLegend() {
    final heat = heatParts();
    // Very large text would cover the house: the list says it all.
    final brief = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    const ink = Color(0xffFFFFFF);
    Widget line(int level, String text) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              heatSwatch(level),
              const SizedBox(width: 8),
              Flexible(
                  child: Text(text,
                      style: const TextStyle(
                          fontSize: 13,
                          color: ink,
                          fontFeatures: [FontFeature.tabularFigures()]))),
            ]);
    return Material(
        color: const Color(0xE6151B26),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            key: const Key('heat-legend'),
            onTap: () => openCostPage('heat'),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Flexible(
                            child: Text(brief ? heatTitle : heatName(costHeatBy),
                                style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: ink))),
                        const Icon(YIcons.chevronRight, size: 16, color: ink),
                      ]),
                      if (!brief)
                      for (final level in [3, 2, 1])
                        if ([
                          for (final h in heat)
                            if (h.level == level) h.value!
                        ]
                            case final List<double> v when v.isNotEmpty)
                          line(
                              level,
                              v.first == v.last
                                  ? shortCash(v.first)
                                  : '${shortCash(v.last)} – ${shortCash(v.first)}'),
                      if (!brief && heat.any((h) => h.level == 0))
                        line(0, _unknown),
                    ]))));
  }

  String get _unknown => costHeatBy == HeatBy.amount
      ? tr3('待核价', 'Бағасы жоқ', 'Без цены', 'No price',
          ky: 'Баасы жок', uz: 'Narxsiz')
      : tr3('不按面积算', 'Ауданмен есептелмейді', 'Не по площади',
          'Not by area',
          ky: 'Аянт менен эсептелбейт', uz: 'Maydon boʻyicha emas');

  /// The colour with its sign on it; hatched where nothing is known.
  Widget heatSwatch(int level) => ExcludeSemantics(
      child: SizedBox(
          width: 34,
          height: 18,
          child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: CustomPaint(
                  painter: level == 0 ? const _Hatch() : null,
                  child: ColoredBox(
                      color: level == 0
                          ? Colors.transparent
                          : heatColor(level),
                      child: Center(
                          child: level == 0
                              ? null
                              : Text(heatMarks(level),
                                  textScaler: TextScaler.noScaling,
                                  style: TextStyle(
                                      fontSize: 7,
                                      height: 1,
                                      letterSpacing: 1,
                                      color: level == 3
                                          ? Colors.white
                                          : Colors.black87))))))));

  /// The same as a list, for those who do not see the house or its colours.
  Widget heatPage() {
    final t = Tokens.of(context);
    final split = costParts();
    final heat = heatParts();
    // Of the whole sum, the reserve in it, as everywhere a share is said.
    final sum = split.estimate.total;
    return costPageList('heat', [
      Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 8),
          child: Seg<HeatBy>(
              fill: true,
              value: costHeatBy,
              items: [for (final by in HeatBy.values) (by, heatName(by))],
              onChanged: (v) => update(() => costHeatBy = v))),
      ...pageRows([
        for (final h in heat)
          InkWell(
              key: ValueKey('heat-${h.part}'),
              onTap: (split.of(h.part)?.budget ?? 0) > 0
                  ? () => openCostPage('part:${h.part}')
                  : null,
              child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Row(children: [
                    heatSwatch(h.level),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 12,
                                children: [
                                  Text(costPartName(h.part),
                                      style: TextStyle(
                                          fontSize: 16, color: t.ink)),
                                  Text(
                                      h.value == null
                                          ? _unknown
                                          : costHeatBy == HeatBy.amount &&
                                                  sum > 0
                                              ? '${heatValue(h.value!)} · ${(h.value! / sum * 100).round()}%'
                                              : heatValue(h.value!),
                                      style: TextStyle(
                                          fontSize: 16,
                                          color: h.value == null
                                              ? t.muted
                                              : t.ink,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures()
                                          ])),
                                  if (h.awaiting > 0 && h.value != null)
                                    Text(
                                        tr3(
                                            '还有 ${h.awaiting} 种没有价格',
                                            'Бағасы жоқ: ${h.awaiting}',
                                            'Без цены: ${h.awaiting}',
                                            '${h.awaiting} without a price',
                                            ky: 'Баасы жок: ${h.awaiting}',
                                            uz: 'Narxsiz: ${h.awaiting}'),
                                        style: TextStyle(
                                            fontSize: 14, color: t.warnText)),
                                ]))),
                    const SizedBox(width: 4),
                    Icon(YIcons.chevronRight, size: 18, color: t.muted),
                  ]))),
      ]),
    ]);
  }
}

class _Hatch extends CustomPainter {
  const _Hatch();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = heatColor(0));
    final line = Paint()
      ..color = Colors.black54
      ..strokeWidth = 1.5;
    for (var x = -size.height; x < size.width; x += 6) {
      canvas.drawLine(
          Offset(x, size.height), Offset(x + size.height, 0), line);
    }
  }

  @override
  bool shouldRepaint(_Hatch old) => false;
}
