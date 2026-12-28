import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/deliveries.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/services.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_analysis.dart';

/// A rough building budget: quantities from the model times unit prices,
/// labour as a share of materials and a contingency on top. The example
/// prices are ballpark village figures for 2026 that the user replaces
/// with local quotes. Pure Dart.

/// Stages of the estimate, in building order; they match the schedule.
const costStages = [
  'found',
  'walls',
  'roof',
  'openings',
  'mep',
  'finish',
  'site',
  'general',
  'other'
];

/// Example unit prices per currency.
const defaultPrices = <Currency, Map<String, int>>{
  Currency.cny: {
    'excavation': 35,
    'cushion': 120,
    'concrete': 480,
    'rebar': 4200,
    'formwork': 45,
    'xps': 40,
    'dampproof': 30,
    'blind': 150,
    'masonryExt': 300,
    'masonryInt': 300,
    'wallIns': 70,
    'facade': 90,
    'floorSlab': 900,
    'roofSlab': 900,
    'roofMembrane': 60,
    'roofIns': 90,
    'parapetWp': 60,
    'roofCover': 120,
    'roofFrame': 160,
    'atticIns': 70,
    'atticLining': 75,
    'railing': 450,
    'stair': 5000,
    'canopy': 350,
    'chimney': 450,
    'chimney_steel': 600,
    'stove': 9000,
    'fireplace': 12000,
    'windows': 650,
    'doorEntry': 3000,
    'doorsInt': 900,
    'elecPoint': 60,
    'cable': 6,
    'pipe': 30,
    'floorPipe': 4,
    'manifold': 80,
    'radiator': 600,
    'boiler': 7000,
    'sanitary': 1200,
    'groundFloor': 180,
    'finishArea': 350,
    'finishTileArea': 390,
    'fence': 150,
    'gate': 2500,
    'outbuilding': 900,
    'paving': 90,
    'well': 6000,
    'septic': 5000,
    'ringBeam': 1100,
    'lintel': 100,
    'gutter': 60,
    'scaffold': 10,
    'delivery': 300,
    'connection': 6000,
  },
  Currency.kzt: {
    'excavation': 2500,
    'cushion': 9000,
    'concrete': 35000,
    'rebar': 380000,
    'formwork': 3000,
    'xps': 3200,
    'dampproof': 2200,
    'blind': 10000,
    'masonryExt': 30000,
    'masonryInt': 30000,
    'wallIns': 5500,
    'facade': 6500,
    'floorSlab': 65000,
    'roofSlab': 65000,
    'roofMembrane': 4500,
    'roofIns': 6500,
    'parapetWp': 4500,
    'roofCover': 9000,
    'roofFrame': 12000,
    'atticIns': 5000,
    'atticLining': 5500,
    'railing': 30000,
    'stair': 380000,
    'canopy': 25000,
    'chimney': 32000,
    'chimney_steel': 45000,
    'stove': 650000,
    'fireplace': 900000,
    'windows': 45000,
    'doorEntry': 200000,
    'doorsInt': 60000,
    'elecPoint': 4500,
    'cable': 450,
    'pipe': 2000,
    'floorPipe': 450,
    'manifold': 9000,
    'radiator': 40000,
    'boiler': 450000,
    'sanitary': 80000,
    'groundFloor': 13000,
    'finishArea': 25000,
    'finishTileArea': 28000,
    'fence': 12000,
    'gate': 180000,
    'outbuilding': 60000,
    'paving': 6000,
    'well': 400000,
    'septic': 350000,
    'ringBeam': 85000,
    'lintel': 8000,
    'gutter': 4500,
    'scaffold': 800,
    'delivery': 25000,
    'connection': 500000,
  },
};

bool usesTileFinish(RoomType type) =>
    type == RoomType.kitchen || type == RoomType.bathroom;

/// Unit of each line: m, m2, m3, t or pcs.
const costUnits = {
  'concrete_pump': 'm3',
  'excavation': 'm3',
  'cushion': 'm3',
  'concrete': 'm3',
  'rebar': 't',
  'formwork': 'm2',
  'xps': 'm2',
  'dampproof': 'm2',
  'blind': 'm2',
  'masonryExt': 'm3',
  'masonryInt': 'm3',
  'wallIns': 'm2',
  'facade': 'm2',
  'floorSlab': 'm3',
  'roofSlab': 'm3',
  'roofMembrane': 'm2',
  'roofIns': 'm2',
  'parapetWp': 'm2',
  'roofCover': 'm2',
  'roofFrame': 'm2',
  'atticIns': 'm2',
  'atticLining': 'm2',
  'railing': 'm',
  'stair': 'pcs',
  'canopy': 'm2',
  'chimney': 'm',
  'chimney_steel': 'm',
  'stove': 'pcs',
  'fireplace': 'pcs',
  'windows': 'm2',
  'doorEntry': 'pcs',
  'doorsInt': 'pcs',
  'elecPoint': 'pcs',
  'cable': 'm',
  'pipe': 'm',
  'floorPipe': 'm',
  'manifold': 'pcs',
  'radiator': 'pcs',
  'boiler': 'pcs',
  'sanitary': 'pcs',
  'groundFloor': 'm2',
  'finishArea': 'm2',
  'finishTileArea': 'm2',
  'fence': 'm',
  'gate': 'pcs',
  'outbuilding': 'm2',
  'paving': 'm2',
  'well': 'pcs',
  'septic': 'pcs',
  'ringBeam': 'm3',
  'lintel': 'm',
  'gutter': 'm',
  'scaffold': 'm2',
  'delivery': 'pcs',
  'connection': 'pcs',
  'facade_brickTile': 'm2',
  'facade_stone': 'm2',
  'facade_wood': 'm2',
  'facade_siding': 'm2',
  'roofCover_profiled': 'm2',
  'roofCover_shingle': 'm2',
  'roofCover_clayTile': 'm2',
  'roofCover_seam': 'm2',
};

/// Lines that are bought as a service: no labour is added to them.
const serviceLines = {
  'concrete_pump',
  'excavation',
  'well',
  'septic',
  'scaffold',
  'delivery',
  'connection'
};

