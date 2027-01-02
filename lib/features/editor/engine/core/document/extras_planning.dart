import 'package:meta/meta.dart';
import 'dart:convert';
import 'package:yusal/features/editor/engine/core/document/house_extras.dart';
export 'cost_details.dart';

/// Planning content added in schema version 4: prices for the cost
/// estimate, climate for the heat-loss calculation, electrical and plumbing
/// points, the plot with its outbuildings, and the building schedule.
/// Each part is written only when it differs from its default.

enum Currency { cny, kzt }

/// What a wall is laid from: aerated concrete blocks on thin glue, fired
/// bricks or cinder blocks on mortar.
enum MasonryUnit {
  aerated,
  brick,
  cinder,
  silicate,
  concreteBrick,
  foam,
  sandCement,
  claydite,
  polystyrene,
  ceramicBlock
}

/// Who said what the walls are laid from: the person, or the prices of the
/// region the house is built in.
enum UnitsBy { person, region }

/// What the outside walls are finished with: render, clinker facing
/// tiles, stone-look panels, wooden boards or metal siding.
enum FacadeFinish { render, brickTile, stone, wood, siding }

/// What a pitched roof is covered with: metal tiles, profiled sheet,
/// bitumen shingles, clay tiles or standing-seam metal.
enum RoofCovering { metalTile, profiled, shingle, clayTile, seam }

/// The look of the house from outside: the facade finish and the roof
/// covering, each in a colour (0xRRGGBB; null is the material's own).
/// The choices also price the facade and roof lines of the estimate.
@immutable
class ExteriorSpec {
  const ExteriorSpec(
      {this.facade = FacadeFinish.render,
      this.facadeColor,
      this.roof = RoofCovering.metalTile,
      this.roofColor});
  final FacadeFinish facade;
  final int? facadeColor;
  final RoofCovering roof;
  final int? roofColor;

  ExteriorSpec copyWith(
          {FacadeFinish? facade,
          int? Function()? facadeColor,
          RoofCovering? roof,
          int? Function()? roofColor}) =>
      ExteriorSpec(
          facade: facade ?? this.facade,
          facadeColor: facadeColor != null ? facadeColor() : this.facadeColor,
          roof: roof ?? this.roof,
          roofColor: roofColor != null ? roofColor() : this.roofColor);

  Json toJson() => {
        if (facade != FacadeFinish.render) 'facade': facade.name,
        if (facadeColor != null) 'facadeColor': facadeColor,
        if (roof != RoofCovering.metalTile) 'roof': roof.name,
        if (roofColor != null) 'roofColor': roofColor,
      };

  bool get isDefault => toJson().isEmpty;

  static ExteriorSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    for (final k in m.keys) {
      if (!const {'facade', 'facadeColor', 'roof', 'roofColor'}.contains(k)) {
        r.err('UNKNOWN_FIELD', p / k, '未知字段 $k');
      }
    }
    int? colour(String k) =>
        m[k] == null ? null : r.integer(m[k], p / k, 0) & 0xffffff;
    return ExteriorSpec(
        facade: r.en(m['facade'], p / 'facade', FacadeFinish.values,
            FacadeFinish.render),
        facadeColor: colour('facadeColor'),
        roof: r.en(
            m['roof'], p / 'roof', RoofCovering.values, RoofCovering.metalTile),
        roofColor: colour('roofColor'));
  }

  @override
  bool operator ==(Object other) =>
      other is ExteriorSpec &&
      facade == other.facade &&
      facadeColor == other.facadeColor &&
      roof == other.roof &&
      roofColor == other.roofColor;
  @override
  int get hashCode => Object.hash(facade, facadeColor, roof, roofColor);
}

/// A basement or cellar under the ground floor: its outer edge on the
/// plan (mm, in footprint coordinates; clipped to the footprint where it
/// is used), its clear height and whether its walls are insulated outside.
/// Monolithic concrete walls and floor, waterproofed outside.
@immutable
class BasementSpec {
  const BasementSpec(
      {required this.x0,
      required this.y0,
      required this.x1,
      required this.y1,
      this.height = 2200,
      this.insulated = true});
  final int x0;
  final int y0;
  final int x1;
  final int y1;
  final int height;
  final bool insulated;

  static const minSide = 1500;
  static const minHeight = 1600;
  static const maxHeight = 3000;

  /// Thickness of its walls and of its floor, and of the bed under it.
  static const wall = 200;
  static const floor = 150;
  static const bed = 200;

  BasementSpec copyWith(
          {int? x0, int? y0, int? x1, int? y1, int? height, bool? insulated}) =>
      BasementSpec(
          x0: x0 ?? this.x0,
          y0: y0 ?? this.y0,
          x1: x1 ?? this.x1,
          y1: y1 ?? this.y1,
          height: height ?? this.height,
          insulated: insulated ?? this.insulated);

  Json toJson() => {
        'x0': x0,
        'y0': y0,
        'x1': x1,
        'y1': y1,
        if (height != 2200) 'height': height,
        if (!insulated) 'insulated': false,
      };

