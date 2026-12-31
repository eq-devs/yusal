import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_scope.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// Prices of the things on the shopping list, each in the unit it is sold
/// by (cement by the tonne, brick by the piece, aerated block by the cubic
/// metre, glue by the bag), and the recipes that turn them into the price
/// of a line of the estimate: a cubic metre of brick wall is so many
/// bricks, so much cement and so much sand. A region's list prices the
/// products the same way, so official statistics and suppliers' lists plug
/// in without conversion. Pure Dart.

/// Unit each product is priced by: t, m3, m2, m, l, kg, pcs, or bag (one
/// whole pack of the list). Products the estimate also prices under the
/// same key take the estimate's unit.
const materialPriceUnits = <String, String>{
  'cement': 't',
  'sand': 'm3',
  'crushedStone': 'm3',
  'gravel': 'm3',
  'brick': 'pcs',
  'blockAerated': 'm3',
  'blockCinder': 'pcs',
  'brickSilicate': 'pcs',
  'brickConcrete': 'pcs',
  'blockFoam': 'pcs',
  'blockSand': 'pcs',
  'blockClaydite': 'pcs',
  'blockPolystyrene': 'pcs',
  'blockCeramic': 'pcs',
  'lintelPrecast': 'pcs',
  'glue': 'bag',
  'formBoard': 'm2',
  'bitumenRoll': 'm2',
  'tieWire': 'kg',
  'insulation': 'm2',
  'adhesive': 'bag',
  'dowel': 'pcs',
  'mesh': 'm2',
  'render': 'bag',
  'timber': 'm3',
  'underlay': 'm2',
  'roofSheet': 'm2',
  'ridgeCap': 'm',
  'downpipe': 'm',
  'screw': 'pcs',
  'wool': 'm3',
  'roofRoll': 'm2',
  'foam': 'pcs',
  'plaster': 'bag',
  'putty': 'bag',
  'paint': 'l',
  'screed': 'bag',
  'tile': 'm2',
  'tileGlue': 'bag',
  'laminate': 'm2',
  // Facade finishes and roof coverings.
  'facadePaint': 'l',
  'facadeTile': 'm2',
  'groutMix': 'bag',
  'facadeStone': 'm2',
  'woodCladding': 'm2',
  'woodStain': 'l',
  'siding': 'm2',
  'subframe': 'm',
  'profiledSheet': 'm2',
  'osb': 'm2',
  'shingle': 'm2',
  'roofNails': 'kg',
  'clayTile': 'pcs',
  'seamSheet': 'm2',
  'seamClip': 'pcs',
  // A lived-in attic's lining.
  'vaporBarrier': 'm2',
  'gypsumBoard': 'm2',
  'drywallProfile': 'm',
  // Chimneys and stoves.
  'fireBrick': 'pcs',
  'stoveKit': 'pcs',
  'sandwichPipe': 'm',
  'chimneyCap': 'pcs',
  // Trim and small parts of a pitched roof.
  'valley': 'm',
  'vergeTrim': 'm',
  'flashing': 'm',
  'sealTape': 'm',
  'timberBracket': 'pcs',
  'woodProtect': 'l',
  // Inside.
  'skirting': 'm',
  'primer': 'l',
};

