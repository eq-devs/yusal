import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_analysis.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';
import 'package:yusal/features/editor/engine/core/checks/construction_checks.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/service/settings/settings.dart';

/// What the home page says about one design: what the house costs, which
/// parts of it take the money and how many findings wait in its issue
/// list. Worked out from the design the way the design tool does, with
/// the built-in example prices (a region's price list is read only once
/// the design is open).
class HouseFigures {
  const HouseFigures(
      {required this.estimate,
      required this.parts,
      required this.crit,
      required this.warn});
  final CostEstimate estimate;

  /// The parts that cost something, dearest first.
  final List<PartCost> parts;
  final int crit;
  final int warn;

  static HouseFigures? of(HouseDocument doc) {
    try {
      final derived = deriveHouse(doc);
      final estimate =
          estimateCost(doc, derived, currency: languageCurrency);
      final split = costBreakdown(doc, derived,
          currency: estimate.currency, estimate: estimate);
      var crit = 0;
      var warn = 0;
      void count(IssueLevel l) {
        if (l == IssueLevel.crit) crit++;
        if (l == IssueLevel.warn) warn++;
      }

      for (final i in doc.extras.issues) {
        count(i.level);
      }
      for (final r in runChecks(doc, derived)) {
        count(r.level == 'important' ? IssueLevel.crit : IssueLevel.warn);
      }
      for (final c in [
        ...constructionChecks(doc, derived),
        ...heatChecks(doc, heatLoss(doc, derived)),
        ...siteChecks(doc),
      ]) {
        count(c.level);
      }
      return HouseFigures(
          estimate: estimate,
          parts: [
            for (final p in split.parts)
              if (p.budget > 0) p
          ]..sort((a, b) => b.budget.compareTo(a.budget)),
          crit: crit,
          warn: warn);
    } catch (_) {
      // A design the engine cannot work out still opens from its tile.
      return null;
    }
  }
}

/// An amount in a few characters, as the design tool's budget chip writes
/// it: "18,4 млн", "1840 万", "18.4M".
String shortAmount(double v) => v < 1e6
    ? groupDigits((v / 1000).round() * 1000)
    : isKk || isRu || isKy
        ? '${dec((v / 1e6).toStringAsFixed(1))} млн'
        : isUz
            ? '${dec((v / 1e6).toStringAsFixed(1))} mln'
            : isEn
                ? '${(v / 1e6).toStringAsFixed(1)}M'
                : '${(v / 1e4).round()} 万';
