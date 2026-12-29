import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_sheets.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_timber.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/util/cost_workbook.dart';
import 'package:yusal/features/editor/util/cut_list.dart';
import 'package:yusal/features/editor/util/xlsx.dart';
import 'package:yusal/service/settings/settings.dart';

/// The papers: the same figures as on the screen, nothing private where it
/// does not belong, and nothing typed by anyone run as a formula.
void main() {
  var n = 0;
  String next() => 'x${n++}';
  const stamp = '2026-12-28T00:00:00Z';
  HouseDocument run(HouseDocument d, String kind, Map<String, dynamic> a) {
    final r = executeCommand(extractDesignState(d), DesignCommand(kind, a),
        CommandContext(newId: next, now: () => stamp));
    if (r is Rejected) throw StateError('$kind: ${r.message}');
    return composeDocument(d.meta, (r as Applied).newState);
  }

  SiteEvent event(String id, SiteEventKind kind,
          {int amount = 0, int quantity = 0}) =>
      SiteEvent(
          id: id,
          kind: kind,
          date: '2026-12-01',
          item: goodsEvents.contains(kind) ? 'cement' : '',
          unit: goodsEvents.contains(kind) ? 'kg' : '',
          quantity: quantity,
          amount: amount,
          stage: 'roof',
          vendor: '=HYPERLINK("http://x","Тайный")',
          note: 'секрет');

  final house = run(
      run(
          run(createKazakhTemplate(stamp, next), 'SetRoof', {
            'roof': {
              'type': 'gable',
              'ridgeDir': 'H',
              'pitchDeg': 30,
              'overhang': 500
            }
          }),
          'SetCost',
          {'priceKey': 'blockAerated', 'price': 71234}),
      'RecordSite',
      {
        'events': [
          event('o', SiteEventKind.order, quantity: 5000).toJson(),
          event('c', SiteEventKind.contract, amount: 800000).toJson(),
          event('p', SiteEventKind.pay, amount: 200000).toJson(),
          event('r', SiteEventKind.refund, amount: 50000).toJson(),
        ]
      });
  final derived = deriveHouse(house);
  final split = costBreakdown(house, derived);
  final e = split.estimate;
  final input = WorkbookInput(
      doc: house,
      derived: derived,
      split: split,
      date: '2026-12-28',
      sourceName: (s) => s.name,
      eventName: (k) => k.name);
  List<XlsxSheet> sheets(CostPaper p) => costSheets(input, p);
  String text(Uint8List xlsx) {
    final z = ZipDecoder().decodeBytes(xlsx);
    return [
      for (final f in z.files)
        if (f.name.startsWith('xl/worksheets')) utf8.decode(f.content)
    ].join('\n');
  }

  setUp(() => appLang = AppLang.zh);
  tearDown(() => appLang = AppLang.zh);

  test('E19 every sheet adds up to the total of the estimate', () {
    final all = sheets(CostPaper.owner);
    expect(all.length, 8);
    XlsxSheet named(String s) => all.firstWhere((x) => x.name == s);
    double column(XlsxSheet s, int c) => [
          for (final r in s.rows.skip(1).take(s.rows.length - 2))
            (r[c] as num?) ?? 0
        ].fold(0, (a, b) => a + b);
    final parts = named('构件');
    expect(column(parts, 3), closeTo(e.total, 1));
    expect(parts.rows.last[3], closeTo(e.total, .01));
    final buy = named('材料');
    expect(column(buy, 10), buy.rows.last[10]);
    expect(buy.rows.last[10],
        e.purchases.fold(0.0, (s, c) => s + c.total).round());
    expect(buy.rows.length, e.purchases.length + 2);
    final sources = named('来源');
    expect(
        [for (final r in sources.rows.skip(1)) r[1]! as num]
            .fold<num>(0, (a, b) => a + b),
        closeTo(e.lines.fold(0.0, (s, l) => s + l.total), 2));
    expect(named('实际支出').rows.last[5], 150000);
  });

  test('the cutting list is the plan the price goes by', () {
    final plan = roofSheets(house)!;
    expect(sheetCuts(house).length, plan.count);
    expect([for (final r in sheetCuts(house)) r.name],
        [for (var i = 1; i <= plan.count; i++) '$i']);
    final timber = roofTimber(house)!;
    expect(
        [
          for (final r in timberCuts(house))
            if (r.name != '!') r.count
        ].fold(0, (a, b) => a + b),
        timber.groups.fold(0, (s, g) => s + g.plan.bars.length));
  });

  test('E16 a shop and the crew see no price, supplier or payment', () {
    for (final lang in AppLang.values) {
      appLang = lang;
      final owner = text(buildCostWorkbook(input, CostPaper.owner));
      expect(owner, contains('71234'));
      expect(owner, contains('Тайный'));
      for (final p in [CostPaper.inquiry, CostPaper.crew]) {
        final xml = text(buildCostWorkbook(input, p));
        for (final secret in [
          '71234',
          'Тайный',
          'секрет',
          '200000',
          '800000',
          '${e.total.round()}'
        ]) {
          expect(xml, isNot(contains(secret)), reason: '$p $lang');
        }
      }
    }
  });

  test('Excel titles stay unique after sanitizing and truncation', () {
    const prefix = '1234567890123456789012345678901';
    final bytes = writeXlsx([
      for (final name in const ['A/B', 'a:b', '${prefix}x', '${prefix}y'])
        XlsxSheet(name, []),
    ]);
    final files = ZipDecoder().decodeBytes(bytes).files;
    final workbook = files.singleWhere((f) => f.name == 'xl/workbook.xml');
    final xml = utf8.decode(workbook.content);
    final titles = RegExp(r'<sheet name="([^"]+)"')
        .allMatches(xml)
        .map((m) => m[1]!)
        .toList();
    expect(titles, ['A B', 'a b 2', prefix, '${prefix.substring(0, 29)} 2']);
  });

  test('text stays text', () {
    final xml = text(writeXlsx([
      XlsxSheet('a/b:c', [
        ['x'],
        ['=1+1', '+7 701', '@cmd', '<b>&"', 'a\u0000b', 1.25, 1200, null]
      ]),
      XlsxSheet('a/b:c', []),
    ]));
    expect(xml, isNot(contains('<f>')));
    expect(xml, contains('t="inlineStr"><is><t xml:space="preserve">=1+1<'));
    expect(xml, contains('&lt;b&gt;&amp;&quot;'));
    expect(xml, contains('>ab<'));
    expect(xml, contains('<v>1.25</v>'));
    expect(xml, contains('<v>1200</v>'));
  });

  final out = Platform.environment['PAPERS_OUT'];
  test('written out to be opened', () {
    Directory(out!).createSync(recursive: true);
    for (final lang in [AppLang.zh, AppLang.kk, AppLang.ru]) {
      appLang = lang;
      for (final p in CostPaper.values) {
        File('$out/${lang.name}_${p.name}.xlsx')
            .writeAsBytesSync(buildCostWorkbook(input, p));
      }
    }
  }, skip: out == null);
}
