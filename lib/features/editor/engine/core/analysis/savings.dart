import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/offers.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_timber.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// Ways to pay less for the house as it is drawn, each worked out again
/// for the whole house: a supplier's quote already in hand, a board length
/// that wastes less, another material. The first two change nothing about
/// the house and come first. None saves by losing a price, leaving work
/// out or lowering what the design asks for. Pure Dart.

enum SavingKind { offer, stock, choice }

class Saving {
  const Saving(
      {required this.kind,
      required this.delta,
      required this.commands,
      this.product,
      this.offer,
      this.from = 0,
      this.to = 0,
      this.choice,
      this.examplePrice = false});
  final SavingKind kind;

  /// What it does to the whole budget, less than nothing.
  final double delta;

  /// What makes it so, all in one step.
  final List<(String, Map<String, dynamic>)> commands;

  /// The product an offer is for, and the offer.
  final MaterialCost? product;
  final LandedOffer? offer;

  /// Board lengths now and then, mm.
  final int from;
  final int to;
  final CostChoice? choice;

  /// Worked out from more example prices than now: to be asked for first.
  final bool examplePrice;
}

/// Lengths boards are commonly sold in, mm.
const boardLengths = [3000, 4000, 4500, 5000, 6000];

/// Every saving, the ones that keep the house as it is first, then the
/// biggest. They are not to be added up: each is worked out by itself.
/// [need] is how much of a product is still to be bought, in its price's
/// unit; [today] is YYYY-MM-DD.
List<Saving> findSavings(
    HouseDocument doc, DerivedHouse derived, CostEstimate now,
    {required List<CostChoice> choices,
    required double Function(MaterialCost) need,
    required String today,
    PriceBook? book}) {
  final cur = now.currency;
  var id = 0;
  (HouseDocument, CostEstimate)? after(
      List<(String, Map<String, dynamic>)> commands) {
    var state = extractDesignState(doc);
    for (final (kind, args) in commands) {
      final r = executeCommand(
          state,
          DesignCommand(kind, args),
          CommandContext(
              newId: () => 'saving${id++}', now: () => doc.meta.updatedAt));
      if (r is! Applied) return null;
      state = r.newState;
    }
    final then = composeDocument(doc.meta, state);
    return (
      then,
      estimateCost(then, derived,
          currency: cur, book: book, today: today, keepQuotes: now.quotesInUse)
    );
  }

  final out = <Saving>[];
  // Cheaper only because a price went missing, or because one that was
  // given fell back to an example, is not cheaper.
  final given = {
    for (final c in now.purchases)
      if (c.source != PriceSource.example) quoteKey(c.line): c.price!
  };
  bool fair(CostEstimate e) =>
      e.missing.length <= now.missing.length &&
      e.gaps.length <= now.gaps.length &&
      !e.purchases.any((c) =>
          c.source == PriceSource.example &&
          (c.price ?? 0) < (given[quoteKey(c.line)] ?? 0));
  final details = doc.extras.cost.details;
  final offered = <String>{};
  for (final c in now.purchases) {
    if (c.covered >= 1 || !offered.add(c.line.id)) continue;
    final mine = [
      for (final o in details.offers)
        if (o.item == c.line.key &&
            o.detail == c.line.detail &&
            o.unit == c.unit)
          o
    ];
    if (mine.isEmpty) continue;
    final raw = need(c);
    final best =
        compareOffers(raw, mine, today, defaultPack: c.defaultPack).firstOrNull;
    if (best == null || !best.complete || best.price == c.price) continue;
    final commands = offerCommands(doc, now, c, best);
    final e = after(commands)?.$2;
    if (e == null || !fair(e)) continue;
    // Repricing the original packs alone misses the supplier minimum,
    // extra packs needed for a discount and the one-off delivery charge.
    final usual = buy(raw, pack: c.defaultPack).quantity;
    final difference = best.total - roundMoney(usual * best.price);
    if (c.price != null && best.total >= roundMoney(usual * c.price!)) {
      continue;
    }
    // What is ordered or in stock is paid for already: the new price
    // saves only on the rest, while a lorry saved is saved whole.
    final repriced = after([commands.first])!.$2.total;
    final whole = c.inPriceUnits(now.purchases
        .where((p) => p.line.id == c.line.id)
        .fold(0.0, (s, p) => s + p.ownerNeed));
    final left = whole <= 0 ? 0.0 : (raw / whole).clamp(0.0, 1.0);
    final delta =
        (repriced - now.total) * left + (e.total - repriced) + difference;
    if (delta < -0.5) {
      out.add(Saving(
          kind: SavingKind.offer,
          delta: delta,
          commands: commands,
          product: c,
          offer: best));
    }
  }

  final timber = roofTimber(doc);
  if (timber != null && !details.skipped.contains('roofFrame')) {
    Saving? best;
    for (final l in boardLengths) {
      if (l == details.timber.stock) continue;
      final commands = [
        (
          'SetCostDetails',
          <String, dynamic>{
            'details': {
              'timber': {...details.timber.toJson(), 'stock': l}
            }
          }
        )
      ];
      final made = after(commands);
      if (made == null) continue;
      final (then, e) = made;
      // Shorter boards must still make every piece the longer ones do.
      if (!fair(e) || roofTimber(then)!.impossible > timber.impossible) {
        continue;
      }
      final delta = e.total - now.total;
      if (delta < -0.5 && (best == null || delta < best.delta)) {
        best = Saving(
            kind: SavingKind.stock,
            delta: delta,
            commands: commands,
            from: details.timber.stock,
            to: l);
      }
    }
    if (best != null) out.add(best);
  }

  for (final c in savingIdeas(choices, doc: doc)) {
    final (kind, args) = c.command;
    final e = after([(kind, args)])?.$2;
    if (e == null || !fair(e)) continue;
    out.add(Saving(
        kind: SavingKind.choice,
        delta: e.total - now.total,
        commands: [(kind, args)],
        choice: c,
        examplePrice: e.examplePrices > now.examplePrices));
  }
  bool same(Saving s) => s.kind != SavingKind.choice;
  return out
    ..sort((a, b) =>
        same(a) != same(b) ? (same(a) ? -1 : 1) : a.delta.compareTo(b.delta));
}

/// What taking [o] for [c] does: its price for this very product, and no
/// lorry for what the supplier brings.
List<(String, Map<String, dynamic>)> offerCommands(
    HouseDocument doc, CostEstimate now, MaterialCost c, LandedOffer o) {
  final delivered = doc.extras.cost.details.delivered;
  return [
    ('SetCost', {'priceKey': ownPriceKey(now.purchases, c), 'price': o.price}),
    if (o.offer.delivery == 0 && !delivered.contains(c.line.key))
      (
        'SetCostDetails',
        {
          'details': {
            'delivered': [...delivered, c.line.key]
          }
        }
      ),
  ];
}
