import 'package:meta/meta.dart';
import 'package:yusal/features/editor/engine/core/document/house_extras.dart';

/// What the estimate is told about how things are bought and built: the
/// sheet the roof is laid with, the timber the yard sells, the blocks the
/// walls are laid of, how far each service is drawn, and the book of
/// orders, deliveries and payments. Everything here has a default, and
/// only what differs from it is written.

/// The sheet a roof is laid with, mm. The defaults are common sizes, not a
/// supplier's: the user puts in the ones on the quote.
@immutable
class SheetSpec {
  const SheetSpec(
      {this.total = 1150,
      this.cover = 1100,
      this.longest = 6000,
      this.lap = 200,
      this.step = 10,
      this.byCover = false,
      this.quality = ''});

  /// Overall width, and the width a sheet adds once laid: the side lap is
  /// already out of it.
  final int total;
  final int cover;

  /// The longest that can be made and brought, the lap where two sheets
  /// meet up the slope, and what lengths go up by.
  final int longest;
  final int lap;
  final int step;

  /// Priced by the width it covers instead of its overall width.
  final bool byCover;

  /// What the seller calls it by besides its size, one of [sheetQualities]: without it
  /// a price list cannot be matched. Empty when nobody has said.
  final String quality;

  static const profiled = SheetSpec();
  static const tile = SheetSpec(total: 1180, lap: 130);
  static const seam = SheetSpec(total: 600, cover: 530, lap: 250);

  static SheetSpec usual(RoofCovering c) => switch (c) {
        RoofCovering.metalTile => tile,
        RoofCovering.seam => seam,
        _ => profiled,
      };

  String? get problem => cover < 100 ||
          total < cover ||
          total > 3000 ||
          longest < 500 ||
          longest > 14000 ||
          lap < 0 ||
          lap * 2 > longest ||
          step < 1 ||
          step > 1000 ||
          longest ~/ step * step <= lap ||
          quality.length > 40
      ? '屋面板尺寸无效'
      : null;

  Json toJson() => {
        'total': total,
        'cover': cover,
        'longest': longest,
        'lap': lap,
        'step': step,
        if (byCover) 'byCover': true,
        if (quality.isNotEmpty) 'quality': quality,
      };
  static SheetSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    const d = profiled;
    return SheetSpec(
        total: r.integer(m['total'], p / 'total', d.total),
        cover: r.integer(m['cover'], p / 'cover', d.cover),
        longest: r.integer(m['longest'], p / 'longest', d.longest),
        lap: r.integer(m['lap'], p / 'lap', d.lap),
        step: r.integer(m['step'], p / 'step', d.step),
        byCover: r.flag(m['byCover'], p / 'byCover', false),
        quality: r.text(m['quality'], p / 'quality'));
  }

  @override
  bool operator ==(Object other) =>
      other is SheetSpec &&
      total == other.total &&
      cover == other.cover &&
      longest == other.longest &&
      lap == other.lap &&
      step == other.step &&
      byCover == other.byCover &&
      quality == other.quality;
  @override
  int get hashCode =>
      Object.hash(total, cover, longest, lap, step, byCover, quality);
}

/// The timber of a pitched roof, mm. Sections and spacing are what the
/// budget counts with until the designer of the roof says otherwise; the
/// app does not work out what they carry.
@immutable
class TimberSpec {
  const TimberSpec(
      {this.stock = 6000,
      this.kerf = 3,
      this.rafterStep = 600,
      this.battenStep = 350,
      this.rafterWidth = 50,
      this.rafterDepth = 150,
      this.joinRafters = false,
      this.quality = ''});

  /// The length the yard sells and what a saw cut takes.
  final int stock;
  final int kerf;
  final int rafterStep;
  final int battenStep;
  final int rafterWidth;
  final int rafterDepth;

  /// The designer allows a rafter longer than the stock to be joined.
  final bool joinRafters;

  /// What the seller calls it by besides its size, one of [timberQualities]: without it
  /// a price list cannot be matched. Empty when nobody has said.
  final String quality;

