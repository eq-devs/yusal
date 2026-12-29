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
List<LandedOffer> compareOffers(double need, List<Offer> offers, String today) {
  final out = <LandedOffer>[];
  for (final o in offers) {
    if (o.problem != null || need <= 0) continue;
    final bought = buy(need,
            pack: o.pack > 0 ? o.pack / 100 : null, minimum: o.minimum / 100)
        .quantity;
    // The price of the highest quantity reached.
    final from = o.prices.keys
        .where((k) => k <= bought * 100 + quantitySlack)
        .fold(-1, (a, b) => b > a ? b : a);
    if (from < 0) continue;
    final price = o.prices[from]!;
    out.add(LandedOffer(
        offer: o,
        quantity: bought,
        price: price,
        goods: roundMoney(bought * price),
        gaps: {
          if (o.delivery == null) OfferGap.delivery,
          if (o.taxIncluded != true) OfferGap.tax,
          if (o.validUntil.isNotEmpty && o.validUntil.compareTo(today) < 0)
            OfferGap.expired,
        }));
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