  static BasementSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    for (final k in m.keys) {
      if (!const {'x0', 'y0', 'x1', 'y1', 'height', 'insulated'}.contains(k)) {
        r.err('UNKNOWN_FIELD', p / k, '未知字段 $k');
      }
    }
    return BasementSpec(
        x0: r.integer(m['x0'], p / 'x0', 0),
        y0: r.integer(m['y0'], p / 'y0', 0),
        x1: r.integer(m['x1'], p / 'x1', 0),
        y1: r.integer(m['y1'], p / 'y1', 0),
        height: m['height'] == null
            ? 2200
            : r.integer(m['height'], p / 'height', 2200),
        insulated: m['insulated'] != false);
  }

  @override
  bool operator ==(Object other) =>
      other is BasementSpec &&
      x0 == other.x0 &&
      y0 == other.y0 &&
      x1 == other.x1 &&
      y1 == other.y1 &&
      height == other.height &&
      insulated == other.insulated;
  @override
  int get hashCode => Object.hash(x0, y0, x1, y1, height, insulated);
}

/// A balcony hung off an upper floor, or a canopy over a ground floor
/// door.
enum BalconyKind { balcony, canopy }

/// The side of the footprint a balcony or canopy stands out from: front is
/// the bottom of the plan (y < 0), back the top, left and right x < 0 and
/// x > width.
enum HouseSide { front, back, left, right }

/// A balcony or canopy along one side of the footprint: [offset] and
/// [length] along that side (from its left or bottom end, mm), [depth] out
/// from the wall. A balcony is a cantilevered slab at its floor's level
/// with a railing on its three open sides; a canopy is a light roof on two
/// posts over the ground floor.
@immutable
class Balcony {
  const Balcony(
      {required this.id,
      required this.kind,
      required this.floorId,
      required this.side,
      required this.offset,
      required this.length,
      required this.depth});
  final String id;
  final BalconyKind kind;
  final String floorId;
  final HouseSide side;
  final int offset;
  final int length;
  final int depth;

  static const minLength = 1000;
  static const minDepth = 600;
  static const maxDepth = {BalconyKind.balcony: 2000, BalconyKind.canopy: 3000};
  static const railing = 1100;

  /// Height of a canopy's underside at the wall, above the ground floor.
  static const canopyHeight = 2600;

  Balcony copyWith({HouseSide? side, int? offset, int? length, int? depth}) =>
      Balcony(
          id: id,
          kind: kind,
          floorId: floorId,
          side: side ?? this.side,
          offset: offset ?? this.offset,
          length: length ?? this.length,
          depth: depth ?? this.depth);

  Json toJson() => {
        'id': id,
        'kind': kind.name,
        'floorId': floorId,
        'side': side.name,
        'offset': offset,
        'length': length,
        'depth': depth,
      };

  static Balcony fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    for (final k in m.keys) {
      if (!const {'id', 'kind', 'floorId', 'side', 'offset', 'length', 'depth'}
          .contains(k)) {
        r.err('UNKNOWN_FIELD', p / k, '未知字段 $k');
      }
    }
    return Balcony(
        id: r.text(m['id'], p / 'id'),
        kind: r.en(
            m['kind'], p / 'kind', BalconyKind.values, BalconyKind.balcony),
        floorId: r.text(m['floorId'], p / 'floorId'),
        side: r.en(m['side'], p / 'side', HouseSide.values, HouseSide.front),
        offset: r.integer(m['offset'], p / 'offset', 0),
        length: r.integer(m['length'], p / 'length', 0),
        depth: r.integer(m['depth'], p / 'depth', 0));
  }

  @override
  bool operator ==(Object other) =>
      other is Balcony &&
      id == other.id &&
      kind == other.kind &&
      floorId == other.floorId &&
      side == other.side &&
      offset == other.offset &&
      length == other.length &&
      depth == other.depth;
  @override
  int get hashCode =>
      Object.hash(id, kind, floorId, side, offset, length, depth);
}

/// What a chimney is built of: a brick stack (510 × 510 with a 140 × 140
/// flue) or an insulated stainless steel pipe.
enum ChimneyKind { brick, steel }

/// What burns at the foot of a chimney on the ground floor: a boiler or
/// another appliance drawn elsewhere (none), a brick heating stove, or a
/// fireplace.
enum StoveKind { none, stove, fireplace }

/// A chimney rising from the ground floor at plan point ([x], [y]) mm
/// through every floor and the roof, with what burns at its foot. Its
/// height follows the roof: see `chimneyTop`.
@immutable
class Chimney {
  const Chimney(
      {required this.id,
      required this.x,
      required this.y,
      this.kind = ChimneyKind.brick,
      this.stove = StoveKind.none});
  final String id;
  final int x;
  final int y;
  final ChimneyKind kind;
  final StoveKind stove;

  /// Outer size of the stack on plan, mm.
  double get size => kind == ChimneyKind.brick ? 510 : 260;

  /// Plan size and height of the stove or fireplace, mm.
  static const stoveSize = {
    StoveKind.stove: (1020.0, 770.0, 2100.0),
    StoveKind.fireplace: (1200.0, 600.0, 1300.0),
  };

