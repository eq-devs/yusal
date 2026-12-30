import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';

/// Two ways of building the house side by side, line by line, and whether
/// the difference in money compares like with like. Pure Dart.

/// One line that differs: its quantity and amount, its labour included, in
/// each.
class PlanRow {
  const PlanRow(
      {required this.key,
      required this.stage,
      required this.unit,
      required this.name,
      required this.before,
      required this.after,
      required this.beforeAmount,
      required this.afterAmount});
  final String key;
  final String stage;
  final String unit;
  final String? name;
  final double before;
  final double after;
  final int beforeAmount;
  final int afterAmount;
  int get delta => afterAmount - beforeAmount;
}

/// Something that makes the two sums not the same thing.
enum PlanGap {
  currency,
  area,
  missingPrices,

  /// Something that holds the house up is not counted in the plan.
  structure,
  region
}

class PlanComparison {
  const PlanComparison(
      {required this.rows,
      required this.before,
      required this.after,
      required this.materials,
      required this.labour,
      required this.reserve,
      required this.gaps});

  /// Lines that differ, the biggest difference first.
  final List<PlanRow> rows;
  final int before;
  final int after;

  /// Differences: after less before.
  final int materials;
  final int labour;
  final int reserve;
  final Set<PlanGap> gaps;
  int get delta => after - before;
  int get saving => before - after;

  /// The saving may be told as one.
  bool get fair => gaps.isEmpty;
}

PlanComparison comparePlans(CostEstimate a, CostEstimate b) {
  final keys = <(String, String)>{
    for (final l in [...a.lines, ...b.lines]) (l.stage, l.key)
  };
  Iterable<CostLine> of(CostEstimate e, (String, String) k) =>
      e.lines.where((l) => l.stage == k.$1 && l.key == k.$2);
  int amount(CostEstimate e, (String, String) k) =>
      roundMoney(of(e, k).fold(0.0, (s, l) => s + l.total + e.lineLabour(l)));
  final rows = <PlanRow>[];
  for (final k in keys) {
    final before = of(a, k);
    final after = of(b, k);
    final row = PlanRow(
        key: k.$2,
        stage: k.$1,
        unit: (after.firstOrNull ?? before.first).unit,
        name: (after.firstOrNull ?? before.first).name,
        before: before.fold(0.0, (s, l) => s + l.quantity),
        after: after.fold(0.0, (s, l) => s + l.quantity),
        beforeAmount: amount(a, k),
        afterAmount: amount(b, k));
    if (row.delta != 0 || (row.after - row.before).abs() > quantitySlack) {
      rows.add(row);
    }
  }
  final total = roundMoney(b.total) - roundMoney(a.total);
  final materials = roundMoney(b.materials - a.materials);
  final labour = roundMoney(b.labour - a.labour);
  return PlanComparison(
      rows: rows..sort((x, y) => y.delta.abs().compareTo(x.delta.abs())),
      before: roundMoney(a.total),
      after: roundMoney(b.total),
      materials: materials,
      labour: labour,
      // What the rounding leaves goes here, so the three are the total.
      reserve: total - materials - labour,
      gaps: {
        if (a.currency != b.currency) PlanGap.currency,
        if (a.region != b.region) PlanGap.region,
        if ((a.buildingArea - b.buildingArea).abs() > 0.05) PlanGap.area,
        if (b.missing.difference(a.missing).isNotEmpty) PlanGap.missingPrices,
        if (b.gaps.keys.any((k) => !a.gaps.containsKey(k))) PlanGap.structure,
      });
}