  String? get problem => stock < 1000 ||
          stock > 13500 ||
          kerf < 0 ||
          kerf > 20 ||
          rafterStep < 200 ||
          rafterStep > 2000 ||
          battenStep < 50 ||
          battenStep > 1200 ||
          rafterWidth < 20 ||
          rafterWidth > 300 ||
          rafterDepth < 50 ||
          rafterDepth > 400 ||
          quality.length > 40
      ? '木料尺寸无效'
      : null;

  Json toJson() => {
        'stock': stock,
        'kerf': kerf,
        'rafterStep': rafterStep,
        'battenStep': battenStep,
        'rafterWidth': rafterWidth,
        'rafterDepth': rafterDepth,
        if (joinRafters) 'joinRafters': true,
        if (quality.isNotEmpty) 'quality': quality,
      };
  static TimberSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    const d = TimberSpec();
    int i(String k, int or) => r.integer(m[k], p / k, or);
    return TimberSpec(
        stock: i('stock', d.stock),
        kerf: i('kerf', d.kerf),
        rafterStep: i('rafterStep', d.rafterStep),
        battenStep: i('battenStep', d.battenStep),
        rafterWidth: i('rafterWidth', d.rafterWidth),
        rafterDepth: i('rafterDepth', d.rafterDepth),
        joinRafters: r.flag(m['joinRafters'], p / 'joinRafters', false),
        quality: r.text(m['quality'], p / 'quality'));
  }

  @override
  bool operator ==(Object other) =>
      other is TimberSpec &&
      stock == other.stock &&
      kerf == other.kerf &&
      rafterStep == other.rafterStep &&
      battenStep == other.battenStep &&
      rafterWidth == other.rafterWidth &&
      rafterDepth == other.rafterDepth &&
      joinRafters == other.joinRafters &&
      quality == other.quality;
  @override
  int get hashCode => Object.hash(stock, kerf, rafterStep, battenStep,
      rafterWidth, rafterDepth, joinRafters, quality);
}

/// A block or brick as laid, mm: its length and height on the wall's face,
/// its width across it, and the joint around it. An aerated block is as
/// wide as the wall, so its width is 0.
@immutable
class BlockSpec {
  const BlockSpec(
      {required this.length,
      required this.height,
      this.width = 0,
      this.joint = 10,
      this.pallet = 0,
      this.wholePallets = false,
      this.spare = 5,
      this.quality = '',
      this.passport = const ProductPassport()});
  final int length;
  final int height;
  final int width;
  final int joint;

  /// How many to a pallet, 0 when the supplier has not said, and whether
  /// only whole pallets are sold.
  final int pallet;
  final bool wholePallets;

  /// Bought on top for breakage and cuts, percent.
  final int spare;

  /// What the seller calls it by besides its size, one of [blockQualities]: without it
  /// a price list cannot be matched. Empty when nobody has said.
  final String quality;

  /// What the maker's papers say, as the user copied it.
  final ProductPassport passport;

  static BlockSpec usual(MasonryUnit u) => masonryCatalog[u]!.sizes.first;

  String? get problem => length < 50 ||
          length > 2000 ||
          height < 30 ||
          height > 1000 ||
          width < 0 ||
          width > 1000 ||
          joint < 0 ||
          joint > 40 ||
          pallet < 0 ||
          pallet > 5000 ||
          (wholePallets && pallet == 0) ||
          spare < 0 ||
          spare > 30 ||
          quality.length > 40
      ? '砌块尺寸无效'
      : passport.problem;

  Json toJson() => {
        'length': length,
        'height': height,
        if (width != 0) 'width': width,
        'joint': joint,
        if (pallet != 0) 'pallet': pallet,
        if (wholePallets) 'wholePallets': true,
        'spare': spare,
        if (quality.isNotEmpty) 'quality': quality,
        if (!passport.isEmpty) 'passport': passport.toJson(),
      };
  static BlockSpec fromJson(Object? v, JsonPath p, JsonReader r, BlockSpec d) {
    final m = r.obj(v, p);
    int i(String k, int or) => r.integer(m[k], p / k, or);
    return BlockSpec(
        length: i('length', d.length),
        height: i('height', d.height),
        width: i('width', d.width),
        joint: i('joint', d.joint),
        pallet: i('pallet', 0),
        wholePallets: r.flag(m['wholePallets'], p / 'wholePallets', false),
        spare: i('spare', d.spare),
        quality: r.text(m['quality'], p / 'quality'),
        passport: m['passport'] == null
            ? const ProductPassport()
            : ProductPassport.fromJson(m['passport'], p / 'passport', r));
  }

