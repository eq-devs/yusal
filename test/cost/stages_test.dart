import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;

/// The stages of the build: their budgets add up to the estimate, and a
/// payment is counted once wherever it was written down.
void main() {
  var n = 0;
  String next() => 's${n++}';
  const stamp = '2026-12-28T00:00:00Z';
  CommandResult tryRun(HouseDocument d, String kind, Map<String, dynamic> a) =>
      executeCommand(extractDesignState(d), DesignCommand(kind, a),
          CommandContext(newId: next, now: () => stamp));
  HouseDocument run(HouseDocument d, String kind, Map<String, dynamic> a) =>
      composeDocument(d.meta, (tryRun(d, kind, a) as Applied).newState);
  HouseDocument record(HouseDocument d, List<SiteEvent> events) =>
      run(d, 'RecordSite', {
        'events': [for (final e in events) e.toJson()]
      });
  SiteEvent pay(String id, String stage, int amount) => SiteEvent(
      id: id,
      kind: SiteEventKind.pay,
      date: '2026-12-01',
      stage: stage,
      amount: amount);
  final house = createKazakhTemplate(stamp, next);

  test('the stages add up to the estimate, however the reserve is counted', () {
    for (final onMaterials in [false, true]) {
      final d = withExtras(
          house,
          house.extras.copyWith(
              cost: house.extras.cost.copyWith(
                  details: CostDetails(reserveOnMaterials: onMaterials))));
      final e = estimateCost(d, deriveHouse(d));
      expect(e.reserveOnMaterials, onMaterials);
      expect(stageBudgets(e).values.fold(0.0, (s, v) => s + v),
          closeTo(e.total, 1),
          reason: '$onMaterials');
      expect(buildSteps(e).last.due, closeTo(e.total, 1));
    }
  });

  test('the cost page and the schedule hold one sum between them', () {
    var d = run(house, 'SetStage', {'stageKey': 'found', 'spent': 500});
    expect(paidByStage(d.extras), {'found': 500});
    d = run(d, 'SetCost', {'paidStage': 'found', 'paid': 700});
    expect(paidByStage(d.extras), {'found': 700});
    d = run(d, 'SetStage', {'stageKey': 'found', 'spent': 900});
    expect(paidByStage(d.extras), {'found': 900});
    d = record(d, [pay('a', 'found', 100), pay('b', 'roof', 50)]);
    expect(paidByStage(d.extras), {'found': 1000, 'roof': 50});
    d = run(d, 'SetCost', {'paidStage': 'found', 'paid': null});
    expect(paidByStage(d.extras), {'found': 100, 'roof': 50});
  });

  test('money written in the schedule holds the currency too', () {
    final d = run(house, 'SetStage', {'stageKey': 'found', 'spent': 500});
    expect(tryRun(d, 'SetCost', {'currency': Currency.cny}), isA<Rejected>());
  });

  test('what is here goes to the earlier stage first', () {
    final e = estimateCost(house, deriveHouse(house));
    final empty = goodsByStage(e.purchases, SiteLedger.of(const []));
    expect(empty.values.fold(0, (s, g) => s + g.here), 0);
    expect(empty.values.fold(0, (s, g) => s + g.all),
        lessThanOrEqualTo(e.purchases.length));
    final c = e.purchases.firstWhere((c) => c.line.stage == 'found');
    SiteEvent goods(SiteEventKind k, [String ref = '']) => SiteEvent(
        id: k.name,
        kind: k,
        date: '2026-12-01',
        item: c.line.key,
        detail: c.line.detail,
        unit: c.line.unit,
        ref: ref,
        quantity: (c.line.quantity * 100).ceil());
    final order = goods(SiteEventKind.order);
    expect(goodsByStage(e.purchases, SiteLedger.of([order]))['found']!.here, 0);
    expect(
        goodsByStage(
                e.purchases,
                SiteLedger.of(
                    [order, goods(SiteEventKind.receive, order.id)]))['found']!
            .here,
        1);
  });

  testWidgets('the build tab shows the payments in the book', (t) async {
    appLang = AppLang.zh;
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final d = record(house, [pay('a', 'found', 123456)]);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                entry: ProjectEntry('project', d),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
    final s = t.state<HouseEditorState>(find.byType(HouseEditor))
      ..showTab('build');
    await t.pumpAndSettle();
    expect(find.textContaining('123\u00a0456'), findsWidgets);
    s.update(() => s.expandedStage = 'found');
    await t.pumpAndSettle();
    await Scrollable.ensureVisible(t.element(find.text('已花费').last),
        alignment: .4);
    await t.pumpAndSettle();
    await t.tap(find.text('已花费').last);
    await t.pumpAndSettle();
    expect(find.text('记下'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await t.pumpAndSettle();
  });
}