/// Example price of a cubic metre of wall laid from each unit other than
/// aerated blocks, which the masonry lines above price.
const masonryPrices = <Currency, Map<MasonryUnit, int>>{
  Currency.cny: {MasonryUnit.brick: 380, MasonryUnit.cinder: 240},
  Currency.kzt: {MasonryUnit.brick: 44000, MasonryUnit.cinder: 25000},
};

/// Example price of a square metre of each facade finish other than
/// render, and of each roof covering other than metal tiles, which the
/// `facade` and `roofCover` lines above price. A region's list keeps them
/// under `facade_<finish>` and `roofCover_<covering>`.
const facadePrices = <Currency, Map<FacadeFinish, int>>{
  Currency.cny: {
    FacadeFinish.brickTile: 170,
    FacadeFinish.stone: 230,
    FacadeFinish.wood: 190,
    FacadeFinish.siding: 110,
  },
  Currency.kzt: {
    FacadeFinish.brickTile: 12500,
    FacadeFinish.stone: 17000,
    FacadeFinish.wood: 14000,
    FacadeFinish.siding: 8000,
  },
};
const roofCoverPrices = <Currency, Map<RoofCovering, int>>{
  Currency.cny: {
    RoofCovering.profiled: 85,
    RoofCovering.shingle: 160,
    RoofCovering.clayTile: 280,
    RoofCovering.seam: 210,
  },
  Currency.kzt: {
    RoofCovering.profiled: 6500,
    RoofCovering.shingle: 12500,
    RoofCovering.clayTile: 21000,
    RoofCovering.seam: 16000,
  },
};

/// Labour per square metre of the same, priced by the work done.
const facadeLabour = <Currency, Map<FacadeFinish, int>>{
  Currency.cny: {
    FacadeFinish.brickTile: 90,
    FacadeFinish.stone: 110,
    FacadeFinish.wood: 60,
    FacadeFinish.siding: 40,
  },
  Currency.kzt: {
    FacadeFinish.brickTile: 7000,
    FacadeFinish.stone: 8500,
    FacadeFinish.wood: 4500,
    FacadeFinish.siding: 3000,
  },
};
const roofCoverLabour = <Currency, Map<RoofCovering, int>>{
  Currency.cny: {
    RoofCovering.profiled: 35,
    RoofCovering.shingle: 70,
    RoofCovering.clayTile: 90,
    RoofCovering.seam: 80,
  },
  Currency.kzt: {
    RoofCovering.profiled: 2800,
    RoofCovering.shingle: 5500,
    RoofCovering.clayTile: 7000,
    RoofCovering.seam: 6000,
  },
};

/// The price key of the facade line for [f]: `facade` for render.
String facadeKey(FacadeFinish f) =>
    f == FacadeFinish.render ? 'facade' : 'facade_${f.name}';

/// The price key of the roof covering line for [c]: `roofCover` for
/// metal tiles.
String roofCoverKey(RoofCovering c) =>
    c == RoofCovering.metalTile ? 'roofCover' : 'roofCover_${c.name}';

/// Every example price of [cur]: the lines and the facade and roof
/// materials other than the usual ones.
Map<String, int> examplePrices(Currency cur) => {
      ...defaultPrices[cur]!,
      for (final e in facadePrices[cur]!.entries) facadeKey(e.key): e.value,
      for (final e in roofCoverPrices[cur]!.entries)
        roofCoverKey(e.key): e.value,
    };

/// Every example labour rate of [cur], as [examplePrices].
Map<String, int> exampleLabour(Currency cur) => {
      ...defaultLabour[cur]!,
      for (final e in facadeLabour[cur]!.entries) facadeKey(e.key): e.value,
      for (final e in roofCoverLabour[cur]!.entries)
        roofCoverKey(e.key): e.value,
    };

/// The unit of a line.
String costUnit(String key) => costUnits[key] ?? 'pcs';

/// Example labour rates per unit of each line, for pricing labour by the
/// work done. Lines left out are bought with their labour.
const defaultLabour = <Currency, Map<String, int>>{
  Currency.cny: {
    'cushion': 30,
    'concrete': 260,
    'rebar': 800,
    'formwork': 35,
    'xps': 10,
    'dampproof': 10,
    'blind': 50,
    'masonryExt': 180,
    'masonryInt': 180,
    'ringBeam': 330,
    'lintel': 40,
    'wallIns': 35,
    'facade': 45,
    'floorSlab': 330,
    'roofSlab': 330,
    'roofMembrane': 20,
    'roofIns': 15,
    'parapetWp': 20,
    'roofCover': 45,
    'roofFrame': 40,
    'atticIns': 12,
    'atticLining': 45,
    'railing': 80,
    'stair': 3500,
    'canopy': 120,
    'chimney': 200,
    'chimney_steel': 120,
    'stove': 4000,
    'fireplace': 5000,
    'gutter': 20,
    'windows': 80,
    'doorEntry': 250,
    'doorsInt': 150,
    'elecPoint': 35,
    'cable': 3,
    'pipe': 15,
    'floorPipe': 5,
    'manifold': 45,
    'radiator': 100,
    'boiler': 600,
    'sanitary': 200,
    'groundFloor': 50,
    'finishArea': 160,
    'finishTileArea': 190,
    'fence': 40,
    'gate': 400,
    'outbuilding': 330,
    'paving': 35,
  },
  Currency.kzt: {
    'cushion': 2000,
    'concrete': 20000,
    'rebar': 60000,
    'formwork': 2500,
    'xps': 800,
    'dampproof': 700,
    'blind': 4000,
    'masonryExt': 14000,
    'masonryInt': 14000,
    'ringBeam': 25000,
    'lintel': 3000,
    'wallIns': 2500,
    'facade': 3500,
    'floorSlab': 25000,
    'roofSlab': 25000,
    'roofMembrane': 1500,
    'roofIns': 1200,
    'parapetWp': 1500,
    'roofCover': 3500,
    'roofFrame': 3000,
    'atticIns': 1000,
    'atticLining': 3500,
    'railing': 6000,
    'stair': 260000,
    'canopy': 9000,
    'chimney': 15000,
    'chimney_steel': 9000,
    'stove': 300000,
    'fireplace': 380000,
    'gutter': 1500,
    'windows': 6000,
    'doorEntry': 20000,
    'doorsInt': 12000,
    'elecPoint': 2500,
    'cable': 250,
    'pipe': 1200,
    'floorPipe': 500,
    'manifold': 5000,
    'radiator': 8000,
    'boiler': 50000,
    'sanitary': 15000,
    'groundFloor': 4000,
    'finishArea': 12000,
    'finishTileArea': 14000,
    'fence': 3000,
    'gate': 30000,
    'outbuilding': 25000,
    'paving': 2500,
  },
};

