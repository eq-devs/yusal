import 'package:yusal/features/shared/ui/toast.dart';
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// What the house would cost built other ways, kept while the design and
/// the price list stay the same: each choice prices the house once.
class CostChoicesCache {
  CostChoicesCache(this.doc, this.book, this.choices, this.estimate);
  final CostEstimate estimate;
  final HouseDocument doc;
  final PriceBook? book;
  final List<CostChoice> choices;
}

/// What the cost view does beyond showing the split: a budget target with
/// the places money can be saved, plans kept to compare with, the house
/// built stage by stage with what it is estimated to cost by then, and sending the
/// figures or a request for a quote to someone else.
extension CostToolsPart on HouseEditorState {
  String get _cancel => cancelText;
  String get _ok => okText;

  /// The choices that move the budget, or the cached ones.
  List<CostChoice> costChoiceList() {
    final doc = history.present;
    final e = estimate;
    final c = costChoicesCache;
    if (c != null && identical(c.doc, doc) && identical(c.book, priceBook) &&
        identical(c.estimate, e)) {
      return c.choices;
    }
    final list = costChoices(doc, derived,
        currency: e.currency, book: priceBook, estimate: e);
    costChoicesCache = CostChoicesCache(doc, priceBook, list, e);
    return list;
  }

  String costGroupName(String group) => switch (group) {
        'outerUnit' => tr3('外墙材料', 'Сыртқы қабырға материалы',
            'Материал наружных стен', 'Outside wall material',
            ky: 'Сырткы дубал материалы', uz: 'Tashqi devor materiali'),
        'innerUnit' => tr3('内墙材料', 'Ішкі қабырға материалы',
            'Материал внутренних стен', 'Inner wall material',
            ky: 'Ички дубал материалы', uz: 'Ichki devor materiali'),
        'facade' => tr3('外饰面', 'Қасбет әрлеуі', 'Отделка фасада',
            'Facade finish',
            ky: 'Фасад жасалгасы', uz: 'Fasad pardozi'),
        _ => tr3('屋面', 'Шатыр жабыны', 'Кровельное покрытие',
            'Roof covering',
            ky: 'Чатыр жабуусу', uz: 'Tom qoplamasi'),
      };

  String costChoiceName(CostChoice c) => switch (c.value) {
        final MasonryUnit u => masonryUnitName(u),
        final FacadeFinish f => facadeFinishName(f),
        final RoofCovering r => roofCoveringName(r),
        _ => c.value.name,
      };

  String costSigned(double delta, Currency cur) =>
      '${delta > 0 ? '+' : delta < 0 ? '−' : ''}${costCash(delta.abs().round(), cur)}';

  /// What speaks against building [group] as [value], in words.
  List<String> costCautionTexts(String group, Enum value) => [
        for (final c in choiceCautions(history.present, group, value))
          switch (c.risk) {
            ChoiceRisk.colder => tr3(
                    '比现在更不保温（墙体 U {a} → {b}）。要保持现在的保暖，保温层约需加厚 {mm} mm。',
                    'Қазіргіден суығырақ (қабырға U {a} → {b}). Жылуды сақтау үшін жылытқышты шамамен {mm} мм қалыңдату керек.',
                    'Холоднее, чем сейчас (U стены {a} → {b}). Чтобы сохранить тепло, утеплитель нужно утолстить примерно на {mm} мм.',
                    'Colder than now (wall U {a} → {b}). To stay as warm, the insulation needs about {mm} mm more.',
                    ky: 'Азыркыдан суугураак (дубал U {a} → {b}). Жылуулукту сактоо үчүн жылуулоочуну болжол менен {mm} мм калыңдатуу керек.',
                    uz: 'Hozirgidan sovuqroq (devor U {a} → {b}). Issiqlikni saqlash uchun izolyatsiyani taxminan {mm} mm qalinlashtirish kerak.')
                .replaceAll('{a}', dec(c.from.toStringAsFixed(2)))
                .replaceAll('{b}', dec(c.to.toStringAsFixed(2)))
                .replaceAll('{mm}', '${c.extra}'),
            ChoiceRisk.storeys => tr3('{n} 层的房子用这种砌块承重，需要结构师核算。',
                    '{n} қабатты үйге бұл блоктан көтергіш қабырғаны конструктор есептеуі керек.',
                    'Для дома в {n} эт. несущие стены из этого блока должен рассчитать конструктор.',
                    'For a house of {n} storeys, have an engineer check walls of this block for the load.',
                    ky: '{n} кабаттуу үйгө бул блоктон көтөрүүчү дубалды инженер эсептеши керек.',
                    uz: '{n} qavatli uy uchun bu blokdan yuk koʻtaruvchi devorni muhandis hisoblashi kerak.')
                .replaceAll('{n}', '${c.from.round()}'),
            ChoiceRisk.roofPitch => tr3('屋面坡度 {a}°，这种屋面一般要 {b}° 以上，否则容易漏水。',
                    'Шатыр еңісі {a}°, бұл жабынға әдетте {b}° және одан жоғары керек, әйтпесе су өтуі мүмкін.',
                    'Уклон крыши {a}°, для этого покрытия обычно нужно от {b}°, иначе возможны протечки.',
                    'The roof slopes {a}°; this covering usually needs {b}° or more, or it may leak.',
                    ky: 'Чатырдын эңкейиши {a}°, бул жабууга адатта {b}° жана андан жогору керек, болбосо суу өтүшү мүмкүн.',
                    uz: 'Tom qiyaligi {a}°, bu qoplamaga odatda {b}° va undan yuqori kerak, aks holda suv oʻtishi mumkin.')
                .replaceAll('{a}', '${c.from.round()}')
                .replaceAll('{b}', '${c.to.round()}'),
            ChoiceRisk.roofWeight => tr3('比金属屋面重得多（约 45 kg/m²），椽子和墙要按这个重量核算。',
                'Металл жабыннан әлдеқайда ауыр (шамамен 45 кг/м²): итарқа мен қабырғаны осы салмаққа есептеу керек.',
                'Намного тяжелее металла (около 45 кг/м²): стропила и стены нужно рассчитать на этот вес.',
                'Much heavier than metal (about 45 kg/m²): the rafters and walls must be sized for it.',
                ky: 'Металлдан алда канча оор (болжол менен 45 кг/м²): чатыр устундарын жана дубалдарды ушул салмакка эсептөө керек.',
                uz: 'Metalldan ancha ogʻir (taxminan 45 kg/m²): stropila va devorlarni shu ogʻirlikka hisoblash kerak.'),
          }
      ];

  /// The same as lines under a choice; [name] goes before each when the
  /// choice is not named beside them.
  List<Widget> costCautionRows(String group, Enum value, Tokens t,
          {String? name}) =>
      [
        for (final (i, text) in costCautionTexts(group, value).indexed)
          Padding(
              key: ValueKey('cost-caution-$group-${value.name}-$i'),
              padding: const EdgeInsets.only(left: 18, bottom: 4),
              child: Text(name == null ? text : '$name: $text',
                  style: TextStyle(color: t.warn, fontSize: 13)))
      ];

  void applyChoice(CostChoice c) {
    final (kind, args) = c.command;
    action(kind, args);
  }

