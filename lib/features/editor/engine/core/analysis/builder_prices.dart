import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// What a builder's prices stand for, as they said on the link's page
/// (yusal-api's `share.Covers`).
enum BuilderCovers { labour, all, materials }

/// Lines whose price takes in another line: a floor has its screed in it,
/// concrete with the work its pumping. While they have one, the estimate has
/// no line for the other.
const _folding = ['finishArea', 'finishTileArea', 'concrete'];

/// [doc] without the prices that hide a line: what a builder's prices are
/// measured against, so that an offer taken after another, or twice, comes
/// to the same.
HouseDocument withoutFoldedPrices(HouseDocument doc) {
  final cost = doc.extras.cost;
  return withExtras(
      doc,
      doc.extras.copyWith(
          cost: cost.copyWith(prices: {
        for (final p in cost.prices.entries)
          if (!_folding.contains(p.key)) p.key: p.value
      }, installedPrices: [
        for (final k in cost.installedPrices)
          if (!_folding.contains(k)) k
      ])));
}

/// How a builder's [prices] go into a house priced by [spec], whose estimate
/// without its folded prices (`withoutFoldedPrices`) is [e]: the arguments of each `SetCost`, and how many of the prices they
/// use. A price the house has no line for, or that would change nothing, is
/// left out.
///
/// - materials: the price of what is bought; our rate for the work stays.
/// - all: a price with the work in it, so no labour of ours is added.
/// - labour: our rate for the work gives way to theirs, what is bought
///   stays. A line that is only a service (digging, a lorry) has no
///   materials: its price is the builder's.
({List<Map<String, dynamic>> steps, int used}) builderPriceSteps(CostEstimate e,
    CostSpec spec, BuilderCovers covers, Map<String, int> prices) {
  CostLine? lineOf(String key) =>
      e.lines.where((l) => l.key == key && !l.custom).firstOrNull;
  final asked = {
    for (final p in prices.entries)
      if (p.value > 0 && lineOf(p.key) != null) p.key: p.value
  };
  final steps = <Map<String, dynamic>>[];
  var used = 0;

  void put(String key, int price, {required bool withWork}) =>
      steps.add({'priceKey': key, 'price': price, 'includesLabour': withWork});

  // The screed is a line of its own only while the floor over it has no
  // price of its own (see `estimateCost`): it goes along with the floor.
  const floors = ['finishArea', 'finishTileArea'];
  final screed = lineOf('floorScreed');
  final theirScreed = asked.remove('floorScreed');
  final tiles = lineOf('finishTileArea');
  if (floors.any(asked.containsKey)) {
    if (theirScreed != null) used++;
    final add = theirScreed ??
        (covers == BuilderCovers.labour || screed == null
            ? 0
            : (screed.total / screed.quantity).round());
    // Tiles nobody priced now would take the price of the other floors.
    if (tiles != null && asked['finishTileArea'] == null) {
      if (covers == BuilderCovers.labour) {
        if (!spec.labourPrices.containsKey('finishTileArea')) {
          steps.add(
              {'labourKey': 'finishTileArea', 'labourPrice': tiles.labourRate});
        }
      } else if (!spec.prices.containsKey('finishTileArea')) {
        put(
            'finishTileArea',
            spec.prices['finishArea'] ??
                (tiles.total / tiles.quantity).round() + add,
            withWork: spec.installedPrices.contains('finishArea'));
      }
    }
    for (final key in floors) {
      if (asked[key] case final price?) asked[key] = price + add;
    }
  } else if (theirScreed != null &&
      covers != BuilderCovers.labour &&
      !floors.any(spec.prices.containsKey)) {
    put('floorScreed', theirScreed, withWork: false);
    used++;
  }
  // Concrete with the work in it has its pumping too.
  if (covers == BuilderCovers.all && asked['concrete'] != null) {
    if (asked.remove('concrete_pump') case final pump?) {
      asked['concrete'] = asked['concrete']! + pump;
      used++;
    }
  }

  for (final MapEntry(:key, value: price) in asked.entries) {
    if (covers != BuilderCovers.labour || serviceLines.contains(key)) {
      // Walls of several kinds have no one price of a cubic metre.
      if (key.startsWith('masonry') && spec.details.walls.isNotEmpty) continue;
      put(key, price, withWork: covers == BuilderCovers.all);
    } else if (e.selfBuild.contains(lineOf(key)!.stage)) {
      // The family does this work itself.
      continue;
    } else if (spec.installedPrices.contains(key)) {
      // An all-in price taken before is not a price of materials.
      steps
        ..add({'priceKey': key, 'price': null})
        ..add({'labourKey': key, 'labourPrice': price});
    } else if (!lineOf(key)!.service) {
      steps.add({'labourKey': key, 'labourPrice': price});
    } else {
      // The supplier's quote has the work in it already.
      continue;
    }
    used++;
  }
  return (steps: steps, used: used);
}
