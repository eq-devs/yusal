import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_journey.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';

/// The estimate as a price list of the house: the stages of the building in
/// their numbered order, and the products it takes, each with where it goes.
/// Both add up to the same total. Nothing is estimated here. Pure Dart.

/// The stages in the order they are built, moving in last. A stage keeps its
/// number whether or not the estimate prices it.
final quoteOrder = [...stageCosts.keys, 'handover'];

int stageNumber(String stage) => quoteOrder.indexOf(stage) + 1;

/// The stage of the schedule a line of the estimate is paid in.
String? stageOfLine(String key) {
  for (final s in stageCosts.entries) {
    if (s.value.contains(key)) return s.key;
  }
  return null;
}

/// What is counted at the counter: whole packs, whole pieces, or the unit
/// itself, and the word for it.
(double, String) goodsCountOf(MaterialCost c) {
  final l = c.line;
  if (l.packs != null && l.pack.isNotEmpty) return (l.packs! + 0.0, l.pack);
  if (l.unit == 'pcs') return ((l.quantity - 1e-6).ceilToDouble(), 'pcs');
  return (c.quantity, c.unit);
}

/// One product over the whole house, or over one stage of it.
class QuoteGood {
  QuoteGood(this.rows);

  /// What is bought for each stage, in the order of the stages.
  final List<MaterialCost> rows;

  MaterialCost get first => rows.first;
  String get id => first.line.id;
  String get key => first.line.key;
  String get detail => first.line.detail;
  double get total => rows.fold(0.0, (s, c) => s + c.total);
  double get count => rows.fold(0.0, (s, c) => s + goodsCountOf(c).$1);
  String get unit => goodsCountOf(first).$2;
  bool get priced => rows.every((c) => c.price != null);
  BuyGroup get group => BuyGroup(rows);

  /// The same product as [stage] alone takes it; null when it takes none.
  QuoteGood? at(String stage) {
    final own = [
      for (final c in rows)
        if (stageOfLine(c.line.stage) == stage) c
    ];
    return own.isEmpty ? null : QuoteGood(own);
  }

  List<String> get stages => {
        for (final c in rows) stageOfLine(c.line.stage) ?? c.line.stage
      }.toList();

  /// The parts of the house it goes into.
  Set<String> get parts => {
        for (final c in rows)
          for (final p in c.line.parts.entries)
            if (p.value > 0) p.key
      };
}

/// The products of [e], or of one [stage] of it, the dearest first; those
/// without a price come first of all, for they are what is not known.
List<QuoteGood> quoteGoods(CostEstimate e, [String? stage]) {
  final by = <String, List<MaterialCost>>{};
  for (final c in e.purchases) {
    if (stage != null && stageOfLine(c.line.stage) != stage) continue;
    (by[c.line.id] ??= []).add(c);
  }
  return [for (final rows in by.values) QuoteGood(rows)]..sort((a, b) =>
      a.priced == b.priced ? b.total.compareTo(a.total) : (a.priced ? 1 : -1));
}

/// A product more or less of after a change. [was] and [now] are the sizes
/// when one size took the place of another.
class GoodsChange {
  const GoodsChange(
      {required this.key,
      required this.detail,
      required this.unit,
      required this.count,
      required this.amount,
      this.was,
      this.now});
  final String key;
  final String detail;
  final String unit;
  final double count;
  final double amount;
  final String? was;
  final String? now;
  bool get swapped => was != null;
}

/// What sets one estimate apart from another.
class QuoteChange {
  const QuoteChange(
      {required this.delta, required this.stages, required this.goods});
  final double delta;

  /// By stage and by product, the biggest first.
  final List<(String, double)> stages;
  final List<GoodsChange> goods;
}

QuoteChange quoteChange(CostEstimate a, CostEstimate b) {
  final (was, now) = (stageBudgets(a), stageBudgets(b));
  final stages = [
    for (final s in stageCosts.keys)
      if (((now[s] ?? 0) - (was[s] ?? 0)).abs() >= 0.5)
        (s, (now[s] ?? 0) - (was[s] ?? 0))
  ]..sort((x, y) => y.$2.abs().compareTo(x.$2.abs()));
  final before = {for (final g in quoteGoods(a)) g.id: g};
  final after = {for (final g in quoteGoods(b)) g.id: g};
  final gone = <QuoteGood>[];
  final come = <QuoteGood>[];
  final goods = <GoodsChange>[];
  for (final id in {...before.keys, ...after.keys}) {
    final (p, q) = (before[id], after[id]);
    if (p == null) {
      come.add(q!);
    } else if (q == null) {
      gone.add(p);
    } else if ((q.count - p.count).abs() >= 0.05 ||
        (q.total - p.total).abs() >= 0.5) {
      goods.add(GoodsChange(
          key: q.key,
          detail: q.detail,
          unit: q.unit,
          count: q.count - p.count,
          amount: q.total - p.total));
    }
  }
  // One size in the place of another is one change, not two.
  for (final q in come) {
    final p = gone
        .where((p) =>
            p.key == q.key &&
            p.unit == 'pcs' &&
            q.unit == 'pcs' &&
            (p.count - q.count).abs() < 0.01)
        .firstOrNull;
    if (p != null) gone.remove(p);
    goods.add(GoodsChange(
        key: q.key,
        detail: q.detail,
        unit: q.unit,
        count: q.count - (p?.count ?? 0),
        amount: q.total - (p?.total ?? 0),
        was: p?.detail,
        now: p == null ? null : q.detail));
  }
  for (final p in gone) {
    goods.add(GoodsChange(
        key: p.key,
        detail: p.detail,
        unit: p.unit,
        count: -p.count,
        amount: -p.total));
  }
  goods.sort((x, y) => y.amount.abs().compareTo(x.amount.abs()));
  return QuoteChange(delta: b.total - a.total, stages: stages, goods: goods);
}

/// The stage a part of the house is built in: the one its form first stands
/// at, or, for what has no form, the one it is paid in.
String? stageOfPart(CostEstimate e, String part, String Function(CostLine) of) {
  for (final s in costJourney(e).stops) {
    if (s.fresh.contains(part)) return s.stage;
  }
  final sums = <String, double>{};
  for (final l in e.lines) {
    if (of(l) != part) continue;
    final s = stageOfLine(l.stage);
    if (s != null) sums[s] = (sums[s] ?? 0) + l.total + e.lineLabour(l);
  }
  if (sums.isEmpty) return null;
  return sums.entries.reduce((a, b) => b.value > a.value ? b : a).key;
}
