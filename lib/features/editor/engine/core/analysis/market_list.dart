import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart'
    show costStages;
import 'package:yusal/features/editor/engine/core/analysis/cost_story.dart';
import 'package:yusal/features/editor/engine/core/analysis/deliveries.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// The shopping list as it is taken to the market: what is bought where,
/// counted the way it is loaded, and what is bought already. Quantities
/// are those of the list; nothing is estimated here but the lorries,
/// which are always said to be about so many. Pure Dart.

/// Where a product is bought, in the order they are listed.
enum Shop {
  concrete,
  metal,
  quarry,
  building,
  roofing,
  openings,
  services,
  finish
}

/// What a product looks like, for the small picture beside it.
enum GoodsLook {
  bar,
  concrete,
  heap,
  board,
  sheet,
  roll,
  wire,
  block,
  bag,
  can,
  frame,
  pipe,
  tile,
  piece
}

const _goods = <String, (Shop, GoodsLook)>{
  'concrete': (Shop.concrete, GoodsLook.concrete),
  'rebar': (Shop.metal, GoodsLook.bar),
  'tieWire': (Shop.metal, GoodsLook.wire),
  'mesh': (Shop.building, GoodsLook.roll),
  'sand': (Shop.quarry, GoodsLook.heap),
  'gravel': (Shop.quarry, GoodsLook.heap),
  'crushedStone': (Shop.quarry, GoodsLook.heap),
  'cement': (Shop.building, GoodsLook.bag),
  'glue': (Shop.building, GoodsLook.bag),
  'adhesive': (Shop.building, GoodsLook.bag),
  'render': (Shop.building, GoodsLook.bag),
  'brick': (Shop.building, GoodsLook.block),
  'fireBrick': (Shop.building, GoodsLook.block),
  'blockAerated': (Shop.building, GoodsLook.block),
  'blockCinder': (Shop.building, GoodsLook.block),
  'brickSilicate': (Shop.building, GoodsLook.block),
  'brickConcrete': (Shop.building, GoodsLook.block),
  'blockFoam': (Shop.building, GoodsLook.block),
  'blockSand': (Shop.building, GoodsLook.block),
  'blockClaydite': (Shop.building, GoodsLook.block),
  'blockPolystyrene': (Shop.building, GoodsLook.block),
  'blockCeramic': (Shop.building, GoodsLook.block),
  'lintelPrecast': (Shop.building, GoodsLook.board),
  'formBoard': (Shop.building, GoodsLook.board),
  'timber': (Shop.building, GoodsLook.board),
  'timberBracket': (Shop.building, GoodsLook.piece),
  'osb': (Shop.building, GoodsLook.sheet),
  'xps': (Shop.building, GoodsLook.sheet),
  'insulation': (Shop.building, GoodsLook.sheet),
  'wool': (Shop.building, GoodsLook.roll),
  'dowel': (Shop.building, GoodsLook.piece),
  'bitumenRoll': (Shop.building, GoodsLook.roll),
  'facadePaint': (Shop.building, GoodsLook.can),
  'facadeTile': (Shop.building, GoodsLook.tile),
  'facadeStone': (Shop.building, GoodsLook.tile),
  'woodCladding': (Shop.building, GoodsLook.board),
  'woodStain': (Shop.building, GoodsLook.can),
  'woodProtect': (Shop.building, GoodsLook.can),
  'siding': (Shop.building, GoodsLook.sheet),
  'subframe': (Shop.building, GoodsLook.bar),
  'roofRoll': (Shop.roofing, GoodsLook.roll),
  'roofMembrane': (Shop.roofing, GoodsLook.roll),
  'vaporBarrier': (Shop.roofing, GoodsLook.roll),
  'roofSheet': (Shop.roofing, GoodsLook.sheet),
  'profiledSheet': (Shop.roofing, GoodsLook.sheet),
  'seamSheet': (Shop.roofing, GoodsLook.sheet),
  'shingle': (Shop.roofing, GoodsLook.tile),
  'clayTile': (Shop.roofing, GoodsLook.tile),
  'ridgeCap': (Shop.roofing, GoodsLook.sheet),
  'valley': (Shop.roofing, GoodsLook.sheet),
  'vergeTrim': (Shop.roofing, GoodsLook.sheet),
  'flashing': (Shop.roofing, GoodsLook.sheet),
  'underlay': (Shop.roofing, GoodsLook.roll),
  'sealTape': (Shop.roofing, GoodsLook.roll),
  'roofNails': (Shop.roofing, GoodsLook.piece),
  'screw': (Shop.roofing, GoodsLook.piece),
  'seamClip': (Shop.roofing, GoodsLook.piece),
  'gutter': (Shop.roofing, GoodsLook.pipe),
  'downpipe': (Shop.roofing, GoodsLook.pipe),
  'chimneyCap': (Shop.roofing, GoodsLook.piece),
  'sandwichPipe': (Shop.roofing, GoodsLook.pipe),
  'window': (Shop.openings, GoodsLook.frame),
  'doorEntry': (Shop.openings, GoodsLook.frame),
  'doorOuter': (Shop.openings, GoodsLook.frame),
  'doorInt': (Shop.openings, GoodsLook.frame),
  'foam': (Shop.openings, GoodsLook.can),
  'cable': (Shop.services, GoodsLook.wire),
  'elecPoint': (Shop.services, GoodsLook.piece),
  'waterPipe': (Shop.services, GoodsLook.pipe),
  'drainPipe': (Shop.services, GoodsLook.pipe),
  'heatPipe': (Shop.services, GoodsLook.pipe),
  'radiator': (Shop.services, GoodsLook.piece),
  'boiler': (Shop.services, GoodsLook.piece),
  'stoveKit': (Shop.building, GoodsLook.piece),
  'sanitary': (Shop.services, GoodsLook.piece),
  'plaster': (Shop.finish, GoodsLook.bag),
  'putty': (Shop.finish, GoodsLook.bag),
  'screed': (Shop.finish, GoodsLook.bag),
  'tileGlue': (Shop.finish, GoodsLook.bag),
  'groutMix': (Shop.finish, GoodsLook.bag),
  'primer': (Shop.finish, GoodsLook.can),
  'paint': (Shop.finish, GoodsLook.can),
  'tile': (Shop.finish, GoodsLook.tile),
  'laminate': (Shop.finish, GoodsLook.board),
  'skirting': (Shop.finish, GoodsLook.board),
  'gypsumBoard': (Shop.finish, GoodsLook.sheet),
  'drywallProfile': (Shop.finish, GoodsLook.bar),
};