  @override
  bool operator ==(Object other) =>
      other is BlockSpec &&
      length == other.length &&
      height == other.height &&
      width == other.width &&
      joint == other.joint &&
      pallet == other.pallet &&
      wholePallets == other.wholePallets &&
      spare == other.spare &&
      quality == other.quality &&
      passport == other.passport;
  @override
  int get hashCode => Object.hash(length, height, width, joint, pallet,
      wholePallets, spare, quality, passport);
}

/// What the maker's papers say of a product, each figure apart. Zero and
/// empty are not said. None of it is a permission to carry a load.
@immutable
class ProductPassport {
  const ProductPassport(
      {this.maker = '',
      this.strength = '',
      this.frost = '',
      this.density = 0,
      this.voids = 0,
      this.lambda = 0,
      this.glue = 0});
  final String maker;

  /// Strength class or mark as printed: B2.5, M100.
  final String strength;
  final String frost;

  /// kg/m³, percent, thousandths of W/(m·K).
  final int density;
  final int voids;
  final int lambda;

  /// Dry glue to a cubic metre of masonry, kg.
  final int glue;

  bool get isEmpty => toJson().isEmpty;
  String? get problem => maker.length > 60 ||
          strength.length > 20 ||
          frost.length > 20 ||
          density < 0 ||
          density > 4000 ||
          voids < 0 ||
          voids > 80 ||
          lambda < 0 ||
          lambda > 3000 ||
          glue < 0 ||
          glue > 200
      ? '产品资料无效'
      : null;

  Json toJson() => {
        if (maker.isNotEmpty) 'maker': maker,
        if (strength.isNotEmpty) 'strength': strength,
        if (frost.isNotEmpty) 'frost': frost,
        if (density != 0) 'density': density,
        if (voids != 0) 'voids': voids,
        if (lambda != 0) 'lambda': lambda,
        if (glue != 0) 'glue': glue,
      };
  static ProductPassport fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    int i(String k) => r.integer(m[k], p / k, 0);
    return ProductPassport(
        maker: r.text(m['maker'], p / 'maker'),
        strength: r.text(m['strength'], p / 'strength'),
        frost: r.text(m['frost'], p / 'frost'),
        density: i('density'),
        voids: i('voids'),
        lambda: i('lambda'),
        glue: i('glue'));
  }

  @override
  bool operator ==(Object other) =>
      other is ProductPassport &&
      maker == other.maker &&
      strength == other.strength &&
      frost == other.frost &&
      density == other.density &&
      voids == other.voids &&
      lambda == other.lambda &&
      glue == other.glue;
  @override
  int get hashCode =>
      Object.hash(maker, strength, frost, density, voids, lambda, glue);
}

/// What one wall is laid from when it is not what the others are.
@immutable
class WallProduct {
  const WallProduct(this.unit, [this.block]);
  final MasonryUnit unit;

  /// Null for the size the house has for [unit].
  final BlockSpec? block;

  Json toJson() => {
        'unit': unit.name,
        if (block != null) 'block': block!.toJson(),
      };
  static WallProduct fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    final unit =
        r.en(m['unit'], p / 'unit', MasonryUnit.values, MasonryUnit.aerated);
    return WallProduct(
        unit,
        m['block'] == null
            ? null
            : BlockSpec.fromJson(
                m['block'], p / 'block', r, BlockSpec.usual(unit)));
  }
}