/// Where a unit price comes from: the user's own quote, the price list of
/// the house's region, or the built-in example.
enum PriceSource { own, region, example }

/// One price of a region's list, with who reported it and when.
class PriceQuote {
  const PriceQuote(this.price, {this.source = '', this.date = ''});
  final int price;

  /// 'stat' for official statistics, 'market' for prices people reported,
  /// 'team' for prices the team entered.
  final String source;

  /// The day the price was seen, YYYY-MM-DD.
  final String date;
}

/// The prices of one region in one currency. A masonry unit other than
/// aerated blocks is priced under `masonry_<unit>`; a labour rate under the
/// key of its line.
class PriceBook {
  const PriceBook(
      {required this.region,
      required this.currency,
      this.prices = const {},
      this.labour = const {},
      this.cached = false});
  final String region;
  final Currency currency;

  /// The list read last time, because this time it could not be read.
  final bool cached;
  final Map<String, PriceQuote> prices;
  final Map<String, PriceQuote> labour;
}

class CostLine {
  const CostLine(
      {required this.key,
      required this.stage,
      required this.quantity,
      required this.unit,
      required this.price,
      this.estimated = false,
      this.name,
      this.custom = false,
      this.source = PriceSource.example,
      this.quote,
      this.labourRate = 0,
      this.ownLabour = false,
      this.service = false,
      this.recipe = false,
      this.labourQuantity,
      this.labourBase,
      this.fixedTotal,
      this.kit = const [],
      this.mix = const {},
      this.missing = const []});

  /// Price key, or the item id for the user's own lines.
  final String key;
  final String stage;
  final String unit;
  final double quantity;
  final int price;

  /// The quantity is a rule of thumb, not measured from the model.
  final bool estimated;

  /// The user's own line and its name.
  final bool custom;
  final String? name;

  /// Where [price] comes from, and the region's quote when it is one.
  final PriceSource source;
  final PriceQuote? quote;

  /// Labour per unit when labour is priced by the work, and whether the
  /// user set that rate.
  final int labourRate;
  final bool ownLabour;

  /// Bought as a service or a fee: no labour is added.
  final bool service;

  /// For mixed supply-only and installed lots, only unbundled lots
  /// attract labour. Unit rates use quantity, percentages use spend.
  final double? labourQuantity;
  final double? labourBase;

  /// The price is worked out from the prices of what the line is made of.
  final bool recipe;

  /// The amount when it was added up from parts each rounded on its own
  /// (rebar of several diameters), so every view shows the same sum.
  final double? fixedTotal;
  double get total => fixedTotal ?? quantity * price;

  /// The products of the shopping list the amount is added up from, when
  /// it is: whole packs, shared with whatever else uses them.
  final List<KitPart> kit;

  /// The amount by where its prices come from, when they differ, and the
  /// products of [kit] nobody has a price for.
  final Map<PriceSource, int> mix;
  final List<String> missing;

  /// How much of [total] is priced from [s].
  double from(PriceSource s) =>
      mix.isEmpty ? (s == source ? total : 0) : (mix[s] ?? 0) + 0.0;

  /// How far the line may be off, as a share of its amount: a quote is
  /// close, a regional price less so, an example least; a quantity that is
  /// only a rule of thumb adds to it.
  double get uncertainty {
    double of(PriceSource s) => switch (s) {
          PriceSource.own => 0.05,
          PriceSource.region => 0.12,
          PriceSource.example => 0.25
        };
    final sum = mix.values.fold(0, (s, v) => s + v);
    final price = sum <= 0
        ? of(source)
        : mix.entries.fold(0.0, (s, e) => s + of(e.key) * e.value) / sum;
    return price + (estimated ? 0.2 : 0);
  }
}

class CostEstimate {
  const CostEstimate(
      {required this.currency,
      required this.lines,
      required this.labourPct,
      required this.contingencyPct,
      required this.buildingArea,
      this.labourByWork = false,
      this.selfBuild = const {},
      this.region,
      this.marketSubtotal,
      this.marketMissingCount,
      this.marketLines = const [],
      this.reserveOnMaterials = false,
      this.purchases = const [],
      this.trips = const [],
      this.serviceChanged = const {}});
  final Currency currency;
  final List<CostLine> lines;
  final int labourPct;
  final int contingencyPct;

  /// Floor area over all floors, m².
  final double buildingArea;

  /// Labour by the work done rather than as a share of the materials, the
  /// stages the family builds itself, and the region of the prices used.
  final bool labourByWork;
  final Set<String> selfBuild;
  final String? region;

  /// Verified supplier/official/project quote subtotal for supported bulk
  /// materials. Null when market quotes were not explicitly requested.
  final double? marketSubtotal;

  /// Requested quote components without a usable, current price, counting
  /// a delivery still to be quoted as one.
  final int? marketMissingCount;

  /// Each priced or pending part of the saved market pricing, by stable id.
  final List<MarketLine> marketLines;

  /// The reserve is counted on what is bought, not on the work.
  final bool reserveOnMaterials;

  /// The shopping list, priced: the products the lines are added up from
  /// and those of the lines priced whole.
  final List<MaterialCost> purchases;

  /// Lorries behind the delivery line, and services called done whose
  /// drawing has changed since.
  final List<LorryLoad> trips;
  final Set<ServiceKind> serviceChanged;

  double stageMaterials(String stage) =>
      lines.where((l) => l.stage == stage).fold(0.0, (s, l) => s + l.total);