  Chimney copyWith({int? x, int? y, ChimneyKind? kind, StoveKind? stove}) =>
      Chimney(
          id: id,
          x: x ?? this.x,
          y: y ?? this.y,
          kind: kind ?? this.kind,
          stove: stove ?? this.stove);

  Json toJson() => {
        'id': id,
        'x': x,
        'y': y,
        if (kind != ChimneyKind.brick) 'kind': kind.name,
        if (stove != StoveKind.none) 'stove': stove.name,
      };

  static Chimney fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    for (final k in m.keys) {
      if (!const {'id', 'x', 'y', 'kind', 'stove'}.contains(k)) {
        r.err('UNKNOWN_FIELD', p / k, '未知字段 $k');
      }
    }
    return Chimney(
        id: r.text(m['id'], p / 'id'),
        x: r.integer(m['x'], p / 'x', 0),
        y: r.integer(m['y'], p / 'y', 0),
        kind:
            r.en(m['kind'], p / 'kind', ChimneyKind.values, ChimneyKind.brick),
        stove: r.en(m['stove'], p / 'stove', StoveKind.values, StoveKind.none));
  }

  @override
  bool operator ==(Object other) =>
      other is Chimney &&
      id == other.id &&
      x == other.x &&
      y == other.y &&
      kind == other.kind &&
      stove == other.stove;
  @override
  int get hashCode => Object.hash(id, x, y, kind, stove);
}

/// The colour of each facade finish and roof covering as it comes.
const facadeColors = {
  FacadeFinish.render: 0xEAE6DF,
  FacadeFinish.brickTile: 0xA4553A,
  FacadeFinish.stone: 0xB9AE9A,
  FacadeFinish.wood: 0x9A6B43,
  FacadeFinish.siding: 0xD5DAD9,
};
const roofColors = {
  RoofCovering.metalTile: 0x394247,
  RoofCovering.profiled: 0x4E5A61,
  RoofCovering.shingle: 0x5A3E36,
  RoofCovering.clayTile: 0xB4553A,
  RoofCovering.seam: 0x5B6468,
};

/// The colours offered for the facade and the roof, besides the
/// material's own.
const facadePalette = [
  0xF4F1EA,
  0xE8DCC4,
  0xD9C2A0,
  0xC9A27E,
  0xA4553A,
  0x8A8F8C,
  0x5E6B73,
  0x3E4A3D,
  0x2F3437,
];
const roofPalette = [
  0x2F3437,
  0x394247,
  0x5A3E36,
  0x7A2E26,
  0xB4553A,
  0x3E5A47,
  0x2E4A6B,
  0x8A8F8C,
];

/// How the house stands on the ground: strips under the walls, one slab
/// under the whole house, or bored piles under a ring of beams.
enum FoundationType { strip, slab, pile }

enum FuelKind { coal, gas, electricity, wood }

enum UtilityKind {
  panel,
  socket,
  lightSwitch,
  light,
  vent,
  water,
  drain,
  radiator
}

enum SiteKind {
  barn,
  bathhouse,
  garage,
  toilet,
  shed,
  greenhouse,
  well,
  septic,
  garden,
  yard,
  gate,
  custom
}

enum StageStatus { todo, doing, done }

/// A line the user adds to the estimate: quantity in hundredths.
class CostItem {
  const CostItem(
      {required this.id,
      required this.name,
      this.unit = '',
      this.quantity = 100,
      this.price = 0});
  final String id;
  final String name;
  final String unit;
  final int quantity;
  final int price;
  CostItem copyWith({String? name, String? unit, int? quantity, int? price}) =>
      CostItem(
          id: id,
          name: name ?? this.name,
          unit: unit ?? this.unit,
          quantity: quantity ?? this.quantity,
          price: price ?? this.price);
  Json toJson() => {
        'id': id,
        'name': name,
        if (unit.isNotEmpty) 'unit': unit,
        'quantity': quantity,
        'price': price,
      };
  static CostItem fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    return CostItem(
        id: r.text(m['id'], p / 'id'),
        name: r.text(m['name'], p / 'name'),
        unit: r.text(m['unit'], p / 'unit'),
        quantity: r.integer(m['quantity'], p / 'quantity', 100),
        price: r.integer(m['price'], p / 'price', 0));
  }
}

/// Unit prices and markups. Prices left out use the prices of [region]
/// when the app has them, else the built-in examples of [currency]; a null
/// currency follows the interface language.
class CostSpec {
  CostSpec(
      {this.currency,
      this.marketSnapshot,
      Map<String, int> prices = const {},
      this.labourPct = 35,
      this.contingencyPct = 10,
      List<CostItem> items = const [],
      this.outerUnit = MasonryUnit.aerated,
      this.innerUnit = MasonryUnit.aerated,
      this.unitsBy,
      this.labourByWork = false,
      Map<String, int> labourPrices = const {},
      List<String> installedPrices = const [],
      List<String> selfBuild = const [],
      this.region,
      this.concreteOnSite = false,
      List<String> owned = const [],
      Map<String, int> ownedQty = const {},
      this.target,
      Map<String, int> paid = const {},
      CostDetails? details})
      : details = details ?? CostDetails(),
        prices = Map.unmodifiable(prices),
        paid = Map.unmodifiable(paid),
        ownedQty = Map.unmodifiable(ownedQty),
        items = List.unmodifiable(items),
        labourPrices = Map.unmodifiable(labourPrices),
        installedPrices = List.unmodifiable(installedPrices),
        selfBuild = List.unmodifiable(selfBuild),
        owned = List.unmodifiable(owned);
  final Currency? currency;

