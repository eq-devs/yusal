import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// [design], an earlier version of the house in [now], with what has
/// happened on the site since: money paid, goods ordered, received and
/// used, quotes got and how far the work is. Going back to an older plan
/// does not undo a payment. The one definition of what the site wrote down:
/// undo and older versions both go by it.
HouseDocument withSiteRecords(HouseDocument design, HouseDocument now) {
  final then = design.extras.cost;
  final cost = now.extras.cost;
  if (_sameRecords(design, now)) return design;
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
          cost: then.currency != cost.currency && _hasSums(cost)
              ? cost
              : then.copyWith(
                  paid: cost.paid,
                  owned: cost.owned,
                  ownedQty: cost.ownedQty,
                  details: then.details.copyWith(
                      offers: cost.details.offers,
                      events: cost.details.events))));
}

bool _sameList<T>(List<T> a, List<T> b) =>
    identical(a, b) ||
    a.length == b.length &&
        [for (var i = 0; i < a.length; i++) i].every((i) => a[i] == b[i]);

bool _sameMap(Map<String, int> a, Map<String, int> b) =>
    a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

/// Whether both hold the same records, so nothing needs carrying over.
bool _sameRecords(HouseDocument a, HouseDocument b) {
  final (x, y) = (a.extras.cost, b.extras.cost);
  return _sameList(a.extras.schedule, b.extras.schedule) &&
      _sameMap(x.paid, y.paid) &&
      _sameList(x.owned, y.owned) &&
      _sameMap(x.ownedQty, y.ownedQty) &&
      _sameList(x.details.offers, y.details.offers) &&
      _sameList(x.details.events, y.details.events);
}

bool _hasSums(CostSpec c) =>
    c.paid.isNotEmpty ||
    c.details.offers.isNotEmpty ||
    c.details.events.isNotEmpty;

/// Whether [next] is the house of [doc] with only its site records changed.
bool onlySiteRecords(HouseDocument doc, HouseDocument next) =>
    extractDesignState(withSiteRecords(doc, next)) == extractDesignState(next);