  /// Labour of one line; the user's own lines and services are taken as
  /// quoted, and nothing is charged on a stage the family builds itself.
  double lineLabour(CostLine l) =>
      l.custom || l.service || selfBuild.contains(l.stage)
          ? 0
          : labourByWork
              ? (l.labourQuantity ?? l.quantity) * l.labourRate
              : (l.labourBase ?? l.total) * labourPct / 100;
  double stageLabour(String stage) => lines
      .where((l) => l.stage == stage)
      .fold(0.0, (s, l) => s + lineLabour(l));
  double stageTotal(String stage) => stageMaterials(stage) + stageLabour(stage);
  double get materials => lines.fold(0.0, (s, l) => s + l.total);
  double get labour => lines.fold(0.0, (s, l) => s + lineLabour(l));
  double get reserveBase => reserveOnMaterials
      ? lines.where((l) => !l.service).fold(0.0, (s, l) => s + l.total)
      : materials + labour;
  double get contingency => reserveBase * contingencyPct / 100;
  double get total => materials + labour + contingency;

  /// The reserve spread evenly over everything, as a share of it.
  double get reserveShare => reserveOnMaterials
      ? contingency / math.max(1, materials + labour)
      : contingencyPct / 100;
  double get perArea => buildingArea <= 0 ? 0 : total / buildingArea;

  /// How far the total may be off either way: each line by how sure its
  /// price and quantity are, labour by how sure its rate is.
  double get spread {
    var s = 0.0;
    for (final l in lines) {
      s += l.total * (l.custom ? 0.05 : l.uncertainty);
      s += lineLabour(l) * (labourByWork && l.ownLabour ? 0.05 : 0.25);
    }
    return s * (1 + reserveShare);
  }

  double get low => math.max(0, total - spread);
  double get high => total + spread;

  /// Share of the total the spread makes, 0.2 for ±20%.
  double get spreadShare => total <= 0 ? 0 : spread / total;

  /// The share of the materials and services priced from [s], 0 to 1.
  double coverage(PriceSource s) =>
      materials <= 0 ? 0 : lines.fold(0.0, (a, l) => a + l.from(s)) / materials;

  /// Products without any price: the total is short of them.
  Set<String> get missing => {for (final l in lines) ...l.missing};

  /// Lines still priced by the built-in example.
  int get examplePrices =>
      lines.where((l) => !l.custom && l.source == PriceSource.example).length;
}

/// Lines priced from supplier files once a vendor sends them, in the order
/// the plan's second phase names: blocks, insulation, waterproofing,
/// roofing, cable and pipe.
const marketExtraKeys = [
  'masonryExt',
  'masonryInt',
  'wallIns',
  'xps',
  'roofIns',
  'atticIns',
  'dampproof',
  'roofMembrane',
  'roofCover',
  'cable',
  'pipe',
];

/// An exact, quantity-bearing request for a regional quote resolver. Steel
/// is kept split by diameter so one house can contain several bar sizes.
List<Map<String, dynamic>> buildMarketRequestLines(
    HouseDocument doc, DerivedHouse derived,
    {required String rebarGrade, required String concreteGrade}) {
  final fd = foundationTakeoff(doc, derived);
  final f = doc.extras.foundation;
  final bs = basementTakeoff(doc);
  final rebar = <(String, int?, double)>[
    (
      'rebar_main',
      f.barDia,
      fd.mainBarLength / 1000 * barKgPerM(f.barDia) / 1000
    ),
    (
      'rebar_partition',
      f.partitionBarDia,
      fd.partitionBarLength / 1000 * barKgPerM(f.partitionBarDia) / 1000
    ),
    (
      'rebar_stirrups',
      f.stirrupDia,
      fd.stirrupLength / 1000 * barKgPerM(f.stirrupDia) / 1000
    ),
    (
      'rebar_partition_stirrups',
      f.partitionStirrupDia,
      fd.partitionStirrupLength / 1000 * barKgPerM(f.partitionStirrupDia) / 1000
    ),
    // Basement reinforcement has a reliable mass estimate, but no specified
    // grade or diameter. Keep it visible as missing instead of claiming a
    // comparable supplier quote.
    ('rebar_basement', null, (bs?.rebarKg ?? 0) / 1000),
  ];
  final out = <Map<String, dynamic>>[
    for (final (id, diameter, quantity) in rebar)
      if (quantity > 0)
        {
          'id': id,
          'material': 'rebar',
          'grade': rebarGrade,
          'diameter_mm': diameter,
          'quantity': quantity,
          'unit': 't',
          'delivery_required': false,
        },
  ];
  if (!doc.extras.cost.concreteOnSite) {
    final volume = (fd.concrete + (bs?.concrete ?? 0)) * 1.03 / 1e9;
    if (volume > 0) {
      out
        ..add({
          'id': 'concrete',
          'material': 'concrete',
          'grade': concreteGrade,
          'diameter_mm': null,
          'quantity': volume,
          'unit': 'm3',
          'delivery_required': true,
        })
        // Pumping is quoted apart from the mix; no public source prices it,
        // so it stays pending until a project quote names it.
        ..add({
          'id': 'concrete_pump',
          'material': 'concrete_pump',
          'grade': 'standard',
          'diameter_mm': null,
          'quantity': volume,
          'unit': 'm3',
          'delivery_required': false,
        });
    }
  }
  // Phase 2 materials: one line each, priced only from supplier files or
  // shared invoices with the same material key, grade word and unit (see
  // docs/price-spec-dictionary.md). Quantities are the estimate's own.
  final x = doc.extras;
  final plain = estimateCost(
      withExtras(
          doc, x.copyWith(cost: x.cost.copyWith(marketSnapshot: () => null))),
      derived);
  for (final key in marketExtraKeys) {
    final l = plain.lines.where((l) => l.key == key && !l.custom).firstOrNull;
    if (l == null || l.quantity <= 0) continue;
    out.add({
      'id': key,
      'material': key,
      'grade': switch (key) {
        'masonryExt' => x.cost.outerUnit.name,
        'masonryInt' => x.cost.innerUnit.name,
        _ => 'standard',
      },
      'diameter_mm': null,
      'quantity': l.quantity,
      'unit': l.unit,
      'delivery_required': false,
    });
  }
  return List.unmodifiable(out);
}

