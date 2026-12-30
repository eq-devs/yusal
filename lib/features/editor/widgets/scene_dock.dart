import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/cost/cost_structure.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render3d/scene_view.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/sun_day.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// What the 3D view's bar opens in its own place, one at a time.
enum ScenePanel { angle, show, cut, light }

/// Where the regions of the price lists are, for the sun over the house:
/// latitude and longitude of each region's main city; the whole country is
/// its middle.
const regionPlaces = <String, (double, double)>{
  'kz': (48.0, 67.0),
  'almaty': (43.24, 76.92),
  'astana': (51.17, 71.43),
  'shymkent': (42.32, 69.59),
  'karaganda': (49.80, 73.10),
  'aktobe': (50.28, 57.17),
  'pavlodar': (52.29, 76.95),
  'kyzylorda': (44.85, 65.51),
  'oral': (51.23, 51.37),
  'atyrau': (47.12, 51.92),
  'kostanay': (53.21, 63.62),
  'oskemen': (49.95, 82.61),
  'taraz': (42.90, 71.37),
  'aktau': (43.65, 51.17),
};

/// The local time and the sun of today where a house of [region] stands.
/// The whole of Kazakhstan keeps UTC+5; a house without a region stands
/// where the phone's clock says.
({double hour, SunDay day}) sunNow(String? region, DateTime now) {
  final place = regionPlaces[region];
  final offset =
      place == null ? now.timeZoneOffset.inMinutes / 60 : 5.0;
  final local =
      now.toUtc().add(Duration(minutes: (offset * 60).round()));
  final (lat, lon) = place ?? (43.0, offset * 15);
  return (
    hour: local.hour + local.minute / 60,
    day: sunDay(local, lat: lat, lon: lon, offset: offset)
  );
}

/// 21.5 as "21:30".
String clockText(double hour) {
  final m = (hour * 60).round() % (24 * 60);
  return '${m ~/ 60}:${(m % 60).toString().padLeft(2, '0')}';
}

/// The phone's 3D view: the house fills the page, and one bar holds what
/// is done to it. A tap on the bar, or on a part of the house, opens what
/// belongs to it in the bar's place; pulled down, the bar is back.
extension SceneDockPart on HouseEditorState {
  /// Shown in place of the bar: a part of the house that was tapped, or
  /// what a button of the bar opened. Null for the bar itself.
  Widget? scenePanelOpen() {
    if (tab != 'ext' || costView) return null;
    if (scenePicked != null) return partPanel(scenePicked!);
    return switch (scenePanel) {
      ScenePanel.angle => anglePanel(),
      ScenePanel.show => showPanel(),
      ScenePanel.cut => cutPanel(),
      ScenePanel.light => lightPanel(),
      null => null,
    };
  }

  /// Which panel is open, for the sheet's change of content.
  Object? get scenePanelKey => costFocus ?? scenePicked ?? scenePanel;

  void closeScenePanel() => update(() {
        scenePanel = null;
        scenePicked = null;
      });

