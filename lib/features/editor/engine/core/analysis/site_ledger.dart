import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// The book of the site read out: what is in the store, what is on its way,
/// and what has been paid against what was agreed. Only entries are kept;
/// everything here is added up from them, so an entry sent twice counts
/// once and one taken back leaves no trace in the sums. Pure Dart;
/// quantities are hundredths of the unit, money whole units.

/// One product in the store.
class StoreItem {
  int ordered = 0;
  int received = 0;
  int sentBack = 0;
  int used = 0;
  int putBack = 0;
  int spoiled = 0;
  int leftover = 0;

  /// Ordered and not here yet.
  int onTheWay = 0;
  bool needsReview = false;

  int get onHand => received + putBack + leftover - used - sentBack - spoiled;

  /// What the work has taken, less what came back from it.
  int get spent => used - putBack;
}

/// One contract, or the payments of a stage without one.
class ContractState {
  int agreed = 0;
  int paid = 0;
  int refunded = 0;
  String stage = '';
  String vendor = '';
  int get netPaid => paid - refunded;
  int get outstanding => math.max(0, agreed - netPaid);
  int get overpaid => math.max(0, netPaid - agreed);
}

/// Why an entry cannot be written.
enum EntryProblem {
  /// The same id is in the book already: the entry was sent again.
  repeated,
  nothing,
  noDate,

  /// The store does not have that much.
  notInStore,

  /// More given back than was paid, or than the contract is for.
  tooMuchBack,

  /// It names an entry that is not there, or is already taken back.
  noSuchEntry,

  /// Taking it back would leave less than nothing of what came after.
  needed,
}

class SiteLedger {
  SiteLedger._(this.items, this.contracts, this.reversed, this.openOrders);

  factory SiteLedger.of(List<SiteEvent> events) {
    final seen = <String>{};
    final once = [
      for (final e in events)
        if (seen.add(e.id)) e
    ];
    final reversed = {
      for (final e in once)
        if (e.kind == SiteEventKind.reverse) e.ref
    };
    final items = <String, StoreItem>{};
    final contracts = <String, ContractState>{};
    // Orders by id: the product and what of it has not come.
    final waiting = {
      for (final e in once)
        if (e.kind == SiteEventKind.order && !reversed.contains(e.id)) e.id: e
    };
    final disputed = <String>{};
    final came = <String, int>{};
    for (final e in once) {
      if (reversed.contains(e.id) || e.kind == SiteEventKind.reverse) continue;
      if (goodsEvents.contains(e.kind)) {
        final key = itemOf(e);
        final i = items[key] ??= StoreItem();
        final q = e.quantity;
        switch (e.kind) {
          case SiteEventKind.order:
            i.ordered += q;
          case SiteEventKind.receive:
            i.received += q;
            if (e.ref.isNotEmpty) {
              final order = waiting[e.ref];
              final received = (came[e.ref] ?? 0) + q;
              if (order == null ||
                  !_matches(order, e) ||
                  received > order.quantity) {
                disputed.add(key);
                if (order != null) disputed.add(itemOf(order));
              }
              came[e.ref] = received;
            }
          case SiteEventKind.sendBack:
            i.sentBack += q;
          case SiteEventKind.use:
            i.used += q;
          case SiteEventKind.putBack:
            i.putBack += q;
          case SiteEventKind.spoil:
            i.spoiled += q;
          case SiteEventKind.leftover:
            i.leftover += q;
          default:
        }
        continue;
      }
      // Money without a contract is kept by its stage.
      final id = e.kind == SiteEventKind.contract
          ? e.id
          : e.ref.isNotEmpty
              ? e.ref
              : 'stage:${e.stage}';
      final c = contracts[id] ??= ContractState();
      if (e.stage.isNotEmpty) c.stage = e.stage;
      if (e.vendor.isNotEmpty) c.vendor = e.vendor;
      switch (e.kind) {
        case SiteEventKind.contract || SiteEventKind.change:
          c.agreed += e.amount;
        case SiteEventKind.pay:
          c.paid += e.amount;
        case SiteEventKind.refund:
          c.refunded += e.amount;
        default:
      }
    }
    final open = <String, int>{};
    // A legacy receipt may have been attached to a completed order.
    // Do not promise stock on another order until it is reconciled.
    for (final id in disputed) {
      items[id]!.needsReview = true;
    }
    for (final e in waiting.values) {
      final key = itemOf(e);
      final left = e.quantity - (came[e.id] ?? 0);
      if (left > 0 && !disputed.contains(key)) {
        open[e.id] = left;
        items[key]!.onTheWay += left;
      }
    }
    return SiteLedger._(Map.unmodifiable(items), Map.unmodifiable(contracts),
        Set.unmodifiable(reversed), Map.unmodifiable(open));
  }

  /// By product and size, and by contract.
  final Map<String, StoreItem> items;
  final Map<String, ContractState> contracts;

  /// Entries taken back.
  final Set<String> reversed;

  /// Order id to undelivered quantity, in hundredths of its original unit.
  final Map<String, int> openOrders;

  int get paid => contracts.values.fold(0, (s, c) => s + c.netPaid);
  int get outstanding => contracts.values
      .where((c) => c.agreed > 0)
      .fold(0, (s, c) => s + c.outstanding);