  /// The name of each stage of the building.
  String costStageName(String key) => switch (key) {
        'prep' => tr3('准备与手续', 'Дайындық және құжаттар',
            'Подготовка и документы', 'Preparation and papers',
            ky: 'Даярдык жана документтер', uz: 'Tayyorgarlik va hujjatlar'),
        'found' => tr3('地基', 'Іргетас', 'Фундамент', 'Foundation',
            ky: 'Пайдубал', uz: 'Poydevor'),
        'walls' => tr3('墙体与楼板', 'Қабырға және плиталар',
            'Стены и перекрытия', 'Walls and floors',
            ky: 'Дубалдар жана жабуулар', uz: 'Devorlar va yopmalar'),
        'roof' =>
          tr3('屋顶', 'Шатыр', 'Кровля', 'Roof', ky: 'Чатыр', uz: 'Tom'),
        'openings' => tr3('门窗', 'Есік-терезе', 'Окна и двери',
            'Windows and doors',
            ky: 'Эшик-терезе', uz: 'Eshik-derazalar'),
        'mep' => tr3('水电暖', 'Су, электр, жылу', 'Вода, свет, тепло',
            'Water, power, heating',
            ky: 'Суу, электр, жылуулук', uz: 'Suv, elektr, isitish'),
        'finish' => tr3('地面与装修', 'Еден және әрлеу', 'Полы и отделка',
            'Floors and finishing',
            ky: 'Пол жана жасалга', uz: 'Pol va pardoz'),
        _ => tr3('院子与附属', 'Аула және қосалқы құрылыс',
            'Участок и постройки', 'Plot and outbuildings',
            ky: 'Короо жана кошумча курулуштар',
            uz: 'Hovli va yordamchi binolar'),
      };

  /// A stage in a word, to stand under its step and in a row of chips.
  String costStageShort(String key) => switch (key) {
        'prep' || 'general' => tr3('准备', 'Дайындық', 'Подготовка', 'Prep',
            ky: 'Даярдык', uz: 'Tayyorlov'),
        'found' => tr3('基础', 'Іргетас', 'Фундамент', 'Footing',
            ky: 'Пайдубал', uz: 'Poydevor'),
        'walls' => tr3('墙体', 'Қабырға', 'Стены', 'Walls',
            ky: 'Дубал', uz: 'Devor'),
        'roof' =>
          tr3('屋顶', 'Шатыр', 'Крыша', 'Roof', ky: 'Чатыр', uz: 'Tom'),
        'openings' => tr3('门窗', 'Есік-терезе', 'Окна, двери', 'Openings',
            ky: 'Эшик-терезе', uz: 'Eshik-deraza'),
        'mep' => tr3('水电', 'Желілер', 'Сети', 'Utilities',
            ky: 'Тармактар', uz: 'Tarmoqlar'),
        'finish' => tr3('装修', 'Әрлеу', 'Отделка', 'Finish',
            ky: 'Жасалга', uz: 'Pardoz'),
        'site' =>
          tr3('院子', 'Аула', 'Двор', 'Yard', ky: 'Короо', uz: 'Hovli'),
        _ => costStageName(key),
      };

  // ------------------------------------------------------------- target

  Future<void> editCostTarget() async {
    final e = estimate;
    final now = history.present.extras.cost.target;
    final text = await promptText(context,
        title: tr3('你打算花多少钱盖这栋房子？', 'Үйге қанша жұмсамақсыз?',
            'Сколько вы планируете потратить на дом?',
            'How much do you mean to spend on the house?',
            ky: 'Үйгө канча коротууну пландап жатасыз?',
            uz: 'Uyga qancha sarflamoqchisiz?'),
        initial: '${now ?? ''}',
        cancel: _cancel,
        ok: _ok,
        number: true,
        reads: parseAmount,
        suffix: currencySymbol(e.currency));
    if (text == null) return;
    final v = parseAmount(text);
    if (text.trim().isEmpty) {
      action('SetCost', {'target': null});
    } else if (v != null && v > 0) {
      action('SetCost', {'target': v.round()});
    }
  }