/// The tiles and boards of the floors as sold, mm: what covers a wet room
/// and a dry one, how many come in a box, and what is bought on top for
/// breakage, percent.
@immutable
class FloorSpec {
  const FloorSpec(
      {this.tileWidth = 600,
      this.tileLength = 600,
      this.joint = 2,
      this.tileBox = 4,
      this.boardWidth = 192,
      this.boardLength = 1285,
      this.boardBox = 8,
      this.spare = 5});
  final int tileWidth;
  final int tileLength;
  final int joint;
  final int tileBox;
  final int boardWidth;
  final int boardLength;
  final int boardBox;
  final int spare;

  static FloorSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    const d = FloorSpec();
    int i(String k, int or) => r.integer(m[k], p / k, or);
    return FloorSpec(
        tileWidth: i('tileWidth', d.tileWidth),
        tileLength: i('tileLength', d.tileLength),
        joint: i('joint', d.joint),
        tileBox: i('tileBox', d.tileBox),
        boardWidth: i('boardWidth', d.boardWidth),
        boardLength: i('boardLength', d.boardLength),
        boardBox: i('boardBox', d.boardBox),
        spare: i('spare', d.spare));
  }

  Json toJson() => {
        'tileWidth': tileWidth,
        'tileLength': tileLength,
        'joint': joint,
        'tileBox': tileBox,
        'boardWidth': boardWidth,
        'boardLength': boardLength,
        'boardBox': boardBox,
        'spare': spare,
      };

  String? get problem => tileWidth < 50 ||
          tileWidth > 3000 ||
          tileLength < 50 ||
          tileLength > 3000 ||
          joint < 0 ||
          joint > 20 ||
          boardWidth < 50 ||
          boardWidth > 1000 ||
          boardLength < 300 ||
          boardLength > 6000 ||
          tileBox < 1 ||
          tileBox > 200 ||
          boardBox < 1 ||
          boardBox > 200 ||
          spare < 0 ||
          spare > 30
      ? '地面材料尺寸无效'
      : null;

  @override
  bool operator ==(Object other) =>
      other is FloorSpec && '${toJson()}' == '${other.toJson()}';
  @override
  int get hashCode => Object.hash(tileWidth, tileLength, joint, tileBox,
      boardWidth, boardLength, boardBox, spare);
}

/// What sheets, boards and blocks are sold as, written the way
/// `docs/price-spec-dictionary.md` writes them for price lists: thickness
/// and coating, sort and dryness, strength or density.
const sheetQualities = [
  '0.4 PE',
  '0.45 PE',
  '0.5 PE',
  '0.7 PE',
  '0.45 PEMA',
  '0.5 PEMA',
  '0.5 PUR',
  '0.4 Zn',
  '0.5 Zn',
];
const timberQualities = ['1 dry', '1 wet', '2 dry', '2 wet', '3 wet'];
final blockQualities = {
  for (final e in masonryCatalog.entries) e.key: e.value.marks
};

/// The services drawn apart from each other.
enum ServiceKind { electric, water, drain, heating }

/// How far a service is drawn. [open] keeps the usual allowance under what
/// is drawn so far; [done] counts the drawing alone, however little it is;
/// [none] is not needed, or the family buys it apart.
enum ServiceState { open, done, none }

/// A service's state; [mark] is what the drawing was when it was called
/// done, so a later change asks for another look.
@immutable
class ServiceSpec {
  const ServiceSpec(this.state, {this.mark = ''});
  final ServiceState state;
  final String mark;
  Json toJson() => {'state': state.name, if (mark.isNotEmpty) 'mark': mark};
  static ServiceSpec fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    return ServiceSpec(
        r.en(m['state'], p / 'state', ServiceState.values, ServiceState.open),
        mark: r.text(m['mark'], p / 'mark'));
  }

  @override
  bool operator ==(Object other) =>
      other is ServiceSpec && state == other.state && mark == other.mark;
  @override
  int get hashCode => Object.hash(state, mark);
}

/// What happened on the site or with the money. An entry is never changed:
/// a mistake is taken back by a [reverse] entry that names it.
enum SiteEventKind {
  /// Goods ordered, received, sent back to the supplier.
  order,
  receive,
  sendBack,

  /// Taken from the store for the work, brought back to it, spoiled.
  use,
  putBack,
  spoil,

