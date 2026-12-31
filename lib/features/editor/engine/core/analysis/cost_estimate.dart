import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/seven_stages.dart';
import 'package:yusal/features/editor/engine/core/analysis/structure_gaps.dart';
import 'package:yusal/features/editor/engine/core/analysis/structure_members.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_scope.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/market_quotes.dart';
import 'package:yusal/features/editor/engine/core/analysis/deliveries.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/services.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_ledger.dart';
import 'package:yusal/features/editor/engine/core/analysis/site_analysis.dart';

export 'package:yusal/features/editor/engine/core/analysis/market_quotes.dart';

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

/// Lines the price lists of the back end have no key for yet: priced by the
/// example or the user, and not sent as a price report.
const ownPriceKeys = {'doorOuter', 'atticFloor'};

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
    'atticFloor': 95,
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
    'doorOuter': 1500,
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
    'atticFloor': 5500,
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
    'doorOuter': 100000,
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
  'atticFloor': 'm2',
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
  'doorOuter': 'pcs',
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
  'column': 'm3',
  'tieColumn': 'm3',
  'beam': 'm3',
  'floorScreed': 'm2',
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
    'atticFloor': 45,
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
    'doorOuter': 200,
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
    'atticFloor': 3500,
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
    'doorOuter': 15000,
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
  const PriceQuote(this.price,
      {this.source = '', this.date = '', this.regional = false});
  final int price;

  /// 'stat' for official statistics, 'market' for prices people reported,
  /// 'team' for prices the team entered.
  final String source;

  /// The day the price was seen, YYYY-MM-DD.
  final String date;

  /// The region's own price, not the whole country's standing in for it.
  final bool regional;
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

  /// Labour per unit of the work done, and whether the user set that rate.
  final int labourRate;
  final bool ownLabour;

  /// Nobody has a labour rate for it: labour is a share of the materials.
  bool get labourByShare => labourRate == 0 && !ownLabour;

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
      this.selfBuild = const {},
      this.region,
      this.marketSubtotal,
      this.marketMissingCount,
      this.marketLines = const [],
      this.reserveOnMaterials = false,
      this.purchases = const [],
      this.trips = const [],
      this.serviceChanged = const {},
      this.gaps = const {},
      this.sevenStages = true});
  final Currency currency;
  final List<CostLine> lines;
  final int labourPct;
  final int contingencyPct;

  /// Floor area over all floors, m².
  final double buildingArea;

  /// The stages the family builds itself, and the region of the prices used.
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

  /// The ids of the saved quotes the prices come from.
  Set<String> get quotesInUse => {
        for (final l in marketLines)
          if (l.priced) l.id
      };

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

  /// Whether the family does all the work itself; null when only some of it.
  bool? get allSelf {
    final work = {
      for (final l in lines)
        if (!l.service && !l.custom) l.stage
    };
    final own = work.where(selfBuild.contains).length;
    return own == 0
        ? false
        : own == work.length
            ? true
            : null;
  }

  /// Labour of one line, by the work done and, only where there is no rate
  /// for it, as a share of its materials; the user's own lines and services are taken as
  /// quoted, and nothing is charged on a stage the family builds itself.
  double lineLabour(CostLine l) =>
      l.custom || l.service || selfBuild.contains(l.stage)
          ? 0
          : l.labourByShare
              ? (l.labourBase ?? l.total) * labourPct / 100
              : (l.labourQuantity ?? l.quantity) * l.labourRate;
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
      s += lineLabour(l) * (l.ownLabour ? 0.05 : 0.25);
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

  /// What holds the house up and is not counted, by the line it belongs to:
  /// the total is short of it.
  final Map<String, StructureGap> gaps;

  /// The lines are grouped by [costStageOf].
  final bool sevenStages;

  /// The gaps of [stage].
  Map<String, StructureGap> gapsIn(String stage) => {
        for (final e in gaps.entries)
          if (costStageOf(e.key, bearingStage(e.key), seven: sevenStages) ==
              stage)
            e.key: e.value
      };

  /// Everything the house needs is counted and has a price.
  bool get complete => missing.isEmpty && gaps.isEmpty;

  /// Products without any price: the total is short of them.
  Set<String> get missing => {for (final l in lines) ...l.missing};

  /// Whether any of the total stands on a built-in example, of a product or
  /// of work.
  bool get examplesInTotal => lines.any((l) =>
      !l.custom &&
      (l.from(PriceSource.example) > 0 || !l.ownLabour && lineLabour(l) > 0));

  /// Lines still priced by the built-in example.
  int get examplePrices =>
      lines.where((l) => !l.custom && l.source == PriceSource.example).length;
}