/// Example prices of the products, retail, late 2026: in tenge from
/// builders' merchants and the statistics bureau's averages, in yuan from
/// county merchants. A region's list replaces them.
const defaultMaterialPrices = <Currency, Map<String, int>>{
  Currency.kzt: {
    'cement': 58000,
    'sand': 10500,
    'crushedStone': 11300,
    'gravel': 7000,
    'brick': 90,
    'blockAerated': 28000,
    'blockCinder': 300,
    'glue': 1600,
    'formBoard': 3000,
    'bitumenRoll': 1500,
    'tieWire': 1000,
    'insulation': 3500,
    'adhesive': 2500,
    'dowel': 40,
    'mesh': 350,
    'render': 3500,
    'timber': 120000,
    'underlay': 600,
    'roofSheet': 3500,
    'ridgeCap': 2000,
    'downpipe': 2500,
    'screw': 25,
    'wool': 25000,
    'roofRoll': 1500,
    'foam': 2500,
    'plaster': 2800,
    'putty': 3000,
    'paint': 1500,
    'screed': 2000,
    'tile': 6000,
    'tileGlue': 2500,
    'laminate': 5500,
    'facadePaint': 2500,
    'facadeTile': 9000,
    'groutMix': 4000,
    'facadeStone': 13000,
    'woodCladding': 9500,
    'woodStain': 4500,
    'siding': 5000,
    'subframe': 700,
    'profiledSheet': 2600,
    'osb': 2400,
    'shingle': 5500,
    'roofNails': 1500,
    'clayTile': 1100,
    'seamSheet': 6500,
    'seamClip': 120,
    'vaporBarrier': 350,
    'gypsumBoard': 1600,
    'drywallProfile': 600,
    'fireBrick': 450,
    'stoveKit': 110000,
    'sandwichPipe': 22000,
    'chimneyCap': 12000,
    'valley': 2500,
    'vergeTrim': 2000,
    'flashing': 3500,
    'sealTape': 300,
    'timberBracket': 250,
    'woodProtect': 900,
    'skirting': 1200,
    'primer': 700,
  },
  Currency.cny: {
    'cement': 500,
    'sand': 120,
    'crushedStone': 130,
    'gravel': 90,
    'brick': 1,
    'blockAerated': 300,
    'blockCinder': 3,
    'glue': 25,
    'formBoard': 45,
    'bitumenRoll': 20,
    'tieWire': 8,
    'insulation': 40,
    'adhesive': 30,
    'dowel': 1,
    'mesh': 4,
    'render': 40,
    'timber': 1800,
    'underlay': 8,
    'roofSheet': 40,
    'ridgeCap': 25,
    'downpipe': 30,
    'screw': 1,
    'wool': 300,
    'roofRoll': 20,
    'foam': 25,
    'plaster': 30,
    'putty': 30,
    'paint': 20,
    'screed': 20,
    'tile': 60,
    'tileGlue': 30,
    'laminate': 60,
    'facadePaint': 30,
    'facadeTile': 120,
    'groutMix': 40,
    'facadeStone': 170,
    'woodCladding': 130,
    'woodStain': 50,
    'siding': 70,
    'subframe': 8,
    'profiledSheet': 32,
    'osb': 30,
    'shingle': 70,
    'roofNails': 15,
    'clayTile': 12,
    'seamSheet': 85,
    'seamClip': 1,
    'vaporBarrier': 5,
    'gypsumBoard': 20,
    'drywallProfile': 7,
    'fireBrick': 6,
    'stoveKit': 1500,
    'sandwichPipe': 300,
    'chimneyCap': 150,
    'valley': 32,
    'vergeTrim': 25,
    'flashing': 45,
    'sealTape': 4,
    'timberBracket': 3,
    'woodProtect': 12,
    'skirting': 15,
    'primer': 9,
  },
};

/// Price key of a list line whose product is priced under another name:
/// the estimate's line for the same product, or a name of its own where
/// the estimate uses the key for something else (its roof membrane is the
/// flat roof's, the list's the underlay of a pitched one).
const _priceKeyOf = {
  'waterPipe': 'pipe',
  'drainPipe': 'pipe',
  'heatPipe': 'pipe',
  'roofMembrane': 'underlay',
  'window': 'windows',
  'doorInt': 'doorsInt',
};

String materialPriceKey(String key) => _priceKeyOf[key] ?? key;

/// Unit a price key is priced by.
String? priceUnitOf(String key) =>
    materialPriceUnits[key] ??
    costUnits[key] ??
    (key.startsWith('masonry_') ? 'm3' : null);

/// A unit price and where it came from.
typedef UnitPrice = ({int price, PriceSource source, PriceQuote? quote});

/// The price of a product or an estimate line: the user's own, else the
/// region's, else the example; null when there is none.
///
/// Insulation is listed for 100 mm; another thickness, said by [detail], is
/// that much more or less. What the user gave is for the very board: a
/// price kept under [id], a product and its size, is for that one alone
/// and comes before one of the kind.
UnitPrice? productPrice(String key, Currency currency, CostSpec spec,
    {PriceBook? book, String detail = '', String? id}) {
  // A line's price with the work in it is not the price of the product:
  // the same concrete is in the belts and the slabs, which we add work to.
  int? given(String? k) =>
      spec.installedPrices.contains(k) ? null : spec.prices[k];
  final own = given(id) ?? given(key);
  if (own != null) return (price: own, source: PriceSource.own, quote: null);
  final mm =
      key == 'insulation' ? int.tryParse(detail.split(' ').first) ?? 100 : 100;
  // Generic books and examples are per gross square metre. Only an
  // exact offer or an explicit user price uses the selected basis.
  final sheet = spec.details.sheet;
  const sheets = {'roofSheet', 'profiledSheet', 'seamSheet'};
  final scale = sheet != null && sheet.byCover && sheets.contains(key)
      ? sheet.total / sheet.cover
      : mm / 100;
  int sized(int price) => math.max(1, (price * scale).round());
  final quote =
      book != null && book.currency == currency ? book.prices[key] : null;
  if (quote != null) {
    return (
      price: sized(quote.price),
      source: PriceSource.region,
      quote: quote
    );
  }
  final example =
      defaultMaterialPrices[currency]![key] ?? defaultPrices[currency]![key];
  return example == null
      ? null
      : (price: sized(example), source: PriceSource.example, quote: null);
}