  /// Confirmed project pricing, including the quantities and evidence used.
  final Map<String, dynamic>? marketSnapshot;
  final Map<String, int> prices;
  final int labourPct;
  final int contingencyPct;
  final List<CostItem> items;

  /// What the outside and the inside walls are laid from.
  final MasonryUnit outerUnit;
  final MasonryUnit innerUnit;

  /// What the wall [id] (`floor/carrier/start/end`) is laid from: a product
  /// of its own, or the one all such walls share.
  ({MasonryUnit unit, BlockSpec block, bool own}) wallProduct(String id,
      {required bool outside}) {
    final own = details.walls[id];
    final unit = own?.unit ?? (outside ? outerUnit : innerUnit);
    return (
      unit: unit,
      block: own?.block ?? details.block(unit),
      own: own != null
    );
  }

  /// Null while nobody has said and the walls are the usual ones.
  final UnitsBy? unitsBy;

  /// A switch of older designs, kept as it was read: labour is always
  /// priced by the work, with the user's own rates in [labourPrices].
  final bool labourByWork;
  final Map<String, int> labourPrices;

  /// User-entered unit prices that already cover installation.
  final List<String> installedPrices;

  /// Stages the family builds itself: no labour is charged on them.
  final List<String> selfBuild;

  /// Where the house is built, a key of the price regions.
  final String? region;

  /// Concrete is mixed on site from cement, sand and crushed stone rather
  /// than bought ready-mixed.
  final bool concreteOnSite;

  /// Materials the family already has, by their shopping-list key: the
  /// house still needs them, but they are not paid for again.
  final List<String> owned;

  /// Materials the family has part of, by shopping-list key: how much, in
  /// hundredths of the unit the list counts them in.
  final Map<String, int> ownedQty;

  /// What the family means to spend on the house, in the currency of the
  /// estimate; null when no target is set.
  final int? target;

  /// What has been paid so far for each stage of the building, by the
  /// stage's key, in the currency of the estimate: what the family
  /// wrote down, not something worked out.
  final Map<String, int> paid;

  /// How things are bought and built, and the book of the site.
  final CostDetails details;

  CostSpec copyWith(
          {Currency? currency,
          Map<String, dynamic>? Function()? marketSnapshot,
          Map<String, int>? prices,
          int? labourPct,
          int? contingencyPct,
          List<CostItem>? items,
          MasonryUnit? outerUnit,
          MasonryUnit? innerUnit,
          UnitsBy? Function()? unitsBy,
          bool? labourByWork,
          Map<String, int>? labourPrices,
          List<String>? installedPrices,
          List<String>? selfBuild,
          String? Function()? region,
          bool? concreteOnSite,
          List<String>? owned,
          Map<String, int>? ownedQty,
          int? Function()? target,
          Map<String, int>? paid,
          CostDetails? details}) =>
      CostSpec(
          currency: currency ?? this.currency,
          marketSnapshot:
              marketSnapshot == null ? this.marketSnapshot : marketSnapshot(),
          prices: prices ?? this.prices,
          labourPct: labourPct ?? this.labourPct,
          contingencyPct: contingencyPct ?? this.contingencyPct,
          items: items ?? this.items,
          outerUnit: outerUnit ?? this.outerUnit,
          innerUnit: innerUnit ?? this.innerUnit,
          unitsBy: unitsBy == null ? this.unitsBy : unitsBy(),
          labourByWork: labourByWork ?? this.labourByWork,
          labourPrices: labourPrices ?? this.labourPrices,
          installedPrices: installedPrices ?? this.installedPrices,
          selfBuild: selfBuild ?? this.selfBuild,
          region: region == null ? this.region : region(),
          concreteOnSite: concreteOnSite ?? this.concreteOnSite,
          owned: owned ?? this.owned,
          ownedQty: ownedQty ?? this.ownedQty,
          target: target == null ? this.target : target(),
          paid: paid ?? this.paid,
          details: details ?? this.details);

