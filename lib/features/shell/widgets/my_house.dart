import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_estimate.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/util/next_step.dart';

/// What the home page says about one design: what the house costs, which
/// parts of it take the money, how many findings wait in its issue list
/// and the one thing to do next. Worked out from the design the way the
/// design tool does, from the same prices.
class HouseFigures {
  const HouseFigures(
      {required this.estimate,
      required this.parts,
      required this.crit,
      required this.warn,
      this.next});
  final CostEstimate estimate;

  /// The parts that cost something, dearest first.
  final List<PartCost> parts;
  final int crit;
  final int warn;
  final NextStep? next;

  /// [book] is the price list of the design's region ([priceBookOf]), null
  /// when it has none or the list has not come.
  static HouseFigures? of(HouseDocument doc, {required PriceBook? book}) {
    try {
      final derived = deriveHouse(doc);
      final estimate =
          houseEstimate(doc, book: book, currency: languageCurrency);
      final split = costBreakdown(doc, derived,
          currency: estimate.currency, book: book, estimate: estimate);
      final findings = findingsOf(doc, derived);
      final crit = findings.where((f) => f.level == IssueLevel.crit).length;
      return HouseFigures(
          estimate: estimate,
          parts: [
            for (final p in split.parts)
              if (p.budget > 0) p
          ]..sort((a, b) => b.budget.compareTo(a.budget)),
          crit: crit,
          warn: findings.length - crit,
          next: nextStep(doc, findings));
    } catch (_) {
      // A design the engine cannot work out still opens from its tile.
      return null;
    }
  }
}
