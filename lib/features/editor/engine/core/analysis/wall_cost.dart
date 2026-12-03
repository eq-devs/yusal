import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

/// What one outside wall takes and costs: its part of the masonry, the
/// insulation and the facade of the whole house, by its share of the
/// outside walls' net face. The whole house is worked out first and then
/// shared out, so corners are counted once and the walls add up to the
/// house. Quantities are net, before waste and whole packs: what a wall
/// "needs about", while the shopping list says what the house buys. Pure
/// Dart.

/// One outside wall of one floor and its share of the outside walls.
class WallShare {
  const WallShare(
      {required this.ref,
      required this.floor,
      required this.length,
      required this.height,
      required this.openings,
      required this.share,
      this.thickness = 0,
      this.inner = false});
  final WallRef ref;
  final int floor;

  /// Centreline length and the height of the outside face, mm.
  final double length;
  final double height;

  /// Doors and windows in it, mm².
  final double openings;

  /// Its part of the net face of all outside walls, 0 to 1; for an inner
  /// wall, its part of the inner walls' masonry.
  final double share;

  /// Thickness of an inner wall, mm; zero for an outside wall, which is
  /// as thick as the structure.
  final double thickness;

  /// A bearing wall or a partition inside the house.
  final bool inner;

  /// Net face, m².
  double get net => math.max(0.0, length * height - openings) / 1e6;
}

/// Every outside wall of every floor with its share; the shares add up
/// to one.
List<WallShare> exteriorWallShares(HouseDocument doc, DerivedHouse derived) {
  final spec = doc.extras.foundation;
  final raw = <(WallRef, int, double, double, double)>[];
  for (var f = 0; f < doc.floors.length && f < derived.floors.length; f++) {
    final attic =
        doc.roof.attic && doc.floors.length > 1 && f == doc.floors.length - 1;
    final h =
        attic ? doc.roof.knee!.toDouble() : doc.floors[f].height.toDouble();
    final g = derived.floors[f];
    for (final wall in wallsOf(g.base, spec)) {
      if (wall.role != WallRole.exterior) continue;
      final openings = g.openings
          .where((p) => p.status == 'ok' && p.host?.ref == wall.segment.ref)
          .fold(
              0.0, (s, p) => s + p.opening.width * p.opening.height.toDouble());
      final along = wall.segment.end.pos - wall.segment.start.pos.toDouble();
      raw.add((wall.segment.ref, f, along, h, openings));
    }
  }
  double weight((WallRef, int, double, double, double) r) =>
      math.max(0.0, r.$3 * r.$4 - r.$5);
  final total = raw.fold(0.0, (s, r) => s + weight(r));
  return [
    for (final r in raw)
      WallShare(
          ref: r.$1,
          floor: r.$2,
          length: r.$3,
          height: r.$4,
          openings: r.$5,
          share: total <= 0 ? 0 : weight(r) / total)
  ];
}

/// Every bearing wall and partition of every floor with its share of the
/// inner walls' masonry; the shares add up to one. Worked out the way the
/// shopping list lays them: the floor's height, less doors.
List<WallShare> innerWallShares(HouseDocument doc, DerivedHouse derived) {
  final spec = doc.extras.foundation;
  final raw = <(WallRef, int, double, double, double, double)>[];
  for (var f = 0; f < doc.floors.length && f < derived.floors.length; f++) {
    final g = derived.floors[f];
    final h = doc.floors[f].height.toDouble();
    for (final wall in wallsOf(g.base, spec)) {
      if (wall.role != WallRole.bearing && wall.role != WallRole.partition) {
        continue;
      }
      final openings = g.openings
          .where((p) => p.status == 'ok' && p.host?.ref == wall.segment.ref)
          .fold(
              0.0, (s, p) => s + p.opening.width * p.opening.height.toDouble());
      final along = wall.segment.end.pos - wall.segment.start.pos.toDouble();
      raw.add((wall.segment.ref, f, along, h, openings, wall.thickness));
    }
  }
  double volume((WallRef, int, double, double, double, double) r) =>
      math.max(0.0, r.$3 * r.$4 - r.$5) * r.$6;
  final total = raw.fold(0.0, (s, r) => s + volume(r));
  return [
    for (final r in raw)
      WallShare(
          ref: r.$1,
          floor: r.$2,
          length: r.$3,
          height: r.$4,
          openings: r.$5,
          thickness: r.$6,
          inner: true,
          share: total <= 0 ? 0 : volume(r) / total)
  ];
}

