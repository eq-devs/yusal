import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_draft.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/toast.dart';
import 'package:yusal/service/settings/settings.dart';

/// What is tried on the house, read over before it is taken: each change
/// and what it alone adds, all of them together, where that money goes,
/// what may come on top, and what only an engineer can say.
extension PriceDraftPagePart on HouseEditorState {
  String get draftTitle =>
      tr3('修改', 'Өзгерістер', 'Изменения', 'Changes', ky: 'Өзгөртүүлөр', uz: 'Oʻzgarishlar');

  /// What a change is of.
  String draftSlotName(String slot) => switch (slot) {
        'outerUnit' => tr3('外墙砌块', 'Сыртқы қабырға блогы', 'Блок наружных стен',
            'Outside wall block', ky: 'Сырткы дубал блогу', uz: 'Tashqi devor bloki'),
        'innerUnit' => tr3('内墙砌块', 'Ішкі қабырға блогы', 'Блок внутренних стен',
            'Inside wall block', ky: 'Ички дубал блогу', uz: 'Ichki devor bloki'),
        'facade' => tr3('外墙饰面', 'Қасбет әрлеуі', 'Отделка фасада', 'Facade finish',
            ky: 'Фасад жасалгасы', uz: 'Fasad pardozi'),
        'roof' => tr3('屋面', 'Шатыр жабыны', 'Кровля', 'Roof covering',
            ky: 'Чатыр жабуусу', uz: 'Tom qoplamasi'),
        DraftChange.insulationSlot => insulationName,
        'footing.width' => tr3('基础宽度', 'Іргетас ені', 'Ширина фундамента',
            'Footing width', ky: 'Пайдубал туурасы', uz: 'Poydevor eni'),
        'footing.height' => tr3('基础高度', 'Іргетас биіктігі', 'Высота фундамента',
            'Footing height', ky: 'Пайдубал бийиктиги', uz: 'Poydevor balandligi'),
        _ => slot,
      };

  String get insulationName => tr3('保温层', 'Жылытқыш', 'Утеплитель', 'Insulation',
      ky: 'Жылуулагыч', uz: 'Izolyatsiya');

  int? _insulation(HouseDocument d) => d.extras.wallLayers
      .where((l) => l.material == LayerMaterial.ins)
      .firstOrNull
      ?.thickness;

  /// What [slot] is in [d], as it is said on a line.
  String _slotValue(String slot, HouseDocument d) => switch (slot) {
        'outerUnit' || 'innerUnit' || 'facade' || 'roof' =>
          costChoiceValueName(slot, choiceNow(d, slot).name),
        DraftChange.insulationSlot => '${_insulation(d) ?? 0} mm',
        'footing.width' => '${d.extras.foundation.width} mm',
        'footing.height' => '${d.extras.foundation.height} mm',
        _ => '',
      };

  String _u(double v) => dec(v.toStringAsFixed(2));