  /// Net payments by stage of the building.
  Map<String, int> get paidByStage {
    final out = <String, int>{};
    for (final c in contracts.values) {
      if (c.netPaid != 0) out[c.stage] = (out[c.stage] ?? 0) + c.netPaid;
    }
    return out;
  }

  /// How much of [needed] of [item] is still to be ordered. What there is
  /// goes to the earlier stages first, which need [before] of it. Without
  /// [coming] what is ordered and not here counts as missing.
  double stillToOrder(String item, double needed,
      {double before = 0, bool coming = true}) {
    if (before > 0) {
      return stillToOrder(item, before + needed, coming: coming) -
          stillToOrder(item, before, coming: coming);
    }
    final i = items[item];
    return i == null
        ? needed
        : stillShort(needed,
            used: math.max(0, i.spent) / 100,
            free: math.max(0, i.onHand) / 100,
            onTheWay: coming ? i.onTheWay / 100 : 0);
  }
}

bool _matches(SiteEvent order, SiteEvent receipt) =>
    order.kind == SiteEventKind.order &&
    itemOf(order) == itemOf(receipt) &&
    order.unit == receipt.unit &&
    (order.vendor.isEmpty ||
        receipt.vendor.isEmpty ||
        order.vendor.trim() == receipt.vendor.trim());

/// The product an entry is about, as the shopping list calls it.
String itemOf(SiteEvent e) =>
    e.detail.isEmpty ? e.item : '${e.item}/${e.detail}';

/// Whether [e] can be written into [events]; null when it can.
EntryProblem? entryProblem(List<SiteEvent> events, SiteEvent e) {
  if (events.any((x) => x.id == e.id)) return EntryProblem.repeated;
  if (DateTime.tryParse(e.date) == null || e.date.length != 10) {
    return EntryProblem.noDate;
  }
  final now = SiteLedger.of(events);
  if (e.kind == SiteEventKind.reverse) {
    final target = events.where((x) => x.id == e.ref).firstOrNull;
    if (target == null ||
        target.kind == SiteEventKind.reverse ||
        now.reversed.contains(e.ref)) {
      return EntryProblem.noSuchEntry;
    }
    // A contract with payments on it, or an order with goods come from it,
    // is taken back after them.
    if (events.any((x) =>
        x.ref == e.ref &&
        x.kind != SiteEventKind.reverse &&
        !now.reversed.contains(x.id))) {
      return EntryProblem.needed;
    }
  } else if (goodsEvents.contains(e.kind)) {
    if (e.item.isEmpty || e.quantity <= 0) return EntryProblem.nothing;
  } else if (e.amount == 0 ||
      (e.amount < 0 && e.kind != SiteEventKind.change)) {
    return EntryProblem.nothing;
  }
  final named = e.kind == SiteEventKind.receive ||
      e.kind == SiteEventKind.change ||
      e.kind == SiteEventKind.pay ||
      e.kind == SiteEventKind.refund;
  if (named &&
      (e.ref.isNotEmpty || e.kind == SiteEventKind.change) &&
      (now.reversed.contains(e.ref) || !events.any((x) => x.id == e.ref))) {
    return EntryProblem.noSuchEntry;
  }
  if (named && e.ref.isNotEmpty) {
    final target = events.firstWhere((x) => x.id == e.ref);
    if (e.kind == SiteEventKind.receive) {
      if (!_matches(target, e) || e.quantity > (now.openOrders[e.ref] ?? 0)) {
        return EntryProblem.noSuchEntry;
      }
    } else if (target.kind != SiteEventKind.contract) {
      return EntryProblem.noSuchEntry;
    }
  }
  // What the book would say with it in.
  final then = SiteLedger.of([...events, e]);
  for (final MapEntry(:key, value: i) in then.items.entries) {
    if (i.onHand < 0 && i.onHand < (now.items[key]?.onHand ?? 0)) {
      return e.kind == SiteEventKind.reverse
          ? EntryProblem.needed
          : EntryProblem.notInStore;
    }
    if (i.spent < 0) return EntryProblem.nothing;
  }
  for (final c in then.contracts.values) {
    if (c.netPaid < 0) {
      return e.kind == SiteEventKind.reverse
          ? EntryProblem.needed
          : EntryProblem.tooMuchBack;
    }
    if (c.agreed < 0) return EntryProblem.tooMuchBack;
  }
  return null;
}

/// What the house will have cost when it is done: what is paid, what is
/// agreed and not paid, and for each stage the part of its estimate that
/// nothing agreed or paid covers yet. The reserve not used is counted
/// apart. [before] is what was written down as paid before the book.
({int spent, int committed, int forecast, int reserve, int total}) atCompletion(
    SiteLedger book, Map<String, double> stages, int reserve,
    {Map<String, int> before = const {}}) {
  final spent = before.values.fold(book.paid, (s, v) => s + v);
  final covered = <String, int>{...before};
  for (final c in book.contracts.values) {
    covered[c.stage] = (covered[c.stage] ?? 0) + math.max(c.agreed, c.netPaid);
  }
  var forecast = 0;
  var over = 0;
  for (final e in stages.entries) {
    final left = roundMoney(e.value) - (covered[e.key] ?? 0);
    left > 0 ? forecast += left : over -= left;
  }
  // A stage that ran over eats the reserve first.
  final free = math.max(0, reserve - over);
  return (
    spent: spent,
    committed: book.outstanding,
    forecast: forecast,
    reserve: free,
    total: spent + book.outstanding + forecast + free
  );
}