/// The list the design is priced from: the one frozen with its market
/// answer, else [book] when it is of the same region and money.
PriceBook? regionalBook(CostSpec spec, Currency cur, PriceBook? book) {
  final saved = asMap(spec.toJson()['marketSnapshot']);
  if (saved == null) {
    return book != null &&
            book.currency == cur &&
            (spec.region == null || book.region == spec.region)
        ? book
        : null;
  }
  return saved['currency'] == cur.name &&
          textOf(saved['region']) == spec.region &&
          textOf(saved['as_of']) != null
      ? readFrozenBook(asMap(saved['book']), textOf(saved['region']) ?? '', cur)
      : null;
}

/// [currency] decides when the design has not chosen one. [book] is the
/// price list of the design's region; it is used when it is in the
/// estimate's currency. [keepQuotes] are the saved quotes that hold
/// whatever the quantity, for a house worked out built another way.
CostEstimate estimateCost(HouseDocument doc, DerivedHouse derived,
    {Currency currency = Currency.cny,
    PriceBook? book,
    String? rebarGrade,
    String? today,
    Set<String> keepQuotes = const {},
    String? concreteGrade}) {
  final x = doc.extras;
  final spec = x.cost;
  final cur = spec.currency ?? currency;
  final prices = examplePrices(cur);
  final labour = exampleLabour(cur);
  final storedSnapshot = asMap(spec.toJson()['marketSnapshot']);
  final regional = regionalBook(spec, cur, book);
  final requests = storedSnapshot == null
      ? const <Map<String, dynamic>>[]
      : buildMarketRequestLines(doc, derived,
          rebarGrade:
              rebarGrade ?? textOf(storedSnapshot['rebar_grade']) ?? 'A500C',
          concreteGrade: concreteGrade ??
              textOf(storedSnapshot['concrete_grade']) ??
              x.foundation.concrete);
  final market = storedSnapshot == null
      ? null
      : readMarketAnswer(storedSnapshot, spec.region, cur, requests,
          today: today ?? marketDay(), keep: keepQuotes);
  // A line is priced from the market only when every part of it is: rebar
  // of all its diameters, or the whole volume of ready-mix.
  final delivered = <String>{};
  CostLine? marketLine(String key, String stage, double quantity,
      {bool estimated = false}) {
    if (market == null || spec.prices.containsKey(key)) return null;
    // Foundation steel is priced per diameter in the kit, including
    // tying wire, even when the market knows only some diameters.
    if (key == 'rebar') return null;
    if (key == 'concrete' && spec.concreteOnSite) return null;
    final parts = market.of(key).toList();
    if (parts.isEmpty || parts.any((p) => !p.priced)) return null;
    final qty = parts.fold(0.0, (a, p) => a + p.quantity);
    final partial = (qty - quantity).abs() > math.max(1e-6, quantity * 1e-6);
    // Ready-mix is requested net of orders. Only the remainder gets
    // the new installed rate. Keep the old basis for the earlier lot.
    // Pumping has no other basis: all of it goes at the quote.
    final pumping = key == 'concrete_pump';
    if (partial && (key != 'concrete' && !pumping || qty > quantity)) {
      return null;
    }
    final prior = partial ? quantity - qty : 0.0;
    final oldPrice =
        regional?.prices[key]?.price ?? (pumping ? parts.first.price : null);
    final earlier = partial ? (prior * (oldPrice ?? prices[key]!)).round() : 0;
    final total = parts.fold(earlier, (a, p) => a + p.amount!);
    final dates = parts.map((p) => p.date ?? '').toList()..sort();
    final price = (total / quantity).round();
    if (!partial &&
        parts.every((p) => p.delivery == 'yes' && !p.deliveryPending)) {
      delivered.add(key);
    }
    final work = parts.where((p) => !p.includesLabour);
    final mixed = (partial || work.isNotEmpty) && work.length != parts.length;
    return CostLine(
        key: key,
        stage: stage,
        quantity: quantity,
        unit: costUnit(key),
        price: price,
        estimated: estimated,
        fixedTotal: total.toDouble(),
        labourQuantity:
            mixed ? work.fold<double>(prior, (s, p) => s + p.quantity) : null,
        labourBase: mixed
            ? work.fold<double>(earlier.toDouble(), (s, p) => s + p.amount!)
            : null,
        source: PriceSource.region,
        mix: partial && oldPrice == null
            ? {
                PriceSource.example: earlier,
                PriceSource.region: total - earlier,
              }
            : const {},
        quote: PriceQuote(price,
            source: parts.map((p) => p.status).toSet().join('+'),
            date: dates.first),
        labourRate: spec.labourPrices[key] ??
            regional?.labour[key]?.price ??
            labour[key] ??
            0,
        ownLabour: spec.labourPrices.containsKey(key),
        service: serviceLines.contains(key) ||
            (!partial && parts.every((p) => p.includesLabour)));
  }

  final details = spec.details;
  final quoted = {
    for (final p in market?.lines ?? const <MarketLine>[])
      if (p.product != null && p.priced)
        p.product!: p
      else if (p.material == 'rebar' && p.diameter != null && p.priced)
        'found:rebar/Ø${p.diameter}': p
  };
  final priced = priceMaterials(materialList(doc, derived), cur, spec,
      book: regional,
      installedProducts: {
        for (final e in quoted.entries)
          if (e.value.includesLabour) e.key
      },
      quotes: {
        for (final MapEntry(:key, value: p) in quoted.entries)
          key: (
            price: p.price!,
            source: PriceSource.region,
            quote: PriceQuote(p.price!, source: p.status, date: p.date ?? '')
          )
      });
  final kits = lineKits(priced);
  final orders = priced.any((m) => m.includesLabour)
      ? ownerOrders(priced, SiteLedger.of(details.events))
      : null;
  double installedShare(MaterialCost m) {
    if (!m.includesLabour || m.line.quantity <= 0) return 0;
    final order = orders!['${m.line.stage}:${m.line.id}']!;
    return (order.need / m.line.quantity).clamp(0.0, 1.0);
  }

  final contracts = {
    for (final e in details.contracts.entries)
      if (stageInScope(details.scope, e.key)) e.key: e.value
  };
  final lines = <CostLine>[];
  final structure = x.structure;
  final seven = bySevenStages(x);
  final gaps = <String, StructureGap>{};
  for (final e in memberGaps(doc, derived).entries) {
    if (!contracts.containsKey('walls')) gaps[e.key] = e.value;
  }
  void line(String key, String was, double quantity,
      {bool estimated = false, MasonryUnit unit = MasonryUnit.aerated}) {
    final stage = costStageOf(key, was, seven: seven);
    if (quantity <= 0 ||
        contracts.containsKey(stage) ||
        structure.notNeeded.contains(key) ||
        !inScope(details.scope, was, key)) {
      return;
    }
    if (details.skipped.contains(key)) {
      // A frame carries by itself; what fills it does not.
      if (bearingLines.contains(key) &&
          !(key == 'masonryExt' && structure.system == StructureSystem.frame)) {
        gaps[key] = StructureGap.leftOut;
      }
      return;
    }
    // Walls of several kinds are what the list buys for them: no price of
    // one cubic metre is right for all.
    final mixed = key.startsWith('masonry') && details.walls.isNotEmpty;
    final fromMarket = marketLine(key, stage, quantity, estimated: estimated);
    if (fromMarket != null) {
      lines.add(fromMarket);
      return;
    }
    // Existing all-room finish quotes also cover tiles until priced separately.
    final inherited = key == 'finishTileArea' ? 'finishArea' : key;
    final own = mixed ? null : spec.prices[key] ?? spec.prices[inherited];
    final bookKey = unit == MasonryUnit.aerated ? key : 'masonry_${unit.name}';
    // Concrete mixed on site is not the ready-mix the list prices.
    final ready = key == 'lintel' && structure.lintels == LintelKind.precast;
    final quote = key == 'concrete' && spec.concreteOnSite || mixed || ready
        ? null
        : regional?.prices[bookKey] ??
            (key == 'finishTileArea' ? regional?.prices[inherited] : null);
    final example = ready
        ? null
        : unit == MasonryUnit.aerated
            ? prices[key]
            : masonryPrices[cur]![unit];
    final installed = own != null &&
        spec.installedPrices
            .contains(spec.prices.containsKey(key) ? key : inherited);
    // Lines the shopping list covers whole are what the list buys for
    // them, so the two are one sum and a price of cement or brick reaches
    // both. A price of the whole line comes first, unless it is the price
    // of the very product the list buys.
    final parts = [
      for (final p in kits[key] ?? const <KitPart>[])
        if (p.product.key != 'screed' || p.product.line.stage == stage) p
    ];
    final product = parts.any((p) => p.product.key == key);
    final kit = parts.isNotEmpty &&
        !installed &&
        (product || own == null && quote == null);
    final sum = parts.fold(0, (s, p) => s + p.amount);
    final bundled = parts.fold<double>(
        0.0, (s, p) => s + p.amount * installedShare(p.product));
    // Installation covers work, not spare packs or expensive trim. Use
    // each primary product's net contribution to this particular line.
    double measure(MaterialCost m) {
      final k = m.line.key;
      if (k == key) return m.quantity;
      if (const {'roofSheet', 'profiledSheet', 'seamSheet'}.contains(k) ||
          (k == 'timber' && (key == 'roofFrame' || key == 'atticFloor')) ||
          (key.startsWith('masonry') &&
              const {'brick', 'blockAerated', 'blockCinder'}.contains(k))) {
        return (m.line.lines[key] ?? 0) * m.line.priceFactor;
      }
      return 0;
    }

    final measured = parts.fold(0.0, (s, p) => s + measure(p.product));
    final installedMeasure = parts.fold<double>(
        0.0, (s, p) => s + measure(p.product) * installedShare(p.product));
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
                    example ??
                    0
                : kit
                    ? (sum / quantity).round()
                    : example ?? 0),
        fixedTotal: kit ? sum + 0.0 : null,
        kit: kit ? List.unmodifiable(parts) : const [],
        mix: mix,
        missing: [
          if (kit)
            for (final p in parts)
              if (p.product.price == null) p.product.key,
          if (!kit && own == null && quote == null && example == null) key,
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
        labourBase: kit ? sum - bundled : null,
        labourQuantity: !kit || bundled == 0
            ? null
            : measured > 0
                ? quantity * (1 - installedMeasure / measured)
                : quantity * (sum - bundled) / sum,
        labourRate: spec.labourPrices[key] ??
            spec.labourPrices[inherited] ??
            (ready ? null : regional?.labour[key]?.price) ??
            regional?.labour[inherited]?.price ??
            labour[key] ??
            0,
        ownLabour: spec.labourPrices.containsKey(key) ||
            spec.labourPrices.containsKey(inherited),
        service: serviceLines.contains(key) ||
            installed ||
            (kit && bundled > 0 && bundled == sum),
        estimated: estimated));
  }

  final fd = foundationTakeoff(doc, derived);
  final wt = wallTakeoff(doc, derived);
  final rebar = priced
      .where((c) => c.line.stage == 'found' && c.line.key == 'rebar')
      .fold(0.0, (s, c) {
    // The mesh of the ground floor is a line of its own.
    final uses = c.line.lines;
    final all = uses.values.fold(0.0, (s, v) => s + v);
    return s + (all <= 0 ? 1 : (uses['rebar'] ?? 0) / all) * c.quantity;
  });
  // A basement is dug, cast and waterproofed with the foundation.
  final bs = basementTakeoff(doc);
  line('excavation', 'found', (fd.excavation + (bs?.excavation ?? 0)) / 1e9);
  line('cushion', 'found', (fd.cushion + (bs?.cushion ?? 0)) / 1e9);
  final concreteQuantity = (fd.concrete + (bs?.concrete ?? 0)) * 1.03 / 1e9;
  line('concrete', 'found', concreteQuantity);
  final pumpPrice = spec.prices['concrete_pump'];
  if ((market != null || pumpPrice != null) &&
      !spec.concreteOnSite &&
      concreteQuantity > 0 &&
      !details.skipped.contains('concrete') &&
      !spec.installedPrices.contains('concrete') &&
      inScope(details.scope, 'found', 'concrete')) {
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
    if (pump != null && !contracts.containsKey('found')) {
      lines.add(pump);
    }
  }
  line('rebar', 'found', rebar);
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
  for (final k in MemberKind.values) {
    line(memberLines[k]!, 'walls',
        st.members.of(k).fold(0.0, (s, m) => s + m.volume) / 1e9);
  }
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
    line('parapetWp', 'roof', parapetFlashing(doc, top));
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
      // Under a cold attic the ceiling hangs on beams of its own.
      line('atticFloor', 'roof', innerTop);
      line('atticIns', 'roof', innerTop);
    }
    line('gutter', 'roof', rt.eaves);
  }

  // Doors and windows.
  var glass = 0.0;
  var entry = 0;
  var outer = 0;
  var inner = 0;
  for (final g in derived.floors) {
    for (final p in g.openings) {
      // One that does not fit its wall is an error, not a purchase.
      if (p.status != 'ok') continue;
      if (p.opening.kind == OpeningKind.door) {
        switch (doorKey(doc, p)) {
          case 'doorEntry':
            entry++;
          case 'doorOuter':
            outer++;
          default:
            inner++;
        }
      } else {
        glass += p.opening.width * p.opening.height / 1e6;
      }
    }
  }
  line('windows', 'openings', glass);
  line('doorEntry', 'openings', entry.toDouble());
  line('doorOuter', 'openings', outer.toDouble());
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
  // A slab foundation is the ground floor already.
  if (x.foundation.type != FoundationType.slab) {
    line('groundFloor', 'finish', math.max(0.0, groundArea - outerGround));
  }
  line('finishArea', 'finish',
      clear > 0 ? clear - tileArea : groundArea - outerGround);

  line('finishTileArea', 'finish', tileArea);
  // The screed under it is laid over the pipes and paid with them. Laying it
  // is in the rate of the finishing, and a price of the whole floor has it.
  if (seven && !contracts.containsKey('mep')) {
    final laid = [
      for (final key in ['finishArea', 'finishTileArea'])
        if (spec.prices[key] == null &&
            spec.prices['finishArea'] == null &&
            regional?.prices[key] == null &&
            regional?.prices['finishArea'] == null &&
            !details.skipped.contains(key))
          for (final p in kits[key] ?? const <KitPart>[])
            if (p.product.key == 'screed') (key, p)
    ];
    final sum = laid.fold(0, (s, p) => s + p.$2.amount);
    if (laid.isNotEmpty) {
      final product = laid.first.$2.product;
      final area = {for (final p in laid) p.$1}.fold(
          0.0, (s, k) => s + (k == 'finishArea' ? clear - tileArea : tileArea));
      final own = spec.prices['floorScreed'];
      if (own != null) {
        lines.add(CostLine(
            key: 'floorScreed',
            stage: 'mep',
            quantity: area,
            unit: 'm2',
            price: own,
            source: PriceSource.own,
            ownLabour: true));
      } else {
        lines.add(CostLine(
            key: 'floorScreed',
            stage: 'mep',
            quantity: area,
            unit: 'm2',
            price: area <= 0 ? 0 : (sum / area).round(),
            fixedTotal: sum + 0.0,
            kit: [(product: product, amount: sum)],
            mix: {product.source: sum},
            missing: [if (product.price == null) product.key],
            source: product.source,
            quote: product.quote,
            recipe: true,
            ownLabour: true));
      }
    }
  }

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
    // Who builds with their own materials brings them, unless the lorries
    // have a price of their own in the same offer.
    final byLorry = spec.installedPrices.contains('delivery');
    double brought(MaterialCost m) =>
        byLorry && !contracts.containsKey(m.line.stage) ? 0 : m.covered;
    trips = deliveries(
        [
          for (final m in priced)
            if (brought(m) < 1 &&
                (m.line.lines.isEmpty ||
                    !m.line.lines.keys.every(delivered.contains)) &&
                !(quoted[quoteKey(m.line)]?.delivery == 'yes' &&
                    !quoted[quoteKey(m.line)]!.deliveryPending &&
                    m.source == PriceSource.region))
              m.line
        ],
        details.delivered.toSet(),
        share: {
          for (final m in priced)
            if (brought(m) > 0) m.line: 1 - brought(m)
        });
    line('delivery', 'general', trips.fold(0.0, (s, t) => s + t.trips),
        estimated: true);
    line('connection', 'general', 1, estimated: true);
  }

  // A stage given away whole costs what was agreed, materials and work.
  for (final e in contracts.entries) {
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
  final asked = market == null
      ? const <MarketLine>[]
      : withoutDoubles(market.lines, priced, kits);
  if (market != null) {
    // The user's own price of a line is kept over any quote and counts as
    // priced; it is not mixed with market parts of the same line.
    var subtotal = 0;
    var missing = 0;
    for (final key in {for (final p in asked) p.material}) {
      final parts = asked.where((p) => p.material == key).toList();
      // A price typed in for one size is kept under the product's id.
      int? own(MarketLine p) =>
          spec.prices[p.product ??
              (p.diameter == null ? key : '$key/Ø${p.diameter}')] ??
          spec.prices[key];
      final typed = parts.where((p) => own(p) != null);
      final quotes = parts.where((p) => own(p) == null);
      subtotal += typed.fold(0.0, (a, p) => a + own(p)! * p.quantity).round();
      subtotal += quotes.fold(0, (a, p) => a + (p.amount ?? 0));
      missing += quotes.where((p) => !p.priced || p.deliveryPending).length;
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
      selfBuild: spec.selfBuild.toSet(),
      region: regional?.region ?? spec.region,
      marketSubtotal: marketSubtotal,
      marketMissingCount: marketMissingCount,
      reserveOnMaterials: details.reserveOnMaterials,
      purchases: List.unmodifiable(priced),
      trips: trips,
      serviceChanged: services.changed,
      gaps: Map.unmodifiable(gaps),
      sevenStages: seven,
      marketLines: asked);
}
