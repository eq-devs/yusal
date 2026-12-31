import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/not_counted.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/service/settings/settings.dart';

String _name(NotCounted n) => switch (n) {
      NotCounted.design => tr3('设计和审批', 'жоба мен рұқсаттар',
          'проект и согласования', 'design and approvals',
          ky: 'долбоор жана уруксаттар', uz: 'loyiha va ruxsatlar'),
      NotCounted.contractor => tr3(
          '施工队的利润和税',
          'мердігердің пайдасы мен салығы',
          'прибыль и налоги подрядчика',
          "contractor's profit and tax",
          ky: 'подрядчынын пайдасы жана салыгы',
          uz: 'pudratchi foydasi va soligʻi'),
      NotCounted.crane =>
        tr3('吊车', 'кран', 'кран', 'crane', ky: 'кран', uz: 'kran'),
      NotCounted.waste => tr3(
          '垃圾清运', 'қоқыс шығару', 'вывоз мусора', 'waste removal',
          ky: 'таштанды чыгаруу', uz: 'chiqindi olib ketish'),
      NotCounted.ventilation => tr3(
          '通风', 'желдету', 'вентиляция', 'ventilation',
          ky: 'желдетүү', uz: 'shamollatish'),
      NotCounted.switchboard => tr3(
          '配电箱', 'электр қалқаны', 'электрощит', 'consumer unit',
          ky: 'электр калканы', uz: 'elektr qalqoni'),
      NotCounted.parapetFinish => tr3('女儿墙饰面', 'парапет әрлеуі',
          'отделка парапета', 'parapet finish',
          ky: 'парапет жасалгасы', uz: 'parapet pardozi'),
      NotCounted.yard => tr3('围墙和院子', 'қоршау мен аула', 'забор и двор',
          'fence and yard',
          ky: 'тосмо жана короо', uz: 'devor va hovli'),
    };

/// What the total does not have: the stages this state of the house leaves
/// for later, the lines it or the family leaves out, what no line of it
/// counts, and furniture.
List<String> leftOutNames(HouseDocument doc, CostEstimate e) => [
    for (final s in stagesLeftOut(doc.extras.cost.details.scope))
      costStageShortName(s).toLowerCase(),
    for (final k in linesLeftOut(doc, e))
      costLineName(k).replaceFirst(RegExp(r'\s*\([^)]*\)$'), '').toLowerCase(),
    for (final n in notCounted(doc, e)) _name(n),
    tr3('家具', 'жиһаз', 'мебель', 'furniture', ky: 'эмерек', uz: 'mebel'),
  ];

String get notInName => tr3('不含', 'Кірмейді', 'Не входит', 'Not included',
    ky: 'Кирбейт', uz: 'Kirmaydi');

/// [leftOutNames] in one line.
String leftOutText(HouseDocument doc, CostEstimate e) {
  final out = leftOutNames(doc, e);
  final zh = appLang == AppLang.zh;
  return '$notInName${zh ? '' : ': '}${out.join(zh ? '、' : ', ')}';
}

/// The total as a headline: while a price in it is an example, no more
/// figures than are true. The sum in full is with the lines it adds up from.
String headlineTotal(CostEstimate e, String Function(num v) inFull,
    [double? shown]) {
  final v = shown ?? e.total;
  final sum = e.examplesInTotal
      ? '${roughFigures(v, down: !e.complete)} ${currencySymbol(e.currency)}'
      : inFull(v.round());
  final text = sum.replaceAll(' ', '\u00a0');
  return e.complete ? '≈\u00a0$text' : leastOf(text);
}

/// Something in it has no price, so it can only come to more.
String leastOf(String sum) =>
    tr3('至少 $sum', 'кемінде $sum', 'от $sum', 'at least $sum',
        ky: 'кеминде $sum', uz: 'kamida $sum');
