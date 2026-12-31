import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/seismic.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_analysis.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';
import 'package:yusal/features/editor/engine/core/checks/construction_checks.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/localization/messages.dart';
import 'package:yusal/service/settings/settings.dart';

/// What everything that leaves the app for a builder says: drawings, the
/// Excel lists and the link's page, which yusal-api makes
/// (`docs/safety_warning.json`, checked by `test/safety_notes_test.dart`).
String get safetyWarning => tr3(
    '未经结构工程师审核，不得用于施工。基础尺寸和配筋为假定值，未经计算。',
    'Конструктор тексермейінше құрылысқа жарамайды. Іргетас өлшемдері мен арматура шартты алынған, есептелмеген.',
    'Не для строительства без проверки конструктора. Размеры фундамента и арматура приняты условно, расчёта нет.',
    'Not for construction until a structural engineer has checked it. Foundation sizes and rebar are assumed, not calculated.',
    ky: 'Конструктор текшермейинче курулушка жарабайт. Пайдубалдын өлчөмдөрү жана арматура шарттуу алынган, эсептелген эмес.',
    uz: 'Konstruktor tekshirmaguncha qurilish uchun emas. Poydevor oʻlchamlari va armatura shartli olingan, hisoblanmagan.');

/// Beside a foundation's sizes and steel.
String get assumedNote => tr3('仅供估算，未经计算', 'сметаға ғана, есептелмеген',
    'для сметы, не рассчитано', 'for estimating, not calculated',
    ky: 'сметага гана, эсептелген эмес', uz: 'smeta uchun, hisoblanmagan');

/// The same as a sentence of its own.
String get assumedSizes =>
    '${tr3('基础尺寸和配筋', 'Іргетас өлшемдері мен арматура', 'Размеры фундамента и арматура', 'Foundation sizes and rebar', ky: 'Пайдубалдын өлчөмдөрү жана арматура', uz: 'Poydevor oʻlchamlari va armatura')}: $assumedNote.';

/// What the star beside a size or a quantity stands for.
String get starNote => '* $assumedSizes';

/// Whether a material to buy follows from sizes nobody calculated: the
/// foundation's concrete, and steel wherever it goes.
bool assumedLine(String stage, String key) =>
    key == 'rebar' || stage == 'found' && key == 'concrete';

/// The same for a line of the estimate, which may have steel in its [kit]; a
/// slab's thickness is assumed too.
bool assumedWork(CostLine l, List<KitPart>? kit) =>
    assumedLine(l.stage, l.key) ||
    l.key == 'roofSlab' ||
    l.key == 'floorSlab' ||
    (kit ?? const []).any((p) => p.product.line.key == 'rebar');

/// The keys of the lines of [e] that are [assumedWork].
Set<String> assumedKeys(CostEstimate e) {
  final kits = lineKits(e.purchases);
  return {
    for (final l in e.lines)
      if (assumedWork(l, kits[l.key])) l.key
  };
}

/// What is known of earthquakes where the house will stand. [region] is a
/// key of the price regions, null when none was chosen.
String seismicNote(String? region) {
  final points = seismicPoints[region];
  if (points == null) {
    return tr3(
        '请核实当地的地震条件。',
        'Учаскенің сейсмикалық жағдайын тексеру керек.',
        'Сейсмические условия участка нужно проверить.',
        'The seismic conditions of the site must be checked.',
        ky: 'Участоктун сейсмикалык шарттарын текшерүү керек.',
        uz: 'Uchastkaning seysmik sharoitini tekshirish kerak.');
  }
  final (low, high) = points;
  final n = low == high ? '$low' : '$low–$high';
  final town = priceRegionName(region!);
  return tr3(
      '$town 是地震区：$n 度（$seismicSource）。必须做抗震设计。',
      '$town — сейсмикалық аймақ: $n балл ($seismicSource). Сейсмикаға есептеу қажет.',
      '$town — сейсмическая зона: $n баллов ($seismicSource). Нужен расчёт на сейсмику.',
      '$town is a seismic zone: intensity $n ($seismicSource). It needs a seismic design.',
      ky: '$town — сейсмикалык аймак: $n балл ($seismicSource). Сейсмикага эсептөө керек.',
      uz: '$town — seysmik hudud: $n ball ($seismicSource). Seysmik hisob kerak.');
}

/// The checks of the building, its heat and its plot, as every page of the
/// editor lists them.
List<ConstructionIssue> buildingChecks(HouseDocument doc, DerivedHouse derived,
        {String Function(Room room)? nameOf}) =>
    [
      ...constructionChecks(doc, derived, nameOf: nameOf),
      ...heatChecks(doc, heatLoss(doc, derived)),
      ...siteChecks(doc, nameOf: (i) => i.label ?? siteName(i.kind)),
    ];

/// One thing to settle before building.
typedef HouseWarning = ({IssueLevel level, String title, String text});

/// Everything the checks ask to change or to look at, the gravest first:
/// what the issue list shows, without the good points and the owner's own
/// notes. What the owner put aside on the screen is still here, as it is
/// still true of the house.
List<HouseWarning> houseWarnings(HouseDocument doc, DerivedHouse derived,
    {required String Function(Room room) nameOf}) {
  final rooms = {
    for (final f in doc.floors)
      for (final r in f.rooms) r.id: nameOf(r)
  };
  return [
    for (final r in runChecks(doc, derived))
      (
        level: r.level == 'important' ? IssueLevel.crit : IssueLevel.warn,
        title: [
          coreMessage(r.message),
          for (final id in r.objectIds)
            if (rooms[id] case final name?) '($name)'
        ].join(' '),
        text: ''
      ),
    for (final c in buildingChecks(doc, derived, nameOf: nameOf))
      if (c.level != IssueLevel.ok)
        (
          level: c.level,
          title: tr3(c.title.$1, c.title.$2, c.title.$3, c.title.$4,
              ky: c.title.$5, uz: c.title.$6),
          text: tr3(c.text.$1, c.text.$2, c.text.$3, c.text.$4,
              ky: c.text.$5, uz: c.text.$6)
        ),
  ]..sort((a, b) => a.level.index.compareTo(b.level.index));
}

/// [houseWarnings] with the same one said once, and how many times it is so.
List<({String title, String text, int times})> warningsByTitle(
    HouseDocument doc, DerivedHouse derived,
    {required String Function(Room room) nameOf}) {
  final byTitle = <String, (String, int)>{};
  for (final w in houseWarnings(doc, derived, nameOf: nameOf)) {
    final old = byTitle[w.title];
    byTitle[w.title] = (w.text, (old?.$2 ?? 0) + 1);
  }
  return [
    for (final MapEntry(key: title, value: (text, times)) in byTitle.entries)
      (title: title, text: text, times: times)
  ];
}