  /// Leftovers long enough to use again, put into the store.
  leftover,

  /// A contract or a change to one, money paid and money given back.
  contract,
  change,
  pay,
  refund,

  reverse,
}

/// Entries that count goods; the rest count money.
const goodsEvents = {
  SiteEventKind.order,
  SiteEventKind.receive,
  SiteEventKind.sendBack,
  SiteEventKind.use,
  SiteEventKind.putBack,
  SiteEventKind.spoil,
  SiteEventKind.leftover,
};

@immutable
class SiteEvent {
  const SiteEvent(
      {required this.id,
      required this.kind,
      required this.date,
      this.item = '',
      this.detail = '',
      this.unit = '',
      this.quantity = 0,
      this.amount = 0,
      this.stage = '',
      this.vendor = '',
      this.ref = '',
      this.note = ''});

  /// Made by the phone that wrote it: the same id twice is the same entry
  /// sent again.
  final String id;
  final SiteEventKind kind;

  /// YYYY-MM-DD.
  final String date;

  /// A shopping-list key with its size, and how much in hundredths of
  /// [unit].
  final String item;
  final String detail;
  final String unit;
  final int quantity;

  /// Whole units of the project's money.
  final int amount;
  final String stage;
  final String vendor;

  /// The order a delivery belongs to, the contract a payment does, or the
  /// entry a reversal takes back.
  final String ref;
  final String note;

  Json toJson() => {
        'id': id,
        'kind': kind.name,
        'date': date,
        if (item.isNotEmpty) 'item': item,
        if (detail.isNotEmpty) 'detail': detail,
        if (unit.isNotEmpty) 'unit': unit,
        if (quantity != 0) 'quantity': quantity,
        if (amount != 0) 'amount': amount,
        if (stage.isNotEmpty) 'stage': stage,
        if (vendor.isNotEmpty) 'vendor': vendor,
        if (ref.isNotEmpty) 'ref': ref,
        if (note.isNotEmpty) 'note': note,
      };
  static SiteEvent fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    String t(String k) => r.text(m[k], p / k);
    return SiteEvent(
        id: t('id'),
        kind: r.en(
            m['kind'], p / 'kind', SiteEventKind.values, SiteEventKind.order),
        date: t('date'),
        item: t('item'),
        detail: t('detail'),
        unit: t('unit'),
        quantity: r.integer(m['quantity'], p / 'quantity', 0),
        amount: r.integer(m['amount'], p / 'amount', 0),
        stage: t('stage'),
        vendor: t('vendor'),
        ref: t('ref'),
        note: t('note'));
  }

  @override
  bool operator ==(Object other) =>
      other is SiteEvent && '${toJson()}' == '${other.toJson()}';
  @override
  int get hashCode => id.hashCode;
}

/// What one supplier asks for one product, as on their quote.
@immutable
class Offer {
  const Offer(
      {required this.id,
      required this.vendor,
      required this.item,
      required this.unit,
      required this.prices,
      this.detail = '',
      this.pack = 0,
      this.minimum = 0,
      this.delivery,
      this.taxIncluded,
      this.validUntil = '',
      this.days = 0});
  final String id;
  final String vendor;

  /// A shopping-list key with its size, and the unit it is priced by.
  final String item;
  final String detail;
  final String unit;

  /// The price per unit from each quantity on, in hundredths of [unit]: 0
  /// is the price of any quantity.
  final Map<int, int> prices;

  /// What a whole pack holds and the least sold, hundredths of [unit].
  final int pack;
  final int minimum;

  /// Bringing it to the site: 0 when it is in the price, null when nobody
  /// has said. The same for the tax.
  final int? delivery;
  final bool? taxIncluded;

  /// The last day it holds, YYYY-MM-DD, and the days until it is brought.
  final String validUntil;
  final int days;