  Widget _panel(Key key,
          {required Widget title, required List<Widget> children}) =>
      Padding(
          key: key,
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 16),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(child: title),
                  IconButton(
                      key: const Key('scene-panel-close'),
                      tooltip: closeText,
                      onPressed: closeScenePanel,
                      icon: const Icon(YIcons.close, size: 20)),
                ]),
                for (final child in children)
                  Padding(padding: const EdgeInsets.only(right: 12), child: child),
              ]));

  /// A name and, beside it, what there is to say about it.
  Widget panelTitle(String name, String about) {
    final t = Tokens.of(context);
    return Text.rich(
        TextSpan(children: [
          TextSpan(
              text: name,
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()])),
          if (about.isNotEmpty)
            TextSpan(
                text: '  $about',
                style: TextStyle(fontSize: 14, color: t.muted)),
        ]),
        maxLines: 2,
        overflow: TextOverflow.ellipsis);
  }

  Widget sceneBar() {
    void open(ScenePanel panel) => update(() => scenePanel = panel);
    return Padding(
        padding: const EdgeInsets.all(PhoneLayoutPart.barPad),
        child: Row(children: [
          dockButton('quick-angle', YIcons.rotate, sceneAngleName, false,
              () => open(ScenePanel.angle)),
          dockButton('quick-show', YIcons.eye, sceneShowName, false,
              () => open(ScenePanel.show)),
          // Lit while the house is open; a tap then closes it.
          dockButton(
              'quick-cut',
              YIcons.layers,
              tr3('剖开', 'Кесу', 'Разрез', 'Cut', ky: 'Кесүү', uz: 'Kesim'),
              sceneSettings.cut, () {
            final cut = !sceneSettings.cut;
            update(() {
              sceneSettings = sceneSettings.copyWith(cut: cut);
              scenePanel = cut ? ScenePanel.cut : null;
            });
          }),
          dockButton(
              'quick-sun',
              YIcons.light,
              tr3('光线', 'Жарық', 'Свет', 'Light', ky: 'Жарык', uz: 'Yorugʻlik'),
              false, () {
            update(() {
              scenePanel = ScenePanel.light;
              // A line drawing has no light to change.
              if (sceneSettings.style == SceneStyle.lines) {
                sceneSettings =
                    sceneSettings.copyWith(style: SceneStyle.shaded);
              }
            });
          }),
          dockButton(
              'quick-walk',
              YIcons.walk,
              tr3('走进去', 'Ішіне кіру', 'Внутрь', 'Inside',
                  ky: 'Ичине', uz: 'Ichkari'),
              false,
              walkHere),
        ]));
  }

  String get sceneAngleName => tr3('角度', 'Бұрыш', 'Ракурс', 'Angle',
      ky: 'Бурч', uz: 'Burchak');

  String get sceneShowName => tr3('显示', 'Көрсету', 'Показать', 'Show',
      ky: 'Көрсөтүү', uz: 'Koʻrsatish');

  /// From which side the house is looked at.
  Widget anglePanel() => _panel(const Key('scene-angle'),
      title: panelTitle(sceneAngleName, ''),
      children: [fadeRow(viewButtons())]);

  /// What of the house is there, and how it is drawn.
  Widget showPanel() {
    final s = sceneSettings;
    final floors = history.present.floors;
    Widget toggle(String label, bool on, SceneSettings Function(bool) next) =>
        PillToggle(
            label: label, selected: on, onChanged: (v) => setScene(next(v)));
    return _panel(const Key('scene-show'),
        title: panelTitle(sceneShowName, ''),
        children: [
          fadeRow([
            toggle(
                tr3('屋顶', 'Шатыр', 'Крыша', 'Roof', ky: 'Чатыр', uz: 'Tom'),
                s.roof,
                (v) => s.copyWith(roof: v)),
            toggle(
                tr3('家具', 'Жиһаз', 'Мебель', 'Furniture',
                    ky: 'Эмерек', uz: 'Mebel'),
                s.furniture,
                (v) => s.copyWith(furniture: v)),
            toggle(
                tr3('地基', 'Іргетас', 'Фундамент', 'Foundation',
                    ky: 'Пайдубал', uz: 'Poydevor'),
                s.foundation,
                (v) => s.copyWith(foundation: v)),
            if (history.present.extras.site != null)
              toggle(tr3('院子', 'Аула', 'Двор', 'Yard', ky: 'Короо', uz: 'Hovli'),
                  s.site, (v) => s.copyWith(site: v)),
          ]),
          const SizedBox(height: 8),
          fadeRow([
            Seg<SceneStyle>(
                key: const ValueKey('scene-style'),
                value: s.style,
                items: [
                  for (final style in const [
                    SceneStyle.shaded,
                    SceneStyle.white,
                    SceneStyle.lines
                  ])
                    (style, sceneStyleName(style))
                ],
                onChanged: (v) => setScene(s.copyWith(style: v))),
            if (floors.length > 1)
              Seg<int>(
                  key: const ValueKey('scene-floors'),
                  value: math.min(s.maxFloor, floors.length - 1),
                  items: [
                    for (var i = 0; i < floors.length; i++)
                      (i, displayFloorName(floors[i].name))
                  ],
                  onChanged: (v) => setScene(s.copyWith(maxFloor: v))),
          ]),
        ]);
  }

  Widget cutPanel() {
    final s = sceneSettings;
    final top = math.max(3.0, derived.height / 1000);
    final at = s.cutHeight.clamp(0.3, top);
    return _panel(const Key('scene-cut'),
        title: panelTitle('${dec(at.toStringAsFixed(2))} $unitM', ''),
        children: [
          Slider(
              key: const ValueKey('cut-height'),
              min: 0.3,
              max: top,
              value: at,
              padding: const EdgeInsets.symmetric(vertical: 10),
              inactiveColor: softFill(Tokens.of(context)),
              semanticFormatterCallback: (v) =>
                  '${dec(v.toStringAsFixed(2))} $unitM',
              onChangeStart: (_) => update(() => sceneAdjusting = true),
              onChangeEnd: (_) => update(() => sceneAdjusting = false),
              onChanged: (v) =>
                  setScene(s.copyWith(cutHeight: v, cut: true))),
        ]);
  }

  /// The day of the house, dawn to dark, under one finger.
  Widget lightPanel() {
    final t = Tokens.of(context);
    // As the scene has it: a dark app opens in the evening.
    final s = sceneSettings.copyWith(dark: t.dark);
    final now =
        sunNow(history.present.extras.cost.region, DateTime.now());
    final day = now.day;
    void show(double hour) {
      hourTicks.update(hour);
      setScene(sceneSettings.copyWith(hour: hour, day: day));
    }

    final small = TextStyle(
        fontSize: 13,
        color: t.muted,
        fontFeatures: const [FontFeature.tabularFigures()]);
    return _panel(const Key('scene-light'),
        title: Row(children: [
          Expanded(
              child: panelTitle(clockText(s.hour), sunPhrase(s.hour, day))),
          const SizedBox(width: 8),
          Btn(
              key: const Key('scene-now'),
              label: tr3('现在', 'Қазір', 'Сейчас', 'Now',
                  ky: 'Азыр', uz: 'Hozir'),
              onPressed: () {
                Haptic.tick();
                show(now.hour);
              }),
        ]),
        children: [
          DayTrack(
              key: const ValueKey('scene-hour'),
              day: day,
              hour: s.hour,
              label: clockText,
              onStart: hourTicks.reset,
              onChanged: show),
          const SizedBox(height: 4),
          Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                    '${tr3('日出', 'Күн шығуы', 'Восход', 'Sunrise', ky: 'Күн чыгыш', uz: 'Quyosh chiqishi')} ${clockText(day.rise)}',
                    style: small),
                Text(
                    '${tr3('日落', 'Күн батуы', 'Закат', 'Sunset', ky: 'Күн батыш', uz: 'Quyosh botishi')} ${clockText(day.set)}',
                    style: small),
              ]),
        ]);
  }

  /// How far [hour] is from the light changing: "40 min after sunset".
  String sunPhrase(double hour, SunDay day) {
    String span(double h) {
      final m = (h * 60).round();
      return m < 60
          ? tr3('$m 分', '$m мин', '$m мин', '$m min',
              ky: '$m мүн', uz: '$m daqiqa')
          : tr3('${m ~/ 60} 小时', '${m ~/ 60} сағ', '${m ~/ 60} ч',
              '${m ~/ 60} h',
              ky: '${m ~/ 60} саат', uz: '${m ~/ 60} soat');
    }

    if (hour < day.rise) {
      final v = span(day.rise - hour);
      return tr3('日出前 $v', 'күн шығуына $v', 'до восхода $v', '$v to sunrise',
          ky: 'күн чыгышына $v', uz: 'quyosh chiqishiga $v');
    }
    if (hour > day.set) {
      final v = span(hour - day.set);
      return tr3('日落后 $v', 'күн батқаннан кейін $v', '$v после заката',
          '$v after sunset',
          ky: 'күн баткандан кийин $v', uz: 'quyosh botgandan keyin $v');
    }
    final v = span(day.set - hour);
    return tr3('离日落 $v', 'күн батуына $v', 'до заката $v', '$v to sunset',
        ky: 'күн батышына $v', uz: 'quyosh botishiga $v');
  }

  /// The part of the house that was tapped: what it comes to, and what
  /// else it could be made of.
  Widget partPanel(SourceRef source) {
    final part = costFocus;
    final split = part == null ? null : costParts();
    final cost = part == null ? null : split!.of(part);
    final name = part == null ? pickedName(source) : costPartName(part);
    final total = split?.estimate.total ?? 0;
    final about = cost == null || cost.budget <= 0
        ? ''
        : [
            '≈ ${costShort(cost.budget.round(), split!.estimate.currency)}',
            if (total > 0) '${(cost.budget / total * 100).round()}%',
          ].join(' · ');
    final choices = part == null ? const <Widget>[] : partChoices(part);
    // A room, a window or a piece of furniture is changed on the plan.
    final onPlan = source is! PartSource;
    return _panel(const Key('scene-part'),
        title: panelTitle(name, about),
        children: [
          if (choices.isNotEmpty || onPlan)
            fadeRow([
              ...choices,
              if (onPlan)
                Btn(
                    key: const Key('scene-part-plan'),
                    icon: YIcons.edit,
                    label: tr3('在平面里改', 'Жоспарда өзгерту', 'Изменить на плане',
                        'Edit on the plan',
                        ky: 'Планда өзгөртүү', uz: 'Rejada oʻzgartirish'),
                    onPressed: () => openInPlan(source)),
            ]),
        ]);
  }

  /// What [part] can be made of: a tap builds the house so, and the
  /// amount above follows.
  List<Widget> partChoices(String part) {
    final extras = history.present.extras;
    List<Widget> units(MasonryUnit now, String field) => [
          // The rest of the catalogue has no price yet: it is behind the last.
          for (final u in MasonryUnit.values)
            if (u == now || masonryPriced(u))
              Btn(
                key: ValueKey('part-unit-${u.name}'),
                label: masonryUnitName(u),
                selected: u == now,
                onPressed: () {
                  if (u != now) action('SetCost', {field: u});
                }),
          Btn(
              key: const Key('part-unit-more'),
              icon: YIcons.chevronRight,
              label: tr3('更多材料', 'Басқа материал', 'Другие материалы',
                  'More materials',
                  ky: 'Башка материалдар', uz: 'Boshqa materiallar'),
              onPressed: () => pickHouseMasonry(inner: field == 'innerUnit')),
        ];
    final look = Btn(
        key: const Key('scene-exterior'),
        icon: YIcons.palette,
        label: tr3('饰面和颜色', 'Әрлеу мен түс', 'Отделка и цвет',
            'Finish and colour',
            ky: 'Жасалга жана түс', uz: 'Pardoz va rang'),
        onPressed: chooseExterior);
    return switch (part) {
      'outerWalls' => [...units(extras.cost.outerUnit, 'outerUnit'), look],
      'innerWalls' => units(extras.cost.innerUnit, 'innerUnit'),
      'roof' || 'attic' => [
          if (history.present.roof.pitched)
            for (final c in RoofCovering.values)
              Btn(
                  key: ValueKey('part-roof-${c.name}'),
                  label: roofCoveringName(c),
                  selected: c == extras.exterior.roof,
                  onPressed: () {
                    if (c == extras.exterior.roof) return;
                    action('SetExterior', {'roof': c, 'roofColor': null});
                  }),
          Btn(
              key: const Key('scene-roof-style'),
              icon: YIcons.roof,
              label: roofStyleName(roofStyle),
              onPressed: chooseRoof),
          if (history.present.roof.pitched) look,
        ],
      _ => const [],
    };
  }

  /// Turned or zoomed away, the house comes back with one press: the one
  /// button that floats over the picture, over the voice button.
  Widget sceneFit() {
    final t = Tokens.of(context);
    return Material(
        color: t.panel.withValues(alpha: 0.96),
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.12),
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: IconButton(
            key: const ValueKey('scene-fit'),
            tooltip: tr3('适配画面', 'Экранға сыйғызу', 'Вписать в экран',
                'Fit to screen',
                ky: 'Экранга батыруу', uz: 'Ekranga sigʻdirish'),
            constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
            onPressed: refitScene,
            icon: const Icon(YIcons.fit, size: 22)));
  }
}

