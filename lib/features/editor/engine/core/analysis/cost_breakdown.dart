import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/analysis/wall_cost.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// The estimate and the shopping list split by the part of the house each
/// line goes into: the foundation, the outside and inner walls, the floors,
/// the roof and so on. Every line goes into exactly one part, and a
/// product used by several parts is shared out by its net quantity, so the
/// parts add up to the house. Pure Dart.

/// Every part, from the ground up, then the costs that belong to no part.
const costParts = [
  ...materialParts,
  'site',
  'general',
  'other',
];

/// The part an estimate line goes into. [attic] is a lived-in attic, whose
/// insulation and lining are its own part.
String partOfLine(CostLine l, {required bool attic}) {
  if (l.custom) return 'other';
  if (chimneyLines.contains(l.key)) return 'chimney';
  if (l.key == 'wallIns' || l.key.startsWith('facade')) return 'outerWalls';
  switch (l.key) {
    case 'masonryInt':
      return 'innerWalls';
    case 'excavation':
      return 'foundation';
    case 'groundFloor' || 'floorScreed':
      return 'finish';
    case 'doorsInt':
      return 'openings';
    case 'floorSlab' || 'stair' || 'beam':
      return 'floors';
    case 'railing' || 'canopy':
      return 'balcony';
    case 'atticIns' || 'atticLining' when attic:
      return 'attic';
  }
  return stageParts[l.stage] ??
      (costParts.contains(l.stage) ? l.stage : 'other');
}

/// The material that leads a part, the one never folded away.
final _masonry = [for (final k in masonryCatalog.values) k.key];
final _mainOf = {
  'foundation': ['concrete', 'cement'],
  'floors': ['concrete', 'cement'],
  'balcony': ['concrete', 'cement'],
  'outerWalls': _masonry,
  'innerWalls': _masonry,
  'roof': [
    'roofSheet',
    'profiledSheet',
    'shingle',
    'clayTile',
    'seamSheet',
    'roofRoll',
  ],
  'attic': ['wool', 'gypsumBoard'],
  'openings': ['window'],
  'chimney': ['brick', 'sandwichPipe'],
  'finish': ['laminate', 'tile', 'paint'],
};

/// One part of the house: its estimate lines and labour, and its share of
/// the shopping list.
class PartCost {
  const PartCost(
      {required this.part,
      required this.lines,
      required this.materials,
      required this.labour,
      required this.rows});
  final String part;

  /// The estimate's lines in it, and what they come to.
  final List<CostLine> lines;
  final double materials;
  final double labour;

  /// Its products: the main one first, then the rest by amount. A row of
  /// a product the family already has is marked by [CostBreakdown.owned].
  final List<WallMaterial> rows;

  /// What the part is budgeted at, before the contingency.
  double get budget => materials + labour;
}

/// The house by part.
class CostBreakdown {
  const CostBreakdown(
      {required this.estimate,
      required this.parts,
      required this.owned,
      this.ownedShare = const {},
      required this.ownedAmount,
      required this.purchase,
      this.stages = const {}});
  final CostEstimate estimate;

  /// The priced shopping list by the estimate stage each product is
  /// bought for, the dearest first: what to buy when.
  final Map<String, List<WallMaterial>> stages;

  /// Parts with something in them, in [costParts] order.
  final List<PartCost> parts;

  /// Products the family already has and that the house uses, by key.
  final Set<String> owned;

  /// The share of each product the family has, 0 to 1, by key: 1 for the
  /// ones in [owned], less for a product it has only part of.
  final Map<String, double> ownedShare;

  /// The share of [key] still to buy.
  double buyShare(String key) => 1 - (ownedShare[key] ?? 0);

  /// What they would have cost: the spend they save, not the budget.
  final double ownedAmount;

  /// The priced shopping list, less what the family has.
  final double purchase;

  PartCost? of(String part) => parts.where((p) => p.part == part).firstOrNull;

  /// What a part's rows still cost to buy.
  double toBuy(PartCost p) =>
      p.rows.fold(0.0, (s, r) => s + r.amount * buyShare(r.key));

  /// What the part comes to: its budget and its labour.
  double amount(PartCost p) => p.budget;

  /// Rows of a part still without a price.
  int awaiting(PartCost p) =>
      p.rows.where((r) => !owned.contains(r.key) && r.awaitingQuote).length;
}

