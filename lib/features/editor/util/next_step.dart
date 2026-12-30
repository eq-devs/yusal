import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_analysis.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';
import 'package:yusal/features/editor/engine/core/checks/construction_checks.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/localization/messages.dart';
import 'package:yusal/service/settings/settings.dart';

/// One thing to do in a design: what, why, and where in the design tool
/// it is done.
class NextStep {
  const NextStep(
      {required this.id,
      required this.title,
      required this.reason,
      required this.tab,
      this.floorId,
      this.areas = const [],
      this.foundation = false});

  /// The same thing in the same place keeps its id while the design
  /// changes around it.
  final String id;
  final String title;
  final String reason;

  /// The page of the design tool, and what to show there.
  final String tab;
  final String? floorId;
  final List<PlanRect> areas;
  final bool foundation;
}

/// One finding of the issue list that asks for a change.
typedef Finding = ({IssueLevel level, String code, NextStep step});

/// What the checks ask to change, in the order of the issue list: the
/// user's own notes, the layout, then the building, its heat and its plot.
List<Finding> findingsOf(HouseDocument doc, DerivedHouse derived) => [
      for (final i in doc.extras.issues)
        (
          level: i.level,
          code: 'own',
          step: NextStep(
              id: 'own:${i.id}',
              title: i.title,
              reason: _firstSentence(i.text),
              tab: i.areas.isEmpty ? 'iss' : 'plan',
              floorId: i.floorId,
              areas: [
                for (final a in i.areas)
                  PlanRect(a.$1.toDouble(), a.$2.toDouble(), a.$3.toDouble(),
                      a.$4.toDouble())
              ])
        ),
      for (final r in runChecks(doc, derived))
        (
          level: r.level == 'important' ? IssueLevel.crit : IssueLevel.warn,
          code: r.ruleId,
          step: NextStep(
              id: '${r.ruleId}:${r.objectIds.isEmpty ? r.floorId ?? '' : r.objectIds.join(',')}',
              title: actionFor(r.ruleId),
              reason: _firstSentence(coreMessage(r.message)),
              tab: 'plan',
              floorId: r.floorId,
              areas: [if (r.focus != null) r.focus!])
        ),
      for (final c in [
        ...constructionChecks(doc, derived, nameOf: roomLabel),
        ...heatChecks(doc, heatLoss(doc, derived)),
        ...siteChecks(doc, nameOf: (i) => i.label ?? siteName(i.kind)),
      ])
        (level: c.level, code: c.code, step: _building(c)),
    ]
        .where((f) => f.level == IssueLevel.crit || f.level == IssueLevel.warn)
        .toList();

/// The one thing most worth doing in the design now, or null when nothing
/// asks for it. In order: what is wrong, what keeps the plan from being a
/// house to live in, what the cost is still guessed from, what could be
/// better.
NextStep? nextStep(HouseDocument doc, List<Finding> findings) {
  NextStep? first(bool Function(Finding f) test) =>
      findings.where(test).firstOrNull?.step;
  // No door and no way in are important, but a plan not yet divided into
  // rooms comes before them: they keep their place in the list below.
  final wrong = first(
      (f) => f.level == IssueLevel.crit && f.code != 'R04' && f.code != 'R08');
  if (wrong != null) return wrong;
  for (final code in const ['own', 'R09', 'R14', 'R04', 'R08', 'R05', 'R12']) {
    final missing = first((f) => f.code == code);
    if (missing != null) return missing;
  }
  if (_foundationUnset(doc.extras.foundation)) {
    return NextStep(
        id: 'foundation',
        title: tr3('填地基', 'Іргетасты толтыру', 'Указать фундамент',
            'Fill in the foundation',
            ky: 'Пайдубалды толтуруу', uz: 'Poydevorni kiritish'),
        reason: tr3(
            '地基还没填，造价先按示例算',
            'Іргетас толтырылмаған, құны үлгі бойынша есептелді',
            'Фундамент не указан, стоимость посчитана по примеру',
            "It isn't set yet, so the cost uses an example",
            ky: 'Пайдубал толтурула элек, наркы үлгү боюнча эсептелди',
            uz: 'Poydevor kiritilmagan, narx namuna boʻyicha hisoblangan'),
        tab: 'det');
  }
  final cost = doc.extras.cost;
  if (cost.region == null &&
      cost.prices.isEmpty &&
      cost.marketSnapshot == null) {
    // Only the prices in tenge are kept by region.
    final regions = (cost.currency ?? languageCurrency) == Currency.kzt;
    return NextStep(
        id: 'prices',
        title: regions
            ? tr3('选建房地区', 'Құрылыс аймағын таңдау', 'Выбрать регион стройки',
                "Choose where you'll build",
                ky: 'Курулуш аймагын тандоо', uz: 'Qurilish hududini tanlash')
            : tr3('填当地单价', 'Жергілікті бағаны енгізу', 'Указать местные цены',
                'Enter local prices',
                ky: 'Жергиликтүү бааны киргизүү',
                uz: 'Mahalliy narxlarni kiritish'),
        reason: tr3(
            '造价现在用的是示例价',
            'Құны қазір үлгі бағамен есептелген',
            'Стоимость пока посчитана по примерным ценам',
            'The cost still uses example prices',
            ky: 'Наркы азыр үлгү баа менен эсептелген',
            uz: 'Narx hozircha namuna narxlar bilan hisoblangan'),
        tab: 'cost');
  }
  return findings.firstOrNull?.step;
}

