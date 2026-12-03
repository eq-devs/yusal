import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';

/// The shopping list of a house: the quantities of the model turned into
/// what is bought, by a recipe for each part (a cubic metre of block wall
/// is so many blocks, so much glue and so much bar), with an allowance for
/// waste and rounded up to whole bags, bars and rolls. The recipes are
/// common rules of thumb; a builder's own figures come first. Pure Dart.

class MaterialLine {
  const MaterialLine(
      {required this.key,
      required this.stage,
      required this.quantity,
      required this.unit,
      this.waste = 0,
      this.detail = '',
      this.packs,
      this.pack = '',
      this.weight,
      this.estimated = false,
      this.priceFactor = 1,
      this.parts = const {}});

  /// What it is, a key of the material names; a line copied from the
  /// estimate keeps the estimate's key.
  final String key;
  final String stage;

  /// To buy, the waste allowance included, in [unit]: pcs, m, m2, m3, kg
  /// or l.
  final double quantity;
  final String unit;

  /// The allowance already in [quantity], percent.
  final int waste;

  /// Size or grade, the same in every language: Ø12, 600×200×300.
  final String detail;

  /// Whole packs to buy and what a pack is: bag, bar, roll, sheet, coil,
  /// can or piece.
  final int? packs;
  final String pack;

  /// Kilograms, for bar sold by weight.
  final double? weight;

  /// From a rule of thumb rather than measured from the model.
  final bool estimated;

  /// How much of the unit the product is priced by one of [unit] is: a
  /// kilogram of cement is 0.001 t, an aerated block so many m³, a window
  /// its area.
  final double priceFactor;

  /// The net quantity, before waste and whole packs, by the part of the
  /// house it goes into (one of [materialParts]): the bricks of the
  /// outside walls apart from those of the inner walls.
  final Map<String, double> parts;
}

/// The parts of the house a material can go into, from the ground up.
const materialParts = [
  'foundation',
  'outerWalls',
  'innerWalls',
  'floors',
  'roof',
  'attic',
  'openings',
  'balcony',
  'chimney',
  'finish',
  'mep',
];

/// The part a stage's materials go into unless said otherwise.
const stageParts = {
  'found': 'foundation',
  'walls': 'outerWalls',
  'roof': 'roof',
  'openings': 'openings',
  'finish': 'finish',
  'mep': 'mep',
};

/// Estimate lines of chimneys and stoves, among the services.
const chimneyLines = {'chimney', 'chimney_steel', 'stove', 'fireplace'};

/// Bars come 11.7 m long.
const barLength = 11.7;

/// Size of each masonry unit, mm; an aerated block is as thick as the
/// wall. How many go to a cubic metre is in material_prices.dart.
const _unitSize = {
  MasonryUnit.brick: '250×120×65',
  MasonryUnit.cinder: '390×190×188'
};
const _unitKey = {
  MasonryUnit.aerated: 'blockAerated',
  MasonryUnit.brick: 'brick',
  MasonryUnit.cinder: 'blockCinder'
};

class _Raw {
  _Raw(this.unit, this.waste, this.packSize, this.pack, this.weightPer,
      this.estimated, this.priceFactor);
  final String unit;
  final int waste;
  final double? packSize;
  final String pack;
  final double? weightPer;
  final double priceFactor;
  bool estimated;
  double net = 0;
  final parts = <String, double>{};
}