/// Where [key] is bought: the building market when nothing else is known.
Shop shopOf(String key) => _goods[key]?.$1 ?? Shop.building;
GoodsLook lookOf(String key) => _goods[key]?.$2 ?? GoodsLook.piece;

/// Whether [key] has a shop and a look of its own.
bool knownGoods(String key) => _goods.containsKey(key);

/// A count to load by: [count] packs of [pack], or the plain quantity
/// when [pack] is empty.
class LoadCount {
  const LoadCount(
      {required this.quantity,
      required this.unit,
      this.packs = 0,
      this.pack = '',
      this.tonnes = 0,
      this.mixers = 0,
      this.tippers = 0});

  final double quantity;
  final String unit;
  final int packs;
  final String pack;

  /// Bar sold by weight, tonnes; 0 for the rest.
  final double tonnes;

  /// About how many mixers bring it, or tippers; 0 when neither does.
  final int mixers;
  final int tippers;
}

/// What a mixer brings in one trip, m³.
const mixerLoad = 7.0;

/// The rows of [g] as they are loaded.
LoadCount loadOf(BuyGroup g) {
  final l = g.first.line;
  final quantity = g.rows.fold(0.0, (s, c) => s + c.line.quantity);
  final packed = g.rows.every((c) => c.line.packs != null);
  final kg = g.rows.fold(0.0, (s, c) => s + (c.line.weight ?? 0));
  final (tonnes, m3) = lorryLoad[Lorry.tipper]!;
  return LoadCount(
      quantity: quantity,
      unit: l.unit,
      packs: packed ? g.rows.fold(0, (s, c) => s + c.line.packs!) : 0,
      pack: packed ? l.pack : '',
      tonnes: kg / 1000,
      mixers: l.key == 'concrete' && l.unit == 'm3'
          ? leastTrips(0, quantity, 1, mixerLoad)
          : 0,
      tippers: l.unit != 'm3'
          ? 0
          : switch (l.key) {
              'sand' => leastTrips(quantity * 1.5, quantity, tonnes, m3),
              'gravel' => leastTrips(quantity * 1.6, quantity, tonnes, m3),
              'crushedStone' =>
                leastTrips(quantity * 1.4, quantity, tonnes, m3),
              _ => 0,
            });
}

/// The rows of [list] by where they are bought, the shops in their order
/// and the dearest first in each.
List<(Shop, List<BuyGroup>)> byShop(Iterable<BuyGroup> list) => [
      for (final shop in Shop.values)
        if ([
          for (final g in list)
            if (shopOf(g.first.line.key) == shop) g
        ]
            case final rows when rows.isNotEmpty)
          (shop, rows..sort((a, b) => b.total.compareTo(a.total)))
    ];

/// What is here of each row of [purchases], in its own unit. A delivery
/// written down for a stage goes to that stage; what is over and what was
/// written for none goes to the stages in the order they are built.
Map<MaterialCost, double> gotOf(
    List<MaterialCost> purchases, List<SiteEvent> events) {
  final book = SiteLedger.of(events);
  final rows = <String, List<MaterialCost>>{};
  for (final s in costStages) {
    for (final c in purchases) {
      if (c.line.stage == s) (rows[c.line.id] ??= []).add(c);
    }
  }
  final out = <MaterialCost, double>{};
  for (final MapEntry(key: id, value: of) in rows.entries) {
    final i = book.items[id];
    if (i == null) continue;
    // What is in the store and what the work has taken from it.
    var free = (math.max(0, i.onHand) + math.max(0, i.spent)) / 100;
    void take(MaterialCost c, double most) {
      final v = math.min(free, math.min(most, c.ownerNeed - (out[c] ?? 0)));
      if (v <= 0) return;
      out[c] = (out[c] ?? 0) + v;
      free -= v;
    }

    for (final c in of) {
      take(
          c,
          events
                  .where((e) =>
                      e.kind == SiteEventKind.receive &&
                      e.stage == c.line.stage &&
                      itemOf(e) == id &&
                      !book.reversed.contains(e.id))
                  .fold(0, (s, e) => s + e.quantity) /
              100);
    }
    for (final c in of) {
      take(c, double.infinity);
    }
  }
  return out;
}

