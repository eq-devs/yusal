import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/widgets.dart' show confirmDialog;
import 'package:yusal/service/settings/settings.dart';

/// The ways the house was kept: each a whole house of its own, set against
/// the house now at today's prices, renamed, copied and let go.
extension PricePlansPart on HouseEditorState {
  String get plansTitle =>
      tr3('方案', 'Нұсқалар', 'Варианты', 'Plans', ky: 'Варианттар', uz: 'Variantlar');

  /// A name no plan has yet: [wish], or it with a number after.
  String freePlanName(String wish) {
    final plans = costPlans ?? const <SavedPlan>[];
    if (!plans.any((p) => p.name == wish)) return wish;
    var n = 2;
    while (plans.any((p) => p.name == '$wish $n')) {
      n++;
    }
    return '$wish $n';
  }

  SavedPlan _named(SavedPlan p, String name) =>
      SavedPlan.fromJson({...p.toJson(), 'name': name})!;

  /// Gives [plan] the name [to]. False when another plan has it.
  Future<bool> renamePlan(SavedPlan plan, String to) async {
    final name = to.trim();
    final plans = costPlans ?? const <SavedPlan>[];
    if (name.isEmpty || name == plan.name) return true;
    if (plans.any((p) => p.name == name)) return false;
    await storeCostPlans([
      for (final p in plans) identical(p, plan) ? _named(p, name) : p
    ]);
    return true;
  }

  /// [plan] once more, under a name of its own, right after it.
  Future<void> copyPlan(SavedPlan plan) async {
    final plans = costPlans ?? const <SavedPlan>[];
    final copy = _named(plan, freePlanName(plan.name));
    await storeCostPlans([
      for (final p in plans) ...[p, if (identical(p, plan)) copy]
    ]);
  }

  Future<void> dropPlan(SavedPlan plan) => storeCostPlans([
        for (final p in costPlans ?? const <SavedPlan>[])
          if (!identical(p, plan)) p
      ]);

  Future<void> _askName(SavedPlan plan) async {
    final name = await promptText(context,
        title: tr3('方案名称', 'Нұсқа атауы', 'Название варианта', 'Name of the plan',
            ky: 'Варианттын аталышы', uz: 'Variant nomi'),
        initial: plan.name,
        cancel: cancelText,
        ok: okText);
    if (name == null || !mounted) return;
    if (!await renamePlan(plan, name) && mounted) {
      update(() => planNote = tr3('已经有叫这个名字的方案', 'Мұндай атаумен нұсқа бар',
          'Вариант с таким названием уже есть', 'Another plan has this name',
          ky: 'Мындай аталыштагы вариант бар', uz: 'Bunday nomli variant bor'));
    } else if (mounted) {
      update(() => planNote = null);
    }
  }

  Future<void> _askDrop(SavedPlan plan) async {
    final yes = await confirmDialog(
        context,
        tr3('删除“${plan.name}”？', '«${plan.name}» жойылсын ба?',
            'Удалить «${plan.name}»?', 'Delete "${plan.name}"?',
            ky: '«${plan.name}» өчүрүлсүнбү?', uz: '«${plan.name}» oʻchirilsinmi?'),
        body: tr3('房子本身不变。', 'Үйдің өзі өзгермейді.', 'Сам дом не изменится.',
            'The house itself stays as it is.',
            ky: 'Үйдүн өзү өзгөрбөйт.', uz: 'Uyning oʻzi oʻzgarmaydi.'),
        danger: true);
    if (yes && mounted) await dropPlan(plan);
  }

  Widget plansPage() {
    final t = Tokens.of(context);
    final plans = costPlans ?? const <SavedPlan>[];
    final e = estimate;
    final cur = e.currency;
    Widget row(SavedPlan saved) {
      final p = costPlanToday(saved);
      final fair = p.comparable(e);
      final more = shownGap(p.total, e.total);
      return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Row(children: [
            Expanded(
                child: InkWell(
                    key: ValueKey('plan-${saved.name}'),
                    onTap: saved.design == null
                        ? null
                        : () => openCostPage('compare:${saved.name}'),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(saved.name,
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: t.ink)),
                              Text.rich(
                                  TextSpan(children: [
                                    TextSpan(
                                        text: costCash(p.total.round(),
                                            p.currency ?? cur)),
                                    if (fair && more.abs() >= 1)
                                      TextSpan(
                                          text: '   ${costSigned(more, cur)}',
                                          style: TextStyle(
                                              color: more < 0
                                                  ? t.ok
                                                  : t.warnText)),
                                  ]),
                                  key: ValueKey('plan-sum-${saved.name}'),
                                  style: TextStyle(
                                      fontSize: 14,
                                      color: t.muted,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ])),
                            ])))),
            PopupMenuButton<String>(
                key: ValueKey('plan-more-${saved.name}'),
                tooltip: '更多操作'.trKey('Басқа әрекеттер', 'Другие действия',
                    'More actions', 'Дагы аракеттер', 'Boshqa amallar'),
                icon: Icon(YIcons.more, size: 20, color: t.muted),
                onSelected: (what) => switch (what) {
                      'name' => _askName(saved),
                      'copy' => copyPlan(saved),
                      _ => _askDrop(saved),
                    },
                itemBuilder: (context) => [
                      PopupMenuItem(
                          key: const Key('plan-rename'),
                          value: 'name',
                          child: Text(tr3('改名', 'Атын өзгерту', 'Переименовать',
                              'Rename', ky: 'Атын өзгөртүү', uz: 'Nomini oʻzgartirish'))),
                      PopupMenuItem(
                          key: const Key('plan-copy'),
                          value: 'copy',
                          child: Text(tr3('复制', 'Көшірме жасау', 'Дублировать',
                              'Duplicate', ky: 'Көчүрмө жасоо', uz: 'Nusxa olish'))),
                      PopupMenuItem(
                          key: const Key('plan-delete'),
                          value: 'drop',
                          child: Text(
                              tr3('删除', 'Жою', 'Удалить', 'Delete',
                                  ky: 'Өчүрүү', uz: 'Oʻchirish'),
                              style: TextStyle(color: t.crit))),
                    ]),
          ]));
    }

    return costPageList('plans', [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ...pageRows([
          factRow(
              tr3('现在的房子', 'Қазіргі үй', 'Дом сейчас', 'The house now',
                  ky: 'Азыркы үй', uz: 'Hozirgi uy'),
              costCash(e.total.round(), cur),
              strong: true),
          for (final p in plans) row(p),
        ]),
        if (planNote case final note?) warnLine(note, key: const Key('plan-note')),
        const SizedBox(height: 16),
        OutlinedButton(
            key: const Key('plan-keep-now'),
            onPressed: () =>
                saveCostPlan(costBreakdown(history.present, derived, estimate: e)),
            child: Text(tr3('把现在的房子存成方案', 'Қазіргі үйді нұсқа етіп сақтау',
                'Сохранить дом как вариант', 'Keep the house now as a plan',
                ky: 'Азыркы үйдү вариант кылып сактоо',
                uz: 'Hozirgi uyni variant qilib saqlash'))),
      ]),
    ]);
  }
}
