import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_heat.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

void main() {
  final doc = () {
    var n = 0;
    return createKazakhTemplate('2026-12-28T00:00:00Z', () => 'h${n++}');
  }();
  final derived = deriveHouse(doc);
  final house = costBreakdown(doc, derived);

  /// The house's split with these sums for its parts.
  CostBreakdown split(Map<String, double> sums) => CostBreakdown(
      estimate: house.estimate,
      owned: const {},
      ownedAmount: 0,
      purchase: 0,
      parts: [
        for (final e in sums.entries)
          PartCost(
              part: e.key,
              lines: const [],
              materials: e.value,
              labour: 0,
              rows: const [])
      ]);
  Map<String, int> levels(Map<String, double> sums) =>
      {for (final h in partHeat(split(sums))) h.part: h.level};

  test('one very dear part does not make the rest look alike', () {
    expect(
        levels({'roof': 1e9, 'walls': 300, 'openings': 200, 'mep': 100}),
        {'roof': 3, 'walls': 2, 'openings': 1, 'mep': 1});
  });

  test('all equal is the middle, not the dearest', () {
    expect(levels({'roof': 5, 'walls': 5}), {'roof': 2, 'walls': 2});
  });

  test('a refund is the cheapest, and nothing at all is no heat', () {
    expect(levels({'roof': 500, 'walls': 200, 'mep': -300}),
        {'roof': 3, 'walls': 2, 'mep': 1});
    expect(partHeat(split({'roof': 0})), isEmpty);
    expect(partHeat(split({})), isEmpty);
  });

  test('by the metre each part is divided by its own face', () {
    final areas = partAreas(doc, derived, house);
    final heat = partHeat(house, by: HeatBy.area, areas: areas);
    final roof = heat.firstWhere((h) => h.part == 'roof');
    expect(roof.value! * areas['roof']!,
        closeTo(house.of('roof')!.budget, 0.01));
    expect(areas['roof'], closeTo(110.88, 0.01));
    expect(areas['openings'],
        closeTo([
          for (final o in doc.floors.first.openings) o.width * o.height / 1e6
        ].reduce((a, b) => a + b), 1e-6));
    // Pipes and the foundation are not sold by the metre of anything.
    for (final part in ['foundation', 'mep', 'general']) {
      final h = heat.firstWhere((h) => h.part == part);
      expect((h.value, h.level), (null, 0));
    }
    // And they come last.
    expect(heat.last.value, isNull);
  });
}
