import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// Suppliers' quotes for one product side by side, by what it costs on the
/// site: the packs and least order each sells, the price at that quantity
/// and what bringing it costs. A quote that leaves something unsaid is
/// never put ahead of one that says it all. Pure Dart.

enum OfferGap { delivery, tax, expired }

class LandedOffer {
  const LandedOffer(
      {required this.offer,
      required this.quantity,
      required this.price,
      required this.goods,
      required this.gaps});
  final Offer offer;

  /// Paid for, in the offer's unit, and the price at that quantity.
  final double quantity;
  final int price;
  final int goods;

  /// What the quote does not say, or that it no longer holds.
  final Set<OfferGap> gaps;

  /// On the site, as far as is known.
  int get total => goods + (offer.delivery ?? 0);
  bool get complete => gaps.isEmpty;
}

/// [offers] for [need], the cheapest complete one first, then those with
/// something to ask about, then those out of date. [today] is YYYY-MM-DD.
List<LandedOffer> compareOffers(double need, List<Offer> offers, String today,
    {double? defaultPack}) {
  final out = <LandedOffer>[];
  for (final o in offers) {
    if (o.problem != null || need <= 0) continue;
    final pack = o.pack > 0 ? o.pack / 100 : defaultPack;
    final least = buy(need, pack: pack, minimum: o.minimum / 100).quantity;
    final tiers = o.prices.keys.toList()..sort();
    if (tiers.first > least * 100 + quantitySlack) continue;
    // A larger order can cost less. Rounding up to a pack may cross
    // several thresholds, so use the rate at the actual paid quantity.
    LandedOffer? best;
    var index = 0;
    for (final tier in tiers) {
      final qty = buy(least, pack: pack, minimum: tier / 100).quantity;
      while (index + 1 < tiers.length &&
          tiers[index + 1] <= qty * 100 + quantitySlack) {
        index++;
      }
      final price = o.prices[tiers[index]]!;
      if (qty * price > maxMoney) continue;
      final candidate = LandedOffer(
          offer: o,
          quantity: qty,
          price: price,
          goods: roundMoney(qty * price),
          gaps: {
            if (o.delivery == null) OfferGap.delivery,
            if (o.taxIncluded != true) OfferGap.tax,
            if (o.validUntil.isNotEmpty && o.validUntil.compareTo(today) < 0)
              OfferGap.expired,
          });
      if (best == null || candidate.total < best.total) best = candidate;
    }
    if (best != null) out.add(best);
  }
  int rank(LandedOffer l) => l.gaps.contains(OfferGap.expired)
      ? 2
      : l.complete
          ? 0
          : 1;
  return out
    ..sort((a, b) => rank(a) != rank(b)
        ? rank(a) - rank(b)
        : a.total != b.total
            ? a.total.compareTo(b.total)
            : a.offer.days != b.offer.days
                ? a.offer.days.compareTo(b.offer.days)
                : a.offer.id.compareTo(b.offer.id));
}
