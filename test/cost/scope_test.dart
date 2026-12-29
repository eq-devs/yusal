import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

void main() {
  var n = 0;
  final ctx =
      CommandContext(newId: () => 's${n++}', now: () => '2026-12-29T00:00:00Z');
  CommandResult edit(HouseDocument doc, String kind, Map<String, dynamic> a) =>
      executeCommand(extractDesignState(doc), DesignCommand(kind, a), ctx);
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> a) =>
      composeDocument(doc.meta, (edit(doc, kind, a) as Applied).newState);
  HouseDocument house([CostScope scope = CostScope.simple]) {
    final doc = createKazakhTemplate('2026-12-29T00:00:00Z', () => 's${n++}');
    return scope == CostScope.simple
        ? doc
        : run(doc, 'SetCostDetails', {
            'details': {'scope': scope.name}
          });
  }

  CostEstimate cost(HouseDocument doc) => estimateCost(doc, deriveHouse(doc));
  Set<String> keys(CostEstimate e) => {for (final l in e.lines) l.key};

  test('each scope adds to the one before', () {
    final shell = cost(house(CostScope.shell));
    final rough = cost(house(CostScope.rough));
    final simple = cost(house());
    expect(shell.total, lessThan(rough.total));
    expect(rough.total, lessThan(simple.total));
    expect(simple.lines.length, cost(house()).lines.length);
    expect(keys(rough).containsAll(keys(shell)), isTrue);
    expect(keys(simple).containsAll(keys(rough)), isTrue);
    expect(keys(shell), containsAll(['concrete', 'masonryExt', 'roofSlab']));
    for (final k in ['windows', 'doorEntry', 'sanitary', 'connection']) {
      expect(keys(shell), isNot(contains(k)));
    }
    expect(keys(rough), containsAll(['windows', 'doorEntry', 'groundFloor']));
    for (final k in ['doorsInt', 'finishArea', 'finishTileArea', 'sanitary']) {
      expect(keys(rough), isNot(contains(k)));
      expect(keys(simple), contains(k));
    }
  });

  test('the shopping list buys for the lines of the estimate, no others', () {
    for (final scope in CostScope.values) {
      final e = cost(house(scope));
      final bought = {for (final p in e.purchases) ...p.line.lines.keys};
      expect(bought.difference(keys(e)), isEmpty, reason: scope.name);
    }
  });

  test('a stage given away counts when the scope has all of it', () {
    double contract(CostScope scope, String stage) => cost(run(
            house(scope), 'SetCostDetails', {
          'details': {
            'contracts': {stage: 5000000}
          }
        }))
            .lines
            .where((l) => l.key == 'contract')
            .fold(0.0, (s, l) => s + l.total);
    expect(contract(CostScope.shell, 'found'), 5000000);
    expect(contract(CostScope.shell, 'mep'), 0);
    expect(contract(CostScope.rough, 'finish'), 0);
    expect(contract(CostScope.simple, 'finish'), 5000000);
  });

  test('one switch gives all the work to the family or to others', () {
    final doc = house();
    expect(cost(doc).allSelf, isFalse);
    final own = run(doc, 'SetCost', {'selfAll': true});
    expect(cost(own).allSelf, isTrue);
    expect(cost(own).labour, 0);
    final part = run(own, 'SetCost', {'selfStage': 'roof', 'self': false});
    expect(cost(part).allSelf, isNull);
    final hired = run(part, 'SetCost', {'selfAll': false});
    expect(cost(hired).total, cost(doc).total);
  });

  test('the scope is saved, as version 6 only where it is used', () {
    int version(HouseDocument d) =>
        (jsonDecode(encodeHouse(d)) as Map)['schemaVersion'] as int;
    final doc = house(CostScope.rough);
    expect(version(doc), 6);
    final loaded = loadHouse(utf8.encode(encodeHouse(doc))).document!;
    expect(loaded, doc);
    expect(loaded.extras.cost.details.scope, CostScope.rough);
    expect(version(house()), 5);
    expect(
        loadHouse(utf8.encode(encodeHouse(doc)), newest: 5)
            .failure!
            .errors
            .single
            .code,
        'UNSUPPORTED_NEWER_VERSION');
  });

  test('a scope nobody knows is refused', () {
    expect(
        edit(house(), 'SetCostDetails', {
          'details': {'scope': 'palace'}
        }),
        isA<Rejected>());
  });
}