/// A material of one wall: how much it needs and what that costs.
class WallMaterial {
  const WallMaterial(
      {required this.key,
      required this.quantity,
      required this.unit,
      this.detail = '',
      this.price,
      this.priceUnit,
      this.priced = 0,
      this.source = PriceSource.example,
      this.parts = const []});

  /// Name key of the material (the shopping list's), or `other` for the
  /// small items put together.
  final String key;

  /// Net, in [unit].
  final double quantity;
  final String unit;
  final String detail;

  /// Per [priceUnit]; null when it has no price yet.
  final int? price;
  final String? priceUnit;

  /// How much of [priceUnit] the quantity is.
  final double priced;
  final PriceSource source;

  /// The materials a combined line is made of (mortar, the small items).
  final List<WallMaterial> parts;

  /// What the line costs; for a combined line, its priced parts.
  double get amount => parts.isNotEmpty
      ? parts.fold(0.0, (s, p) => s + p.amount)
      : price == null
          ? 0
          : priced * price!;

  /// Some part has no price yet.
  bool get awaitingQuote =>
      parts.isNotEmpty ? parts.any((p) => p.awaitingQuote) : price == null;
}

/// A line of the estimate as far as it concerns one wall.
class WallBudgetLine {
  const WallBudgetLine(
      {required this.key,
      required this.amount,
      required this.labour,
      required this.source,
      required this.recipe});

  /// The estimate's price key: masonryExt, wallIns, facade….
  final String key;

  /// This wall's part of the line's materials and of its labour.
  final double amount;
  final double labour;
  final PriceSource source;

  /// The price is worked out from what the line is made of.
  final bool recipe;
}

/// One outside wall, what it takes and costs.
class WallCost {
  const WallCost(
      {required this.wall,
      required this.unit,
      required this.masonry,
      required this.pieces,
      required this.materials,
      required this.budget,
      required this.houseTotal,
      required this.currency});
  final WallShare wall;

  /// What the outside walls are built of; the same for all of them.
  final MasonryUnit unit;

  /// Masonry of this wall, m³, and blocks or bricks it needs.
  final double masonry;
  final int pieces;

  /// The main unit first, then the rest by amount.
  final List<WallMaterial> materials;
  final List<WallBudgetLine> budget;

  /// The whole estimate: materials, labour and contingency.
  final double houseTotal;
  final Currency currency;

  /// Expected spend on materials, the priced part only.
  double get purchase => materials.fold(0.0, (s, m) => s + m.amount);

  /// Materials still without a price.
  int get awaitingQuote => materials.where((m) => m.awaitingQuote).length;
  double get budgetMaterials => budget.fold(0.0, (s, l) => s + l.amount);
  double get budgetLabour => budget.fold(0.0, (s, l) => s + l.labour);

  /// The masonry line alone: what laying this wall is budgeted at.
  WallBudgetLine? get masonryBudget => budget
      .where((l) => l.key == (wall.inner ? 'masonryInt' : 'masonryExt'))
      .firstOrNull;
}

/// Thickness of the outside masonry, mm, and the block an aerated wall is
/// laid of.
double _blockVolume(double thickness) => 0.6 * 0.2 * thickness / 1000;

/// Pieces of [unit] in [m3] of outside wall [thickness] mm thick.
int masonryPieces(MasonryUnit unit, double m3, double thickness) =>
    (unit == MasonryUnit.aerated
            ? m3 / _blockVolume(thickness)
            : m3 * unitsPerM3[unit]!)
        .round();

/// Masonry of the outside walls without the gables, m³: what the walls of
/// the floors share. The gables stand above them, under the roof.
double exteriorWallMasonry(HouseDocument doc, DerivedHouse derived) {
  final wt = wallTakeoff(doc, derived);
  final st = structureTakeoff(doc, derived);
  final all = masonryVolumes(doc, wt, st).exterior;
  final gables = st.gableArea * structuralThickness(doc) / 1e9;
  return math.max(0.0, all - gables);
}

/// Masonry of the inner walls, m³, with the belts taken out.
double innerWallMasonry(HouseDocument doc, DerivedHouse derived) =>
    masonryVolumes(
            doc, wallTakeoff(doc, derived), structureTakeoff(doc, derived))
        .interior;