  Json toJson() => {
        'id': id,
        'vendor': vendor,
        'item': item,
        if (detail.isNotEmpty) 'detail': detail,
        'unit': unit,
        'prices': {
          for (final k in prices.keys.toList()..sort()) '$k': prices[k]
        },
        if (pack != 0) 'pack': pack,
        if (minimum != 0) 'minimum': minimum,
        if (delivery != null) 'delivery': delivery,
        if (taxIncluded != null) 'taxIncluded': taxIncluded,
        if (validUntil.isNotEmpty) 'validUntil': validUntil,
        if (days != 0) 'days': days,
      };
  static Offer fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    String t(String k) => r.text(m[k], p / k);
    return Offer(
        id: t('id'),
        vendor: t('vendor'),
        item: t('item'),
        detail: t('detail'),
        unit: t('unit'),
        prices: {
          for (final e in r.obj(m['prices'], p / 'prices').entries)
            int.tryParse(e.key) ?? -1:
                r.integer(e.value, p / 'prices' / e.key, 0)
        },
        pack: r.integer(m['pack'], p / 'pack', 0),
        minimum: r.integer(m['minimum'], p / 'minimum', 0),
        delivery: m['delivery'] == null
            ? null
            : r.integer(m['delivery'], p / 'delivery', 0),
        taxIncluded: m['taxIncluded'] == null
            ? null
            : r.flag(m['taxIncluded'], p / 'taxIncluded', false),
        validUntil: t('validUntil'),
        days: r.integer(m['days'], p / 'days', 0));
  }

  String? get problem => id.isEmpty ||
          vendor.trim().isEmpty ||
          item.isEmpty ||
          prices.isEmpty ||
          prices.entries.any((e) => e.key < 0 || e.value <= 0) ||
          pack < 0 ||
          minimum < 0 ||
          (delivery ?? 0) < 0 ||
          days < 0
      ? '报价不完整'
      : null;

  @override
  bool operator ==(Object other) =>
      other is Offer && '${toJson()}' == '${other.toJson()}';
  @override
  int get hashCode => id.hashCode;
}

/// How far the estimate goes: the house under its roof, one closed and
/// connected but bare inside, or one to move into.
enum CostScope { shell, rough, simple }

/// The rest of what the estimate is told, kept together in
/// [CostSpec.details].
@immutable
class CostDetails {
  CostDetails(
      {this.sheet,
      this.timber = const TimberSpec(),
      this.floor = const FloorSpec(),
      Map<MasonryUnit, BlockSpec> blocks = const {},
      Map<String, WallProduct> walls = const {},
      this.sevenStages = false,
      List<String> loose = const [],
      List<String> delivered = const [],
      List<String> skipped = const [],
      Map<ServiceKind, ServiceSpec> services = const {},
      List<String> warmFloors = const [],
      Map<String, int> contracts = const {},
      Map<String, int> limits = const {},
      this.reserveOnMaterials = false,
      this.formUses = 1,
      List<Offer> offers = const [],
      List<SiteEvent> events = const [],
      this.scope = CostScope.simple})
      : blocks = Map.unmodifiable(blocks),
        walls = Map.unmodifiable(walls),
        loose = List.unmodifiable(loose),
        delivered = List.unmodifiable(delivered),
        skipped = List.unmodifiable(skipped),
        services = Map.unmodifiable(services),
        warmFloors = List.unmodifiable(warmFloors),
        contracts = Map.unmodifiable(contracts),
        limits = Map.unmodifiable(limits),
        offers = List.unmodifiable(offers),
        events = List.unmodifiable(events);

  /// Null uses the usual sheet of the covering chosen.
  final SheetSpec? sheet;
  final TimberSpec timber;
  final FloorSpec floor;
  final Map<MasonryUnit, BlockSpec> blocks;

  /// Walls laid from something of their own, by `floor/carrier/start/end`.
  final Map<String, WallProduct> walls;

  /// Money, orders and limits of this design were written down by the seven
  /// stages ([costStageOf]); one with such records and without this was
  /// kept by the older grouping and stays with it.
  final bool sevenStages;

  /// Shopping-list keys the supplier opens a pack of, and keys whose price
  /// already brings them to the site.
  final List<String> loose;
  final List<String> delivered;

  /// Estimate lines this house does not need.
  final List<String> skipped;
  final Map<ServiceKind, ServiceSpec> services;

