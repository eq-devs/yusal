import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';

/// The money the family means to spend against the estimate, for the house
/// and for each stage. Pure Dart.

class BudgetRoom {
  const BudgetRoom(
      {required this.limit,
      required this.amount,
      this.missing = 0,
      this.gaps = 0});
  final int limit;

  /// What the estimate comes to, whole money.
  final int amount;

  /// Products without a price: the room is that of what is known.
  final int missing;

  /// Parts that hold the house up and are not counted.
  final int gaps;

  /// Left of the limit; less than nothing when it is passed.
  int get room => limit - amount;
  bool get over => room < 0;
}

/// Room under [limit] for a house estimated at [amount].
BudgetRoom budgetRoom(int limit, num amount, {int missing = 0, int gaps = 0}) =>
    BudgetRoom(
        limit: limit, amount: roundMoney(amount), missing: missing, gaps: gaps);

/// Room in every stage with a limit, its share of the reserve included.
Map<String, BudgetRoom> stageRooms(CostEstimate e, Map<String, int> limits) {
  return {
    for (final s in costStages)
      if (limits[s] case final limit?)
        s: budgetRoom(limit, e.stageTotal(s) * (1 + e.reserveShare),
            missing: {
              for (final l in e.lines)
                if (l.stage == s) ...l.missing
            }.length,
            gaps: e.gapsIn(s).length)
  };
}