/// The cost of the wall [ref], outside or inner, or null when it is
/// neither (a temporary wall, or not in the design).
WallCost? wallCost(HouseDocument doc, DerivedHouse derived, WallRef ref,
    {Currency currency = Currency.kzt,
    PriceBook? book,
    CostEstimate? estimate}) {
  final shares = exteriorWallShares(doc, derived);
  final outer = shares.where((s) => s.ref == ref).firstOrNull;
  final wall = outer ??
      innerWallShares(doc, derived).where((s) => s.ref == ref).firstOrNull;
  if (wall == null) return null;
  final x = doc.extras;
  final spec = x.cost;
  final cur = spec.currency ?? currency;
  final e = estimate ?? estimateCost(doc, derived, currency: cur, book: book);
  final unit = wall.inner ? spec.innerUnit : spec.outerUnit;
  final thickness = wall.inner ? wall.thickness : structuralThickness(doc);
  final m3 = wall.inner
      ? innerWallMasonry(doc, derived) * wall.share
      : exteriorWallMasonry(doc, derived) * wall.share;
  final wt = wallTakeoff(doc, derived);
  final houseNet = math.max(0.0, wt.exteriorGross - wt.exteriorOpenings) / 1e6;
  final net = wall.inner ? wall.net : houseNet * wall.share;

  WallMaterial item(String key, double quantity, String unit,
      {String detail = '', double? perPriceUnit}) {
    final priceKey = materialPriceKey(key);
    final priceUnit = priceUnitOf(priceKey) ?? unit;
    final p = productPrice(priceKey, cur, spec, book: book);
    return WallMaterial(
        key: key,
        quantity: quantity,
        unit: unit,
        detail: detail,
        price: p?.price,
        priceUnit: priceUnit,
        priced: quantity * (perPriceUnit ?? 1),
        source: p?.source ?? PriceSource.example);
  }

  WallMaterial group(String key, List<WallMaterial> parts) =>
      WallMaterial(key: key, quantity: 0, unit: '', parts: [
        for (final p in parts)
          if (p.quantity > 0) p
      ]);

  final pieces = masonryPieces(unit, m3, thickness);
  final main = switch (unit) {
    MasonryUnit.aerated => item('blockAerated', pieces.toDouble(), 'pcs',
        detail: '600×200×${thickness.round()}',
        perPriceUnit: _blockVolume(thickness)),
    MasonryUnit.brick =>
      item('brick', pieces.toDouble(), 'pcs', detail: '250×120×65'),
    MasonryUnit.cinder =>
      item('blockCinder', pieces.toDouble(), 'pcs', detail: '390×190×188'),
  };
  final rest = <WallMaterial>[];
  if (unit == MasonryUnit.aerated) {
    rest.add(item('glue', m3 * gluePerM3Aerated, 'kg', perPriceUnit: 1 / 25));
    // Two bars in grooves every fourth course.
    // Metres of bar: the wall's face (m3 over its thickness) times the
    // bar a square metre takes.
    final bar = m3 * 1000 / thickness * grooveBarPerM2;
    rest.add(item('rebar', bar * barKgPerM(8), 'kg',
        detail: 'Ø8', perPriceUnit: 0.001));
  } else {
    final mortar = m3 * mortarPerM3[unit]!;
    rest.add(group('mortar', [
      item('cement', mortar * cementPerM3Mortar, 'kg', perPriceUnit: 0.001),
      item('sand', mortar * sandPerM3Mortar, 'm3'),
    ]));
  }
  final small = <WallMaterial>[];
  final wallIns = wall.inner
      ? 0
      : x.wallLayers
          .where((l) => l.material == LayerMaterial.ins)
          .fold(0, (s, l) => s + l.thickness);
  if (wallIns > 0) {
    rest.add(item('insulation', net, 'm2', detail: '$wallIns mm'));
    small.addAll([
      item('adhesive', net * 6, 'kg', perPriceUnit: 1 / 25),
      item('dowel', net * 6, 'pcs'),
      item('mesh', net, 'm2'),
    ]);
  }
  if (!wall.inner) {
    switch (x.exterior.facade) {
      case FacadeFinish.render:
        rest.add(item('render', net * 3.5, 'kg', perPriceUnit: 1 / 25));
        small.add(item('facadePaint', net * 0.3, 'l'));
      case FacadeFinish.brickTile:
        rest.add(item('facadeTile', net, 'm2', detail: '240×71'));
        small.addAll([
          item('tileGlue', net * 5, 'kg', perPriceUnit: 1 / 25),
          item('groutMix', net * 3, 'kg', perPriceUnit: 1 / 25),
        ]);
      case FacadeFinish.stone:
        rest.add(item('facadeStone', net, 'm2'));
        small.add(item('tileGlue', net * 6, 'kg', perPriceUnit: 1 / 25));
      case FacadeFinish.wood:
        rest.add(item('woodCladding', net, 'm2'));
        small.addAll([
          item('timber', net * 2 * 0.025 * 0.05, 'm3', detail: '25×50'),
          item('woodStain', net * 0.25, 'l'),
        ]);
      case FacadeFinish.siding:
        rest.add(item('siding', net, 'm2'));
        small.add(item('subframe', net * 2.5, 'm'));
    }
  }
  rest
    ..removeWhere((m) => m.parts.isEmpty && m.quantity <= 0)
    ..sort((a, b) => b.amount.compareTo(a.amount));
  // At most four lines under the main one; the rest go together.
  while (rest.length > 3) {
    small.insert(0, rest.removeLast());
  }
  final other = group('other', small);
  final materials = [
    main,
    ...rest,
    if (other.parts.isNotEmpty) other,
  ];

  // The estimate's lines this wall has a part of: the masonry by volume,
  // the insulation and the facade by face.
  final volumes = masonryVolumes(doc, wt, structureTakeoff(doc, derived));
  final totalMasonry = wall.inner ? volumes.interior : volumes.exterior;
  final budget = <WallBudgetLine>[];
  void part(String key, double share) {
    final line = e.lines.where((l) => l.key == key && !l.custom).firstOrNull;
    if (line == null || share <= 0) return;
    budget.add(WallBudgetLine(
        key: key,
        amount: line.total * share,
        labour: e.lineLabour(line) * share,
        source: line.source,
        recipe: line.recipe));
  }

  if (wall.inner) {
    part('masonryInt', totalMasonry <= 0 ? 0 : m3 / totalMasonry);
  } else {
    part('masonryExt', totalMasonry <= 0 ? 0 : m3 / totalMasonry);
    part('wallIns', wall.share);
    part(facadeKey(x.exterior.facade), wall.share);
  }
  return WallCost(
      wall: wall,
      unit: unit,
      masonry: m3,
      pieces: pieces,
      materials: materials,
      budget: budget,
      houseTotal: e.total,
      currency: e.currency);
}

