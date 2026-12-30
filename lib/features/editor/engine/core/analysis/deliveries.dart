import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';

/// Lorries for what is not already brought by its supplier: what is
/// bought, by weight and by volume, in the kinds of lorry it travels in. A
/// count of trips is the least that can carry it; what each trip carries
/// is there to read. Pure Dart.

/// The lorry goods travel in: a tipper for loose stone and sand, a flatbed
/// for blocks and bags on pallets, a long one for bar, timber and sheets,
/// and a van for the rest.
enum Lorry { tipper, flatbed, long, van }

/// What each carries, tonnes and m³.
const lorryLoad = {
  Lorry.tipper: (15.0, 10.0),
  Lorry.flatbed: (10.0, 30.0),
  Lorry.long: (10.0, 30.0),
  Lorry.van: (3.0, 16.0),
};

/// The least trips for [tonnes] and [m3] that may be split freely.
int leastTrips(double tonnes, double m3, double maxTonnes, double maxM3) {
  if (tonnes <= 0 && m3 <= 0) return 0;
  return math.max(1,
      math.max((tonnes / maxTonnes - 1e-9).ceil(), (m3 / maxM3 - 1e-9).ceil()));
}

/// Lorry, kilograms and m³ of a unit of each product. Bulk weights are
/// rounded reference figures for planning trips, not for buying by weight.
const _freight = <String, (Lorry, double, double)>{
  'sand': (Lorry.tipper, 1500, 1),
  'gravel': (Lorry.tipper, 1600, 1),
  'crushedStone': (Lorry.tipper, 1400, 1),
  'cement': (Lorry.flatbed, 1, 1 / 1300),
  'glue': (Lorry.flatbed, 1, 1 / 1300),
  'adhesive': (Lorry.flatbed, 1, 1 / 1300),
  'render': (Lorry.flatbed, 1, 1 / 1300),
  'plaster': (Lorry.flatbed, 1, 1 / 1000),
  'putty': (Lorry.flatbed, 1, 1 / 1000),
  'screed': (Lorry.flatbed, 1, 1 / 1400),
  'tileGlue': (Lorry.flatbed, 1, 1 / 1300),
  'groutMix': (Lorry.flatbed, 1, 1 / 1300),
  'tile': (Lorry.flatbed, 18, 0.01),
  'clayTile': (Lorry.flatbed, 3.6, 0.006),
  'facadeStone': (Lorry.flatbed, 30, 0.03),
  'facadeTile': (Lorry.flatbed, 18, 0.015),
  'shingle': (Lorry.flatbed, 9, 0.006),
  'formBoard': (Lorry.long, 12, 0.021),
  'timber': (Lorry.long, 550, 1.2),
  'roofSheet': (Lorry.long, 5, 0.01),
  'profiledSheet': (Lorry.long, 5, 0.01),
  'seamSheet': (Lorry.long, 5, 0.01),
  'osb': (Lorry.long, 6, 0.01),
  'gypsumBoard': (Lorry.long, 9, 0.0125),
  'woodCladding': (Lorry.long, 12, 0.025),
  'siding': (Lorry.long, 4, 0.01),
  'insulation': (Lorry.van, 4, 0.1),
  'xps': (Lorry.van, 2, 0.05),
  'wool': (Lorry.van, 40, 1),
  'laminate': (Lorry.van, 8, 0.009),
  'bitumenRoll': (Lorry.van, 4, 0.005),
  'roofRoll': (Lorry.van, 4, 0.005),
  'radiator': (Lorry.van, 12, 0.08),
  'boiler': (Lorry.van, 60, 0.4),
  'sanitary': (Lorry.van, 25, 0.25),
};

class LorryLoad {
  const LorryLoad(this.lorry, this.keys, this.tonnes, this.m3);
  final Lorry lorry;

  /// Products it carries, heaviest first.
  final List<String> keys;
  final double tonnes;
  final double m3;
  int get trips =>
      leastTrips(tonnes, m3, lorryLoad[lorry]!.$1, lorryLoad[lorry]!.$2);
}

/// Loads for [list], without what [brought] already covers; of a line in
/// [share] only that much, 0 to 1. Ready-mixed
/// concrete comes in its own mixer, windows and doors with their maker.
List<LorryLoad> deliveries(List<MaterialLine> list, Set<String> brought,
    {Map<MaterialLine, double> share = const {}}) {
  final kg = <Lorry, Map<String, double>>{};
  final volume = <Lorry, double>{};
  for (final l in list) {
    if (brought.contains(l.key)) continue;
    final (lorry, w, v) = switch (l.key) {
      'rebar' => (
          Lorry.long,
          (l.weight ?? 0) / math.max(1e-9, l.quantity),
          0.0
        ),
      'brick' || 'fireBrick' => (Lorry.flatbed, 3.6, 0.002),
      'blockAerated' => (
          Lorry.flatbed,
          600 * l.priceFactor,
          l.priceFactor * 1.05
        ),
      'blockCinder' => (Lorry.flatbed, 17.0, 0.0146),
      _ when masonryUnitOf.containsKey(l.key) => _blocks(l),
      _ => _freight[l.key] ?? (Lorry.van, -1.0, 0.0),
    };
    if (w < 0) continue;
    final m = kg[lorry] ??= {};
    final quantity = l.quantity * (share[l] ?? 1);
    m[l.key] = (m[l.key] ?? 0) + w * quantity;
    volume[lorry] = (volume[lorry] ?? 0) + v * quantity;
  }
  return [
    for (final lorry in Lorry.values)
      if (kg[lorry] case final m?)
        LorryLoad(
            lorry,
            m.keys.toList()..sort((a, b) => m[b]!.compareTo(m[a]!)),
            m.values.fold(0.0, (s, v) => s + v) / 1000,
            volume[lorry]!)
  ];
}

/// A block by its size and the usual weight of its kind.
(Lorry, double, double) _blocks(MaterialLine l) {
  final size = [
    for (final m in RegExp(r'\d+').allMatches(l.detail).take(3))
      int.parse(m.group(0)!)
  ];
  final m3 = size.length < 3 ? 0.0 : size.fold(1.0, (s, v) => s * v) / 1e9;
  return (Lorry.flatbed, m3 * masonryUnitOf[l.key]!.kind.density, m3 * 1.05);
}
