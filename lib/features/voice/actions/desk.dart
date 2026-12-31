import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/commands/command_catalog.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/session/engine_session.dart';
import 'package:yusal/features/voice/actions/design.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/state/screen.dart';

/// What a family needs besides drawing: what is wrong with the plan, what a
/// material costs, the region's prices, a link for the builder. The gateway
/// offers these only once the exam says they help (GATEWAY_TRY=newtools).

/// Failure code when a material is not one the estimate can price.
const noSuchMaterial = 'no_such_material';

DesignHost? get _host {
  final Object? screen = VoiceScreens.current;
  return screen is DesignHost ? screen : null;
}

bool _inEditor(ActionContext ctx) => _host != null;

final deskActions = <AppAction>[
  AppAction(
    id: 'design.command_help',
    title: const L3('查看引擎命令的写法', 'Пәрменнің жазылуын көру',
        'Показать, как пишется команда', 'Show how a command is written',
        ky: 'Буйруктун жазылышын көрүү', uz: 'Buyruq yozilishini koʻrish'),
    examples: const L3('怎么加插座', 'Розетка қалай қосылады',
        'Как добавить розетку', 'How is a socket added',
        ky: 'Розетка кантип кошулат', uz: 'Rozetka qanday qoʻshiladi'),
    params: {
      'kind': Param.choice([for (final c in commandCatalog) c.kind])
    },
    when: _inEditor,
    risk: Risk.read,
    run: (ctx, args) async =>
        ActionResult.ok(say: commandSpec(args.choice('kind'))!.toJson()),
  ),
  AppAction(
    id: 'design.problems',
    title: const L3('检查平面图的问题', 'Жоспардағы кемшіліктерді табу',
        'Найти ошибки в плане', 'Find problems in the plan',
        ky: 'Пландагы кемчиликтерди табуу', uz: 'Rejadagi kamchiliklarni topish'),
    examples: const L3('看看哪里不合理', 'Жоспарда қандай қате бар',
        'Проверь, что в плане не так', 'Check what is wrong with the plan',
        ky: 'Планда кандай ката бар', uz: 'Rejada nima xato'),
    when: _inEditor,
    risk: Risk.read,
    run: (ctx, args) async {
      final alias = {for (final e in ctx.entities) e.id: e.alias};
      final found = EngineSession(_host!.document).check();
      return ActionResult.ok(changed: [
        for (final id in (found.firstOrNull?['objectIds'] as List?) ?? const [])
          '$id'
      ], say: {
        'count': found.length,
        'problems': [
          for (final p in found.take(12))
            {
              'level': p['level'],
              'message': p['message'],
              if (p['floorId'] case final String f) 'floor': alias[f] ?? f,
              'things': [
                for (final id in p['objectIds']! as List)
                  if (alias[id] != null) alias[id]
              ],
            }
        ],
      });
    },
  ),
  AppAction(
    id: 'cost.options',
    title: const L3('比较可用的材料和差价', 'Материалдар мен баға айырмасын салыстыру',
        'Сравнить материалы и разницу в цене', 'Compare materials and prices',
        ky: 'Материалдарды жана баа айырмасын салыштыруу',
        uz: 'Materiallar va narx farqini solishtirish'),
    examples: const L3('外墙换成砖要贵多少', 'Қабырғаны кірпіштен салса қанша қосылады',
        'Насколько дороже стены из кирпича', 'How much more are brick walls',
        ky: 'Дубал кыштан болсо канча кошулат',
        uz: 'Devor gʻishtdan boʻlsa qancha qoʻshiladi'),
    params: {
      'part': Param.choice(choiceGroups.values.toSet().toList(), optional: true)
    },
    when: _inEditor,
    risk: Risk.read,
    run: (ctx, args) async => ActionResult.ok(
        say:
            _host!.desk.options(args.has('part') ? args.choice('part') : null)),
  ),
  AppAction(
    id: 'cost.choose',
    title: const L3('换材料', 'Материалды ауыстыру', 'Поменять материал',
        'Change a material',
        ky: 'Материалды алмаштыруу', uz: 'Materialni almashtirish'),
    examples: const L3('外墙改用加气块', 'Сыртқы қабырға газоблоктан болсын',
        'Наружные стены сделай из газоблока', 'Use aerated blocks outside',
        ky: 'Сырткы дубал газоблоктон болсун',
        uz: 'Tashqi devor gazoblokdan boʻlsin'),
    params: {
      'of': Param.choice([...choiceGroups.keys]),
      'material': const Param.text(),
    },
    when: _inEditor,
    risk: Risk.undoable,
    run: (ctx, args) async {
      final done = _host!.desk.choose(args.choice('of'), args.text('material'));
      if (done == null) {
        return ActionResult.fail(noSuchMaterial, say: {
          'hint': 'use a material of cost.options',
          'materials': [
            for (final o in _host!.desk.options(null)['options']! as List)
              if ((o as Map)['of'] == args.choice('of')) o['material']
          ],
        });
      }
      return switch (done.result) {
        Applied() => ActionResult.ok(say: {
            'was': done.was,
            'now': args.text('material'),
            'total_before': done.before,
            'total_after': done.after,
          }),
        Rejected(:final reason, :final message) =>
          ActionResult.fail(reason, say: {'message': message}),
        NeedsResolution(:final conflict) =>
          ActionResult.fail(needsResolution, say: {'message': conflict.message}),
      };
    },
  ),
  AppAction(
    id: 'cost.pick_region',
    title: const L3('选择建房地区', 'Құрылыс аймағын таңдау',
        'Выбрать регион строительства', 'Pick the building region',
        ky: 'Курулуш аймагын тандоо', uz: 'Qurilish hududini tanlash'),
    examples: const L3('用阿拉木图的价格', 'Алматы бағасымен есепте',
        'Посчитай по ценам Алматы', 'Use Almaty prices',
        ky: 'Алматы баасы менен эсепте', uz: 'Almati narxida hisobla'),
    when: _inEditor,
    risk: Risk.read,
    run: (ctx, args) async {
      _host!.desk.openRegions();
      return const ActionResult.ok(say: {'opened': 'the user picks the region'});
    },
  ),
  AppAction(
    id: 'share.builder',
    title: const L3('准备给施工方的链接', 'Құрылысшыға сілтеме дайындау',
        'Подготовить ссылку для строителя', 'Prepare a link for a builder',
        ky: 'Куруучуга шилтеме даярдоо', uz: 'Quruvchiga havola tayyorlash'),
    examples: const L3('发给施工队报价', 'Құрылысшыға жіберейік',
        'Хочу отправить дом строителю', 'I want to send the house to a builder',
        ky: 'Куруучуга жиберели', uz: 'Quruvchiga yuboraylik'),
    when: (ctx) => _host != null && ctx.loggedIn,
    risk: Risk.read,
    run: (ctx, args) async {
      _host!.desk.openBuilderLinks();
      return const ActionResult.ok(
          say: {'opened': 'nothing is sent until the user taps send'});
    },
  ),
  AppAction(
    id: 'share.export',
    title: const L3('导出造价表格', 'Смета кестесін шығару',
        'Выгрузить смету в таблицу', 'Export the estimate',
        ky: 'Сметаны чыгаруу', uz: 'Smetani chiqarish'),
    examples: const L3('把预算导出成表格', 'Сметаны Excel-ге шығар',
        'Выгрузи смету в Excel', 'Export the estimate to Excel',
        ky: 'Сметаны Excelге чыгар', uz: 'Smetani Excelga chiqar'),
    when: _inEditor,
    risk: Risk.read,
    run: (ctx, args) async {
      _host!.desk.openExport();
      return const ActionResult.ok(
          say: {'opened': 'the user picks who it is for and where it goes'});
    },
  ),
];
