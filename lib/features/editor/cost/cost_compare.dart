import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/plan_compare.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';

/// The house now against one of the plans kept, line by line, both at
/// today's prices. Looking changes nothing; taking the plan is one step
/// that can be undone.
extension CostComparePart on HouseEditorState {
  Widget comparePage(String name) {
    final t = Tokens.of(context);
    final plan = costPlans?.where((p) => p.name == name).firstOrNull;
    final design = plan?.design;
    final was = design == null ? null : loadHouse(utf8.encode(design)).document;
    if (plan == null || was == null) {
      return Center(
          child: Text(
              tr3(
                  '这个方案没存下房子，比不了',
                  'Бұл нұсқада үй сақталмаған',
                  'В этом варианте дом не сохранён',
                  'This plan kept no house to compare',
                  ky: 'Бул вариантта үй сакталган эмес',
                  uz: 'Bu variantda uy saqlanmagan'),
              style: TextStyle(color: t.muted)));
    }
    final now = estimate;
    final cur = now.currency;
    final kept = costCompared;
    final CostEstimate then;
    if (kept != null &&
        identical(kept.$1, plan) &&
        identical(kept.$2, history.present) &&
        identical(kept.$3, priceBook)) {
      then = kept.$4;
    } else {
      final doc = SavedPlan.restored(was, history.present);
      then = houseEstimate(doc, currency: cur, book: priceBook);
      costCompared = (plan, history.present, priceBook, then);
    }
    final c = comparePlans(now, then);
    String gap(PlanGap g) => switch (g) {
          PlanGap.currency => tr3('币种不同，不能直接比', 'Валютасы басқа',
              'Разные валюты', 'Different money',
              ky: 'Валютасы башка', uz: 'Valyutasi boshqa'),
          PlanGap.region => tr3(
              '建在不同地区', 'Аймағы басқа', 'Разные регионы', 'Different regions',
              ky: 'Аймагы башка', uz: 'Hududi boshqa'),
          PlanGap.area => tr3(
              '面积不同：现在 ${dec(now.buildingArea.toStringAsFixed(1))} $unitM2，方案 ${dec(then.buildingArea.toStringAsFixed(1))} $unitM2',
              'Ауданы басқа: қазір ${dec(now.buildingArea.toStringAsFixed(1))} $unitM2, нұсқада ${dec(then.buildingArea.toStringAsFixed(1))} $unitM2',
              'Площадь разная: сейчас ${dec(now.buildingArea.toStringAsFixed(1))} $unitM2, в варианте ${dec(then.buildingArea.toStringAsFixed(1))} $unitM2',
              'Different floor area: now ${dec(now.buildingArea.toStringAsFixed(1))} $unitM2, the plan ${dec(then.buildingArea.toStringAsFixed(1))} $unitM2',
              ky: 'Аянты башка: азыр ${dec(now.buildingArea.toStringAsFixed(1))} $unitM2, вариантта ${dec(then.buildingArea.toStringAsFixed(1))} $unitM2',
              uz: 'Maydoni boshqa: hozir ${dec(now.buildingArea.toStringAsFixed(1))} $unitM2, variantda ${dec(then.buildingArea.toStringAsFixed(1))} $unitM2'),
          PlanGap.missingPrices => tr3(
              '方案里有材料没价格，它实际更贵',
              'Нұсқада бағасыз материал бар, ол шын мәнінде қымбатырақ',
              'В варианте есть материалы без цены: он дороже, чем кажется',
              'The plan has materials without a price; it costs more than shown',
              ky: 'Вариантта баасы жок материал бар, ал чындап кымбатыраак',
              uz: 'Variantda narxsiz material bor, u aslida qimmatroq'),
        };
    String q(double v) => dec(v >= 100 || v == v.roundToDouble()
        ? v.toStringAsFixed(0)
        : v.toStringAsFixed(1));
    Color? sign(int v) => v < 0
        ? t.ok
        : v > 0
            ? t.warnText
            : null;
    return costPageList('compare-$name', [
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ...pageRows([
          factRow(
              tr3('现在的房子', 'Қазіргі үй', 'Дом сейчас', 'The house now',
                  ky: 'Азыркы үй', uz: 'Hozirgi uy'),
              costCash(c.before, cur)),
          factRow(name, costCash(c.after, cur)),
          factRow(
              c.delta <= 0
                  ? tr3('方案省', 'Нұсқа үнемдейді', 'Вариант дешевле на',
                      'The plan saves',
                      ky: 'Вариант үнөмдөйт', uz: 'Variant tejaydi')
                  : tr3('方案多花', 'Нұсқа қымбатырақ', 'Вариант дороже на',
                      'The plan costs more',
                      ky: 'Вариант кымбатыраак', uz: 'Variant qimmatroq'),
              costCash(c.delta.abs(), cur),
              key: const Key('compare-delta'),
              strong: true,
              color: c.fair ? sign(c.delta) : null),
        ]),
        for (final g in c.gaps)
          warnLine(gap(g), key: ValueKey('gap-${g.name}')),
        pageHeading(tr3(
            '差在哪', 'Айырмасы', 'Из чего разница', 'Where it differs',
            ky: 'Айырмасы', uz: 'Farqi nimada')),
        ...pageRows([
          factRow(
              tr3('材料与服务', 'Материалдар мен қызметтер', 'Материалы и услуги',
                  'Materials and services',
                  ky: 'Материал жана кызмат', uz: 'Material va xizmat'),
              costSigned(c.materials + 0.0, cur)),
          factRow(
              tr3('人工', 'Еңбек', 'Работа', 'Labour', ky: 'Эмгек', uz: 'Mehnat'),
              costSigned(c.labour + 0.0, cur)),
          factRow(
              tr3('预备费', 'Резерв', 'Резерв', 'Reserve',
                  ky: 'Резерв', uz: 'Zaxira'),
              costSigned(c.reserve + 0.0, cur)),
        ]),
        const SizedBox(height: 14),
        ...pageRows([
          for (final r in c.rows)
            moneyRow(
                name: r.name ?? costLineName(r.key),
                about: (r.after - r.before).abs() <= quantitySlack
                    ? ''
                    : '${q(r.before)} → ${q(r.after)} ${unitName(r.unit)}',
                amount: costSigned(r.delta + 0.0, cur)),
          if (c.rows.isEmpty)
            factRow(
                tr3('没有差别', 'Айырма жоқ', 'Разницы нет', 'No difference',
                    ky: 'Айырма жок', uz: 'Farq yoʻq'),
                ''),
        ]),
        const SizedBox(height: 16),
        FilledButton(
            key: const Key('compare-take'),
            onPressed: () {
              restoreCostPlan(plan);
              costBackStep();
            },
            child: Text(tr3('换成这个方案', 'Осы нұсқаға ауысу',
                'Перейти на этот вариант', 'Take this plan',
                ky: 'Ушул вариантка өтүү', uz: 'Shu variantga oʻtish'))),
      ]),
    ]);
  }
}