/// Midnight to midnight as a strip of its own light, the thumb on the
/// time shown.
class DayTrack extends StatelessWidget {
  const DayTrack(
      {super.key,
      required this.day,
      required this.hour,
      required this.label,
      required this.onStart,
      required this.onChanged});
  final SunDay day;
  final double hour;
  final String Function(double) label;
  final VoidCallback onStart;
  final ValueChanged<double> onChanged;

  static const _dark = Color(0xff26304F);
  static const _dusk = Color(0xffF0A15C);
  static const _light = Color(0xffBFDCEB);

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    double at(double h) => (h / 24).clamp(0.0, 1.0);
    return Stack(alignment: Alignment.center, children: [
      Container(
          height: 8,
          decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              gradient: LinearGradient(colors: const [
                _dark,
                _dark,
                _dusk,
                _light,
                _light,
                _dusk,
                _dark,
                _dark
              ], stops: [
                0,
                at(day.rise - 1),
                at(day.rise),
                at(day.rise + 1.5),
                at(day.set - 1.5),
                at(day.set),
                at(day.set + 1),
                1
              ]))),
      SliderTheme(
          data: SliderThemeData(
              trackHeight: 8,
              activeTrackColor: Colors.transparent,
              inactiveTrackColor: Colors.transparent,
              // Light in both themes, to stand out on the strip.
              thumbColor: t.dark ? t.ink : t.panel,
              overlayColor: Colors.transparent,
              thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 13, elevation: 3, pressedElevation: 5)),
          child: Slider(
              max: 24,
              padding: const EdgeInsets.symmetric(vertical: 10),
              value: hour.clamp(0.0, 24.0),
              semanticFormatterCallback: label,
              onChangeStart: (_) => onStart(),
              // Five minutes a step; midnight is 0:00, not 24:00.
              onChanged: (v) =>
                  onChanged(math.min((v * 12).roundToDouble() / 12, 23 + 55 / 60)))),
    ]);
  }
}