  Json toJson() => {
        if (currency != null) 'currency': currency!.name,
        if (marketSnapshot != null) 'marketSnapshot': marketSnapshot,
        if (prices.isNotEmpty)
          'prices': {
            for (final k in (prices.keys.toList()..sort())) k: prices[k]
          },
        if (labourPct != 35) 'labourPct': labourPct,
        if (contingencyPct != 10) 'contingencyPct': contingencyPct,
        if (items.isNotEmpty) 'items': [for (final i in items) i.toJson()],
        if (outerUnit != MasonryUnit.aerated) 'outerUnit': outerUnit.name,
        if (innerUnit != MasonryUnit.aerated) 'innerUnit': innerUnit.name,
        if (unitsBy != null) 'unitsBy': unitsBy!.name,
        if (labourByWork) 'labourByWork': true,
        if (installedPrices.isNotEmpty)
          'installedPrices': installedPrices.toList()..sort(),
        if (labourPrices.isNotEmpty)
          'labourPrices': {
            for (final k in (labourPrices.keys.toList()..sort()))
              k: labourPrices[k]
          },
        if (selfBuild.isNotEmpty) 'selfBuild': [...selfBuild]..sort(),
        if (region != null) 'region': region,
        if (concreteOnSite) 'concreteOnSite': true,
        if (owned.isNotEmpty) 'owned': [...owned]..sort(),
        if (ownedQty.isNotEmpty)
          'ownedQty': {
            for (final k in (ownedQty.keys.toList()..sort())) k: ownedQty[k]
          },
        if (target != null) 'target': target,
        if (paid.isNotEmpty)
          'paid': {for (final k in (paid.keys.toList()..sort())) k: paid[k]},
        if (!details.isDefault) 'details': details.toJson(),
      };
  bool get isDefault => toJson().isEmpty;

  static CostSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    Map<String, int> ints(String key) {
      final out = <String, int>{};
      if (m[key] != null) {
        for (final e in r.obj(m[key], p / key).entries) {
          out[e.key] = r.integer(e.value, p / key / e.key, 0);
        }
      }
      return out;
    }

    final raw = r.list(m['items'], p / 'items');
    final prices = ints('prices');
    final installed =
        r.list(m['installedPrices'] ?? const [], p / 'installedPrices');
    final self = r.list(m['selfBuild'], p / 'selfBuild');
    final owned = r.list(m['owned'], p / 'owned');
    return CostSpec(
        marketSnapshot: m['marketSnapshot'] == null
            ? null
            : r.obj(m['marketSnapshot'], p / 'marketSnapshot'),
        currency: m['currency'] == null
            ? null
            : r.en(
                m['currency'], p / 'currency', Currency.values, Currency.cny),
        prices: prices,
        labourPct: r.integer(m['labourPct'], p / 'labourPct', 35),
        contingencyPct:
            r.integer(m['contingencyPct'], p / 'contingencyPct', 10),
        items: [
          for (var i = 0; i < raw.length; i++)
            CostItem.fromJson(raw[i], p / 'items' / i, r)
        ],
        outerUnit: m['outerUnit'] == null
            ? MasonryUnit.aerated
            : r.en(m['outerUnit'], p / 'outerUnit', MasonryUnit.values,
                MasonryUnit.aerated),
        innerUnit: m['innerUnit'] == null
            ? MasonryUnit.aerated
            : r.en(m['innerUnit'], p / 'innerUnit', MasonryUnit.values,
                MasonryUnit.aerated),
        unitsBy: m['unitsBy'] == null
            ? null
            : r.en(m['unitsBy'], p / 'unitsBy', UnitsBy.values, UnitsBy.person),
        labourByWork: m['labourByWork'] == true,
        labourPrices: ints('labourPrices'),
        installedPrices: {
          for (var i = 0; i < installed.length; i++)
            r.text(installed[i], p / 'installedPrices' / i)
        }.where(prices.containsKey).toList(),
        selfBuild: [
          for (var i = 0; i < self.length; i++)
            r.text(self[i], p / 'selfBuild' / i)
        ],
        region: m['region'] == null ? null : r.text(m['region'], p / 'region'),
        concreteOnSite: m['concreteOnSite'] == true,
        owned: [
          for (var i = 0; i < owned.length; i++)
            r.text(owned[i], p / 'owned' / i)
        ],
        ownedQty: ints('ownedQty'),
        target: m['target'] == null
            ? null
            : r.integer(m['target'], p / 'target', 0),
        paid: ints('paid'),
        details: m['details'] == null
            ? null
            : CostDetails.fromJson(m['details'], p / 'details', r));
  }
}

/// Default boiler or stove efficiency per fuel, percent.
const fuelEfficiency = {
  FuelKind.coal: 75,
  FuelKind.gas: 92,
  FuelKind.electricity: 100,
  FuelKind.wood: 70,
};

/// Climate and equipment for the heat-loss calculation. U-values and the
/// air change rate are in hundredths (110 = 1.10 W/m²K, 50 = 0.5 per hour).
@immutable
class HeatSpec {
  const HeatSpec(
      {this.outdoor = -25,
      this.indoor = 20,
      this.degreeDays = 4500,
      this.airChange = 50,
      this.windowU = 110,
      this.doorU = 150,
      this.fuel = FuelKind.coal,
      this.efficiency = 75});

  /// Design temperatures, °C.
  final int outdoor;
  final int indoor;

  /// Heating degree-days, K·day.
  final int degreeDays;
  final int airChange;
  final int windowU;
  final int doorU;
  final FuelKind fuel;

