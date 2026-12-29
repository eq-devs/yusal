import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// [design], an earlier version of the house in [now], with what has
/// happened on the site since: money paid, goods ordered, received and
/// used, quotes got and how far the work is. Going back to an older plan
/// does not undo a payment.
HouseDocument withSiteRecords(HouseDocument design, HouseDocument now) {
  final then = design.extras.cost;
  final cost = now.extras.cost;
  return HouseDocument(
      meta: design.meta,
      mainEntranceOpeningId: design.mainEntranceOpeningId,
      defaults: design.defaults,
      footprint: design.footprint,
      axes: design.axes,
      floors: design.floors,
      roof: design.roof,
      extras: design.extras.copyWith(
          schedule: now.extras.schedule,
          // Sums are in the money they were written in: with another one,
          // the prices of now stay with them.
          cost: then.currency != cost.currency
              ? cost
              : then.copyWith(
                  paid: cost.paid,
                  owned: cost.owned,
                  ownedQty: cost.ownedQty,
                  details: then.details.copyWith(
                      offers: cost.details.offers,
                      events: cost.details.events))));
}
