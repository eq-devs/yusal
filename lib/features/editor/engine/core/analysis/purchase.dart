import 'dart:math' as math;

/// How a need becomes something bought: whole packs or loose, the least a
/// supplier sells, what is left over, and how one amount is shared out so
/// that the shares add up to it again. Every list and every total goes
/// through here, so rounding happens in one place. Pure Dart.

/// Quantities that differ by less than this are the same quantity: a need
/// of 200.0000001 blocks is 200 blocks.
const quantitySlack = 1e-6;

/// Money past this no longer survives as a whole number on the web.
const maxMoney = 9007199254740991;

/// [v] rounded to whole units of money, halves away from zero, so a refund
/// rounds the way the payment did. Throws on what is not an amount.
int roundMoney(num v) {
  if (!v.isFinite || v.abs() > maxMoney) {
    throw ArgumentError.value(v, 'v', 'not an amount of money');
  }
  return v.round();
}

int ceilWhole(double v) => (v - quantitySlack).ceil();

/// What is bought for a need.
class Purchase {
  const Purchase(
      {required this.need, required this.quantity, this.packs, this.loose = 0});

  /// What the work takes, its waste included.
  final double need;

  /// What is paid for, in the same unit.
  final double quantity;

  /// Whole packs, or null when it is sold loose.
  final int? packs;

  /// Pieces outside the whole packs, when a pack may be opened.
  final double loose;

  double get spare => math.max(0, quantity - need);
}

/// Buys [need]. With a [pack] size only whole packs are sold unless
/// [divisible]; [minimum] is the least a supplier sells and [step] what the
/// quantity goes up by. Nothing is bought for a need of nothing, whatever
/// the minimum is.
Purchase buy(double need,
    {double? pack,
    bool divisible = false,
    double minimum = 0,
    double step = 0}) {
  if (!need.isFinite || need < 0) {
    throw ArgumentError.value(need, 'need', 'not a quantity');
  }
  if (pack != null && !(pack > 0)) {
    throw ArgumentError.value(pack, 'pack', 'not a pack');
  }
  if (need <= quantitySlack) return const Purchase(need: 0, quantity: 0);
  var want = math.max(need, minimum);
  if (step > 0) want = ceilWhole(want / step) * step;
  if (pack == null) return Purchase(need: need, quantity: want);
  if (divisible) {
    final full = ((want + quantitySlack) / pack).floor();
    return Purchase(
        need: need,
        quantity: want,
        packs: full,
        loose: math.max(0, want - full * pack));
  }
  final packs = ceilWhole(want / pack);
  return Purchase(need: need, quantity: packs * pack, packs: packs);
}

/// What is still short of [needed]: what the work has already [used], what
/// the store has free and what is on its way are each taken off once.
double stillShort(double needed,
        {double used = 0, double free = 0, double onTheWay = 0}) =>
    math.max(0, needed - used - free - onTheWay);

/// [total] shared out by [weights] in whole units that add up to [total]:
/// the shares left over go to the largest remainders, ties to the first.
List<int> shareOut(int total, List<double> weights) {
  if (weights.isEmpty) return const [];
  final sum = weights.fold(0.0, (s, w) => s + math.max(0, w));
  if (sum <= 0) {
    return [for (var i = 0; i < weights.length; i++) i == 0 ? total : 0];
  }
  final sign = total < 0 ? -1 : 1;
  final whole = total.abs();
  final exact = [for (final w in weights) whole * math.max(0.0, w) / sum];
  final out = [for (final e in exact) e.floor()];
  var left = whole - out.fold(0, (s, v) => s + v);
  final order = [for (var i = 0; i < weights.length; i++) i]..sort((a, b) {
      final d = (exact[b] - out[b]).compareTo(exact[a] - out[a]);
      return d != 0 ? d : a.compareTo(b);
    });
  for (var i = 0; left > 0; i = (i + 1) % order.length) {
    if (weights[order[i]] <= 0) continue;
    out[order[i]]++;
    left--;
  }
  return [for (final v in out) v * sign];
}