/// One part of the saved market pricing: what was asked, what price was
/// taken and why, and its amount rounded to whole tenge.
class MarketLine {
  const MarketLine(
      {required this.id,
      required this.material,
      required this.quantity,
      required this.unit,
      this.grade,
      this.diameter,
      this.status = 'missing',
      this.price,
      this.amount,
      this.source,
      this.date,
      this.geography,
      this.vendor,
      this.reason,
      this.deliveryPending = false,
      this.delivery = 'unknown',
      this.includesLabour = false,
      this.validUntil});
  final String id;
  final String material;
  final String unit;
  final String? grade;
  final int? diameter;
  final double quantity;

  /// 'project', 'supplier', 'official' or 'missing'.
  final String status;
  final int? price;
  final int? amount;
  final String? source;
  final String? date;
  final String? geography;
  final String? vendor;
  final String? reason;
  final String? validUntil;

  /// The material is priced but its delivery is still to be quoted.
  final bool deliveryPending;
  final String delivery;

  /// A supply-and-install price: the work is in it, so no labour is added
  /// on top. Only one way of pricing a line is ever used.
  final bool includesLabour;
  bool get priced => amount != null;
}

class _MarketSnapshot {
  const _MarketSnapshot(this.lines);
  final List<MarketLine> lines;
  int get subtotal => lines.fold(0, (a, l) => a + (l.amount ?? 0));
  int get missing => lines.where((l) => !l.priced || l.deliveryPending).length;
  Iterable<MarketLine> of(String material) =>
      lines.where((l) => l.material == material);
}

Map<String, dynamic>? _asMap(Object? value) =>
    value is Map ? value.map((k, v) => MapEntry(k.toString(), v)) : null;