/// Splits the house's estimate and shopping list by part.
CostBreakdown costBreakdown(HouseDocument doc, DerivedHouse derived,
    {Currency currency = Currency.kzt,
    PriceBook? book,
    CostEstimate? estimate}) {
  final spec = doc.extras.cost;
  final cur = spec.currency ?? currency;
  final e = estimate ?? estimateCost(doc, derived, currency: cur, book: book);
  final attic = doc.roof.attic;
  final lines = <String, List<CostLine>>{};
  for (final l in e.lines) {
    (lines[partOfLine(l, attic: attic)] ??= []).add(l);
  }
  // The very prices the estimate went by, its quotes included.
  final priced = e.purchases;
  final rows = <String, List<WallMaterial>>{};
  for (final m in priced) {
    final l = m.line;
    var parts = l.parts;
    final sum = parts.values.fold(0.0, (s, v) => s + v);
    if (sum <= 0) parts = {stageParts[l.stage] ?? 'other': 1};
    final whole = sum <= 0 ? 1.0 : sum;
    for (final p in parts.entries) {
      if (p.value <= 0) continue;
      final f = p.value / whole;
      final list = rows[p.key] ??= [];
      // The same product from two lines of the list goes into one row when
      // it is bought by the same unit at the same price.
      final i = list.indexWhere((r) =>
          r.key == l.key &&
          r.unit == l.unit &&
          r.price == m.price &&
          r.priceUnit == m.unit);
      final row = WallMaterial(
          key: l.key,
          quantity: l.quantity * f,
          unit: l.unit,
          detail: l.detail,
          price: m.price,
          priceUnit: m.unit,
          priced: m.quantity * f,
          source: m.source);
      if (i < 0) {
        list.add(row);
      } else {
        final r = list[i];
        list[i] = WallMaterial(
            key: r.key,
            quantity: r.quantity + row.quantity,
            unit: r.unit,
            detail: r.detail == row.detail ? r.detail : '',
            price: r.price,
            priceUnit: r.priceUnit,
            priced: r.priced + row.priced,
            source: r.source);
      }
    }
  }
  final parts = <PartCost>[];
  for (final part in costParts) {
    final ls = lines[part] ?? const <CostLine>[];
    final rs = [...?rows[part]]..sort((a, b) => b.amount.compareTo(a.amount));
    if (ls.isEmpty && rs.isEmpty) continue;
    final prefer = _mainOf[part] ?? const <String>[];
    var main = -1;
    for (final k in prefer) {
      main = rs.indexWhere((r) => r.key == k);
      if (main >= 0) break;
    }
    if (main > 0) rs.insert(0, rs.removeAt(main));
    final materials = ls.fold(0.0, (s, l) => s + l.total);
    final labour = ls.fold(0.0, (s, l) => s + e.lineLabour(l));
    if (materials <= 0 && labour <= 0 && rs.every((r) => r.quantity <= 0)) {
      continue;
    }
    parts.add(PartCost(
        part: part,
        lines: List.unmodifiable(ls),
        materials: materials,
        labour: labour,
        rows: List.unmodifiable(rs)));
  }
  final used = {for (final m in priced) m.line.key};
  final owned = {
    for (final k in spec.owned)
      if (used.contains(k)) k
  };
  // A product the family has part of: that much of what the house needs.
  final need = <String, double>{};
  for (final m in priced) {
    need[m.line.key] = (need[m.line.key] ?? 0) + m.line.quantity;
  }
  final share = <String, double>{
    for (final k in owned) k: 1.0,
    for (final e in spec.ownedQty.entries)
      if (!owned.contains(e.key) && (need[e.key] ?? 0) > 0)
        e.key: math.min(1.0, e.value / 100 / need[e.key]!)
  };
  for (final e in share.entries) {
    if (e.value >= 1) owned.add(e.key);
  }
  var ownedAmount = 0.0;
  var purchase = 0.0;
  for (final m in priced) {
    final f = share[m.line.key] ?? 0;
    ownedAmount += m.total * f;
    purchase += m.total * (1 - f);
  }
  final stages = <String, List<WallMaterial>>{};
  for (final m in priced) {
    final l = m.line;
    final list = stages[l.stage] ??= [];
    final i = list.indexWhere((r) =>
        r.key == l.key &&
        r.unit == l.unit &&
        r.price == m.price &&
        r.priceUnit == m.unit);
    if (i < 0) {
      list.add(WallMaterial(
          key: l.key,
          quantity: l.quantity,
          unit: l.unit,
          detail: l.detail,
          price: m.price,
          priceUnit: m.unit,
          priced: m.quantity,
          source: m.source));
    } else {
      final r = list[i];
      list[i] = WallMaterial(
          key: r.key,
          quantity: r.quantity + l.quantity,
          unit: r.unit,
          detail: r.detail == l.detail ? r.detail : '',
          price: r.price,
          priceUnit: r.priceUnit,
          priced: r.priced + m.quantity,
          source: r.source);
    }
  }
  for (final list in stages.values) {
    list.sort((a, b) => b.amount.compareTo(a.amount));
  }
  return CostBreakdown(
      estimate: e,
      stages: Map.unmodifiable(stages),
      parts: List.unmodifiable(parts),
      owned: owned,
      ownedShare: Map.unmodifiable(share),
      ownedAmount: math.max(0.0, ownedAmount),
      purchase: purchase);
}

/// The part of a change that is the contingency moving with the rest.
const contingencyChange = 'contingency';

/// What a change did to one part of the house.
class CostChange {
  const CostChange(this.part, this.delta);

  /// A key of [costParts], or [contingencyChange].
  final String part;
  final double delta;
}

/// What turned [before] into [after], part by part, the biggest first:
/// each part's budget and the contingency on top, so that the lines add
/// up to what the total moved by. Empty when the two are not in the same
/// money, or nothing moved.
List<CostChange> costChanges(CostBreakdown before, CostBreakdown after) {
  if (before.estimate.currency != after.estimate.currency) return const [];
  final out = <CostChange>[];
  final seen = <String>{};
  for (final p in [...after.parts, ...before.parts]) {
    if (!seen.add(p.part)) continue;
    final d =
        (after.of(p.part)?.budget ?? 0) - (before.of(p.part)?.budget ?? 0);
    if (d.abs() >= 0.5) out.add(CostChange(p.part, d));
  }
  final reserve = after.estimate.contingency - before.estimate.contingency;
  if (reserve.abs() >= 0.5) out.add(CostChange(contingencyChange, reserve));
  // Whatever of the total the parts do not hold moves with the reserve
  // line, so that the list never says less than the total did.
  final total = after.estimate.total - before.estimate.total;
  final rest = total - out.fold(0.0, (s, c) => s + c.delta);
  if (rest.abs() >= 0.5) {
    final i = out.indexWhere((c) => c.part == contingencyChange);
    if (i < 0) {
      out.add(CostChange(contingencyChange, rest));
    } else {
      out[i] = CostChange(contingencyChange, out[i].delta + rest);
    }
  }
  return out..sort((a, b) => b.delta.abs().compareTo(a.delta.abs()));
}