/// Whether everything [g] asks of the family is here.
bool boughtAll(BuyGroup g, Map<MaterialCost, double> got) =>
    g.rows.any((c) => c.ownerNeed > 0) &&
    g.rows.every((c) => c.ownerNeed - (got[c] ?? 0) < 0.005);

/// The deliveries that say the rest of [g] is bought, one for each stage
/// it is for. [id] names them.
List<SiteEvent> boughtEvents(BuyGroup g, Map<MaterialCost, double> got,
        {required String date, required String Function() id}) =>
    [
      for (final c in g.rows)
        if (c.ownerNeed - (got[c] ?? 0) case final short when short >= 0.005)
          SiteEvent(
              id: id(),
              kind: SiteEventKind.receive,
              date: date,
              item: c.line.key,
              detail: c.line.detail,
              unit: c.line.unit,
              quantity: (short * 100 - 1e-6).ceil(),
              stage: c.line.stage)
    ];

/// How much of [g] is still to buy and how much there is to buy in all: in
/// whole packs where it is sold by them, in its unit otherwise.
({double left, double all, bool packs}) leftToBuy(
    BuyGroup g, Map<MaterialCost, double> got) {
  final size = g.first.line.packSize ?? 0;
  final packs = size > 0 && g.rows.every((c) => c.line.packs != null);
  double count(double v) =>
      packs ? (v / size - 1e-6).ceilToDouble() : math.max(0, v);
  return (
    left: g.rows.fold(
        0.0, (s, c) => s + math.max(0, count(c.ownerNeed - (got[c] ?? 0)))),
    all: g.rows.fold(0.0, (s, c) => s + count(c.ownerNeed)),
    packs: packs
  );
}

/// What is still to pay for [rows], the share of each that is here left out.
double dueFor(Iterable<MaterialCost> rows, Map<MaterialCost, double> got) =>
    rows.fold(
        0.0,
        (s, c) =>
            s +
            (c.ownerNeed <= 0
                ? 0
                : c.total * (1 - math.min(1, (got[c] ?? 0) / c.ownerNeed))));

/// The entries that make [total] of [g], in its unit, what is bought: more
/// deliveries, or the ticked ones taken back and written anew. Null when
/// less is said than what came some other way.
List<SiteEvent>? boughtInAll(BuyGroup g, Map<MaterialCost, double> got,
    List<SiteEvent> events, double total,
    {required String date, required String Function() id}) {
  final here = g.rows.fold(0.0, (s, c) => s + (got[c] ?? 0));
  if ((total - here).abs() < 0.005) return const [];
  final ticked = total < here ? tickedEvents(g, events) : const <SiteEvent>[];
  final rest = here - ticked.fold(0.0, (s, e) => s + e.quantity / 100);
  if (total < rest - 0.005) return null;
  var more = total - (total < here ? math.max(0, rest) : here);
  final out = [
    for (final e in ticked)
      SiteEvent(id: id(), kind: SiteEventKind.reverse, date: date, ref: e.id)
  ];
  for (final (i, c) in g.rows.indexed) {
    if (more < 0.005) break;
    final last = i == g.rows.length - 1;
    final room =
        math.max(0.0, c.ownerNeed - (total < here ? 0 : (got[c] ?? 0)));
    final q = last ? more : math.min(more, room);
    if (q < 0.005) continue;
    out.add(SiteEvent(
        id: id(),
        kind: SiteEventKind.receive,
        date: date,
        item: c.line.key,
        detail: c.line.detail,
        unit: c.line.unit,
        quantity: (q * 100).round(),
        stage: c.line.stage));
    more -= q;
  }
  return out;
}

/// The deliveries a tick wrote down for [g] and nothing took back since:
/// for its stages, from no order and no named seller.
List<SiteEvent> tickedEvents(BuyGroup g, List<SiteEvent> events) {
  final reversed = SiteLedger.of(events).reversed;
  final stages = {for (final c in g.rows) c.line.stage};
  return [
    for (final e in events)
      if (e.kind == SiteEventKind.receive &&
          e.ref.isEmpty &&
          e.vendor.isEmpty &&
          stages.contains(e.stage) &&
          itemOf(e) == g.first.line.id &&
          !reversed.contains(e.id))
        e
  ];
}

/// The first stage with something still to buy; null when there is none.
String? nextToBuy(List<MaterialCost> purchases, Map<MaterialCost, double> got) {
  for (final s in costStages) {
    for (final c in purchases) {
      if (c.line.stage == s && c.ownerNeed - (got[c] ?? 0) >= 0.005) return s;
    }
  }
  return null;
}