/// A line of the shopping list with its price.
class MaterialCost {
  const MaterialCost(
      {required this.line,
      required this.key,
      required this.unit,
      required this.quantity,
      this.price,
      this.source = PriceSource.example,
      this.quote,
      this.includesLabour = false,
      this.divisible = false,
      this.covered = 0});
  final MaterialLine line;

  /// The price key, and how much of [unit] is paid for.
  final String key;
  final String unit;
  final double quantity;

  /// Per [unit]; null when the product has no price yet.
  final int? price;
  final PriceSource source;
  final PriceQuote? quote;

  /// The share a contractor brings for the price agreed with them, 0 to 1:
  /// needed on the site, not bought by the family.
  final double covered;
  final bool includesLabour;
  final bool divisible;

  double get ownerNeed => line.quantity * (1 - covered);

  double? get defaultPack =>
      divisible || line.packSize == null ? null : inPriceUnits(line.packSize!);

  double inPriceUnits(double units) {
    if (unit == 'bag') return units / line.packSize!;
    if (unit == 't' && line.weight != null) {
      final length = line.packs! * line.packSize!;
      return length > 0 ? units / length * line.weight! / 1000 : 0;
    }
    return units * line.priceFactor;
  }

  /// What it comes to, whoever buys it, and what of that the family does:
  /// whole money, so every sum of lines is the sum of what is shown.
  double get full => price == null ? 0 : roundMoney(quantity * price!) + 0.0;
  double get total => full - roundMoney(full * covered);
}

/// Allocate stock, deliveries and surplus from earlier packs only to the
/// owner's share. Difference of cumulative purchases rounds each SKU once.
Map<String, Purchase> ownerOrders(List<MaterialCost> list, SiteLedger book) {
  final before = <String, double>{};
  final orders = <String, Purchase>{};
  for (final c in list) {
    final l = c.line;
    final prior = before[l.id] ?? 0.0;
    final total = prior + c.ownerNeed;
    before[l.id] = total;
    Purchase order(double need) => buy(book.stillToOrder(l.id, need),
        pack: l.packSize,
        divisible: c.divisible,
        step: l.unit == 'pcs' ? 1 : 0);
    final first = order(prior);
    final last = order(total);
    orders['${l.stage}:${l.id}'] = Purchase(
        need: last.need - first.need,
        quantity: last.quantity - first.quantity,
        packs:
            l.packSize == null ? null : (last.packs ?? 0) - (first.packs ?? 0));
  }
  return orders;
}

/// The supplier replaces the standard pack. Deduct inventory and orders
/// once across stages, before applying either pack in the price unit.
double offerNeed(MaterialCost c, List<MaterialCost> list, SiteLedger book) {
  if (c.ownerNeed <= 0) return 0;
  final total = list
      .where((p) => p.line.id == c.line.id)
      .fold(0.0, (s, p) => s + p.ownerNeed);
  final raw = book.stillToOrder(c.line.id, total);
  return c.inPriceUnits(c.line.unit == 'pcs' ? ceilWhole(raw).toDouble() : raw);
}

String quoteKey(MaterialLine l) =>
    l.key == 'rebar' ? '${l.stage}:${l.id}' : l.id;

