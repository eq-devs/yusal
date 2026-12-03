import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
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
  },
};

/// Price key of a list line whose product is priced under another name:
/// the estimate's line for the same product, or a name of its own where
/// the estimate uses the key for something else (its roof membrane is the
/// flat roof's, the list's the underlay of a pitched one).
const _priceKeyOf = {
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
UnitPrice? productPrice(String key, Currency currency, CostSpec spec,
    {PriceBook? book}) {
  final own = spec.prices[key];
  if (own != null) return (price: own, source: PriceSource.own, quote: null);
  final quote =
      book != null && book.currency == currency ? book.prices[key] : null;
  if (quote != null) {
    return (price: quote.price, source: PriceSource.region, quote: quote);
  }
  final example =
      defaultMaterialPrices[currency]![key] ?? defaultPrices[currency]![key];
  return example == null
      ? null
      : (price: example, source: PriceSource.example, quote: null);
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
      this.quote});
  final MaterialLine line;

  /// The price key, and how much of [unit] is bought.
  final String key;
  final String unit;
  final double quantity;

  /// Per [unit]; null when the product has no price yet.
  final int? price;
  final PriceSource source;
  final PriceQuote? quote;
  double get total => price == null ? 0 : quantity * price!;
}

/// Prices every line of [list]: whole bags for products sold by the bag,
/// the weight of whole bars for bar, otherwise the quantity to buy in the
/// unit the product is priced by.
List<MaterialCost> priceMaterials(
    List<MaterialLine> list, Currency currency, CostSpec spec,
    {PriceBook? book}) {
  return [
    for (final l in list)
      () {
        final key = materialPriceKey(l.key);
        final unit = priceUnitOf(key) ?? l.unit;
        final quantity = unit == 'bag'
            ? (l.packs ?? 0).toDouble()
            : unit == 't' && l.weight != null
                ? l.weight! / 1000
                : l.quantity * l.priceFactor;
        final p = productPrice(key, currency, spec, book: book);
        return MaterialCost(
            line: l,
            key: key,
            unit: unit,
            quantity: quantity,
            price: p?.price,
            source: p?.source ?? PriceSource.example,
            quote: p?.quote);
      }()
  ];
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

/// The price per unit of an estimate line worked out from the prices of
/// what it is made of, for the lines the shopping list fully covers; null
/// for the others. Waste is included as the list includes it.
UnitPrice? recipePrice(String key, HouseDocument doc, Currency currency,
    {PriceBook? book, MasonryUnit unit = MasonryUnit.aerated}) {
  final spec = doc.extras.cost;
  final used = <UnitPrice>[];
  double? m(String k) {
    final p = productPrice(k, currency, spec, book: book);
    if (p == null) return null;
    used.add(p);
    return p.price.toDouble();
  }

  double rebarKg(double kg) => kg / 1000 * (m('rebar') ?? 0);
  double concrete(String grade) => spec.concreteOnSite
      ? cementPerM3(grade) / 1000 * m('cement')! +
          sandPerM3Concrete * m('sand')! +
          stonePerM3Concrete * m('crushedStone')!
      : m('concrete')!;
  double masonry(double thickness) => switch (unit) {
        MasonryUnit.aerated => 1.05 * m('blockAerated')! +
            gluePerM3Aerated / 25 * m('glue')! +
            rebarKg(grooveBarPerM2 / (thickness / 1000) * 1.05 * barKgPerM(8)),
        _ => unitsPerM3[unit]! *
                1.05 *
                m(unit == MasonryUnit.brick ? 'brick' : 'blockCinder')! +
            mortarPerM3[unit]! *
                (cementPerM3Mortar / 1000 * m('cement')! +
                    sandPerM3Mortar * 1.1 * m('sand')!),
      };

  final belt = structuralThickness(doc) / 1000;
  const h = ringBeamHeight / 1000;
  final double? price = switch (key) {
    'cushion' => 1.15 * m('gravel')!,
    'formwork' => m('formBoard'),
    'dampproof' => 1.1 * m('bitumenRoll')!,
    'concrete' when spec.concreteOnSite =>
      concrete(doc.extras.foundation.concrete),
    'masonryExt' => masonry(structuralThickness(doc)),
    'masonryInt' => masonry(doc.defaults.innerWallThickness.toDouble()),
    // Four Ø12 with their laps and a Ø6 stirrup every 250 mm.
    'ringBeam' => concrete('') +
        rebarKg((4 * barKgPerM(12) * 1.08 +
                4 * (2 * (belt - 0.08 + h - 0.08) + 0.15) * barKgPerM(6)) /
            (belt * h) *
            1.05),
    'chimney' => chimneyBricksPerM * 1.05 * m('brick')! +
        chimneyMortarPerM *
            (cementPerM3Mortar / 1000 * m('cement')! +
                sandPerM3Mortar * 1.1 * m('sand')!),
    'floorSlab' || 'roofSlab' => concrete('') +
        rebarKg(slabBarPerM3 * 1.05) +
        m('formBoard')! / (doc.defaults.slabThickness / 1000),
    _ => null,
  };
  if (price == null) return null;
  final source = used.every((p) => p.source == PriceSource.own)
      ? PriceSource.own
      : used.any((p) => p.source != PriceSource.example)
          ? PriceSource.region
          : PriceSource.example;
  final quotes = used.map((p) => p.quote).whereType<PriceQuote>();
  return (
    price: price.round(),
    source: source,
    quote: quotes.isEmpty
        ? null
        : quotes.reduce((a, b) => a.date.compareTo(b.date) <= 0 ? a : b)
  );
}
