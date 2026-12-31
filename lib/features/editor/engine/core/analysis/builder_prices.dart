import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// What a builder's prices stand for, as they said on the link's page
/// (yusal-api's `share.Covers`).
enum BuilderCovers { labour, all, materials }

/// How a builder's [prices] go into the estimate [e] of a house priced by
/// [spec]: the arguments of each `SetCost`, and how many of the prices they
/// use. A price the house has no line for is left out.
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

  // The screed is a line of its own only while the floor over it has no
  // price of its own (see `estimateCost`): it goes along with the floor.
  const floors = ['finishArea', 'finishTileArea'];
  final screed = lineOf('floorScreed');
  final theirScreed = asked.remove('floorScreed');
  if (screed != null && floors.any(asked.containsKey)) {
    if (theirScreed != null) used++;
    final add = theirScreed ??
        (covers == BuilderCovers.labour
            ? 0
            : (screed.total / screed.quantity).round());
    for (final key in floors) {
      if (asked[key] case final price?) asked[key] = price + add;
    }
    // Tiles nobody priced would take the price of the other floors.
    final tiles = lineOf('finishTileArea');
    if (covers != BuilderCovers.labour &&
        tiles != null &&
        asked['finishTileArea'] == null &&
        !spec.prices.containsKey('finishTileArea')) {
      steps.add({
        'priceKey': 'finishTileArea',
        'price': (tiles.total / tiles.quantity).round() + add,
        'includesLabour': false
      });
    }
  }

  for (final MapEntry(:key, value: price) in asked.entries) {
    if (covers != BuilderCovers.labour || serviceLines.contains(key)) {
      steps.add({
        'priceKey': key,
        'price': price,
        'includesLabour': covers == BuilderCovers.all
      });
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