  /// Rooms warmed through the floor instead of by radiators.
  final List<String> warmFloors;

  /// Stages given to a contractor whole, materials and work, for one sum;
  /// and the most the family means to spend on a stage.
  final Map<String, int> contracts;
  final Map<String, int> limits;

  /// The reserve is counted on materials alone, not on labour and services.
  final bool reserveOnMaterials;

  /// How many pours one set of form boards serves.
  final int formUses;

  /// Suppliers' quotes to choose from.
  final List<Offer> offers;
  final List<SiteEvent> events;

  final CostScope scope;

  BlockSpec block(MasonryUnit u) => blocks[u] ?? BlockSpec.usual(u);
  ServiceState service(ServiceKind k) =>
      services[k]?.state ?? ServiceState.open;

  CostDetails copyWith(
          {SheetSpec? Function()? sheet,
          TimberSpec? timber,
          FloorSpec? floor,
          Map<MasonryUnit, BlockSpec>? blocks,
          Map<String, WallProduct>? walls,
          bool? sevenStages,
          List<String>? loose,
          List<String>? delivered,
          List<String>? skipped,
          Map<ServiceKind, ServiceSpec>? services,
          List<String>? warmFloors,
          Map<String, int>? contracts,
          Map<String, int>? limits,
          bool? reserveOnMaterials,
          int? formUses,
          List<Offer>? offers,
          List<SiteEvent>? events,
          CostScope? scope}) =>
      CostDetails(
          sheet: sheet == null ? this.sheet : sheet(),
          timber: timber ?? this.timber,
          floor: floor ?? this.floor,
          blocks: blocks ?? this.blocks,
          walls: walls ?? this.walls,
          sevenStages: sevenStages ?? this.sevenStages,
          loose: loose ?? this.loose,
          delivered: delivered ?? this.delivered,
          skipped: skipped ?? this.skipped,
          services: services ?? this.services,
          warmFloors: warmFloors ?? this.warmFloors,
          contracts: contracts ?? this.contracts,
          limits: limits ?? this.limits,
          reserveOnMaterials: reserveOnMaterials ?? this.reserveOnMaterials,
          formUses: formUses ?? this.formUses,
          offers: offers ?? this.offers,
          events: events ?? this.events,
          scope: scope ?? this.scope);

  static Map<String, int> _sorted(Map<String, int> m) =>
      {for (final k in m.keys.toList()..sort()) k: m[k]!};

  Json toJson() => {
        if (sheet != null) 'sheet': sheet!.toJson(),
        if (timber != const TimberSpec()) 'timber': timber.toJson(),
        if (floor != const FloorSpec()) 'floor': floor.toJson(),
        if (blocks.isNotEmpty)
          'blocks': {
            for (final u in MasonryUnit.values)
              if (blocks[u] != null) u.name: blocks[u]!.toJson()
          },
        if (walls.isNotEmpty)
          'walls': {
            for (final k in walls.keys.toList()..sort()) k: walls[k]!.toJson()
          },
        if (sevenStages) 'sevenStages': true,
        if (loose.isNotEmpty) 'loose': [...loose]..sort(),
        if (delivered.isNotEmpty) 'delivered': [...delivered]..sort(),
        if (skipped.isNotEmpty) 'skipped': [...skipped]..sort(),
        if (services.isNotEmpty)
          'services': {
            for (final k in ServiceKind.values)
              if (services[k] != null) k.name: services[k]!.toJson()
          },
        if (warmFloors.isNotEmpty) 'warmFloors': [...warmFloors]..sort(),
        if (contracts.isNotEmpty) 'contracts': _sorted(contracts),
        if (limits.isNotEmpty) 'limits': _sorted(limits),
        if (reserveOnMaterials) 'reserveOnMaterials': true,
        if (formUses != 1) 'formUses': formUses,
        if (offers.isNotEmpty) 'offers': [for (final o in offers) o.toJson()],
        if (events.isNotEmpty) 'events': [for (final e in events) e.toJson()],
        if (scope != CostScope.simple) 'scope': scope.name,
      };
  bool get isDefault => toJson().isEmpty;