  /// Boiler or stove efficiency, percent.
  final int efficiency;

  static const fields = [
    'outdoor',
    'indoor',
    'degreeDays',
    'airChange',
    'windowU',
    'doorU',
    'efficiency'
  ];

  Map<String, int> get ints => {
        'outdoor': outdoor,
        'indoor': indoor,
        'degreeDays': degreeDays,
        'airChange': airChange,
        'windowU': windowU,
        'doorU': doorU,
        'efficiency': efficiency,
      };

  HeatSpec withInt(String field, int value) {
    final m = {...ints, field: value};
    return HeatSpec(
        outdoor: m['outdoor']!,
        indoor: m['indoor']!,
        degreeDays: m['degreeDays']!,
        airChange: m['airChange']!,
        windowU: m['windowU']!,
        doorU: m['doorU']!,
        fuel: fuel,
        efficiency: m['efficiency']!);
  }

  HeatSpec withFuel(FuelKind value) => HeatSpec(
      outdoor: outdoor,
      indoor: indoor,
      degreeDays: degreeDays,
      airChange: airChange,
      windowU: windowU,
      doorU: doorU,
      fuel: value,
      efficiency: efficiency);

  Json toJson() {
    const d = HeatSpec();
    return {
      for (final e in ints.entries)
        if (e.value != d.ints[e.key]) e.key: e.value,
      if (fuel != d.fuel) 'fuel': fuel.name,
    };
  }

  bool get isDefault => toJson().isEmpty;

  static HeatSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    var spec = const HeatSpec();
    for (final f in fields) {
      spec = spec.withInt(f, r.integer(m[f], p / f, spec.ints[f]!));
    }
    return spec
        .withFuel(r.en(m['fuel'], p / 'fuel', FuelKind.values, FuelKind.coal));
  }

  @override
  bool operator ==(Object other) =>
      other is HeatSpec && jsonEncode(toJson()) == jsonEncode(other.toJson());
  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// An electrical or plumbing point on a floor plan (plan millimetres).
class UtilityPoint {
  const UtilityPoint(
      {required this.id,
      required this.floorId,
      required this.kind,
      required this.x,
      required this.y,
      this.label});
  final String id;
  final String floorId;
  final UtilityKind kind;
  final int x;
  final int y;
  final String? label;
  UtilityPoint copyWith(
          {int? x,
          int? y,
          UtilityKind? kind,
          String? label,
          bool clearLabel = false}) =>
      UtilityPoint(
          id: id,
          floorId: floorId,
          kind: kind ?? this.kind,
          x: x ?? this.x,
          y: y ?? this.y,
          label: clearLabel ? null : label ?? this.label);
  Json toJson() => {
        'id': id,
        'floorId': floorId,
        'kind': kind.name,
        'x': x,
        'y': y,
        if (label != null) 'label': label,
      };
  static UtilityPoint fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    return UtilityPoint(
        id: r.text(m['id'], p / 'id'),
        floorId: r.text(m['floorId'], p / 'floorId'),
        kind:
            r.en(m['kind'], p / 'kind', UtilityKind.values, UtilityKind.socket),
        x: r.integer(m['x'], p / 'x', 0),
        y: r.integer(m['y'], p / 'y', 0),
        label: r.optionalText(m['label'], p / 'label'));
  }
}

/// An outbuilding, area or gate on the plot (plot millimetres, lower-left
/// corner, y towards the back of the plot).
class SiteItem {
  const SiteItem(
      {required this.id,
      required this.kind,
      required this.x,
      required this.y,
      required this.width,
      required this.depth,
      this.label});
  final String id;
  final SiteKind kind;
  final int x;
  final int y;
  final int width;
  final int depth;
  final String? label;
  int get right => x + width;
  int get top => y + depth;
  SiteItem copyWith(
          {int? x,
          int? y,
          int? width,
          int? depth,
          SiteKind? kind,
          String? label,
          bool clearLabel = false}) =>
      SiteItem(
          id: id,
          kind: kind ?? this.kind,
          x: x ?? this.x,
          y: y ?? this.y,
          width: width ?? this.width,
          depth: depth ?? this.depth,
          label: clearLabel ? null : label ?? this.label);
  Json toJson() => {
        'id': id,
        'kind': kind.name,
        'x': x,
        'y': y,
        'width': width,
        'depth': depth,
        if (label != null) 'label': label,
      };
  static SiteItem fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    return SiteItem(
        id: r.text(m['id'], p / 'id'),
        kind: r.en(m['kind'], p / 'kind', SiteKind.values, SiteKind.custom),
        x: r.integer(m['x'], p / 'x', 0),
        y: r.integer(m['y'], p / 'y', 0),
        width: r.integer(m['width'], p / 'width', 0),
        depth: r.integer(m['depth'], p / 'depth', 0),
        label: r.optionalText(m['label'], p / 'label'));
  }
}

