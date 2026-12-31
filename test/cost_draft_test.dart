import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_draft.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

void main() {
  var n = 0;
  String next() => 'cd${n++}';
  const stamp = '2026-12-31T00:00:00Z';
  final context = CommandContext(newId: next, now: () => stamp);
  HouseDocument applyCommand(
      HouseDocument doc, String kind, Map<String, dynamic> args) {
    final result = executeCommand(
        extractDesignState(doc), DesignCommand(kind, args), context);
    expect(result, isA<Applied>(),
        reason: result is Rejected ? result.message : kind);
    return composeDocument(doc.meta, (result as Applied).newState);
  }

  HouseDocument two() =>
      applyCommand(createTemplate('two', stamp, next), 'SetCostDetails', {
        'details': {'scope': 'simple'}
      });
  CostEstimate cost(HouseDocument d) =>
      estimateCost(d, deriveHouse(d), currency: Currency.kzt);
  DraftSum sum(HouseDocument d, CostDraft draft) =>
      draftSum(d, draft, context: context, estimate: cost);

  test('a draft is kept in the order made, one change to a thing', () {
    var d = const CostDraft()
        .put(DraftChange.choice('outerUnit', MasonryUnit.brick))
        .put(DraftChange.footing('width', 500))
        .put(DraftChange.choice('outerUnit', MasonryUnit.cinder));
    expect([for (final c in d.changes) c.slot], ['outerUnit', 'footing.width']);
    expect(d.changes.first.args, {'outerUnit': 'cinder'});
    d = d.without('outerUnit');
    expect([for (final c in d.changes) c.slot], ['footing.width']);
    final again = CostDraft.fromJson(jsonDecode(jsonEncode(d.toJson())));
    expect(jsonEncode(again.toJson()), jsonEncode(d.toJson()));
    expect(CostDraft.fromJson('nonsense').isEmpty, isTrue);
  });

  test(
      'the house itself is not touched, and the draft comes to what the '
      'same changes made for good come to', () {
    final doc = two();
    final before = encodeHouse(doc, compact: true);
    for (final unit in [MasonryUnit.brick, MasonryUnit.cinder]) {
      for (final roof in RoofCovering.values) {
        final draft = const CostDraft()
            .put(DraftChange.choice('outerUnit', unit))
            .put(DraftChange.choice('roof', roof))
            .put(DraftChange.footing('width', 500));
        final s = sum(doc, draft);
        var made = applyCommand(doc, 'SetCost', {'outerUnit': unit});
        made = applyCommand(made, 'SetExterior', {'roof': roof});
        made = applyCommand(
            made, 'SetFoundation', {'field': 'width', 'value': 500});
        expect(s.after.total, closeTo(cost(made).total, 0.01),
            reason: '${unit.name} ${roof.name}');
        expect(s.refused, isEmpty);
      }
    }
    expect(encodeHouse(doc, compact: true), before);
  });

  test('changes together are not always the changes one by one added up', () {
    final doc = two();
    var apart = 0;
    for (final unit in [MasonryUnit.brick, MasonryUnit.cinder]) {
      for (final facade in FacadeFinish.values) {
        for (final roof in RoofCovering.values) {
          final s = sum(
              doc,
              const CostDraft()
                  .put(DraftChange.choice('outerUnit', unit))
                  .put(DraftChange.choice('facade', facade))
                  .put(DraftChange.choice('roof', roof)));
          if ((s.together - s.apart).abs() > 1) apart++;
          // Where the money went, stage by stage, is all of it.
          expect(s.stages.values.fold(0.0, (a, b) => a + b),
              closeTo(s.together, 0.5));
        }
      }
    }
    expect(apart, greaterThan(0));
  });

  test('brick alone: where the rest of the money went is said', () {
    final doc = two();
    final s = sum(
        doc,
        const CostDraft()
            .put(DraftChange.choice('outerUnit', MasonryUnit.brick)));
    expect(s.alone.keys, ['outerUnit']);
    expect(s.alone['outerUnit'], closeTo(s.together, 0.01));
    expect(s.stages['walls'], greaterThan(0));
    // More lorries: money outside the walls.
    expect(s.tripsAfter, greaterThan(s.tripsBefore));
    expect(s.tonnesAfter, greaterThan(s.tonnesBefore));
    expect(s.stages['prep'], greaterThan(0));
    expect(s.stages['walls']! + s.stages['prep']!, closeTo(s.together, 0.5));
  });

  test(
      'a colder wall says the insulation that makes it as warm again, '
      'and what the house comes to with it', () {
    final doc = two();
    final brick = const CostDraft()
        .put(DraftChange.choice('outerUnit', MasonryUnit.brick));
    final s = sum(doc, brick);
    final warm = s.keepWarm!;
    expect(warm.from, 100);
    expect(warm.to, 170);
    expect(warm.together, greaterThan(s.together));
    final both = sum(doc, brick.put(warm.change));
    expect(both.together, closeTo(warm.together, 0.01));
    expect(both.keepWarm, isNull);
    expect(outerWallU(both.doc), lessThanOrEqualTo(outerWallU(doc) + 0.02));
    expect(both.alone.keys, ['outerUnit', 'wall.insulation']);
  });

  test('what an engineer has to look at is passed on, never priced', () {
    final doc = two();
    final s = sum(
        doc,
        const CostDraft()
            .put(DraftChange.choice('outerUnit', MasonryUnit.cinder))
            .put(DraftChange.choice('roof', RoofCovering.clayTile)));
    expect({for (final c in s.cautions) c.$2.risk},
        containsAll([ChoiceRisk.storeys, ChoiceRisk.roofWeight]));
  });

  test(
      'a change that cannot be made is left out and said; one that '
      'changes nothing is dropped', () {
    final doc = two();
    final now = doc.extras.cost.outerUnit;
    final draft = const CostDraft()
        .put(const DraftChange('nonsense', 'NoSuchCommand', {}))
        .put(DraftChange.choice('outerUnit', now))
        .put(DraftChange.choice('roof', RoofCovering.seam));
    final s = sum(doc, draft);
    expect(s.refused.keys, ['nonsense']);
    expect(s.alone.keys, ['roof']);
    expect([for (final c in s.draft.changes) c.slot], ['roof']);
  });
}