String? _text(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

double? _number(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : null;

bool _sameNumber(Object? a, Object? b) {
  final x = _number(a);
  final y = _number(b);
  return x != null &&
      y != null &&
      (x - y).abs() <= math.max(1e-8, x.abs() * 1e-8);
}

/// Prices the current takeoff from the saved result. A saved line counts
/// only while its request is unchanged; when the house changed, the line is
/// pending again and the old result stays stored for comparison.
_MarketSnapshot? _marketSnapshot(Map<String, dynamic> root, String? region,
    Currency currency, List<Map<String, dynamic>> requests) {
  final asOf = _text(root['as_of']);
  final valid = asOf != null &&
      _text(root['region']) == region &&
      root['currency'] == currency.name;
  final saved = <String, Map<String, dynamic>>{};
  for (final raw
      in root['requests'] is List ? root['requests'] as List : const []) {
    final row = _asMap(raw);
    final id = _text(row?['id']);
    if (row != null && id != null) saved[id] = row;
  }
  final results = <String, Map<String, dynamic>>{};
  for (final raw in root['lines'] is List ? root['lines'] as List : const []) {
    final row = _asMap(raw);
    final id = _text(row?['id']);
    if (row != null && id != null) results[id] = row;
  }
  final out = <MarketLine>[];
  for (final req in requests) {
    final id = req['id'] as String;
    final old = saved[id];
    final same = valid &&
        old != null &&
        old['material'] == req['material'] &&
        old['grade'] == req['grade'] &&
        old['diameter_mm'] == req['diameter_mm'] &&
        old['unit'] == req['unit'] &&
        old['delivery_required'] == req['delivery_required'] &&
        _sameNumber(old['quantity'], req['quantity']);
    final row = same ? results[id] : null;
    final quantity = (req['quantity'] as num).toDouble();
    final price = row == null ? null : _usableMarketPrice(row, req, asOf!);
    out.add(MarketLine(
        id: id,
        material: req['material'] as String,
        grade: _text(req['grade']),
        diameter: req['diameter_mm'] as int?,
        quantity: quantity,
        unit: req['unit'] as String,
        status: price == null ? 'missing' : row!['status'] as String,
        price: price,
        // Each line is rounded to whole tenge before lines are added up.
        amount: price == null ? null : (price * quantity).round(),
        source: _text(row?['source']),
        date: _text(row?['date']),
        geography: _text(row?['geography']),
        vendor: _text(row?['vendor']),
        validUntil: _text(row?['valid_until']),
        delivery: _text(row?['delivery']) ??
            (row?['delivery_included'] == true ? 'yes' : 'unknown'),
        deliveryPending: price != null && row!['delivery_pending'] == true,
        includesLabour: price != null && row!['includes_labour'] == true,
        reason: !same
            ? (old == null ? 'not priced yet' : 'quantity or spec changed')
            : _text(row?['reason'])));
  }
  return _MarketSnapshot(List.unmodifiable(out));
}

/// Prices [requests] from a saved market result the way the estimate does.
List<MarketLine> priceMarketRequests(Map<String, dynamic> saved, String? region,
        Currency currency, List<Map<String, dynamic>> requests) =>
    _marketSnapshot(saved, region, currency, requests)!.lines;

int? _usableMarketPrice(
    Map<String, dynamic> row, Map<String, dynamic> request, String asOf) {
  if (!{'supplier', 'official', 'project'}.contains(row['status'])) return null;
  final price = _number(row['price']);
  final date = _text(row['date']);
  if (price == null ||
      price <= 0 ||
      price > 0x7fffffff ||
      row['unit'] != request['unit'] ||
      date == null ||
      date.compareTo(asOf) > 0) {
    return null;
  }
  if (request['material'] == 'rebar' && request['diameter_mm'] == null) {
    return null;
  }
  if (request['delivery_required'] == true &&
      row['delivery_included'] != true &&
      row['delivery_pending'] != true) {
    return null;
  }
  if (row['status'] == 'project') {
    final validUntil = _text(row['valid_until']);
    if (validUntil == null || validUntil.compareTo(asOf) < 0) return null;
  }
  return price.round();
}

PriceBook? _readFrozenBook(
    Map<String, dynamic>? raw, String region, Currency currency) {
  if (raw == null) return null;
  final prices = <String, PriceQuote>{};
  final labour = <String, PriceQuote>{};
  void read(Object? value, Map<String, PriceQuote> into) {
    final map = _asMap(value);
    if (map == null) return;
    for (final entry in map.entries) {
      final v = entry.value;
      if (v is num) {
        into[entry.key] = PriceQuote(v.round(), source: 'snapshot');
      } else {
        final m = _asMap(v);
        final p = _number(m?['price']);
        if (p != null && p > 0 && p <= 0x7fffffff) {
          into[entry.key] = PriceQuote(p.round(),
              source: _text(m?['source']) ?? 'snapshot',
              date: _text(m?['date']) ?? '');
        }
      }
    }
  }

  read(raw['prices'], prices);
  read(raw['labour'], labour);
  return PriceBook(
      region: region,
      currency: currency,
      prices: Map.unmodifiable(prices),
      labour: Map.unmodifiable(labour));
}

/// [currency] decides when the design has not chosen one. [book] is the
/// price list of the design's region; it is used when it is in the
/// estimate's currency.
CostEstimate estimateCost(HouseDocument doc, DerivedHouse derived,
    {Currency currency = Currency.cny,
    PriceBook? book,
    String? rebarGrade,
    String? concreteGrade}) {
  final x = doc.extras;
  final spec = x.cost;
  final cur = spec.currency ?? currency;
  final prices = examplePrices(cur);
  final labour = exampleLabour(cur);
  final storedSnapshot = _asMap(spec.toJson()['marketSnapshot']);
  final frozenBook = _readFrozenBook(_asMap(storedSnapshot?['book']),
      _text(storedSnapshot?['region']) ?? '', cur);
  final regional = storedSnapshot != null
      ? (storedSnapshot['currency'] == cur.name &&
              _text(storedSnapshot['region']) == spec.region &&
              _text(storedSnapshot['as_of']) != null
          ? frozenBook
          : null)
      : book != null &&
              book.currency == cur &&
              (spec.region == null || book.region == spec.region)
          ? book
          : null;
  final requests = storedSnapshot == null
      ? const <Map<String, dynamic>>[]
      : buildMarketRequestLines(doc, derived,
          rebarGrade:
              rebarGrade ?? _text(storedSnapshot['rebar_grade']) ?? 'A500C',
          concreteGrade: concreteGrade ??
              _text(storedSnapshot['concrete_grade']) ??
              x.foundation.concrete);
  final market = storedSnapshot == null
      ? null
      : _marketSnapshot(storedSnapshot, spec.region, cur, requests);
  // A line is priced from the market only when every part of it is: rebar
  // of all its diameters, or the whole volume of ready-mix.
  final delivered = <String>{};
  CostLine? marketLine(String key, String stage, double quantity,
      {bool estimated = false}) {
    if (market == null || spec.prices.containsKey(key)) return null;
    if (key == 'concrete' && spec.concreteOnSite) return null;
    final parts = market.of(key).toList();
    if (parts.isEmpty || parts.any((p) => !p.priced)) return null;
    final qty = parts.fold(0.0, (a, p) => a + p.quantity);
    if ((qty - quantity).abs() > math.max(1e-6, quantity * 1e-6)) return null;
    final total = parts.fold(0, (a, p) => a + p.amount!);
    final dates = parts.map((p) => p.date ?? '').toList()..sort();
    final price = (total / quantity).round();
    if (parts.every((p) => p.delivery == 'yes' && !p.deliveryPending)) {
      delivered.add(key);
    }
    final work = parts.where((p) => !p.includesLabour);
    final mixed = work.isNotEmpty && work.length != parts.length;
    return CostLine(
        key: key,
        stage: stage,
        quantity: quantity,
        unit: costUnit(key),
        price: price,
        estimated: estimated,
        fixedTotal: total.toDouble(),
        labourQuantity:
            mixed ? work.fold<double>(0.0, (s, p) => s + p.quantity) : null,
        labourBase:
            mixed ? work.fold<double>(0.0, (s, p) => s + p.amount!) : null,
        source: PriceSource.region,
        quote: PriceQuote(price,
            source: parts.map((p) => p.status).toSet().join('+'),
            date: dates.first),
        labourRate: spec.labourPrices[key] ??
            regional?.labour[key]?.price ??
            labour[key] ??
            0,
        ownLabour: spec.labourPrices.containsKey(key),
        service:
            serviceLines.contains(key) || parts.every((p) => p.includesLabour));
  }

  final details = spec.details;
  final priced =
      priceMaterials(materialList(doc, derived), cur, spec, book: regional);
  final kits = lineKits(priced);
  final lines = <CostLine>[];
  void line(String key, String stage, double quantity,
      {bool estimated = false, MasonryUnit unit = MasonryUnit.aerated}) {
    if (quantity <= 0 ||
        details.skipped.contains(key) ||
        details.contracts.containsKey(stage)) {
      return;
    }
    final fromMarket = marketLine(key, stage, quantity, estimated: estimated);
    if (fromMarket != null) {
      lines.add(fromMarket);
      return;
    }
    // Existing all-room finish quotes also cover tiles until priced separately.
    final inherited = key == 'finishTileArea' ? 'finishArea' : key;
    final own = spec.prices[key] ?? spec.prices[inherited];
    final bookKey = unit == MasonryUnit.aerated ? key : 'masonry_${unit.name}';
    // Concrete mixed on site is not the ready-mix the list prices.
    final quote = key == 'concrete' && spec.concreteOnSite
        ? null
        : regional?.prices[bookKey] ??
            (key == 'finishTileArea' ? regional?.prices[inherited] : null);
    final example =
        unit == MasonryUnit.aerated ? prices[key]! : masonryPrices[cur]![unit]!;
    final installed = own != null &&
        spec.installedPrices
            .contains(spec.prices.containsKey(key) ? key : inherited);
    // Lines the shopping list covers whole are what the list buys for
    // them, so the two are one sum and a price of cement or brick reaches
    // both. A price of the whole line comes first, unless it is the price
    // of the very product the list buys.
    final parts = kits[key] ?? const <KitPart>[];
    final product = parts.any((p) => p.product.key == key);
    final kit = parts.isNotEmpty &&
        !installed &&
        (product || own == null && quote == null);
    final sum = parts.fold(0, (s, p) => s + p.amount);
    final mix = <PriceSource, int>{};
    if (kit) {
      for (final p in parts) {
        mix[p.product.source] = (mix[p.product.source] ?? 0) + p.amount;
      }
    }
    final dated = [
      for (final p in parts)
        if (p.product.quote case final q?) q
    ]..sort((a, b) => a.date.compareTo(b.date));
    lines.add(CostLine(
        key: key,
        stage: stage,
        quantity: quantity,
        unit: costUnit(key),
        price: own ??
            quote?.price ??
            (product
                ? parts.firstWhere((p) => p.product.key == key).product.price ??
                    example
                : kit
                    ? (sum / quantity).round()
                    : example),
        fixedTotal: kit ? sum + 0.0 : null,
        kit: kit ? List.unmodifiable(parts) : const [],
        mix: mix,
        missing: [
          if (kit)
            for (final p in parts)
              if (p.product.price == null) p.product.key
        ],
        source: kit
            ? mix.entries.reduce((a, b) => b.value > a.value ? b : a).key
            : own != null
                ? PriceSource.own
                : quote != null
                    ? PriceSource.region
                    : PriceSource.example,
        quote: own != null
            ? null
            : quote ?? (kit && dated.isNotEmpty ? dated.first : null),
        recipe: kit && !product,
        // Work on a roof is a share of the whole covering put up, which is
        // what the share was set against, not of the bare sheets.
        labourBase: kit && (key == 'roofFrame' || key.startsWith('roofCover'))
            ? quantity * example
            : null,
        labourRate: spec.labourPrices[key] ??
            spec.labourPrices[inherited] ??
            regional?.labour[key]?.price ??
            regional?.labour[inherited]?.price ??
            labour[key] ??
            0,
        ownLabour: spec.labourPrices.containsKey(key) ||
            spec.labourPrices.containsKey(inherited),
        service: serviceLines.contains(key) || installed,
        estimated: estimated));
  }

  final fd = foundationTakeoff(doc, derived);
  final wt = wallTakeoff(doc, derived);
  final f = x.foundation;
  final rebar = (fd.mainBarLength / 1000 * barKgPerM(f.barDia) +
          fd.partitionBarLength / 1000 * barKgPerM(f.partitionBarDia) +
          fd.stirrupLength / 1000 * barKgPerM(f.stirrupDia) +
          fd.partitionStirrupLength / 1000 * barKgPerM(f.partitionStirrupDia)) /
      1000;
  // A basement is dug, cast and waterproofed with the foundation.
  final bs = basementTakeoff(doc);
  line('excavation', 'found', (fd.excavation + (bs?.excavation ?? 0)) / 1e9);
  line('cushion', 'found', (fd.cushion + (bs?.cushion ?? 0)) / 1e9);
  final concreteQuantity = (fd.concrete + (bs?.concrete ?? 0)) * 1.03 / 1e9;
  line('concrete', 'found', concreteQuantity);
  if (market != null && !spec.concreteOnSite && concreteQuantity > 0) {
    final pumpPrice = spec.prices['concrete_pump'];
    final pump = pumpPrice == null
        ? marketLine('concrete_pump', 'found', concreteQuantity)
        : CostLine(
            key: 'concrete_pump',
            stage: 'found',
            quantity: concreteQuantity,
            unit: 'm3',
            price: pumpPrice,
            fixedTotal: (concreteQuantity * pumpPrice).roundToDouble(),
            source: PriceSource.own,
            service: true);
    if (pump != null && !details.contracts.containsKey('found')) {
      lines.add(pump);
    }
  }
  line('rebar', 'found', rebar + (bs?.rebarKg ?? 0) / 1000);
  line('formwork', 'found', (fd.formwork + (bs?.formwork ?? 0)) / 1e6);
  line('xps', 'found', (fd.xps + (bs?.xps ?? 0)) / 1e6);
  line('dampproof', 'found',
      (fd.waterproofing + (bs?.waterproofing ?? 0)) / 1e6);
  line('blind', 'found', fd.blinding / 1e6);

  // Walls: the structural layers of the outside wall with the gables, then
  // inner walls; the reinforced belts take the place of masonry.
  final st = structureTakeoff(doc, derived);
  final net = math.max(0.0, wt.exteriorGross - wt.exteriorOpenings) / 1e6;
  final masonry = masonryVolumes(doc, wt, st);
  line('masonryExt', 'walls', masonry.exterior, unit: spec.outerUnit);
  line('masonryInt', 'walls', masonry.interior, unit: spec.innerUnit);
  line('ringBeam', 'walls', st.beltVolume / 1e9);
  line('lintel', 'walls', st.lintelLength / 1000);
  if (x.wallLayers.any((l) => l.material == LayerMaterial.ins)) {
    line('wallIns', 'walls', net);
  }
  // The facade and the roof covering are priced as the material chosen.
  line(facadeKey(x.exterior.facade), 'walls', net);

  final ground = derived.floors.first.base;
  final top = derived.floors.last.base;
  double cellArea(FloorBase base) => footprintArea(base) / 1e6;
  final groundArea = cellArea(ground);
  final topArea = cellArea(top);
  final slab = doc.defaults.slabThickness / 1000;
  var upperArea = 0.0;
  for (var i = 1; i < derived.floors.length; i++) {
    upperArea += cellArea(derived.floors[i].base);
  }
  // Balconies are cast with the floor they open from.
  final bt = balconyTakeoff(doc);
  line('floorSlab', 'walls', (upperArea + bt.slab / 1e6) * slab);
  line('railing', 'finish', bt.railing / 1000);
  // Each flight of stairs, cast with the floors it joins.
  line('stair', 'walls', doc.floors.fold(0.0, (s, f) => s + f.stairs.length));
  line('canopy', 'roof', bt.canopy / 1e6);
  // Chimneys and the stoves at their feet.
  final ch = chimneyTakeoff(doc);
  line('chimney', 'mep', ch.brick / 1000);
  line('chimney_steel', 'mep', ch.steel / 1000);
  line('stove', 'mep', ch.stoves.toDouble());
  line('fireplace', 'mep', ch.fireplaces.toDouble());

  // Roof.
  final roof = doc.roof;
  final t = doc.defaults.outerWallThickness / 1000;
  final outerWalls = wallsOf(top, x.foundation)
      .where((wall) => wall.role == WallRole.exterior)
      .fold(0.0, (s, wall) => s + wall.rect.area / 1e6);
  final innerTop = math.max(0.0, topArea - outerWalls);
  if (roof.type == RoofType.flat) {
    line('roofSlab', 'roof', topArea * slab);
    line('roofMembrane', 'roof', innerTop);
    if (x.roofLayers.any((l) => l.material == LayerMaterial.ins)) {
      line('roofIns', 'roof', innerTop);
    }
    final perimeter = top.edges
        .where((e) => e.kind == 'exterior')
        .fold(0.0, (s, e) => s + (e.end.pos - e.start.pos) / 1000);
    line('parapetWp', 'roof', math.max(0.0, perimeter - 8 * t) * 0.3);
  } else {
    final rt = roofTakeoff(doc)!;
    final area = rt.area;
    line(roofCoverKey(x.exterior.roof), 'roof', area);
    line('roofFrame', 'roof', area);
    if (roof.attic) {
      // A lived-in attic is insulated and lined along the slopes.
      final slopes = innerTop / math.cos(roof.pitchDeg! * math.pi / 180);
      line('atticIns', 'roof', slopes);
      line('atticLining', 'roof', slopes);
    } else {
      line('atticIns', 'roof', innerTop);
    }
    line('gutter', 'roof', rt.eaves);
  }

  // Doors and windows.
  var glass = 0.0;
  var entry = 0;
  var inner = 0;
  for (final g in derived.floors) {
    for (final p in g.openings) {
      // One that does not fit its wall is an error, not a purchase.
      if (p.status != 'ok') continue;
      if (p.opening.kind == OpeningKind.door) {
        p.host?.kind == 'exterior' ? entry++ : inner++;
      } else {
        glass += p.opening.width * p.opening.height / 1e6;
      }
    }
  }
  line('windows', 'openings', glass);
  line('doorEntry', 'openings', entry.toDouble());
  line('doorsInt', 'openings', inner.toDouble());

  var clear = 0.0;
  var tileArea = 0.0;
  for (var i = 0; i < doc.floors.length; i++) {
    final g = derived.floors[i];
    for (final r in doc.floors[i].rooms) {
      if (usesTileFinish(r.type)) {
        tileArea += (g.base.roomsById[r.id]?.clearArea ?? 0) / 1e6;
      }
    }
    for (final s in g.base.roomGeometry) {
      clear += s.clearArea / 1e6;
    }
  }
  final services = houseServices(doc, derived);
  for (final l in services.lines) {
    line(l.key, 'mep', l.quantity, estimated: l.estimated);
  }

  // Floors and finishes.
  final outerGround = wallsOf(ground, x.foundation)
      .where((wall) => wall.role == WallRole.exterior)
      .fold(0.0, (s, wall) => s + wall.rect.area / 1e6);
  line('groundFloor', 'finish', math.max(0.0, groundArea - outerGround));
  line('finishArea', 'finish',
      clear > 0 ? clear - tileArea : groundArea - outerGround);

  line('finishTileArea', 'finish', tileArea);

  // The plot.
  final site = x.site;
  if (site != null) {
    final areas = siteAreas(site);
    final gates = site.items.where((i) => i.kind == SiteKind.gate);
    if (site.fence) {
      line(
          'fence',
          'site',
          math.max(
              0.0,
              2 * (site.width + site.depth) / 1000 -
                  gates.fold(
                      0.0, (s, g) => s + math.max(g.width, g.depth) / 1000)));
    }
    line('gate', 'site', gates.length.toDouble());
    line('outbuilding', 'site',
        siteBuildings.fold(0.0, (s, k) => s + (areas[k] ?? 0)));
    line('paving', 'site', areas[SiteKind.yard] ?? 0);
    line('well', 'site',
        site.items.where((i) => i.kind == SiteKind.well).length.toDouble());
    line('septic', 'site',
        site.items.where((i) => i.kind == SiteKind.septic).length.toDouble());
  }

  // What no drawing shows: scaffolding around the walls, lorries for what
  // the suppliers do not bring, and connecting the house to the mains.
  var trips = const <LorryLoad>[];
  if (masonry.exterior + masonry.interior > 0) {
    line('scaffold', 'general', wt.exteriorGross / 1e6);
    trips = deliveries([
      for (final m in priced)
        if (m.covered < 1 &&
            (m.line.lines.isEmpty ||
                !m.line.lines.keys.every(delivered.contains)))
          m.line
    ], details.delivered.toSet());
    line('delivery', 'general', trips.fold(0.0, (s, t) => s + t.trips),
        estimated: true);
    line('connection', 'general', 1, estimated: true);
  }

  // A stage given away whole costs what was agreed, materials and work.
  for (final e in details.contracts.entries) {
    lines.add(CostLine(
        key: 'contract',
        stage: e.key,
        quantity: 1,
        unit: 'pcs',
        price: e.value,
        source: PriceSource.own,
        service: true));
  }

  for (final item in spec.items) {
    lines.add(CostLine(
        key: item.id,
        stage: 'other',
        quantity: item.quantity / 100,
        unit: item.unit,
        price: item.price,
        name: item.name,
        source: PriceSource.own,
        custom: true));
  }

  double? marketSubtotal;
  int? marketMissingCount;
  if (market != null) {
    // The user's own price of a line is kept over any quote and counts as
    // priced; it is not mixed with market parts of the same line.
    var subtotal = 0;
    var missing = 0;
    for (final key in {for (final p in market.lines) p.material}) {
      final parts = market.of(key).toList();
      final own = spec.prices[key];
      if (own != null) {
        subtotal += (own * parts.fold(0.0, (a, p) => a + p.quantity)).round();
      } else {
        subtotal += parts.fold(0, (a, p) => a + (p.amount ?? 0));
        missing += parts.where((p) => !p.priced || p.deliveryPending).length;
      }
    }
    marketSubtotal = subtotal.toDouble();
    marketMissingCount = missing;
  }

  var area = 0.0;
  for (final g in derived.floors) {
    area += cellArea(g.base);
  }
  return CostEstimate(
      currency: cur,
      lines: List.unmodifiable(lines),
      labourPct: spec.labourPct,
      contingencyPct: spec.contingencyPct,
      buildingArea: area,
      labourByWork: spec.labourByWork,
      selfBuild: spec.selfBuild.toSet(),
      region: regional?.region ?? spec.region,
      marketSubtotal: marketSubtotal,
      marketMissingCount: marketMissingCount,
      reserveOnMaterials: details.reserveOnMaterials,
      purchases: List.unmodifiable(priced),
      trips: trips,
      serviceChanged: services.changed,
      marketLines: market?.lines ?? const []);
}