/// Nobody has touched it: every size is the one a new design starts with.
bool _foundationUnset(FoundationSpec f) {
  const start = FoundationSpec();
  final sizes = start.ints;
  return f.type == start.type &&
      f.partitions == start.partitions &&
      f.concrete == start.concrete &&
      f.ints.entries.every((e) => sizes[e.key] == e.value);
}

/// The first sentence alone, without its full stop: the rest is advice
/// the issue list gives in full.
String _firstSentence(String text) {
  final end = RegExp(r'。|[.!?](?=\s|$)').firstMatch(text)?.start;
  return (end == null ? text : text.substring(0, end))
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

NextStep _building(ConstructionIssue c) {
  String said((String, String, String, String, String, String) s) =>
      tr3(s.$1, s.$2, s.$3, s.$4, ky: s.$5, uz: s.$6);
  final insulation = c.code.startsWith('H');
  // Where the check speaks in figures of the trade, the reason is said
  // plainly.
  final plain = switch (c.code) {
    'C02' => tr3(
        '埋得浅，冻土会把它顶起来',
        'Таяз, тоң топырақ көтеріп жіберуі мүмкін',
        'Он неглубокий, мёрзлый грунт может его поднять',
        "It's shallow, and frozen ground can lift it",
        ky: 'Тайыз, тоң топурак көтөрүп жибериши мүмкүн',
        uz: 'U sayoz, muzlagan tuproq koʻtarib yuborishi mumkin'),
    'C04' => tr3(
        '窗太小，白天也会偏暗',
        'Терезе кіші, күндіз де қараңғы болады',
        'Окно мало, днём будет темно',
        "The window is small, so it's dim even by day",
        ky: 'Терезе кичине, күндүз да караңгы болот',
        uz: 'Deraza kichik, kunduzi ham qorongʻi boʻladi'),
    'H01' => tr3(
        '冬天热量会从墙上跑掉',
        'Қыста жылу қабырғадан кетеді',
        'Зимой тепло уходит через стены',
        'Heat leaves through the walls in winter',
        ky: 'Кышында жылуулук дубалдан кетет',
        uz: 'Qishda issiqlik devordan chiqib ketadi'),
    'H02' => tr3(
        '冬天热量会从屋顶跑掉',
        'Қыста жылу шатырдан кетеді',
        'Зимой тепло уходит через крышу',
        'Heat leaves through the roof in winter',
        ky: 'Кышында жылуулук чатырдан кетет',
        uz: 'Qishda issiqlik tomdan chiqib ketadi'),
    _ => null,
  };
  return NextStep(
      id: '${c.code}:${c.floorId ?? ''}',
      title: c.code == 'C02'
          ? tr3('加深地基', 'Іргетасты тереңдету', 'Углубить фундамент',
              'Take the foundation deeper',
              ky: 'Пайдубалды тереңдетүү', uz: 'Poydevorni chuqurlashtirish')
          : said(c.title),
      reason: plain ?? _firstSentence(said(c.text)),
      // The insulation is chosen where the walls and the roof are made up.
      tab: insulation || c.code == 'C02'
          ? 'det'
          : c.site
              ? 'site'
              : c.areas.isEmpty
                  ? 'iss'
                  : 'plan',
      floorId: c.floorId,
      areas: c.areas,
      foundation: c.showFoundation);
}

/// What to do about each layout rule.
String actionFor(String rule) => switch (rule) {
      'R01' => tr3(
          '加宽房间', 'Бөлмені кеңейту', 'Расширить комнату', 'Widen the room',
          ky: 'Бөлмөнү кеңейтүү', uz: 'Xonani kengaytirish'),
      'R02' => tr3('给房间腾出空间', 'Бөлмеге орын босату',
          'Освободить место в комнате', 'Make space in the room',
          ky: 'Бөлмөгө орун бошотуу', uz: 'Xonada joy ochish'),
      'R03' => tr3('加大房间', 'Бөлмені үлкейту', 'Увеличить комнату',
          'Make the room bigger',
          ky: 'Бөлмөнү чоңойтуу', uz: 'Xonani kattalashtirish'),
      'R04' => tr3('加一扇门', 'Есік қосу', 'Добавить дверь', 'Add a door',
          ky: 'Эшик кошуу', uz: 'Eshik qoʻshish'),
      'R05' || 'R12' => tr3(
          '开一扇窗', 'Терезе қосу', 'Добавить окно', 'Add a window',
          ky: 'Терезе кошуу', uz: 'Deraza qoʻshish'),
      'R06' => tr3('给楼梯腾出空间', 'Баспалдаққа орын босату',
          'Освободить место для лестницы', 'Make space for the stairs',
          ky: 'Тепкичке орун бошотуу', uz: 'Zinaga joy ochish'),
      'R07' || 'R10' => tr3('挪一下门窗', 'Есік-терезені жылжыту',
          'Передвинуть дверь или окно', 'Move a door or window',
          ky: 'Эшик-терезени жылдыруу', uz: 'Eshik-derazani surish'),
      'R08' => tr3('定主入口', 'Басты кіреберісті таңдау', 'Выбрать главный вход',
          'Choose the main entrance',
          ky: 'Башкы кире беришти тандоо', uz: 'Asosiy kirishni tanlash'),
      'R09' => tr3('分好剩下的空间', 'Қалған орынды бөлу',
          'Распределить оставшееся место', 'Divide up the space left',
          ky: 'Калган орунду бөлүштүрүү', uz: 'Qolgan joyni taqsimlash'),
      'R11' => tr3('给卫生间的门换个位置', 'Жуыну бөлмесінің есігін ауыстыру',
          'Перенести дверь санузла', 'Move the bathroom door',
          ky: 'Ванна бөлмөнүн эшигин жылдыруу',
          uz: 'Hammom eshigini koʻchirish'),
      'R13' => tr3('加宽门', 'Есікті кеңейту', 'Расширить дверь', 'Widen the door',
          ky: 'Эшикти кеңейтүү', uz: 'Eshikni kengaytirish'),
      'R14' => tr3(
          '把墙接上', 'Қабырғаны жалғау', 'Соединить стену', 'Join up the wall',
          ky: 'Дубалды туташтыруу', uz: 'Devorni ulash'),
      'R15' => tr3('把家具挪进房间', 'Жиһазды бөлмеге жылжыту',
          'Передвинуть мебель в комнату', 'Move the furniture into a room',
          ky: 'Эмеректи бөлмөгө жылдыруу', uz: 'Mebelni xonaga surish'),
      'R16' => tr3(
          '加阳台或换成窗',
          'Балкон қосу не терезеге ауыстыру',
          'Добавить балкон или заменить на окно',
          'Add a balcony or make it a window',
          ky: 'Балкон кошуу же терезеге алмаштыруу',
          uz: 'Balkon qoʻshish yoki derazaga almashtirish'),
      'R17' => tr3('加一扇内门', 'Ішкі есік қосу', 'Добавить внутреннюю дверь',
          'Add an inside door',
          ky: 'Ички эшик кошуу', uz: 'Ichki eshik qoʻshish'),
      _ => throw ArgumentError.value(rule, 'rule'),
    };
