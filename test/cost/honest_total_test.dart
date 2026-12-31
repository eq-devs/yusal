import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/not_counted.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/model/left_out.dart';
import 'package:yusal/service/settings/settings.dart';

void main() {
  tearDown(() => appLang = AppLang.zh);
  var n = 0;
  String id() => 'h${n++}';
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> args) {
    final r = executeCommand(extractDesignState(doc), DesignCommand(kind, args),
        CommandContext(newId: id, now: () => 'x'));
    expect(r, isA<Applied>(),
        reason: r is Rejected ? '${r.message} $args' : '');
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  HouseDocument house() => createTemplate('three', '2026-12-31T00:00:00Z', id);
  CostEstimate price(HouseDocument d) =>
      estimateCost(d, deriveHouse(d), currency: Currency.kzt);

  test('a headline with examples in it has no more figures than are true', () {
    final e = price(house());
    expect(e.examplesInTotal, isTrue);
    for (final (lang, million) in [
      (AppLang.ru, 'млн'),
      (AppLang.kk, 'млн'),
      (AppLang.en, 'M'),
    ]) {
      appLang = lang;
      final said = headlineTotal(e, (v) => 'in full $v');
      final m = (e.total / 1e6).round();
      expect(said.replaceAll('\u00a0', ' '),
          lang == AppLang.en ? '≈ ${m}M ₸' : '≈ $m $million ₸');
    }
    appLang = AppLang.zh;
    String said(num v) => roughFigures(v).replaceAll('\u00a0', ' ');
    expect(said(26682467), '2700 万');
    appLang = AppLang.ru;
    expect(said(9449000), '9,4 млн');
    expect(said(9960000), '10 млн');
    expect(said(999600), '1 000 000');
    expect(said(455000), '460 000');
  });

  test('with no example left the sum is said in full', () {
    // One line of the family's own is all this estimate has.
    const e = CostEstimate(
        currency: Currency.kzt,
        lines: [
          CostLine(
              key: 'windows',
              stage: 'openings',
              quantity: 1,
              unit: 'm2',
              price: 12345678,
              source: PriceSource.own,
              service: true)
        ],
        labourPct: 0,
        contingencyPct: 0,
        buildingArea: 100);
    expect(e.examplesInTotal, isFalse);
    expect(headlineTotal(e, (v) => '$v ₸'), contains('12345678'));
  });

  group('what is not included', () {
    List<NotCounted> of(HouseDocument d) => notCounted(d, price(d));

    test('is what no line of this house counts', () {
      expect(of(house()), [
        NotCounted.design,
        NotCounted.contractor,
        NotCounted.crane,
        NotCounted.waste,
        NotCounted.ventilation,
        NotCounted.switchboard,
        NotCounted.yard,
      ]);
    });

    test('has nothing that is counted', () {
      final self = run(house(), 'SetCost', {'selfAll': true});
      expect(of(self), isNot(contains(NotCounted.contractor)));
      final allIn = run(house(), 'SetCost',
          {'priceKey': 'windows', 'price': 90000, 'includesLabour': true});
      // One line at an agreed price; the rest of the work is at our rates.
      expect(of(allIn), contains(NotCounted.contractor));
      var agreed = house();
      for (final l in price(agreed).lines) {
        if (!l.service) {
          agreed = run(agreed, 'SetCost',
              {'labourKey': l.key, 'labourPrice': l.labourRate + 1});
        }
      }
      expect(of(agreed), isNot(contains(NotCounted.contractor)));
      final crane = run(house(), 'AddCostItem',
          {'name': 'Кран на день', 'quantity': 1.0, 'unit': 'шт', 'price': 90000});
      expect(of(crane), isNot(contains(NotCounted.crane)));
      final flat = run(house(), 'SetRoof', {
        'roof': {'type': 'flat', 'parapetHeight': 900}
      });
      expect(of(flat), contains(NotCounted.parapetFinish));
    });
  });

  test('a word inside another word is not the thing', () {
    HouseDocument having(String name) => run(house(), 'AddCostItem',
        {'name': name, 'quantity': 1.0, 'unit': 'шт', 'price': 90000});
    List<NotCounted> of(HouseDocument d) => notCounted(d, price(d));
    expect(of(having('Краны и смесители')), contains(NotCounted.crane));
    expect(of(having('Кран-смеситель')), contains(NotCounted.crane));
    expect(of(having('Огнезащита дерева')), contains(NotCounted.switchboard));
    expect(of(having('Электрощит')), isNot(contains(NotCounted.switchboard)));
    expect(of(having('Автокран')), isNot(contains(NotCounted.crane)));
    expect(of(having('吊车一天')), isNot(contains(NotCounted.crane)));
  });

  test('what was crossed off or waits is said by name', () {
    appLang = AppLang.en;
    final off = run(house(), 'SetCostDetails', {
      'details': {
        'skipped': ['windows', 'boiler']
      }
    });
    final said = leftOutText(off, price(off));
    for (final k in ['windows', 'boiler']) {
      final name = costLineName(k).split(' (').first.toLowerCase();
      expect(said, contains(name));
    }
    for (final (scope, keys) in [
      ('rough', ['sanitary']),
      ('shell', ['wallIns', 'facade', 'atticIns', 'connection']),
    ]) {
      final d = run(house(), 'SetCostDetails', {
        'details': {'scope': scope}
      });
      expect(linesLeftOut(d, price(d)), keys, reason: scope);
    }
  });

  test('"at least" is never more than what was counted', () {
    appLang = AppLang.en;
    final off = run(house(), 'SetCostDetails', {
      'details': {
        'skipped': ['concrete']
      }
    });
    final e = price(off);
    expect(e.complete, isFalse);
    expect(headlineTotal(e, (v) => '$v').replaceAll('\u00a0', ' '),
        'at least ${(e.total / 1e6).floor()}M ₸');
    expect(e.total / 1e6 % 1, greaterThan(0.5), reason: 'it would round up');
  });

  test('the sums in the details still add up to the total in full', () {
    final e = price(house());
    final lines = e.lines.fold(0.0, (s, l) => s + l.total + e.lineLabour(l));
    expect(lines * (1 + e.contingencyPct / 100), closeTo(e.total, 0.01));
  });
}
