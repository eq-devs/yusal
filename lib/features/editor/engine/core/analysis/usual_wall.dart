import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// What walls are usually laid from where the house is built, by what the
/// blocks cost there. Pure Dart.

/// The walls of a house nobody has said anything about.
const commonUnit = MasonryUnit.aerated;

/// How much cheaper than [commonUnit] the walls have to be, as a share of
/// what they cost: a city's list often rests on a handful of prices, and a
/// small difference between two of them says nothing.
const usualWallMargin = 0.1;

/// The shopping-list product and the lines of the estimate of each unit.
const _priced = {
  MasonryUnit.aerated: ('blockAerated', ['masonryExt', 'masonryInt']),
  MasonryUnit.brick: ('brick', ['masonry_brick']),
  MasonryUnit.cinder: ('blockCinder', ['masonry_cinder']),
};

class UsualWall {
  const UsualWall(this.unit, {this.extra = 0});
  final MasonryUnit unit;

  /// Insulation to add for the wall to stay as warm, mm.
  final int extra;
}

/// The price the estimate takes for [unit] is one of the region itself.
bool _local(PriceBook book, MasonryUnit unit) {
  final priced = _priced[unit];
  if (priced == null) return false;
  final (product, lines) = priced;
  return lines.every(
      (l) => (book.prices[l] ?? book.prices[product])?.regional ?? false);
}

/// What the walls of [doc] are laid from in the region of [book]; null when
/// it is not for the region to say: the person chose, gave a price or a
/// quote for blocks, or has begun to buy.
///
/// Only units the region has a price of its own for are compared, and only
/// when [commonUnit] is one of them: against an example or the country's
/// price the difference would be that of the lists, not of the walls. A
/// unit that wants an engineer's check is never the usual one, and one that
/// is colder carries the price of the insulation that makes up for it.
UsualWall? usualWall(HouseDocument doc, DerivedHouse derived, PriceBook? book) {
  final spec = doc.extras.cost;
  final keys = {
    for (final (product, lines) in _priced.values) ...[product, ...lines]
  };
  if (spec.unitsBy == UnitsBy.person ||
      spec.unitsBy == null &&
          (spec.outerUnit != commonUnit || spec.innerUnit != commonUnit) ||
      spec.prices.keys.any((k) => keys.contains(k.split('/').first)) ||
      spec.details.offers.any((o) => keys.contains(o.item)) ||
      spec.details.walls.isNotEmpty ||
      spec.details.events.isNotEmpty) {
    return null;
  }
  const common = UsualWall(commonUnit);
  if (book == null || !_local(book, commonUnit)) return common;

  HouseDocument laid(MasonryUnit u) =>
      withChoice(withChoice(doc, 'outerUnit', u), 'innerUnit', u);
  CostEstimate cost(HouseDocument d) =>
      estimateCost(d, derived, currency: book.currency, book: book);
  final base = laid(commonUnit);
  final now = cost(base);
  double sum(bool Function(CostLine l) of) =>
      now.lines.where(of).fold(0.0, (s, l) => s + l.total);
  final insulated = doc.extras.wallLayers
      .where((l) => l.material == LayerMaterial.ins)
      .fold(0, (s, l) => s + l.thickness);
  var best = common;
  var least = now.total -
      usualWallMargin *
          sum((l) => const {'masonryExt', 'masonryInt'}.contains(l.key));
  for (final u in MasonryUnit.values) {
    if (u == commonUnit || !_local(book, u)) continue;
    final cautions = choiceCautions(base, 'outerUnit', u);
    if (cautions.any((c) => c.risk != ChoiceRisk.colder)) continue;
    final extra = cautions.firstOrNull?.extra ?? 0;
    // Nothing says what insulation costs on a wall that has none.
    if (extra > 0 && insulated == 0) continue;
    final warm =
        extra == 0 ? 0.0 : sum((l) => l.key == 'wallIns') * extra / insulated;
    final total = cost(laid(u)).total + warm;
    if (total < least) {
      least = total;
      best = UsualWall(u, extra: extra);
    }
  }
  return best;
}