/// Prices every line of [list] by what is paid for: whole packs, unless the
/// supplier opens one; the weight of whole bars; pieces and measures of
/// everything else.
List<MaterialCost> priceMaterials(
    List<MaterialLine> list, Currency currency, CostSpec spec,
    {PriceBook? book,
    Map<String, UnitPrice> quotes = const {},
    Set<String> installedProducts = const {}}) {
  final d = spec.details;
  bool contracted(String line) =>
      spec.installedPrices.contains(line) && spec.prices.containsKey(line);
  return [
    for (final l in list)
      () {
        final key = materialPriceKey(l.key);
        final unit = priceUnitOf(key) ?? l.unit;
        // Wire is sold by the metre off the coil.
        final loose = l.key == 'cable' || d.loose.contains(l.key);
        final bought = buy(l.quantity, pack: l.packSize, divisible: loose);
        final quantity = unit == 'bag'
            ? bought.quantity / l.packSize!
            : unit == 't' && l.weight != null
                ? l.weight! / 1000
                : bought.quantity * l.priceFactor;
        // A quote for this very product, by its id on the list, comes before
        // a region's price of the kind; the user's own before either.
        final id = quoteKey(l);
        final matched =
            spec.prices.containsKey(key) || spec.prices.containsKey(l.id)
                ? null
                : quotes[id];
        final p = matched ??
            productPrice(key, currency, spec,
                book: book, detail: l.detail, id: l.id);
        final net = l.lines.values.fold(0.0, (s, v) => s + v);
        final all = math.max(net, l.parts.values.fold(0.0, (s, v) => s + v));
        final covered =
            d.contracts.containsKey(l.stage) && stageInScope(d.scope, l.stage)
                ? 1.0
                : all <= 0
                    ? 0.0
                    : l.lines.entries
                            .where((e) => contracted(e.key))
                            .fold(0.0, (s, e) => s + e.value) /
                        all;
        return MaterialCost(
            line: l,
            key: key,
            unit: unit,
            quantity: quantity,
            price: p?.price,
            source: p?.source ?? PriceSource.example,
            quote: p?.quote,
            divisible: loose,
            includesLabour: matched != null && installedProducts.contains(id),
            covered: covered.clamp(0.0, 1.0));
      }()
  ];
}

/// What the user's price of [c] is kept under: its kind, or, where the
/// house takes several sizes or uses of the kind, this one of them.
String ownPriceKey(List<MaterialCost> list, MaterialCost c) =>
    list.any((o) => o.key == c.key && o.line.id != c.line.id)
        ? c.line.id
        : c.key;

/// A product's part of a line of the estimate.
typedef KitPart = ({MaterialCost product, int amount});

/// The shopping list by the line of the estimate each product goes into.
/// Whole packs are shared by what each line uses, to the last unit of
/// money, so the lines and the list are one sum.
Map<String, List<KitPart>> lineKits(List<MaterialCost> priced) {
  final out = <String, List<KitPart>>{};
  for (final m in priced) {
    final uses = m.line.lines;
    if (uses.isEmpty) continue;
    final keys = uses.keys.toList();
    // What the row takes for no line of its own is a share of it too.
    final rest = m.line.parts.values.fold(0.0, (s, v) => s + v) -
        uses.values.fold(0.0, (s, v) => s + v);
    final amounts = shareOut(
        m.full.round(), [for (final k in keys) uses[k]!, math.max(0, rest)]);
    for (final (i, k) in keys.indexed) {
      (out[k] ??= []).add((product: m, amount: amounts[i]));
    }
  }
  return out;
}

/// Cement in a cubic metre of concrete mixed on site with CEM I 42.5
/// (M400), kg, by the concrete's grade; with it go about 0.48 m³ of sand
/// and 0.85 m³ of crushed stone.
int cementPerM3(String grade) {
  final m = RegExp(r'M(\d{3})').firstMatch(grade);
  final g = m == null ? 250 : int.parse(m.group(1)!);
  return switch (g) {
    <= 100 => 170,
    <= 150 => 210,
    <= 200 => 270,
    <= 250 => 320,
    <= 300 => 370,
    <= 350 => 410,
    _ => 450,
  };
}

const sandPerM3Concrete = 0.48;
const stonePerM3Concrete = 0.85;

/// Bricks and cinder blocks in a cubic metre of wall with their joints,
/// and the mortar between them, m³; a cubic metre of mortar takes 300 kg
/// of cement and 1.1 m³ of sand.
const unitsPerM3 = {MasonryUnit.brick: 394.0, MasonryUnit.cinder: 63.0};
const mortarPerM3 = {MasonryUnit.brick: 0.24, MasonryUnit.cinder: 0.12};
const cementPerM3Mortar = 300.0;
const sandPerM3Mortar = 1.1;

/// Glue for a cubic metre of aerated block, kg, and the bar laid in its
/// grooves: two Ø8 bars every fourth course of 200 mm, m per m² of wall.
const gluePerM3Aerated = 25.0;
const grooveBarPerM2 = 2.5;

/// Bar in a cubic metre of slab, kg.
const slabBarPerM3 = 100.0;