  Widget draftPage() {
    final t = Tokens.of(context);
    final sum = draftSumNow;
    if (sum == null) {
      return Center(
          child: Text(
              tr3('没有待确认的修改', 'Күтіп тұрған өзгеріс жоқ', 'Изменений нет',
                  'Nothing is waiting',
                  ky: 'Күтүп турган өзгөртүү жок', uz: 'Kutilayotgan oʻzgarish yoʻq'),
              key: const Key('draft-none'),
              style: TextStyle(color: t.muted)));
    }
    final cur = sum.after.currency;
    final base = history.present;
    final many = sum.draft.changes.length > 1;
    final was = sum.before.total;
    final together = shownGap(sum.after.total, was);
    double alone(String slot) => shownGap(was + (sum.alone[slot] ?? 0), was);
    final j = journeyFor(0);
    double stage(String s, double more) {
      final at = j.of(s)?.step.amount ?? 0;
      return shownGap(at + more, at);
    }
    Color sign(double v) => v < 0 ? t.ok : t.warnText;
    final warm = sum.keepWarm;
    final footing =
        sum.draft.changes.any((c) => c.slot.startsWith('footing.'));
    final trips = (sum.tripsBefore.round(), sum.tripsAfter.round());
    final tonnes = (sum.tonnesBefore, sum.tonnesAfter);
    return costPageList('draft', [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ...pageRows([
          factRow(
              tr3('现在的房子', 'Қазіргі үй', 'Дом сейчас', 'The house now',
                  ky: 'Азыркы үй', uz: 'Hozirgi uy'),
              costCash(sum.before.total.round(), cur)),
          factRow(
              tr3('改了以后', 'Өзгерістен кейін', 'После изменений', 'With the changes',
                  ky: 'Өзгөртүүдөн кийин', uz: 'Oʻzgarishdan keyin'),
              costCash(sum.after.total.round(), cur),
              key: const Key('draft-after'),
              strong: true),
        ]),
        const SizedBox(height: 14),
        ...pageRows([
          for (final c in sum.draft.changes)
            _changeRow(
                slot: c.slot,
                about: '${_slotValue(c.slot, base)} → ${_slotValue(c.slot, sum.doc)}',
                amount: costSigned(alone(c.slot), cur),
                color: sign(alone(c.slot))),
          if (many)
            factRow(
                tr3('一起算', 'Бәрі бірге', 'Всё вместе', 'All together',
                    ky: 'Баары чогуу', uz: 'Hammasi birga'),
                costSigned(together, cur),
                key: const Key('draft-together'),
                strong: true,
                color: sign(together)),
        ]),
        if (sum.refused.isNotEmpty)
          warnLine(
              tr3('有 ${sum.refused.length} 项现在改不了，没算进去',
                  '${sum.refused.length} өзгеріс қазір жасалмайды, есепке кірмеді',
                  'Не удалось применить изменений: ${sum.refused.length}; они не учтены',
                  '${sum.refused.length} could not be made now and are left out',
                  ky: '${sum.refused.length} өзгөртүү азыр жасалбайт, эсепке кирген жок',
                  uz: '${sum.refused.length} ta oʻzgarish hozir bajarilmaydi, hisobga kirmadi'),
              key: const Key('draft-refused')),
        pageHeading(tr3('这笔钱去了哪', 'Бұл ақша қайда кетеді', 'Куда уходят эти деньги',
            'Where this money goes',
            ky: 'Бул акча кайда кетет', uz: 'Bu pul qayerga ketadi')),
        ...pageRows([
          for (final e in sum.stages.entries)
            moneyRow(
                key: ValueKey('draft-stage-${e.key}'),
                name: this.costStageName(e.key),
                about: e.key == 'prep' && trips.$1 != trips.$2
                    ? '${costLineName('delivery')}: ${trips.$1} → ${trips.$2} $tripsName'
                    : '',
                amount: costSigned(stage(e.key, e.value), cur),
                onTap: () {
                  costBackStep();
                  openStop(e.key);
                }),
        ]),
        if ((tonnes.$2 - tonnes.$1).abs() >= 0.5)
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                  tr3(
                      '要运的材料 ${tonnes.$1.round()} → ${tonnes.$2.round()} 吨',
                      'Тасылатын материал ${tonnes.$1.round()} → ${tonnes.$2.round()} т',
                      'Везти материалов: ${tonnes.$1.round()} → ${tonnes.$2.round()} т',
                      'To be carried: ${tonnes.$1.round()} → ${tonnes.$2.round()} t',
                      ky: 'Ташылуучу материал ${tonnes.$1.round()} → ${tonnes.$2.round()} т',
                      uz: 'Tashiladigan material ${tonnes.$1.round()} → ${tonnes.$2.round()} t'),
                  key: const Key('draft-tonnes'),
                  style: TextStyle(fontSize: 14, color: t.muted))),
        if (warm != null) ...[
          pageHeading(tr3('可能还要加', 'Қосылуы мүмкін', 'Может добавиться', 'May come on top',
              ky: 'Кошулушу мүмкүн', uz: 'Qoʻshilishi mumkin')),
          Text(
              tr3(
                  '墙比现在冷（U ${_u(sum.wallU.$1)} → ${_u(sum.wallU.$2)}）。保温层加到 ${warm.to} mm 就和现在一样暖。',
                  'Қабырға қазіргіден суығырақ (U ${_u(sum.wallU.$1)} → ${_u(sum.wallU.$2)}). Жылытқыш ${warm.to} mm болса, қазіргідей жылы.',
                  'Стена холоднее, чем сейчас (U ${_u(sum.wallU.$1)} → ${_u(sum.wallU.$2)}). С утеплителем ${warm.to} мм будет так же тепло.',
                  'The wall is colder than now (U ${_u(sum.wallU.$1)} → ${_u(sum.wallU.$2)}). With ${warm.to} mm of insulation it is as warm.',
                  ky: 'Дубал азыркыдан суугураак (U ${_u(sum.wallU.$1)} → ${_u(sum.wallU.$2)}). Жылуулагыч ${warm.to} mm болсо, азыркыдай жылуу.',
                  uz: 'Devor hozirgidan sovuqroq (U ${_u(sum.wallU.$1)} → ${_u(sum.wallU.$2)}). Izolyatsiya ${warm.to} mm boʻlsa, hozirgidek issiq.'),
              style: TextStyle(fontSize: 15, height: 1.35, color: t.ink)),
          factRow(
              '$insulationName ${warm.from} → ${warm.to} mm',
              costSigned(shownGap(was + warm.together, sum.after.total), cur),
              key: const Key('draft-warm-cost')),
          factRow(
              tr3('那样一共', 'Сонда барлығы', 'Тогда всего', 'In all then',
                  ky: 'Ошондо баары', uz: 'Shunda jami'),
              costSigned(shownGap(was + warm.together, was), cur),
              strong: true,
              color: sign(warm.together)),
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                  key: const Key('draft-warm'),
                  onPressed: () => tryChange(warm.change),
                  child: Text(tr3('加上保温', 'Жылытқышты қосу', 'Добавить утеплитель',
                      'Add the insulation',
                      ky: 'Жылуулагычты кошуу', uz: 'Izolyatsiyani qoʻshish')))),
        ],
        if (sum.cautions.isNotEmpty || footing) ...[
          pageHeading(tr3('要请专业人员看，这里没算钱', 'Маман тексеруі керек, бағасы мұнда жоқ',
              'Нужно показать специалисту; в цену не входит',
              'For a professional to check; not in the price',
              ky: 'Адис текшериши керек, баасы бул жерде жок',
              uz: 'Mutaxassis tekshirishi kerak, narxi bu yerda yoʻq')),
          if (footing)
            warnLine(footingCaution, key: const Key('draft-caution-footing')),
          for (final (slot, c) in sum.cautions)
            warnLine(costCautionText(c), key: ValueKey('draft-caution-$slot-${c.risk.name}')),
        ],
        const SizedBox(height: 20),
        FilledButton(
            key: const Key('draft-take'),
            onPressed: () {
              if (!takeDraft()) return;
              costBackStep();
              showToast(
                  context,
                  tr3('房子已经改了，可以撤销', 'Үй өзгертілді, қайтаруға болады',
                      'Дом изменён; это можно отменить',
                      'The house is changed; this can be undone',
                      ky: 'Үй өзгөртүлдү, артка кайтарса болот',
                      uz: 'Uy oʻzgartirildi, bekor qilish mumkin'));
            },
            child: Text(tr3('确认修改', 'Растау', 'Применить', 'Make the changes',
                ky: 'Ырастоо', uz: 'Tasdiqlash'))),
        const SizedBox(height: 8),
        OutlinedButton(
            key: const Key('draft-keep'),
            onPressed: _keepAsPlan,
            child: Text(tr3('存成另一个方案', 'Бөлек нұсқа етіп сақтау',
                'Сохранить как вариант', 'Keep as another plan',
                ky: 'Өзүнчө вариант кылып сактоо', uz: 'Alohida variant qilib saqlash'))),
        TextButton(
            key: const Key('draft-drop'),
            onPressed: () {
              dropDraft();
              costBackStep();
            },
            child: Text(tr3('全部放弃', 'Бәрінен бас тарту', 'Отменить всё', 'Let all of it go',
                ky: 'Баарынан баш тартуу', uz: 'Hammasidan voz kechish'))),
      ]),
    ]);
  }

  Future<void> _keepAsPlan() async {
    final plans = costPlans ?? const <SavedPlan>[];
    final word =
        tr3('方案', 'Нұсқа', 'Вариант', 'Plan', ky: 'Вариант', uz: 'Variant');
    var n = plans.length + 1;
    while (plans.any((p) => p.name == '$word $n')) {
      n++;
    }
    final name = await promptText(context,
        title: tr3('给这个方案起个名字', 'Нұсқаға ат беріңіз', 'Назовите вариант',
            'Name this plan',
            ky: 'Вариантка ат бериңиз', uz: 'Variantga nom bering'),
        initial: '$word $n',
        cancel: cancelText,
        ok: okText);
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty || !mounted) return;
    await keepDraftAsPlan(trimmed);
    if (mounted) costBackStep();
  }

  /// A change with what it alone adds, and the way to let it go.
  Widget _changeRow(
      {required String slot,
      required String about,
      required String amount,
      required Color color}) {
    final t = Tokens.of(context);
    return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(children: [
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            spacing: 12,
                            children: [
                              Text(draftSlotName(slot),
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: t.ink)),
                              Text(amount,
                                  key: ValueKey('draft-alone-$slot'),
                                  style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: color,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ])),
                            ]),
                        Text(about,
                            style: TextStyle(fontSize: 14, color: t.muted)),
                      ]))),
          IconButton(
              key: ValueKey('draft-drop-$slot'),
              tooltip: tr3('去掉这项', 'Осыны алып тастау', 'Убрать', 'Let this one go',
                  ky: 'Муну алып салуу', uz: 'Buni olib tashlash'),
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              onPressed: () => dropChange(slot),
              icon: Icon(YIcons.close, size: 18, color: t.muted)),
        ]));
  }
}