  /// The target against the total: how much is left or how far over, and
  /// under it the places the most can be saved.
  List<Widget> costTargetRows(CostBreakdown split, Tokens t) {
    final target = history.present.extras.cost.target;
    if (target == null) return const [];
    final cur = split.estimate.currency;
    final total = split.estimate.total;
    final over = total - target;
    return [
      // Side by side where there is room, one under the other where not.
      Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
        Text(
                    over > 0.5
                        ? '${tr3('超出目标', 'Мақсаттан асты', 'Сверх цели', 'Over the target', ky: 'Максаттан ашты', uz: 'Maqsaddan oshdi')} ${costCash(over.round(), cur)}'
                        : '${tr3('离目标还剩', 'Мақсатқа дейін қалды', 'До цели осталось', 'Left under the target', ky: 'Максатка чейин калды', uz: 'Maqsadgacha qoldi')} ${costCash((-over).round(), cur)}',
                    key: const ValueKey('cost-target-state'),
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: over > 0.5 ? t.warn : t.ok)),
        TextButton(
            key: const ValueKey('cost-target-edit'),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: editCostTarget,
            child: Text(
                '${tr3('目标', 'Мақсат', 'Цель', 'Target', ky: 'Максат', uz: 'Maqsad')} ${costCash(target, cur)}')),
      ]),
      ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
              value: (total / target).clamp(0.0, 1.0),
              minHeight: 4,
              color: over > 0.5 ? t.warn : t.ok,
              backgroundColor: t.line)),
    ];
  }

  /// The choices that together bring the house inside the target, as one
  /// tap; or, when no set of them does, how far the materials can take it.
  List<Widget> costCombinationRows(double over, Currency cur, Tokens t) {
    final combo =
        bestCombination(costChoiceList(), over, doc: history.present,
            together: (set) {
      var doc = history.present;
      for (final c in set) {
        doc = withChoice(doc, c.group, c.value);
      }
      return houseEstimate(doc, currency: cur, book: priceBook).total -
          estimate.total;
    });
    if (combo == null) return const [];
    final muted = TextStyle(color: t.muted, fontSize: 13);
    if (!combo.reaches) {
      return [
        Text(
            tr3('材料全换成最省的，最多省 {a}，离目标还差 {b}：要再省，得改房子的大小。',
                    'Материалдарды түгел ауыстырса да ең көбі {a} үнемделеді, мақсатқа {b} жетпейді: үйдің өлшемін өзгерту керек.',
                    'Даже при замене всех материалов экономия не больше {a}, до цели не хватает {b}: нужно менять размер дома.',
                    'Changing every material saves {a} at most, {b} short of the target: to save more, change the size of the house.',
                    ky: 'Бардык материалдарды алмаштырса да эң көбү {a} үнөмдөлөт, максатка {b} жетпейт: үйдүн өлчөмүн өзгөртүү керек.',
                    uz: 'Barcha materiallar almashtirilsa ham koʻpi bilan {a} tejaladi, maqsadga {b} yetmaydi: uy oʻlchamini oʻzgartirish kerak.')
                .replaceAll('{a}', costCash((-combo.delta).round(), cur))
                .replaceAll(
                    '{b}', costCash((over + combo.delta).round(), cur)),
            key: const ValueKey('cost-combo-short'),
            style: muted)
      ];
    }
    // One change that does it is already a line above.
    if (combo.changes.length < 2) return const [];
    return [
      const SizedBox(height: 4),
      FilledButton.tonal(
          key: const ValueKey('cost-combo-apply'),
          onPressed: () {
            beginUndoGroup();
            for (final c in combo.changes) {
              applyChoice(c);
            }
            endUndoGroup();
          },
          child: Text(
              tr3('一起换这 {n} 处，进目标（共省 {a}）', 'Осы {n} жерді бірге ауыстыру (барлығы {a} үнем)',
                      'Заменить эти {n} вместе и уложиться (экономия {a})',
                      'Change these {n} together to fit the target (saves {a})',
                      ky: 'Ушул {n} жерди чогуу алмаштыруу (жалпы {a} үнөм)',
                      uz: 'Shu {n} joyni birga almashtirish (jami {a} tejam)')
                  .replaceAll('{n}', '${combo.changes.length}')
                  .replaceAll('{a}', costCash((-combo.delta).round(), cur)))),
      Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 4),
          child: Text(
              [
                for (final c in combo.changes)
                  '${costGroupName(c.group)}: ${costChoiceName(c)}'
              ].join(' · '),
              style: muted)),
      if (combo.cautioned)
        for (final c in combo.changes)
          ...costCautionRows(c.group, c.value, t, name: costChoiceName(c)),
    ];
  }

  // -------------------------------------------------------------- funds

  Future<void> editCostFunds() async {
    final e = estimate;
    final now = history.present.extras.cost.funds;
    final text = await promptText(context,
        title: tr3('现在手头有多少钱可以盖房？', 'Қазір үйге қанша ақшаңыз бар?',
            'Сколько денег на дом есть сейчас?',
            'How much money do you have for the house now?',
            ky: 'Азыр үйгө канча акчаңыз бар?',
            uz: 'Hozir uy uchun qancha pulingiz bor?'),
        initial: '${now ?? ''}',
        cancel: _cancel,
        ok: _ok,
        number: true,
        reads: parseAmount,
        suffix: currencySymbol(e.currency));
    if (text == null) return;
    final v = parseAmount(text);
    if (text.trim().isEmpty) {
      costHeld.value = null;
      action('SetCost', {'funds': null});
    } else if (v != null && v > 0) {
      costHeld.value = null;
      action('SetCost', {'funds': v.round()});
    }
  }

  /// Corrects what was written down as paid for [step] before the book;
  /// empty takes the record away.
  Future<void> editCostPaid(BuildStep step) async {
    final e = estimate;
    final now = writtenAsPaid(history.present.extras)[step.stage] ?? 0;
    final name = costStageName(step.stage);
    final text = await promptText(context,
        title:
            '$name · ${tr3('这一阶段到现在一共付了多少？留空清除记录', 'Осы кезеңге барлығы қанша төленді? Бос — жазбаны өшіру', 'Сколько всего заплачено за этап? Пусто: убрать запись', 'How much has been paid for this stage in all? Empty takes the record away', ky: 'Бул этапка баары канча төлөндү? Бош — жазууну өчүрүү', uz: 'Bu bosqichga jami qancha toʻlandi? Boʻsh — yozuvni oʻchirish')}',
        initial: '$now',
        cancel: _cancel,
        ok: _ok,
        number: true,
        reads: parseAmount,
        suffix: currencySymbol(e.currency));
    if (text == null) return;
    final v = parseAmount(text);
    if (text.trim().isEmpty) {
      action('SetCost', {'paidStage': step.stage, 'paid': null});
    } else if (v != null && v > 0) {
      action('SetCost', {'paidStage': step.stage, 'paid': v.round()});
    }
  }

  /// What was paid for the stage shown and for the house so far, against
  /// what they are estimated at.
  List<Widget> costPaidRows(
      List<BuildStep> steps, BuildStep step, Currency cur, Tokens t) {
    final paid = paidSoFar;
    final here = paid[step.stage] ?? 0;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    final compact = TextButton.styleFrom(visualDensity: VisualDensity.compact);
    final spent = spentSoFar(steps, paid);
    return [
      Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            Text(
                here == 0
                    ? tr3('这一阶段还没记付款', 'Бұл кезеңге төлем жазылмаған',
                        'За этот этап оплат не записано',
                        'Nothing written down as paid for this stage',
                        ky: 'Бул этапка төлөм жазылган эмес',
                        uz: 'Bu bosqichga toʻlov yozilmagan')
                    : '${tr3('这一阶段已付', 'Бұл кезеңге төленді', 'За этап заплачено', 'Paid for this stage', ky: 'Бул этапка төлөндү', uz: 'Bu bosqichga toʻlandi')} ${costCash(here, cur)}',
                key: const ValueKey('cost-paid-here'),
                style: here > step.amount + 0.5
                    ? muted.copyWith(color: t.warn)
                    : muted),
            TextButton(
                key: const ValueKey('cost-paid-add'),
                style: compact,
                onPressed: () => recordMoney(stage: step.stage),
                child: Text(tr3('记一笔付款', 'Төлем жазу', 'Записать оплату',
                    'Write down a payment',
                    ky: 'Төлөм жазуу', uz: 'Toʻlov yozish'))),
            // Written down before there was a book.
            if ((writtenAsPaid(history.present.extras)[step.stage] ?? 0) > 0)
              TextButton(
                  key: const ValueKey('cost-paid-edit'),
                  style: compact,
                  onPressed: () => editCostPaid(step),
                  child: Text(tr3('改', 'Түзету', 'Исправить', 'Correct',
                      ky: 'Оңдоо', uz: 'Tuzatish'))),
          ]),
      if (spent.paid > 0)
        Text(
            '${tr3('已付合计 {a}，余下估计还要 {b}', 'Барлығы төленді {a}, қалғанына шамамен {b} керек', 'Всего заплачено {a}, на остальное нужно около {b}', 'Paid in all {a}; the rest is estimated to want {b}', ky: 'Баары төлөндү {a}, калганына болжол менен {b} керек', uz: 'Jami toʻlandi {a}, qolganiga taxminan {b} kerak').replaceAll('{a}', costCash(spent.paid.round(), cur)).replaceAll('{b}', costCash(spent.left.round(), cur))}${spent.over < 0.5 ? '' : ' · ${tr3('有阶段超出估算 {c}', 'кезеңдер сметадан {c} асты', 'этапы вышли за смету на {c}', 'stages ran over their estimate by {c}', ky: 'этаптар сметадан {c} ашты', uz: 'bosqichlar smetadan {c} oshdi').replaceAll('{c}', costCash(spent.over.round(), cur))}'}',
            key: const ValueKey('cost-paid-total'),
            style: spent.over < 0.5 ? muted : muted.copyWith(color: t.warn)),
      factRow(siteTitle, '',
          key: const Key('open-site'), onTap: () => openCostPage('site')),
    ];
  }

  /// How far the money in hand builds the house, over the list of stages.
  List<Widget> costFundsRows(List<BuildStep> steps, Currency cur, Tokens t) {
    final funds = history.present.extras.cost.funds;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    if (funds == null) {
      return [
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
                key: const ValueKey('cost-funds-edit'),
                style:
                    TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: editCostFunds,
                child: Text(tr3('填手头的钱，看能盖到哪一步', 'Қолдағы ақшаны жазып, қай кезеңге жететінін көру',
                    'Указать деньги на руках и увидеть, до какого этапа хватит',
                    'Say what money you have, and see how far it builds',
                    ky: 'Колдогу акчаны жазып, кайсы этапка жетерин көрүү',
                    uz: 'Qoʻldagi pulni yozib, qaysi bosqichgacha yetishini koʻrish'))))
      ];
    }
    // Against what is still to pay: money in hand does not pay again
    // for what was paid.
    final (last, short) = fundedStep(
        stepsLeft(steps, paidSoFar), funds);
    final String state;
    if (last == steps.length - 1) {
      state = tr3('够把整栋房子盖完', 'Үйді түгел салуға жетеді',
          'Хватает на весь дом', 'Enough to build the whole house',
          ky: 'Үйдү толук курууга жетет', uz: 'Uyni toʻliq qurishga yetadi');
    } else if (last < 0) {
      state = tr3('第一步“{s}”还差 {a}', 'Бірінші кезең «{s}» үшін {a} жетпейді',
              'На первый этап «{s}» не хватает {a}',
              'The first stage, {s}, is {a} short',
              ky: 'Биринчи этап «{s}» үчүн {a} жетпейт',
              uz: 'Birinchi bosqich «{s}» uchun {a} yetmaydi')
          .replaceAll('{s}', costStageName(steps.first.stage))
          .replaceAll('{a}', costCash(short.round(), cur));
    } else {
      state = tr3('够盖到“{s}”；下一步“{n}”还差 {a}', '«{s}» кезеңіне дейін жетеді; келесі «{n}» үшін {a} жетпейді',
              'Хватает до этапа «{s}»; на следующий, «{n}», не хватает {a}',
              'Enough to build through {s}; the next stage, {n}, is {a} short',
              ky: '«{s}» этабына чейин жетет; кийинки «{n}» үчүн {a} жетпейт',
              uz: '«{s}» bosqichigacha yetadi; keyingi «{n}» uchun {a} yetmaydi')
          .replaceAll('{s}', costStageName(steps[last].stage))
          .replaceAll('{n}', costStageName(steps[last + 1].stage))
          .replaceAll('{a}', costCash(short.round(), cur));
    }
    return [
      Text(state,
          key: const ValueKey('cost-funds-state'),
          style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
              color: last == steps.length - 1 ? t.ok : t.warn)),
      Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
              key: const ValueKey('cost-funds-edit'),
              style:
                  TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: editCostFunds,
              child: Text(
                  '${tr3('手头', 'Қолда', 'На руках', 'In hand', ky: 'Колдо', uz: 'Qoʻlda')} ${costCash(funds, cur)}'))),
      Text(
          paidSoFar.isEmpty
              ? tr3('按估价算。付过的钱记在各阶段里，就不会再算一遍。',
                  'Смета бойынша. Төленгенді кезеңдерге жазсаңыз, ол қайта есептелмейді.',
                  'По смете. Запишите оплаченное по этапам, и оно не будет считаться снова.',
                  'By the estimate. Write down what you paid by stage and it is not counted again.',
                  ky: 'Смета боюнча. Төлөнгөндү этаптарга жазсаңыз, ал кайра эсептелбейт.',
                  uz: 'Smeta boʻyicha. Toʻlanganini bosqichlarga yozsangiz, u qayta hisoblanmaydi.')
              : tr3('按估价算，已经记下的付款不再算一遍。',
                  'Смета бойынша; жазылған төлемдер қайта есептелмейді.',
                  'По смете; записанные оплаты не считаются снова.',
                  'By the estimate; the payments written down are not counted again.',
                  ky: 'Смета боюнча; жазылган төлөмдөр кайра эсептелбейт.',
                  uz: 'Smeta boʻyicha; yozilgan toʻlovlar qayta hisoblanmaydi.'),
          style: muted),
    ];
  }

  // ---------------------------------------------------------- shopping

  /// The products bought for the stage of [step], with what is still to
  /// buy of each.
  List<WallMaterial> stageShopping(CostBreakdown split, BuildStep step) => [
        for (final k in stageCosts[step.stage] ?? const <String>[])
          ...?split.stages[k]
      ];

  String stageShoppingText(CostBreakdown split, BuildStep step) {
    final cur = split.estimate.currency;
    final list = stageShopping(split, step);
    var sum = 0.0;
    final lines = <String>[];
    for (final m in list) {
      final share = split.buyShare(m.key);
      if (share <= 0) continue;
      sum += m.amount * share;
      lines.add(
          '- ${costMaterialName(m.key)}${m.detail.isEmpty ? '' : ' ${m.detail}'}: ${costQty(m.quantity * share, m.unit)}${m.price == null ? '' : ' ≈ ${costCash((m.amount * share).round(), cur)}'}');
    }
    return [
      '${history.present.meta.name.trim()} · ${costStageName(step.stage)} · ${tr3('采购清单', 'сатып алу тізімі', 'список закупки', 'shopping list', ky: 'сатып алуу тизмеси', uz: 'xarid roʻyxati')}',
      ...lines,
      '${tr3('材料合计约', 'Материалдар шамамен', 'Материалы примерно', 'Materials, about', ky: 'Материалдар болжол менен', uz: 'Materiallar taxminan')} ${costCash(sum.round(), cur)}',
    ].join('\n');
  }

  /// What to buy for the stage shown, the dearest first.
  List<Widget> costShoppingRows(CostBreakdown split, BuildStep step, Tokens t) {
    final cur = split.estimate.currency;
    final list = stageShopping(split, step);
    if (list.isEmpty) return const [];
    final muted = TextStyle(color: t.muted, fontSize: 13);
    const figures = [FontFeature.tabularFigures()];
    const most = 8;
    return [
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
            child: Text(
                '${costStageName(step.stage)} · ${tr3('这一步要买的', 'осы кезеңге сатып алатындар', 'что купить на этот этап', 'what to buy for this stage', ky: 'бул этапка сатып алынуучулар', uz: 'shu bosqich uchun xaridlar')}',
                style: muted)),
        TextButton(
            key: const ValueKey('cost-shopping-share'),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () async {
              final text = stageShoppingText(split, step);
              if (kIsWeb) {
                await Clipboard.setData(ClipboardData(text: text));
              } else {
                await SharePlus.instance.share(ShareParams(text: text));
              }
            },
            child: Text(tr3('发清单', 'Тізімді жіберу', 'Отправить список',
                'Send the list',
                ky: 'Тизмени жөнөтүү', uz: 'Roʻyxatni yuborish'))),
      ]),
      for (final m in list.take(most))
        Padding(
            key: ValueKey('cost-shopping-${m.key}-${m.detail}'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(
                  child: Text(
                      '${costMaterialName(m.key)}${m.detail.isEmpty ? '' : ' ${m.detail}'}')),
              Text(
                  split.buyShare(m.key) <= 0
                      ? tr3('已有', 'бар', 'есть', 'have it',
                          ky: 'бар', uz: 'bor')
                      : costQty(m.quantity * split.buyShare(m.key), m.unit),
                  style: muted),
              const SizedBox(width: 10),
              SizedBox(
                  width: 104,
                  child: Text(
                      m.price == null
                          ? awaitingQuoteLabel
                          : costCash(
                              (m.amount * split.buyShare(m.key)).round(), cur),
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontFeatures: figures))),
            ])),
      if (list.length > most)
        Text(
            tr3('还有 {n} 项，在发出的清单里', 'тағы {n} жол жіберілетін тізімде',
                    'ещё {n} поз. в отправляемом списке',
                    '{n} more, in the list you send',
                    ky: 'дагы {n} сап жөнөтүлүүчү тизмеде',
                    uz: 'yana {n} qator yuboriladigan roʻyxatda')
                .replaceAll('{n}', '${list.length - most}'),
            style: muted),
    ];
  }

  /// Where the house can be made cheaper, shown while it is over the
  /// target.
  List<Widget> costIdeaRows(CostBreakdown split, Tokens t) {
    final target = history.present.extras.cost.target;
    if (target == null) return const [];
    final cur = split.estimate.currency;
    final over = split.estimate.total - target;
    if (over <= 0.5) return const [];
    final ideas = savingIdeas(costChoiceList(), doc: history.present);
    final muted = TextStyle(color: t.muted, fontSize: 13);
    return [
      if (ideas.isNotEmpty) ...[
        Text(
            tr3('能省钱的地方', 'Үнемдеуге болатын жерлер', 'Где можно сэкономить', 'Where money can be saved', ky: 'Үнөмдөөгө боло турган жерлер', uz: 'Tejash mumkin boʻlgan joylar'),
            style: muted),
        for (final c in ideas) ...[
          InkWell(
              key: ValueKey('cost-idea-${c.group}'),
              onTap: () => applyChoice(c),
              child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    Container(
                        width: 10,
                        height: 10,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                            color: costColor(c.part),
                            borderRadius: BorderRadius.circular(3))),
                    Expanded(
                        child: Text(
                            '${costGroupName(c.group)}: ${costChoiceName(c)}')),
                    Text(costSigned(c.delta, cur),
                        style: TextStyle(
                            color: t.ok,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [
                              FontFeature.tabularFigures()
                            ])),
                    const SizedBox(width: 6),
                    Icon(YIcons.swap, size: 18, color: t.muted),
                  ]))),
          ...costCautionRows(c.group, c.value, t),
        ],
        ...costCombinationRows(over, cur, t),
        Text(
            tr3('提醒按常用数值粗算，不是结构和热工计算；动工前请施工方确认。',
                'Ескертулер әдеттегі мәндермен шамаланған, есеп емес; бастар алдында құрылысшыдан нақтылаңыз.',
                'Предупреждения оценены по типовым значениям, это не расчёт; перед стройкой уточните у строителя.',
                'The cautions are rough, from the usual figures, not a calculation; check with your builder before building.',
                ky: 'Эскертүүлөр адаттагы маанилер менен болжолдонгон, эсеп эмес; курулуш алдында куруучудан тактаңыз.',
                uz: 'Ogohlantirishlar odatdagi qiymatlar boʻyicha taxminiy, hisob emas; qurilishdan oldin quruvchidan aniqlang.'),
            key: const ValueKey('cost-idea-caution'),
            style: muted),
      ] else
        Text(
            tr3('材料已经是最省的：要再省，得改房子的大小。', 'Материалдар ең арзаны: одан әрі үнемдеу үшін үйдің өлшемін өзгертіңіз.', 'Материалы уже самые недорогие: дальше экономит только размер дома.', 'The materials are already the cheapest: to save more, change the size of the house.', ky: 'Материалдар эң арзаны: дагы үнөмдөө үчүн үйдүн өлчөмүн өзгөртүңүз.', uz: 'Materiallar eng arzoni: yana tejash uchun uy oʻlchamini oʻzgartiring.'),
            style: muted),
    ];
  }

  // -------------------------------------------------------------- plans

  String get costPlansKey => 'cost_plans_${widget.entry.id}';

  Future<void> loadCostPlans() async {
    final prefs = await SharedPreferences.getInstance();
    final plans = <SavedPlan>[];
    try {
      final raw = jsonDecode(prefs.getString(costPlansKey) ?? '[]');
      if (raw is List) {
        for (final v in raw) {
          final p = SavedPlan.fromJson(v);
          if (p != null) plans.add(p);
        }
      }
    } on FormatException {
      // A list that cannot be read is an empty one.
    }
    if (mounted) update(() => costPlans = plans);
  }

  /// Keeps [plans] on the device; the list on screen goes back to what
  /// it was, with a word of why, when they could not be written.
  Future<void> storeCostPlans(List<SavedPlan> plans) async {
    final before = costPlans;
    update(() => costPlans = plans);
    var kept = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      kept = await prefs.setString(
          costPlansKey, jsonEncode([for (final s in plans) s.toJson()]));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'cost_plans.store');
      kept = false;
    }
    if (kept || !mounted) return;
    update(() => costPlans = before);
    showToast(context, tr3('方案没有存下来，请再试一次', 'Нұсқа сақталмады, қайталап көріңіз',
            'Вариант не сохранён, попробуйте ещё раз',
            "The plan wasn't kept; try again",
            ky: 'Вариант сакталган жок, кайра аракет кылыңыз',
            uz: 'Variant saqlanmadi, qaytadan urinib koʻring'));
  }

  Future<void> saveCostPlan(CostBreakdown split) async {
    final plans = costPlans ?? const <SavedPlan>[];
    final word =
        tr3('方案', 'Нұсқа', 'Вариант', 'Plan', ky: 'Вариант', uz: 'Variant');
    var n = plans.length + 1;
    while (plans.any((p) => p.name == '$word $n')) {
      n++;
    }
    final name = await promptText(context,
        title: tr3('把现在的房子和总价存成方案', 'Қазіргі үй мен бағаны нұсқа етіп сақтау',
            'Сохранить нынешний дом и итог как вариант',
            'Keep the house as it is now, and the total, as a plan',
            ky: 'Азыркы үйдү жана жыйынтыкты вариант катары сактоо',
            uz: 'Hozirgi uy va jamini variant sifatida saqlash'),
        initial: '$word $n',
        cancel: _cancel,
        ok: _ok);
    final trimmed = name?.trim() ?? '';
    if (trimmed.isEmpty) return;
    await storeCostPlans([
      ...plans.where((p) => p.name != trimmed),
      SavedPlan.of(trimmed, history.present, split,
          design: encodeHouse(history.present))
    ]);
  }

  void restoreCostPlan(SavedPlan plan) {
    final design = plan.design;
    if (design != null) {
      // The whole house of then, as one step that can be undone.
      final was = loadHouse(utf8.encode(design)).document;
      if (was != null) {
        replaceDesign(SavedPlan.restored(was, history.present));
        update(() => costPlanOpen = null);
        showToast(context, tr3('已回到“{n}”的房子，可以撤销', '«{n}» үйіне оралдық, қайтаруға болады',
                    'Дом возвращён к «{n}»; это можно отменить',
                    'The house is back to "{n}"; this can be undone',
                    ky: 'Үй «{n}» вариантына кайтты; артка кайтарса болот',
                    uz: 'Uy «{n}» variantiga qaytdi; bekor qilish mumkin')
                .replaceAll('{n}', plan.name));
        return;
      }
    }
    final commands = plan.commandsFor(history.present);
    if (commands.isEmpty) return;
    beginUndoGroup();
    for (final (kind, args) in commands) {
      action(kind, args);
    }
    endUndoGroup();
    update(() => costPlanOpen = null);
  }

  /// [p] as its house comes to at today's prices, which is what it is
  /// set against the house now with; [p] itself when it kept no house
  /// or is in other money.
  SavedPlan costPlanToday(SavedPlan p) {
    final design = p.design;
    final e = estimate;
    if (design == null || !p.comparable(e)) return p;
    final doc = history.present;
    final kept = costPlanNow[p.name];
    if (kept != null &&
        identical(kept.$1, doc) &&
        identical(kept.$2, priceBook) &&
        identical(kept.$3, p)) {
      return kept.$4;
    }
    final was = loadHouse(utf8.encode(design)).document;
    final out = was == null
        ? p
        : p.repriced(was, doc,
            currency: e.currency, book: priceBook, keepQuotes: e.quotesInUse);
    costPlanNow[p.name] = (doc, priceBook, p, out);
    return out;
  }

  String costChoiceValueName(String group, String value) {
    for (final Enum v in switch (group) {
      'outerUnit' || 'innerUnit' => MasonryUnit.values,
      'facade' => FacadeFinish.values,
      _ => RoofCovering.values,
    }) {
      if (v.name == value) {
        return costChoiceName(CostChoice(
            group: group, value: v, current: false, houseTotal: 0, delta: 0));
      }
    }
    return value;
  }

  /// The plans kept, each against the house as it is now.
  List<Widget> costPlanRows(CostBreakdown split, Tokens t) {
    final plans = costPlans ?? const <SavedPlan>[];
    if (plans.isEmpty) return const [];
    final cur = split.estimate.currency;
    final total = split.estimate.total;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    const figures = [FontFeature.tabularFigures()];
    final rows = <Widget>[
      const SizedBox(height: 8),
      Text(
          tr3('存下的方案，和现在比', 'Сақталған нұсқалар, қазіргімен салыстыру',
              'Сохранённые варианты против текущего',
              'Plans kept, against the house now',
              ky: 'Сакталган варианттар, азыркы менен салыштыруу',
              uz: 'Saqlangan variantlar, hozirgisi bilan'),
          style: muted),
    ];
    for (final saved in plans) {
      final p = costPlanToday(saved);
      final open = costPlanOpen == p.name;
      final delta = p.total - total;
      // A plan in other money is shown in its own and not compared.
      final same = p.comparable(split.estimate);
      final pcur = p.currency ?? cur;
      rows.add(InkWell(
          key: ValueKey('cost-plan-${p.name}'),
          onTap: () => update(() => costPlanOpen = open ? null : p.name),
          child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                Expanded(
                    child: Text('${p.name} ${open ? '▾' : '▸'}',
                        style: const TextStyle(fontWeight: FontWeight.w600))),
                Text(costCash(p.total.round(), pcur),
                    style: const TextStyle(fontFeatures: figures)),
                const SizedBox(width: 10),
                SizedBox(
                    width: 96,
                    child: Text(
                        !same
                            ? tr3('币种不同', 'валюта басқа', 'другая валюта',
                                'other currency',
                                ky: 'валюта башка', uz: 'boshqa valyuta')
                            : delta.abs() < 0.5
                                ? tr3('一样', 'бірдей', 'столько же', 'the same',
                                    ky: 'бирдей', uz: 'bir xil')
                                : costSigned(delta, cur),
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            color: !same || delta.abs() < 0.5
                                ? t.muted
                                : delta < 0
                                    ? t.ok
                                    : t.warn,
                            fontFeatures: figures))),
              ]))));
      if (!open) continue;
      final doc = history.present;
      if ((p.total - saved.total).abs() >= 0.5) {
        rows.add(Padding(
            key: const ValueKey('cost-plan-repriced'),
            padding: const EdgeInsets.only(left: 12, bottom: 2),
            child: Text(
                tr3('存的时候是 {a}，价格变了：这里按今天的价格算。',
                        'Сақталғанда {a} болған, бағалар өзгерді: мұнда бүгінгі бағамен есептелген.',
                        'При сохранении было {a}, цены изменились: здесь посчитано по сегодняшним.',
                        "It came to {a} when kept and prices have changed since: here it is at today's prices.",
                        ky: 'Сакталганда {a} болгон, баалар өзгөрдү: бул жерде бүгүнкү баа менен эсептелген.',
                        uz: 'Saqlanganda {a} edi, narxlar oʻzgardi: bu yerda bugungi narxda hisoblangan.')
                    .replaceAll('{a}', costCash(saved.total.round(), cur)),
                style: muted)));
      }
      if (p.resized(split.estimate)) {
        rows.add(Padding(
            key: const ValueKey('cost-plan-resized'),
            padding: const EdgeInsets.only(left: 12, bottom: 2),
            child: Text(
                (p.design != null
                        ? tr3('存方案时房子是 {a}，之后改过大小。回到这个方案会把房型也换回去。', 'Нұсқа сақталғанда үй {a} болған, кейін өлшемі өзгерді. Нұсқаға оралсаңыз, жоспар да қайтады.', 'При сохранении дом был {a}, потом размер менялся. Возврат к варианту вернёт и планировку.', 'The house was {a} when this was kept and has changed size since. Going back to the plan brings its layout back too.', ky: 'Сакталганда үй {a} болгон, кийин өлчөмү өзгөргөн. Вариантка кайтсаңыз, план да кайтат.', uz: 'Saqlanganda uy {a} edi, keyin oʻlchami oʻzgargan. Variantga qaytsangiz, reja ham qaytadi.')
                        : tr3('存方案时房子是 {a}，之后改过大小。这个旧方案只记了材料，没记房型。', 'Нұсқа сақталғанда үй {a} болған, кейін өлшемі өзгерді. Бұл ескі нұсқа тек материалдарды сақтаған.', 'При сохранении дом был {a}, потом размер менялся. Этот старый вариант хранит только материалы, не планировку.', 'The house was {a} when this was kept and has changed size since. This older plan kept the materials only, not the layout.', ky: 'Сакталганда үй {a} болгон, кийин өлчөмү өзгөргөн. Бул эски вариант материалдарды гана сактаган.', uz: 'Saqlanganda uy {a} edi, keyin oʻlchami oʻzgargan. Bu eski variant faqat materiallarni saqlagan.'))
                    .replaceAll('{a}',
                        '${dec(p.area!.toStringAsFixed(1))} ${unitName('m2')}'),
                style: TextStyle(color: t.warn, fontSize: 13))));
      }
      for (final g in choiceGroups.keys) {
        final was = p.choices[g];
        final now = choiceNow(doc, g).name;
        if (was == null || was == now) continue;
        rows.add(Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 2),
            child: Text(
                '${costGroupName(g)}: ${costChoiceValueName(g, was)} → ${costChoiceValueName(g, now)}',
                style: muted)));
      }
      for (final part in same ? costParts : const <String>[]) {
        final was = p.parts[part] ?? 0;
        final now = split.of(part)?.budget ?? 0;
        if ((was - now).abs() < 0.5) continue;
        rows.add(Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(children: [
              Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                      color: costColor(part),
                      borderRadius: BorderRadius.circular(2))),
              Expanded(child: Text(costPartName(part), style: muted)),
              Text(costSigned(was - now, cur),
                  style: muted.copyWith(fontFeatures: figures)),
            ])));
      }
      final changes = p.commandsFor(doc);
      rows.add(Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Wrap(spacing: 4, children: [
            if (p.design != null)
              TextButton(
                  key: const ValueKey('cost-plan-compare'),
                  onPressed: () => openCostPage('compare:${p.name}'),
                  child: Text(tr3('逐项对比', 'Жолма-жол салыстыру',
                      'Сравнить по строкам', 'Compare line by line',
                      ky: 'Сапма-сап салыштыруу',
                      uz: 'Qatorma-qator solishtirish'))),
            if (p.design != null)
              TextButton(
                  key: const ValueKey('cost-plan-restore'),
                  onPressed: () => restoreCostPlan(p),
                  child: Text(tr3('回到这个方案的房子', 'Осы нұсқаның үйіне оралу',
                      'Вернуть дом этого варианта',
                      "Go back to this plan's house",
                      ky: 'Ушул варианттын үйүнө кайтуу',
                      uz: 'Shu variantning uyiga qaytish')))
            else if (changes.isNotEmpty)
              TextButton(
                  key: const ValueKey('cost-plan-restore'),
                  onPressed: () => restoreCostPlan(p),
                  child: Text(tr3('换回这个方案的材料', 'Осы нұсқаның материалдарына оралу',
                      'Вернуть материалы этого варианта',
                      "Go back to this plan's materials",
                      ky: 'Ушул варианттын материалдарына кайтуу',
                      uz: 'Shu variant materiallariga qaytish'))),
            TextButton(
                key: const ValueKey('cost-plan-delete'),
                onPressed: () => storeCostPlans(
                    [...plans.where((x) => x.name != p.name)]),
                child: Text(deleteText)),
          ])));
    }
    return rows;
  }

  // ----------------------------------------------------------- building

  /// The house built stage by stage: a slider through the stages, and
  /// what the house is estimated to have cost by the end of the one shown.
  List<Widget> costStageRows(CostBreakdown split, Tokens t) {
    final steps = buildSteps(split.estimate);
    final i = (costStage ?? 0).clamp(0, steps.length - 1);
    final step = steps[i];
    final cur = split.estimate.currency;
    final total = split.estimate.total;
    final muted = TextStyle(color: t.muted, fontSize: 13);
    const figures = [FontFeature.tabularFigures()];
    final paid = paidSoFar;
    return [
      Row(children: [
        Expanded(
            child: Text(
                '${i + 1}/${steps.length} · ${costStageName(step.stage)}',
                key: const ValueKey('cost-stage-name'),
                style: const TextStyle(
                    fontWeight: FontWeight.w600, fontSize: 16))),
        TextButton(
            key: const ValueKey('cost-stage-close'),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () => update(() => costStage = null),
            child: Text(tr3('完成', 'Дайын', 'Готово', 'Done',
                ky: 'Даяр', uz: 'Tayyor'))),
      ]),
      Slider(
          key: const ValueKey('cost-stage-slider'),
          value: i.toDouble(),
          max: (steps.length - 1).toDouble(),
          divisions: steps.length - 1,
          onChanged: (v) => update(() => costStage = v.round())),
      Row(children: [
        Expanded(
            child: Text(
                tr3('到这一步预计累计花费', 'Осы кезеңнің соңына дейінгі болжамды шығын',
                    'Расчётные затраты к концу этапа',
                    'Estimated cost by the end of this stage',
                    ky: 'Ушул этаптын аягына чейинки болжолдуу чыгым',
                    uz: 'Shu bosqich oxirigacha taxminiy xarajat'),
                style: muted)),
        Text(costCash(step.due.round(), cur),
            key: const ValueKey('cost-stage-paid'),
            style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 18,
                fontFeatures: figures)),
      ]),
      Text(
          '${tr3('占总额 {p}%', 'жалпының {p}%', '{p}% от итога', '{p}% of the total', ky: 'жалпынын {p}%', uz: 'jamining {p}%').replaceAll('{p}', '${total <= 0 ? 0 : (step.due / total * 100).round()}')} · ${tr3('这一阶段', 'осы кезең', 'этот этап', 'this stage', ky: 'бул этап', uz: 'shu bosqich')} ${costCash(step.amount.round(), cur)}',
          style: muted),
      ...costPaidRows(steps, step, cur, t),
      ...costFundsRows(steps, cur, t),
      const SizedBox(height: 6),
      for (var k = 0; k < steps.length; k++)
        InkWell(
            key: ValueKey('cost-stage-${steps[k].stage}'),
            onTap: () => update(() => costStage = k),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  Icon(k <= i ? YIcons.checkCircle : YIcons.radioOff,
                      size: 16, color: k <= i ? t.ok : t.muted),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text(costStageName(steps[k].stage),
                          style: TextStyle(
                              fontWeight:
                                  k == i ? FontWeight.w600 : FontWeight.w400,
                              color: k <= i ? null : t.muted))),
                  Text(
                      paid[steps[k].stage] == null
                          ? costCash(steps[k].amount.round(), cur)
                          : '${costCash(paid[steps[k].stage]!, cur)} / ${groupDigits(steps[k].amount.round())}',
                      style: TextStyle(
                          color: (paid[steps[k].stage] ?? 0) >
                                  steps[k].amount + 0.5
                              ? t.warn
                              : k <= i
                                  ? null
                                  : t.muted,
                          fontFeatures: figures)),
                ]))),
      ...costShoppingRows(split, step, t),
    ];
  }

  // ------------------------------------------------------------- owned

  /// Says how much of [m] the family has: all the house needs, or a
  /// quantity of it.
  Future<void> editOwned(WallMaterial m, double need) async {
    final now = history.present.extras.cost.ownedQty[m.key];
    final text = await promptText(context,
        title:
            '${costMaterialName(m.key)} · ${tr3('已经有多少？留空表示全部都有', 'Қаншасы бар? Бос қалдырсаңыз — бәрі бар', 'Сколько уже есть? Пусто: есть всё', 'How much do you have? Leave empty for all of it', ky: 'Канчасы бар? Бош калтырсаңыз — баары бар', uz: 'Qanchasi bor? Boʻsh qoldirsangiz — hammasi bor')} (${tr3('需要约', 'керегі шамамен', 'нужно около', 'needs about', ky: 'керектүүсү болжол менен', uz: 'kerak taxminan')} ${costQty(need, m.unit)})',
        initial: now == null ? '' : dec((now / 100).toString()),
        cancel: _cancel,
        ok: _ok,
        number: true,
        suffix: unitName(m.unit));
    if (text == null) return;
    final v = parseNumber(text);
    if (text.trim().isEmpty) {
      action('SetCost', {'ownedKey': m.key, 'owned': true});
    } else if (v != null && v > 0) {
      action('SetCost',
          {'ownedKey': m.key, 'owned': true, 'ownedQty': (v * 100).round()});
    }
  }

  /// The price of one of a part's products, as the estimate page's
  /// shopping list sets it.
  Future<void> editRowPrice(WallMaterial m, Currency currency) async {
    // One size with a price of its own is changed by itself.
    final id = m.detail.isEmpty ? m.key : '${m.key}/${m.detail}';
    final key = history.present.extras.cost.prices.containsKey(id)
        ? id
        : materialPriceKey(m.key);
    final unit = m.priceUnit ?? m.unit;
    final suffix = '${currencySymbol(currency)}/${unitName(unit)}';
    final text = await promptText(context,
        title:
            '${costMaterialName(m.key)} · ${tr3('整屋共用的材料单价，留空恢复示例价', 'Бүкіл үйге ортақ баға. Бос қалса, үлгі баға қолданылады', 'Цена материала для всего дома. Пусто — примерная цена', 'Material rate for the whole house. Leave empty to use the example rate', ky: 'Бүт үйгө бирдей баа. Бош калса, үлгү баа колдонулат', uz: 'Butun uy uchun material narxi. Namuna narxiga qaytish uchun boʻsh qoldiring')} ($suffix)',
        initial: '${m.price ?? ''}',
        cancel: _cancel,
        ok: _ok,
        number: true,
        reads: parseAmount,
        suffix: suffix);
    if (text == null) return;
    final v = parseAmount(text);
    if (text.trim().isEmpty) {
      action('SetCost', {'priceKey': key, 'price': null});
    } else if (v != null) {
      action('SetCost', {'priceKey': key, 'price': v.round()});
    }
  }

  // -------------------------------------------------------------- share

  /// The figures as text: the total, its range and each part.
  String costSummaryText(CostBreakdown split) {
    final e = split.estimate;
    final cur = e.currency;
    final name = history.present.meta.name.trim();
    return [
      if (name.isNotEmpty) name,
      '${tr3('预算总额', 'Смета барлығы', 'Итого по смете', 'Budget total', ky: 'Сметанын жыйындысы', uz: 'Smeta jami')}: ${costCash(e.total.round(), cur)}',
      costRangeText(split),
      '',
      for (final p in split.parts)
        '${costPartName(p.part)}: ${costCash(p.budget.round(), cur)}',
      if (e.contingency > 0)
        '${tr3('不可预见费', 'Күтпеген шығын', 'Непредвиденные', 'Contingency', ky: 'Күтүлбөгөн чыгым', uz: 'Kutilmagan xarajat')} ${e.contingencyPct}%: ${costCash(e.contingency.round(), cur)}',
    ].join('\n');
  }

  Future<void> shareCostSummary(CostBreakdown split) async {
    await shareSceneImage(
        text: costSummaryText(split),
        suffix:
            tr3('成本', 'Құны', 'Стоимость', 'Cost', ky: 'Наркы', uz: 'Narxi'));
  }

  /// What to send a builder or a supplier to get a price for [p]: its
  /// materials and how much of each.
  String costQuoteText(CostBreakdown split, PartCost p) {
    final name = history.present.meta.name.trim();
    final e = split.estimate;
    return [
      '${tr3('询价', 'Баға сұрау', 'Запрос цены', 'Request for a quote', ky: 'Баа суроо', uz: 'Narx soʻrovi')}: ${costPartName(p.part)}${name.isEmpty ? '' : ' · $name'}',
      '${tr3('建筑面积', 'Құрылыс ауданы', 'Площадь дома', 'Floor area', ky: 'Курулуш аянты', uz: 'Qurilish maydoni')}: ${dec(e.buildingArea.toStringAsFixed(1))} ${unitName('m2')}',
      '',
      tr3('需要的材料 (估算量)：', 'Керек материалдар (шамамен):',
          'Нужные материалы (примерно):', 'Materials needed (estimated):',
          ky: 'Керектүү материалдар (болжол менен):',
          uz: 'Kerakli materiallar (taxminan):'),
      for (final m in p.rows)
        if (m.quantity > 0 && split.buyShare(m.key) > 0)
          '- ${costMaterialName(m.key)}${m.detail.isEmpty ? '' : ' ${m.detail}'}: ${costQty(m.quantity * split.buyShare(m.key), m.unit)}',
      '',
      tr3('请分别报材料价和人工价，谢谢。', 'Материал мен жұмыс бағасын бөлек жазыңызшы, рақмет.',
          'Пожалуйста, укажите отдельно цену материалов и работы. Спасибо.',
          'Please quote the materials and the labour separately. Thank you.',
          ky: 'Материал менен иштин баасын өзүнчө жазыңызчы, рахмат.',
          uz: 'Material va ish narxini alohida yozing, rahmat.'),
    ].join('\n');
  }

  /// The request goes out with a picture of the part, as it shows.
  Future<void> shareCostQuote(CostBreakdown split, PartCost p) async {
    final text = costQuoteText(split, p);
    if (kIsWeb) {
      await Clipboard.setData(ClipboardData(text: text));
      return;
    }
    await shareSceneImage(text: text, suffix: costPartName(p.part));
  }

  /// The range the total stands in, the estimate's own ([CostEstimate.low]
  /// to [CostEstimate.high], as the budget tab shows it), and how many of
  /// its prices are only examples.
  String costRangeText(CostBreakdown split) {
    final e = split.estimate;
    final cur = e.currency;
    final examples = e.lines
        .where((l) => !l.custom && l.source == PriceSource.example)
        .length;
    // A few figures are all an estimate is good for.
    String round(double v) => fewFigures(v);

    // Each figure stays on one line: a narrow panel wraps between them,
    // never inside one ("₸ 16 104 144 – 27 / 492 848").
    String keep(String s) => s.replaceAll(' ', '\u00A0');
    return [
      '${tr3('大约', 'Шамамен', 'Примерно', 'About', ky: 'Болжол менен', uz: 'Taxminan')} ${keep('${currencySymbol(cur)} ${round(e.low)}')} – ${keep(round(e.high))}',
      if (examples > 0)
        '$examples ${tr3('项示例价', 'үлгі баға', 'примерных цен', 'example prices', ky: 'үлгү баа', uz: 'namuna narx')}',
    ].join(' · ');
  }

  // -------------------------------------------------------------- voice

  /// Opens the cost view on [part] (the whole house when null) and says
  /// what it comes to, for the assistant.
  Map<String, Object?> voiceCost(String? part) {
    final split = this.costParts();
    final e = split.estimate;
    final p = part == null ? null : split.of(part);
    if (phone) {
      if (tab != 'cost') showTab('cost');
      costLens = 'parts';
      costStep = null;
      openCost(p == null ? null : 'part:${p.part}');
    } else {
      if (tab != 'ext') showTab('ext');
      update(() {
        costView = true;
        budgetDetailsOpen = false;
        costStage = null;
        costPlanMode = false;
        costPreview = null;
        costMore = false;
        scenePicked = p == null ? null : PartSource(p.part);
      });
    }
    if (costHidden == null) loadCostHidden();
    if (costPlans == null) loadCostPlans();
    return {
      'currency': e.currency.name,
      'total': e.total.round(),
      if (part != null && p == null) 'part': 'none in this house',
      if (p != null) ...{
        'part': p.part,
        'amount': p.budget.round(),
        'labour': p.labour.round(),
        'materials_to_buy': split.toBuy(p).round(),
        'share_percent':
            e.total <= 0 ? 0 : (p.budget / e.total * 100).round(),
      } else
        'parts': {for (final x in split.parts) x.part: x.budget.round()},
      if (history.present.extras.cost.target != null)
        'target': history.present.extras.cost.target,
    };
  }

  /// Opens the cost view and says where the house could be built for
  /// less, for the assistant: the biggest saving first, each with what
  /// speaks against it and the command that makes the change.
  Map<String, Object?> voiceSavings() {
    final said = voiceCost(null);
    final doc = history.present;
    final target = doc.extras.cost.target;
    final total = said['total']! as int;
    return {
      'currency': said['currency'],
      'total': total,
      if (target != null && total > target) 'over_target': total - target,
      'ideas': [
        for (final c in savingIdeas(costChoiceList(), doc: doc))
          {
            'part': c.part,
            'now': choiceNow(doc, c.group).name,
            'instead': c.value.name,
            'saves': (-c.delta).round(),
            'cautions': [
              for (final k in choiceCautions(doc, c.group, c.value))
                switch (k.risk) {
                  ChoiceRisk.colder => {
                      'risk': k.risk.name,
                      'wall_u_now': (k.from * 100).round() / 100,
                      'wall_u_then': (k.to * 100).round() / 100,
                      'insulation_to_add_mm': k.extra,
                    },
                  _ => {'risk': k.risk.name},
                }
            ],
            // Runs through design.command; it can be undone.
            'command': {
              'kind': c.command.$1,
              'arguments': {c.group: c.value.name},
            },
          }
      ],
    };
  }

  /// Shows the house built as far as [funds] pays for (the money kept
  /// with the design when null) and says how far that is, for the
  /// assistant. Nothing is saved: the money is kept with SetCost.
  Map<String, Object?> voiceFunds(num? funds) {
    final said = voiceCost(null);
    final paid = paidSoFar;
    final all = buildSteps(estimate);
    // What is still to pay: the money in hand does not pay again for
    // what was paid.
    final steps = stepsLeft(all, paid);
    final spent = spentSoFar(all, paid);
    final have = funds ?? history.present.extras.cost.funds;
    final stages = [
      for (final s in all)
        {
          'stage': s.stage,
          'costs': s.amount.round(),
          'by_its_end': s.due.round(),
          if (paid[s.stage] != null) 'paid': paid[s.stage],
        }
    ];
    if (have == null || steps.isEmpty) {
      return {
        'currency': said['currency'],
        'total': said['total'],
        'funds': 'not told yet',
        'stages': stages,
      };
    }
    final (last, short) = fundedStep(steps, have);
    final written = {
      if (spent.paid > 0) ...{
        'paid_so_far': spent.paid.round(),
        'still_to_pay': spent.left.round(),
        if (spent.over >= 0.5) 'stages_ran_over_by': spent.over.round(),
      }
    };
    if (phone) {
      costStep = null;
      openCost(null);
      costHeld.value = have.round();
    } else {
      update(() {
        costStage = last < 0 ? 0 : last;
        costPlanMode = false;
        scenePicked = null;
      });
    }
    return {
      'currency': said['currency'],
      'total': said['total'],
      'funds': have.round(),
      ...written,
      'builds_through': last < 0 ? 'no stage in full' : steps[last].stage,
      if (last + 1 < steps.length) ...{
        'next_stage': steps[last + 1].stage,
        'next_stage_short_by': short.round(),
        'whole_house_short_by': (steps.last.due - have).round(),
      } else
        'left_over': (have - steps.last.due).round(),
      'stages': stages,
    };
  }
}