  static CostDetails fromJson(Object? v, JsonPath p, JsonReader r) {
    final m = r.obj(v, p);
    List<String> texts(String k) {
      final l = r.list(m[k], p / k);
      return [for (var i = 0; i < l.length; i++) r.text(l[i], p / k / i)];
    }

    Json part(String k) => m[k] == null ? const {} : r.obj(m[k], p / k);
    Map<String, int> ints(String k) => {
          for (final e in part(k).entries)
            e.key: r.integer(e.value, p / k / e.key, 0)
        };
    final events = r.list(m['events'], p / 'events');
    final offers = r.list(m['offers'], p / 'offers');
    final blocks = part('blocks');
    final services = part('services');
    return CostDetails(
        sheet: m['sheet'] == null
            ? null
            : SheetSpec.fromJson(m['sheet'], p / 'sheet', r),
        timber: m['timber'] == null
            ? const TimberSpec()
            : TimberSpec.fromJson(m['timber'], p / 'timber', r),
        floor: m['floor'] == null
            ? const FloorSpec()
            : FloorSpec.fromJson(m['floor'], p / 'floor', r),
        blocks: {
          for (final u in MasonryUnit.values)
            if (blocks[u.name] != null)
              u: BlockSpec.fromJson(
                  blocks[u.name], p / 'blocks' / u.name, r, BlockSpec.usual(u))
        },
        walls: {
          for (final e in part('walls').entries)
            e.key: WallProduct.fromJson(e.value, p / 'walls' / e.key, r)
        },
        sevenStages: r.flag(m['sevenStages'], p / 'sevenStages', false),
        loose: texts('loose'),
        delivered: texts('delivered'),
        skipped: texts('skipped'),
        services: {
          for (final k in ServiceKind.values)
            if (services[k.name] != null)
              k: ServiceSpec.fromJson(
                  services[k.name], p / 'services' / k.name, r)
        },
        warmFloors: texts('warmFloors'),
        contracts: ints('contracts'),
        limits: ints('limits'),
        reserveOnMaterials:
            r.flag(m['reserveOnMaterials'], p / 'reserveOnMaterials', false),
        formUses: r.integer(m['formUses'], p / 'formUses', 1),
        offers: [
          for (var i = 0; i < offers.length; i++)
            Offer.fromJson(offers[i], p / 'offers' / i, r)
        ],
        events: [
          for (var i = 0; i < events.length; i++)
            SiteEvent.fromJson(events[i], p / 'events' / i, r)
        ],
        scope:
            r.en(m['scope'], p / 'scope', CostScope.values, CostScope.simple));
  }

  /// What is wrong with these numbers, by path; empty when nothing is.
  Iterable<(String, String)> problems(String p) sync* {
    if (sheet?.problem case final m?) yield ('$p/sheet', m);
    if (timber.problem case final m?) yield ('$p/timber', m);
    if (floor.problem case final m?) yield ('$p/floor', m);
    for (final e in blocks.entries) {
      if (e.value.problem case final m?) yield ('$p/blocks/${e.key.name}', m);
    }
    for (final e in walls.entries) {
      if (e.value.block?.problem case final m?) yield ('$p/walls/${e.key}', m);
    }
    for (final (name, map) in [('contracts', contracts), ('limits', limits)]) {
      for (final e in map.entries) {
        if (e.value < 0) yield ('$p/$name/${e.key}', '金额不得为负');
      }
    }
    if (formUses < 1 || formUses > 50) {
      yield ('$p/formUses', '模板周转次数无效');
    }
    for (final (i, o) in offers.indexed) {
      if (o.problem case final m?) yield ('$p/offers/$i', m);
    }
    final seen = <String>{};
    for (final (i, e) in events.indexed) {
      if (e.id.isEmpty || !seen.add(e.id)) {
        yield ('$p/events/$i/id', '记录 id 无效或重复');
      }
      // Only a change to a contract may take money off it.
      if (e.quantity < 0 || (e.amount < 0 && e.kind != SiteEventKind.change)) {
        yield ('$p/events/$i', '数量和金额不得为负');
      }
    }
  }
}