/// The plot: its size, where the house stands on it (lower-left corner of
/// the footprint), the fence and the outbuildings. The street is along the
/// bottom edge.
class SitePlan {
  SitePlan(
      {required this.width,
      required this.depth,
      required this.houseX,
      required this.houseY,
      this.fence = true,
      List<SiteItem> items = const []})
      : items = List.unmodifiable(items);
  final int width;
  final int depth;
  final int houseX;
  final int houseY;
  final bool fence;
  final List<SiteItem> items;

  SitePlan copyWith(
          {int? width,
          int? depth,
          int? houseX,
          int? houseY,
          bool? fence,
          List<SiteItem>? items}) =>
      SitePlan(
          width: width ?? this.width,
          depth: depth ?? this.depth,
          houseX: houseX ?? this.houseX,
          houseY: houseY ?? this.houseY,
          fence: fence ?? this.fence,
          items: items ?? this.items);

  Json toJson() => {
        'width': width,
        'depth': depth,
        'houseX': houseX,
        'houseY': houseY,
        'fence': fence,
        if (items.isNotEmpty) 'items': [for (final i in items) i.toJson()],
      };

  static SitePlan fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    final raw = r.list(m['items'], p / 'items');
    return SitePlan(
        width: r.integer(m['width'], p / 'width', 0),
        depth: r.integer(m['depth'], p / 'depth', 0),
        houseX: r.integer(m['houseX'], p / 'houseX', 0),
        houseY: r.integer(m['houseY'], p / 'houseY', 0),
        fence: r.flag(m['fence'], p / 'fence', true),
        items: [
          for (var i = 0; i < raw.length; i++)
            SiteItem.fromJson(raw[i], p / 'items' / i, r)
        ]);
  }
}

/// Built-in building stages, in order.
const stageKeys = [
  'prep',
  'found',
  'walls',
  'roof',
  'openings',
  'mep',
  'finish',
  'site',
  'handover'
];

/// Default duration of each built-in stage, days.
const stageDays = {
  'prep': 14,
  'found': 21,
  'walls': 30,
  'roof': 21,
  'openings': 7,
  'mep': 21,
  'finish': 45,
  'site': 14,
  'handover': 7,
};

/// One stage of the build: progress, dates, money spent and ticked checks.
/// Built-in stages use their [key] from [stageKeys]; added ones have a
/// key starting with "own-" and a [name].
class BuildStage {
  BuildStage(
      {required this.key,
      this.name = '',
      this.status = StageStatus.todo,
      this.start,
      int? days,
      this.spent = 0,
      this.note = '',
      List<int> checks = const []})
      : days = days ?? stageDays[key] ?? 14,
        checks = List.unmodifiable(checks.toSet().toList()..sort());
  final String key;
  final String name;
  final String note;
  final StageStatus status;

  /// Planned start, "YYYY-MM-DD"; null follows the previous stage.
  final String? start;
  final int days;
  final int spent;

  /// Indexes of the stage's checklist items that are done.
  final List<int> checks;
  bool get custom => !stageKeys.contains(key);

  BuildStage copyWith(
          {String? name,
          StageStatus? status,
          String? start,
          bool clearStart = false,
          int? days,
          int? spent,
          String? note,
          List<int>? checks}) =>
      BuildStage(
          key: key,
          name: name ?? this.name,
          status: status ?? this.status,
          start: clearStart ? null : start ?? this.start,
          days: days ?? this.days,
          spent: spent ?? this.spent,
          note: note ?? this.note,
          checks: checks ?? this.checks);

  Json toJson() => {
        'key': key,
        if (name.isNotEmpty) 'name': name,
        if (status != StageStatus.todo) 'status': status.name,
        if (start != null) 'start': start,
        'days': days,
        if (spent != 0) 'spent': spent,
        if (note.isNotEmpty) 'note': note,
        if (checks.isNotEmpty) 'checks': checks,
      };

  static BuildStage fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    final raw = r.list(m['checks'], p / 'checks');
    return BuildStage(
        key: r.text(m['key'], p / 'key'),
        name: r.text(m['name'], p / 'name'),
        status: r.en(
            m['status'], p / 'status', StageStatus.values, StageStatus.todo),
        start: r.optionalText(m['start'], p / 'start'),
        days: r.integer(m['days'], p / 'days', 14),
        spent: r.integer(m['spent'], p / 'spent', 0),
        note: r.text(m['note'], p / 'note'),
        checks: [
          for (var i = 0; i < raw.length; i++)
            r.integer(raw[i], p / 'checks' / i, 0)
        ]);
  }
}

/// The schedule before the user changes anything.
List<BuildStage> defaultSchedule() =>
    [for (final k in stageKeys) BuildStage(key: k)];