/// [estimate] is the estimate of the same document when the caller has it.
List<MaterialLine> materialList(HouseDocument doc, DerivedHouse derived,
    {CostEstimate? estimate}) {
  final x = doc.extras;
  final f = x.foundation;
  final spec = x.cost;
  final raw = <(String, String, String), _Raw>{};
  void add(String key, String stage, double net, String unit,
      {int waste = 0,
      String detail = '',
      double? packSize,
      String pack = '',
      double? weightPer,
      bool estimated = false,
      double priceFactor = 1,
      String? part}) {
    if (net <= 0) return;
    final r = raw.putIfAbsent(
        (stage, key, detail),
        () => _Raw(
            unit, waste, packSize, pack, weightPer, estimated, priceFactor));
    r
      ..net += net
      ..estimated = r.estimated && estimated;
    final into = part ?? stageParts[stage] ?? stage;
    r.parts[into] = (r.parts[into] ?? 0) + net;
  }

  void bar(String stage, int dia, double mm,
          {bool estimated = false, String? part}) =>
      add('rebar', stage, mm / 1000, 'm',
          part: part,
          waste: 5,
          detail: 'Ø$dia',
          packSize: barLength,
          pack: 'bar',
          weightPer: barKgPerM(dia),
          estimated: estimated);
  void cement(String stage, double kg, {String? part}) =>
      add('cement', stage, kg, 'kg',
          packSize: 50, pack: 'bag', priceFactor: 0.001, part: part);
  // Bought ready-mixed, or mixed on site from cement, sand and stone.
  void concrete(String stage, double mm3,
      {String grade = '', String? part}) {
    final m3 = mm3 / 1e9 * 1.03;
    if (!spec.concreteOnSite) {
      add('concrete', stage, mm3 / 1e9, 'm3',
          waste: 3, detail: grade, part: part);
      return;
    }
    cement(stage, m3 * cementPerM3(grade), part: part);
    add('sand', stage, m3 * sandPerM3Concrete, 'm3', waste: 10, part: part);
    add('crushedStone', stage, m3 * stonePerM3Concrete, 'm3',
        waste: 10, part: part);
  }

  // Foundation.
  final fd = foundationTakeoff(doc, derived);
  concrete('found', fd.concrete, grade: f.concrete);
  bar('found', f.barDia, fd.mainBarLength);
  bar('found', f.partitionBarDia, fd.partitionBarLength);
  bar('found', f.stirrupDia, fd.stirrupLength);
  bar('found', f.partitionStirrupDia, fd.partitionStirrupLength);
  // A basement: walls and floor cast with the foundation's concrete,
  // 12 mm bars both ways in both faces.
  final bs = basementTakeoff(doc);
  if (bs != null) {
    concrete('found', bs.concrete, grade: f.concrete);
    bar('found', 12, bs.rebarKg / barKgPerM(12) * 1000);
  }
  add('gravel', 'found', (fd.cushion + (bs?.cushion ?? 0)) / 1e9, 'm3',
      waste: 15);
  add('formBoard', 'found', (fd.formwork + (bs?.formwork ?? 0)) / 1e6, 'm2');
  add('xps', 'found', (fd.xps + (bs?.xps ?? 0)) / 1e6, 'm2',
      waste: 5, packSize: 0.72, pack: 'sheet');
  add('bitumenRoll', 'found',
      (fd.waterproofing + (bs?.waterproofing ?? 0)) / 1e6, 'm2',
      waste: 10, packSize: 10, pack: 'roll');

  // Walls: the outside wall at its structural thickness, inner walls by
  // the thickness drawn.
  final wt = wallTakeoff(doc, derived);
  final st = structureTakeoff(doc, derived);
  final volumes = masonryVolumes(doc, wt, st);
  final outer = structuralThickness(doc);
  void masonry(MasonryUnit unit, double m3, double thickness, String part) {
    if (m3 <= 0) return;
    if (unit == MasonryUnit.aerated) {
      final t = thickness.round();
      final block = 0.6 * 0.2 * t / 1000;
      add(_unitKey[unit]!, 'walls', m3 / block, 'pcs',
          waste: 5, detail: '600×200×$t', priceFactor: block, part: part);
      add('glue', 'walls', m3 * gluePerM3Aerated, 'kg',
          packSize: 25, pack: 'bag', part: part);
      // Two bars in grooves every fourth course.
      bar('walls', 8, m3 * 1e9 / thickness / 1000 * grooveBarPerM2,
          part: part);
    } else {
      add(_unitKey[unit]!, 'walls', m3 * unitsPerM3[unit]!, 'pcs',
          waste: 5, detail: _unitSize[unit]!, part: part);
      final mortar = m3 * mortarPerM3[unit]!;
      cement('walls', mortar * cementPerM3Mortar, part: part);
      add('sand', 'walls', mortar * sandPerM3Mortar, 'm3',
          waste: 10, part: part);
    }
  }

  masonry(spec.outerUnit, volumes.exterior, outer, 'outerWalls');
  final inner = <int, double>{};
  for (var i = 0; i < doc.floors.length; i++) {
    final g = derived.floors[i];
    final h = doc.floors[i].height.toDouble();
    for (final wall in wallsOf(g.base, f)) {
      if (wall.role != WallRole.bearing && wall.role != WallRole.partition) {
        continue;
      }
      final openings = g.openings
          .where((p) => p.status == 'ok' && p.host?.ref == wall.segment.ref)
          .fold(
              0.0, (s, p) => s + p.opening.width * p.opening.height.toDouble());
      final along = wall.segment.end.pos - wall.segment.start.pos.toDouble();
      final t = wall.thickness.round();
      inner[t] = (inner[t] ?? 0) + (along * h - openings) * wall.thickness;
    }
  }
  final innerSum = inner.values.fold(0.0, (s, v) => s + v) / 1e9;
  var innerFace = 0.0;
  for (final e in inner.entries) {
    // The belts come out of each thickness in proportion.
    masonry(
        spec.innerUnit,
        innerSum <= 0 ? 0 : e.value / 1e9 * volumes.interior / innerSum,
        e.key.toDouble(),
        'innerWalls');
    innerFace += e.value / e.key / 1e6;
  }

  // Belts and lintels: four bars and a stirrup every 250 mm.
  concrete('walls', st.beltVolume + st.lintelVolume);
  bar('walls', 12, (st.beltLength * 1.08 + st.lintelLength) * 4);
  final beltWidth = st.beltLength <= 0
      ? outer
      : st.beltVolume / st.beltLength / ringBeamHeight;
  bar(
      'walls',
      6,
      ((st.beltLength + st.lintelLength) / 250).ceil() *
          (2 * (beltWidth - 80 + ringBeamHeight - 80) + 150));

  // Slabs between floors and under a flat roof: concrete, an allowance
  // of bar and the deck to pour on.
  final slab = doc.defaults.slabThickness.toDouble();
  final top = derived.floors.last.base;
  var upper = 0.0;
  for (var i = 1; i < derived.floors.length; i++) {
    upper += footprintArea(derived.floors[i].base);
  }
  void slabOf(String stage, double mm2, {String? part}) {
    if (mm2 <= 0) return;
    concrete(stage, mm2 * slab, part: part);
    bar(stage, 12, mm2 * slab / 1e9 * slabBarPerM3 / barKgPerM(12) * 1000,
        estimated: true, part: part);
    add('formBoard', stage, mm2 / 1e6, 'm2', part: part);
  }

  // Balconies: a slab cast with the floor, a railing round the open sides.
  // Canopies: a timber frame on two 100 × 100 posts under profiled sheet.
  final bt = balconyTakeoff(doc);
  slabOf('walls', upper, part: 'floors');
  slabOf('walls', bt.slab, part: 'balcony');
  add('railing', 'finish', bt.railing / 1000, 'm', part: 'balcony');
  if (bt.canopy > 0) {
    add('profiledSheet', 'roof', bt.canopy / 1e6, 'm2',
        waste: 10, part: 'balcony');
    add('timber', 'roof', bt.canopy / 1e6 * 0.02 + bt.posts * 0.1 * 0.1 * 2.8,
        'm3',
        waste: 10, part: 'balcony');
    add('screw', 'roof', bt.canopy / 1e6 * 8, 'pcs',
        packSize: 250, pack: 'pack', part: 'balcony');
  }
  // Chimneys: a brick stack laid in cement mortar, or a sandwich pipe
  // with a cap; brick stoves and fireplaces with fire brick and their kit.
  final ch = chimneyTakeoff(doc);
  if (ch.brick > 0) {
    final m = ch.brick / 1000;
    add('brick', 'mep', m * chimneyBricksPerM, 'pcs',
        waste: 5, detail: '250×120×65', part: 'chimney');
    final mortar = m * chimneyMortarPerM;
    cement('mep', mortar * cementPerM3Mortar, part: 'chimney');
    add('sand', 'mep', mortar * sandPerM3Mortar, 'm3',
        waste: 10, part: 'chimney');
  }
  add('sandwichPipe', 'mep', ch.steel / 1000, 'm',
      waste: 5, part: 'chimney');
  add('chimneyCap', 'mep', ch.count.toDouble(), 'pcs', part: 'chimney');
  for (final stove in const [StoveKind.stove, StoveKind.fireplace]) {
    final n = stove == StoveKind.stove ? ch.stoves : ch.fireplaces;
    if (n == 0) continue;
    add('brick', 'mep', n * stoveBricks[stove]!.toDouble(), 'pcs',
        waste: 5, detail: '250×120×65', part: 'chimney');
    add('fireBrick', 'mep', n * stoveFireBricks[stove]!.toDouble(), 'pcs',
        waste: 5, part: 'chimney');
    add('stoveKit', 'mep', n.toDouble(), 'pcs', part: 'chimney');
  }

  // The outside face: insulation when the build-up has it, then render.
  final net = math.max(0.0, wt.exteriorGross - wt.exteriorOpenings) / 1e6;
  final wallIns = x.wallLayers
      .where((l) => l.material == LayerMaterial.ins)
      .fold(0, (s, l) => s + l.thickness);
  if (wallIns > 0) {
    add('insulation', 'walls', net, 'm2', waste: 5, detail: '$wallIns mm');
    add('adhesive', 'walls', net * 6, 'kg', packSize: 25, pack: 'bag');
    add('dowel', 'walls', net * 6, 'pcs');
    add('mesh', 'walls', net, 'm2', waste: 10, packSize: 50, pack: 'roll');
  }
  // The finish over it, as chosen for the look of the house.
  switch (x.exterior.facade) {
    case FacadeFinish.render:
      add('render', 'walls', net * 3.5, 'kg', packSize: 25, pack: 'bag');
      add('facadePaint', 'walls', net * 0.3, 'l', packSize: 10, pack: 'can');
    case FacadeFinish.brickTile:
      add('facadeTile', 'walls', net, 'm2', waste: 10, detail: '240×71');
      add('tileGlue', 'walls', net * 5, 'kg', packSize: 25, pack: 'bag');
      add('groutMix', 'walls', net * 3, 'kg', packSize: 25, pack: 'bag');
    case FacadeFinish.stone:
      add('facadeStone', 'walls', net, 'm2', waste: 10);
      add('tileGlue', 'walls', net * 6, 'kg', packSize: 25, pack: 'bag');
    case FacadeFinish.wood:
      add('woodCladding', 'walls', net, 'm2', waste: 10);
      add('timber', 'walls', net * 2 * 0.025 * 0.05, 'm3',
          waste: 10, detail: '25×50');
      add('woodStain', 'walls', net * 0.25, 'l', packSize: 3, pack: 'can');
    case FacadeFinish.siding:
      add('siding', 'walls', net, 'm2', waste: 10);
      add('subframe', 'walls', net * 2.5, 'm', packSize: 3, pack: 'piece');
  }

  // Roof.
  final topArea = footprintArea(top) / 1e6;
  final outerTop = wallsOf(top, f)
      .where((wall) => wall.role == WallRole.exterior)
      .fold(0.0, (s, wall) => s + wall.rect.area / 1e6);
  final innerTop = math.max(0.0, topArea - outerTop);
  final roofIns = x.roofLayers
      .where((l) => l.material == LayerMaterial.ins)
      .fold(0, (s, l) => s + l.thickness);
  final rt = roofTakeoff(doc);
  if (rt == null) {
    slabOf('roof', topArea * 1e6);
    add('roofRoll', 'roof', innerTop * 2, 'm2',
        waste: 15, packSize: 10, pack: 'roll');
    if (roofIns > 0) {
      add('insulation', 'roof', innerTop, 'm2',
          waste: 5, detail: '$roofIns mm');
    }
  } else {
    add('timber', 'roof', rt.rafterLength * 0.05 * 0.15, 'm3',
        waste: 10, detail: '50×150');
    add('timber', 'roof', rt.battenLength * 0.025 * 0.1, 'm3',
        waste: 10, detail: '25×100');
    add('timber', 'roof', rt.eaves * 0.15 * 0.15, 'm3',
        waste: 5, detail: '150×150');
    add('roofMembrane', 'roof', rt.area, 'm2',
        waste: 10, packSize: 75, pack: 'roll');
    switch (x.exterior.roof) {
      case RoofCovering.metalTile:
        add('roofSheet', 'roof', rt.area, 'm2', waste: 10);
      case RoofCovering.profiled:
        add('profiledSheet', 'roof', rt.area, 'm2', waste: 8);
      case RoofCovering.shingle:
        // On a solid deck of OSB with an underlay.
        add('osb', 'roof', rt.area, 'm2',
            waste: 8, packSize: 3.125, pack: 'sheet', detail: '9 mm');
        add('shingle', 'roof', rt.area, 'm2',
            waste: 10, packSize: 3, pack: 'pack');
        add('roofNails', 'roof', rt.area * 0.08, 'kg');
      case RoofCovering.clayTile:
        add('clayTile', 'roof', rt.area * 12, 'pcs', waste: 5);
      case RoofCovering.seam:
        add('seamSheet', 'roof', rt.area, 'm2', waste: 8);
        add('seamClip', 'roof', rt.area * 4, 'pcs');
    }
    add('ridgeCap', 'roof', rt.ridge + rt.hips, 'm',
        waste: 5, packSize: 2, pack: 'piece');
    add('gutter', 'roof', rt.eaves, 'm', packSize: 3, pack: 'piece');
    add('downpipe', 'roof', 4 * wt.height / 1000, 'm',
        packSize: 3, pack: 'piece');
    if (x.exterior.roof == RoofCovering.metalTile ||
        x.exterior.roof == RoofCovering.profiled) {
      add('screw', 'roof', rt.area * 8, 'pcs', packSize: 250, pack: 'pack');
    }
    // A lived-in attic is insulated along the slopes, behind a vapour
    // barrier and plasterboard; a cold one on the ceiling.
    final insulated = doc.roof.attic
        ? innerTop / math.cos(doc.roof.pitchDeg! * math.pi / 180)
        : innerTop;
    final attic = doc.roof.attic ? 'attic' : null;
    add('wool', 'roof', insulated * (roofIns > 0 ? roofIns : 200) / 1000, 'm3',
        waste: 5, part: attic);
    if (attic != null) {
      add('vaporBarrier', 'roof', insulated, 'm2',
          waste: 10, packSize: 75, pack: 'roll', part: attic);
      add('gypsumBoard', 'roof', insulated, 'm2',
          waste: 10,
          packSize: 3,
          pack: 'sheet',
          detail: '12.5 mm',
          part: attic);
      add('drywallProfile', 'roof', insulated * 3, 'm',
          packSize: 3, pack: 'piece', part: attic);
    }
  }

  // Windows and doors, one line per size.
  var around = 0.0;
  for (final g in derived.floors) {
    for (final p in g.openings) {
      if (p.status != 'ok') continue;
      final o = p.opening;
      add(
          o.kind != OpeningKind.door
              ? 'window'
              : p.host?.kind == 'exterior'
                  ? 'doorEntry'
                  : 'doorInt',
          'openings',
          1,
          'pcs',
          detail: '${o.width}×${o.height}',
          priceFactor:
              o.kind != OpeningKind.door ? o.width * o.height / 1e6 : 1);
      around += 2 * (o.width + o.height) / 1000;
    }
  }
  add('foam', 'openings', (around / 10).ceilToDouble(), 'pcs', estimated: true);

  // Services are counted in the estimate; wire and pipe get a tenth more.
  final e = estimate ?? estimateCost(doc, derived);
  for (final l in e.lines.where((l) => l.stage == 'mep')) {
    final run = l.unit == 'm';
    add(l.key, 'mep', l.quantity, l.unit,
        waste: run ? 10 : 0,
        packSize: l.key == 'cable' ? 100 : null,
        pack: l.key == 'cable' ? 'coil' : '',
        estimated: l.estimated,
        part: chimneyLines.contains(l.key) ? 'chimney' : 'mep');
  }

  // Inside: plaster and paint on the walls, screed and a floor covering.
  var clear = 0.0;
  var wet = 0.0;
  for (var i = 0; i < doc.floors.length; i++) {
    final g = derived.floors[i].base;
    for (final r in doc.floors[i].rooms) {
      final area = (g.roomsById[r.id]?.clearArea ?? 0) / 1e6;
      clear += area;
      if (usesTileFinish(r.type)) {
        wet += area;
      }
    }
  }
  int layer(List<Layer> layers, LayerMaterial m, int usual) => layers
      .lastWhere((l) => l.material == m, orElse: () => Layer('', '', usual, m))
      .thickness;
  final faces = net + 2 * innerFace;
  if (clear > 0) {
    add('plaster', 'finish',
        faces * layer(x.wallLayers, LayerMaterial.plaster, 15) * 0.85, 'kg',
        packSize: 30, pack: 'bag');
    add('putty', 'finish', faces * 1.2, 'kg', packSize: 20, pack: 'bag');
    add('paint', 'finish', (faces + clear) * 0.3, 'l',
        packSize: 10, pack: 'can');
    add('screed', 'finish',
        clear * layer(x.floorLayers, LayerMaterial.plaster, 50) * 2, 'kg',
        packSize: 40, pack: 'bag');
    add('tile', 'finish', wet, 'm2', waste: 10);
    add('tileGlue', 'finish', wet * 5, 'kg', packSize: 25, pack: 'bag');
    add('laminate', 'finish', clear - wet, 'm2', waste: 7);
  }

  final out = <MaterialLine>[];
  final wire = <String, Map<String, double>>{};
  for (final entry in raw.entries) {
    final (stage, key, detail) = entry.key;
    final r = entry.value;
    final quantity = r.net * (1 + r.waste / 100);
    final packs =
        r.packSize == null ? null : (quantity / r.packSize! - 1e-9).ceil();
    // Whole bars are bought, so their weight is that of whole bars.
    final weight = r.weightPer == null
        ? null
        : (r.pack == 'bar' ? packs! * r.packSize! : quantity) * r.weightPer!;
    if (key == 'rebar') {
      // Tying wire goes where the bar goes.
      final w = wire.putIfAbsent(stage, () => {});
      for (final p in r.parts.entries) {
        w[p.key] = (w[p.key] ?? 0) + weight! * p.value / r.net;
      }
    }
    out.add(MaterialLine(
        key: key,
        stage: stage,
        quantity: r.unit == 'pcs' ? quantity.ceilToDouble() : quantity,
        unit: r.unit,
        waste: r.waste,
        detail: detail,
        packs: packs,
        pack: r.pack,
        weight: weight,
        estimated: r.estimated,
        priceFactor: r.priceFactor,
        parts: Map.unmodifiable(r.parts)));
  }
  // Tying wire: about ten kilograms to a tonne of bar.
  for (final w in wire.entries) {
    final kg = w.value.values.fold(0.0, (s, v) => s + v);
    out.add(MaterialLine(
        key: 'tieWire',
        stage: w.key,
        quantity: (kg * 0.01 * 10).ceil() / 10,
        unit: 'kg',
        estimated: true,
        parts: {for (final p in w.value.entries) p.key: p.value * 0.01}));
  }
  int order(MaterialLine l) => costStages.indexOf(l.stage);
  final index = {for (final (i, l) in out.indexed) l: i};
  out.sort((a, b) => order(a) != order(b)
      ? order(a).compareTo(order(b))
      : index[a]!.compareTo(index[b]!));
  return List.unmodifiable(out);
}