/// The same design with the outside walls built of [unit].
HouseDocument withOuterUnit(HouseDocument doc, MasonryUnit unit) =>
    HouseDocument(
        meta: doc.meta,
        mainEntranceOpeningId: doc.mainEntranceOpeningId,
        defaults: doc.defaults,
        footprint: doc.footprint,
        axes: doc.axes,
        floors: doc.floors,
        roof: doc.roof,
        extras: doc.extras
            .copyWith(cost: doc.extras.cost.copyWith(outerUnit: unit)));

/// The same design with the inner walls built of [unit].
HouseDocument withInnerUnit(HouseDocument doc, MasonryUnit unit) =>
    HouseDocument(
        meta: doc.meta,
        mainEntranceOpeningId: doc.mainEntranceOpeningId,
        defaults: doc.defaults,
        footprint: doc.footprint,
        axes: doc.axes,
        floors: doc.floors,
        roof: doc.roof,
        extras: doc.extras
            .copyWith(cost: doc.extras.cost.copyWith(innerUnit: unit)));

/// What building every outside wall of [unit] would do: the pieces wall
/// [ref] would need and the whole estimate after.
class UnitSwap {
  const UnitSwap(
      {required this.unit, required this.pieces, required this.houseTotal});
  final MasonryUnit unit;
  final int pieces;
  final double houseTotal;
}

/// The outside walls built of each other unit, for wall [ref]. The
/// geometry does not change with the unit, so [derived] is reused.
List<UnitSwap> unitSwaps(HouseDocument doc, DerivedHouse derived, WallRef ref,
    {Currency currency = Currency.kzt, PriceBook? book}) {
  final outer =
      exteriorWallShares(doc, derived).where((s) => s.ref == ref).firstOrNull;
  final wall = outer ??
      innerWallShares(doc, derived).where((s) => s.ref == ref).firstOrNull;
  if (wall == null) return const [];
  final inner = wall.inner;
  final m3 = inner
      ? innerWallMasonry(doc, derived) * wall.share
      : exteriorWallMasonry(doc, derived) * wall.share;
  final thickness = inner ? wall.thickness : structuralThickness(doc);
  final spec = doc.extras.cost;
  return [
    for (final u in MasonryUnit.values)
      UnitSwap(
          unit: u,
          pieces: masonryPieces(u, m3, thickness),
          houseTotal: u == (inner ? spec.innerUnit : spec.outerUnit)
              ? estimateCost(doc, derived, currency: currency, book: book).total
              : estimateCost(
                      inner ? withInnerUnit(doc, u) : withOuterUnit(doc, u),
                      derived,
                      currency: currency,
                      book: book)
                  .total)
  ];
}