final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Problems in the planning parts, as (path, message).
List<(String, String)> planningProblems(
    {required CostSpec cost,
    required HeatSpec heat,
    required List<UtilityPoint> utilities,
    required SitePlan? site,
    required List<BuildStage> schedule}) {
  final out = <(String, String)>[];
  for (final e in cost.prices.entries) {
    if (e.value < 0 || e.value > 1000000000) {
      out.add(('/extras/cost/prices/${e.key}', '单价超出范围'));
    }
  }
  if (cost.labourPct < 0 || cost.labourPct > 300) {
    out.add(('/extras/cost/labourPct', '人工比例超出范围'));
  }
  if (cost.contingencyPct < 0 || cost.contingencyPct > 100) {
    out.add(('/extras/cost/contingencyPct', '预备费比例超出范围'));
  }
  for (final e in cost.labourPrices.entries) {
    if (e.value < 0 || e.value > 1000000000) {
      out.add(('/extras/cost/labourPrices/${e.key}', '单价超出范围'));
    }
  }
  if (cost.selfBuild.any((s) => s.isEmpty || s.length > 40) ||
      cost.selfBuild.toSet().length != cost.selfBuild.length) {
    out.add(('/extras/cost/selfBuild', '自建阶段无效或重复'));
  }
  if (cost.region != null &&
      (cost.region!.isEmpty || cost.region!.length > 40)) {
    out.add(('/extras/cost/region', '地区无效'));
  }
  out.addAll(cost.details.problems('/extras/cost/details'));
  final itemIds = <String>{};
  for (var i = 0; i < cost.items.length; i++) {
    final item = cost.items[i];
    if (item.id.isEmpty || !itemIds.add(item.id)) {
      out.add(('/extras/cost/items/$i/id', '预算项 id 无效或重复'));
    }
    if (item.quantity < 0 || item.price < 0) {
      out.add(('/extras/cost/items/$i', '数量和单价不得为负'));
    }
  }
  if (heat.outdoor < -60 || heat.outdoor > 20) {
    out.add(('/extras/heat/outdoor', '室外计算温度应在 -60 到 20 °C 之间'));
  }
  if (heat.indoor < 10 || heat.indoor > 30) {
    out.add(('/extras/heat/indoor', '室内温度应在 10 到 30 °C 之间'));
  }
  if (heat.indoor <= heat.outdoor) {
    out.add(('/extras/heat/indoor', '室内温度应高于室外'));
  }
  if (heat.degreeDays < 0 || heat.degreeDays > 15000) {
    out.add(('/extras/heat/degreeDays', '采暖度日数超出范围'));
  }
  if (heat.airChange < 0 || heat.airChange > 500) {
    out.add(('/extras/heat/airChange', '换气次数超出范围'));
  }
  if (heat.windowU <= 0 || heat.windowU > 1000) {
    out.add(('/extras/heat/windowU', '窗传热系数超出范围'));
  }
  if (heat.doorU <= 0 || heat.doorU > 1000) {
    out.add(('/extras/heat/doorU', '门传热系数超出范围'));
  }
  if (heat.efficiency < 10 || heat.efficiency > 110) {
    out.add(('/extras/heat/efficiency', '效率应在 10% 到 110% 之间'));
  }
  final utilityIds = <String>{};
  for (var i = 0; i < utilities.length; i++) {
    final u = utilities[i];
    if (u.id.isEmpty || !utilityIds.add(u.id)) {
      out.add(('/extras/utilities/$i/id', '点位 id 无效或重复'));
    }
    if (u.x.abs() > 200000 || u.y.abs() > 200000) {
      out.add(('/extras/utilities/$i', '点位位置超出范围'));
    }
  }
  if (site != null) {
    if (site.width < 3000 ||
        site.depth < 3000 ||
        site.width > 500000 ||
        site.depth > 500000) {
      out.add(('/extras/site', '宅基地长宽应在 3 到 500 米之间'));
    }
    if (site.houseX.abs() > 500000 || site.houseY.abs() > 500000) {
      out.add(('/extras/site', '房屋位置超出范围'));
    }
    final ids = <String>{};
    for (var i = 0; i < site.items.length; i++) {
      final item = site.items[i];
      if (item.id.isEmpty || !ids.add(item.id)) {
        out.add(('/extras/site/items/$i/id', '附属设施 id 无效或重复'));
      }
      if (item.width <= 0 ||
          item.depth <= 0 ||
          item.width > 200000 ||
          item.depth > 200000) {
        out.add(('/extras/site/items/$i', '附属设施尺寸超出范围'));
      }
      if (item.x.abs() > 500000 || item.y.abs() > 500000) {
        out.add(('/extras/site/items/$i', '附属设施位置超出范围'));
      }
    }
  }
  final keys = <String>{};
  for (var i = 0; i < schedule.length; i++) {
    final s = schedule[i];
    if (s.key.isEmpty || !keys.add(s.key)) {
      out.add(('/extras/schedule/$i/key', '施工阶段重复'));
    }
    if (s.days < 1 || s.days > 3650) {
      out.add(('/extras/schedule/$i/days', '工期应在 1 到 3650 天之间'));
    }
    if (s.spent < 0) out.add(('/extras/schedule/$i/spent', '花费不得为负'));
    if (s.start != null && !_date.hasMatch(s.start!)) {
      out.add(('/extras/schedule/$i/start', '日期格式应为 YYYY-MM-DD'));
    }
    if (s.checks.any((c) => c < 0 || c > 99)) {
      out.add(('/extras/schedule/$i/checks', '检查项编号无效'));
    }
  }
  return out;
}
