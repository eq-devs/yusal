import 'dart:math' as math;

import 'package:yusal/features/editor/engine/core/analysis/build_schedule.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_scope.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// One estimate read three ways: by part, by stage and as a list to buy.
/// The pages differ in what they add up, never in what they add: each sum
/// is made of the same four things, so one page's figure is found again on
/// the next. Pure Dart.

/// What a sum of the estimate is made of.
class CostMakeup {
  const CostMakeup(
      {required this.materials,
      required this.services,
      required this.labour,
      required this.reserve});

  /// The products of the shopping list.
  final double materials;

  /// What is paid for whole and is no product: digging, lorries, fees.
  final double services;
  final double labour;
  final double reserve;

  /// What a part of the house is budgeted at: all but the reserve.
  double get before => materials + services + labour;
  double get total => before + reserve;
}

/// What the lines of [stages] come to, the reserve spread over them as
/// [stageBudgets] spreads it; of every line when [stages] is null, and
/// then the reserve is the estimate's own.
CostMakeup costMakeup(CostEstimate e, [Iterable<String>? stages]) {
  var materials = 0.0;
  var services = 0.0;
  var labour = 0.0;
  for (final l in e.lines) {
    if (stages != null && !stages.contains(l.stage)) continue;
    final list = math.min(l.total, l.kit.fold(0.0, (s, k) => s + k.amount));
    materials += list;
    services += l.total - list;
    labour += e.lineLabour(l);
  }
  final before = materials + services + labour;
  return CostMakeup(
      materials: materials,
      services: services,
      labour: labour,
      reserve: stages == null ? e.contingency : before * e.reserveShare);
}

/// A product of a line of the estimate, as the list writes it: how much of
/// what is bought this line takes, at the price it is bought at.
typedef KitShare = ({MaterialCost product, double quantity, int amount});

List<KitShare> kitShares(CostLine l) => [
      for (final k in l.kit)
        (
          product: k.product,
          quantity: k.product.full <= 0
              ? 0
              : k.product.quantity * k.amount / k.product.full,
          amount: k.amount
        )
    ];

/// One product bought the same way for several stages: a row of the list.
class BuyGroup {
  const BuyGroup(this.rows);

  /// The rows it is made of, in the order of the stages.
  final List<MaterialCost> rows;
  MaterialCost get first => rows.first;
  bool get merged => rows.length > 1;

  /// What is paid for, in the unit of the price, and what it comes to:
  /// the sums of the rows, so nothing is rounded a second time.
  double get quantity => rows.fold(0.0, (s, c) => s + c.quantity);
  double get total => rows.fold(0.0, (s, c) => s + c.total);
}

/// [rows] with the same product, sold by the same unit at the same price
/// from the same source and with the same share brought by a contractor,
/// put together. A product without a price stays a row of its own.
List<BuyGroup> mergePurchases(Iterable<MaterialCost> rows) {
  final groups = <Object, List<MaterialCost>>{};
  for (final c in rows) {
    final Object key = c.price == null
        ? c
        : (
            c.line.id,
            c.unit,
            c.price,
            c.source,
            c.quote?.source,
            c.quote?.date,
            c.covered,
            c.includesLabour,
            c.line.waste,
            c.line.packSize,
          );
    (groups[key] ??= []).add(c);
  }
  return [for (final g in groups.values) BuyGroup(g)];
}

/// Whether the prices of the estimate come from more than one place. With
/// one source it is said once for the page; only with several does each
/// amount need its own mark.
bool pricesMixed(CostEstimate e) {
  final seen = <PriceSource>{};
  for (final l in e.lines) {
    if (l.custom) continue;
    if (l.mix.isNotEmpty) {
      seen.addAll(l.mix.keys);
    } else {
      seen.add(l.source);
    }
  }
  for (final c in e.purchases) {
    if (c.price != null) seen.add(c.source);
  }
  return seen.length > 1;
}

/// The stages of the schedule an estimate of [scope] leaves out.
List<String> stagesLeftOut(CostScope scope) => [
      for (final s in stageCosts.entries)
        if (!s.value.any((k) => stageInScope(scope, k))) s.key
    ];

/// What the house would come to with [command] done to its estimate, on
/// the same walls: null where the design refuses it.
double? totalAfter(HouseDocument doc, DerivedHouse derived, String command,
    Map<String, Object?> args,
    {required PriceBook? book,
    required Currency currency,
    required String today}) {
  final done = executeCommand(
      extractDesignState(doc),
      DesignCommand(command, args),
      CommandContext(newId: () => '', now: () => today));
  if (done is! Applied) return null;
  return estimateCost(composeDocument(doc.meta, done.newState), derived,
          currency: currency, book: book, today: today)
      .total;
}
