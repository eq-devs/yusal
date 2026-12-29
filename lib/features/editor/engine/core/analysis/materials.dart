import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_scope.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_analysis.dart';
import 'package:yusal/features/editor/engine/core/analysis/block_layout.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/purchase.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_faces.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_sheets.dart';
import 'package:yusal/features/editor/engine/core/analysis/roof_timber.dart';
import 'package:yusal/features/editor/engine/core/analysis/services.dart';
import 'package:yusal/features/editor/engine/core/analysis/surface_layout.dart';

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
      this.packSize,
      this.parts = const {},
      this.lines = const {}});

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

  /// How much a whole pack holds, in [unit]; null when it is not packed.
  final double? packSize;

  /// The same net quantity by the line of the estimate it is part of, for
  /// the lines the list covers whole.
  final Map<String, double> lines;

  /// What tells this product and size from every other.
  String get id => detail.isEmpty ? key : '$key/$detail';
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
  final lines = <String, double>{};
}

/// The rolls turned up inside the parapet of a flat roof, m².
double parapetFlashing(HouseDocument doc, FloorBase top) {
  final round = top.edges
      .where((e) => e.kind == 'exterior')
      .fold(0.0, (s, e) => s + (e.end.pos - e.start.pos) / 1000);
  return math.max(0.0, round - 8 * doc.defaults.outerWallThickness / 1000) *
      0.3;
}

/// What a door is bought as: the way in, another door to the outside (a
/// boiler room, a terrace) or one between rooms.
String doorKey(HouseDocument doc, OpeningPlacement p) =>
    p.host?.kind != 'exterior'
        ? 'doorInt'
        : p.opening.id == doc.mainEntranceOpeningId
            ? 'doorEntry'
            : 'doorOuter';

List<MaterialLine> materialList(HouseDocument doc, DerivedHouse derived) {
  final x = doc.extras;
  final f = x.foundation;
  final spec = x.cost;
  final skipped = spec.details.skipped.toSet();
  final raw = <(String, String, String), _Raw>{};
  void add(String key, String stage, double net, String unit,
      {int waste = 0,
      String detail = '',
      double? packSize,
      String pack = '',
      double? weightPer,
      bool estimated = false,
      double priceFactor = 1,
      String? part,
      String? line}) {
    if (net <= 0 ||
        skipped.contains(line) ||
        !inScope(spec.details.scope, stage, line ?? key)) {
      return;
    }
    final r = raw.putIfAbsent(
        (stage, key, detail),
        () => _Raw(
            unit, waste, packSize, pack, weightPer, estimated, priceFactor));
    r
      ..net += net
      // One guess in it makes the whole a guess.
      ..estimated = r.estimated || estimated;
    if (line != null) r.lines[line] = (r.lines[line] ?? 0) + net;
    final into = part ?? stageParts[stage] ?? stage;
    r.parts[into] = (r.parts[into] ?? 0) + net;
  }

  void bar(String stage, int dia, double mm,
          {bool estimated = false, String? part, String? line}) =>
      add('rebar', stage, mm / 1000, 'm',
          part: part,
          line: line,
          waste: 5,
          detail: estimated && stage == 'found' ? 'Ø?' : 'Ø$dia',
          packSize: barLength,
          pack: 'bar',
          weightPer: barKgPerM(dia),
          estimated: estimated);
  void cement(String stage, double kg, {String? part, String? line}) =>
      add('cement', stage, kg, 'kg',
          packSize: 50,
          pack: 'bag',
          priceFactor: 0.001,
          part: part,
          line: line);
  // Bought ready-mixed, or mixed on site from cement, sand and stone.
  void concrete(String stage, double mm3,
      {String grade = '', String? part, String? line}) {
    final m3 = mm3 / 1e9 * 1.03;
    if (!spec.concreteOnSite) {
      add('concrete', stage, mm3 / 1e9, 'm3',
          waste: 3, detail: grade, part: part, line: line);
      return;
    }
    cement(stage, m3 * cementPerM3(grade), part: part, line: line);
    add('sand', stage, m3 * sandPerM3Concrete, 'm3',
        waste: 10, part: part, line: line);
    add('crushedStone', stage, m3 * stonePerM3Concrete, 'm3',
        waste: 10, part: part, line: line);
  }

  // Foundation.
  final fd = foundationTakeoff(doc, derived);
  concrete('found', fd.concrete, grade: f.concrete, line: 'concrete');
  bar('found', f.barDia, fd.mainBarLength, line: 'rebar');
  bar('found', f.partitionBarDia, fd.partitionBarLength, line: 'rebar');
  bar('found', f.stirrupDia, fd.stirrupLength, line: 'rebar');
  bar('found', f.partitionStirrupDia, fd.partitionStirrupLength, line: 'rebar');
  // A basement: walls and floor cast with the foundation's concrete,
  // 12 mm bars both ways in both faces.
  final bs = basementTakeoff(doc);
  if (bs != null) {
    concrete('found', bs.concrete, grade: f.concrete, line: 'concrete');
    bar('found', 12, bs.rebarKg / barKgPerM(12) * 1000,
        estimated: true, line: 'rebar');
  }
  add('gravel', 'found', (fd.cushion + (bs?.cushion ?? 0)) / 1e9, 'm3',
      waste: 15, line: 'cushion');
  final turns = spec.details.formUses;
  add('formBoard', 'found', (fd.formwork + (bs?.formwork ?? 0)) / 1e6 / turns,
      'm2',
      line: 'formwork');
  add('xps', 'found', (fd.xps + (bs?.xps ?? 0)) / 1e6, 'm2',
      waste: 5, packSize: 0.72, pack: 'sheet', line: 'xps');
  add('bitumenRoll', 'found',
      (fd.waterproofing + (bs?.waterproofing ?? 0)) / 1e6, 'm2',
      waste: 10, packSize: 10, pack: 'roll', line: 'dampproof');

  // Walls: the outside wall at its structural thickness, inner walls by
  // the thickness drawn.
  final wt = wallTakeoff(doc, derived);
  final st = structureTakeoff(doc, derived);
  final volumes = masonryVolumes(doc, wt, st);
  final outer = structuralThickness(doc);
  final neighbours = <int, List<WallInfo>>{};
  int mothers(LaidWall w) => layoutForWall(doc, derived, w,
          keepCourses: false,
          neighbours: neighbours.putIfAbsent(
              w.floor, () => wallsOf(derived.floors[w.floor].base, f)))
      .mothers;
  void masonry(MasonryUnit unit, double m3, double thickness, String part,
      int count, {double extra = 0, bool estimated = false}) {
    if (m3 <= 0) return;
    final line = part == 'outerWalls' ? 'masonryExt' : 'masonryInt';
    final b = spec.details.block(unit);
    final volume = blockVolume(b, thickness);
    final pieces = count + extra * piecesPerM3(unit, b, thickness);
    add(_unitKey[unit]!, 'walls', pieces, 'pcs',
        waste: b.spare,
        estimated: estimated || extra > 0,
        detail: blockSize(b, thickness),
        packSize: b.wholePallets ? b.pallet.toDouble() : null,
        pack: b.wholePallets ? 'pallet' : '',
        priceFactor: unit == MasonryUnit.aerated ? volume : 1,
        part: part,
        line: line);
    if (unit == MasonryUnit.aerated) {
      add('glue', 'walls', m3 * gluePerM3Aerated, 'kg',
          packSize: 25, pack: 'bag', part: part, line: line);
      // Two bars in grooves every fourth course.
      bar('walls', 8, m3 * 1e9 / thickness / 1000 * grooveBarPerM2,
          part: part, line: line);
    } else {
      final mortar = m3 * mortarIn(unit, b, thickness);
      cement('walls', mortar * cementPerM3Mortar, part: part, line: line);
      add('sand', 'walls', mortar * sandPerM3Mortar, 'm3',
          waste: 10, part: part, line: line);
    }
  }

  final outerCount = laidWallsOf(doc, derived, exterior: true)
      .fold(0, (n, w) => n + mothers(w));
  masonry(spec.outerUnit, volumes.exterior, outer, 'outerWalls', outerCount,
      extra: st.gableArea * outer / 1e9);
  final innerCount = <int, int>{};
  final inner = <int, double>{};
  for (final w in laidWallsOf(doc, derived, exterior: false)) {
    final t = w.wall.thickness.round();
    innerCount[t] = (innerCount[t] ?? 0) + mothers(w);
    inner[t] =
        (inner[t] ?? 0) + (w.length * w.height - w.openings) * w.wall.thickness;
  }
  final innerSum = inner.values.fold(0.0, (s, v) => s + v) / 1e9;
  var innerFace = 0.0;
  for (final e in inner.entries) {
    // The belts come out of each thickness in proportion.
    masonry(
        spec.innerUnit,
        innerSum <= 0 ? 0 : e.value / 1e9 * volumes.interior / innerSum,
        e.key.toDouble(),
        'innerWalls',
        innerCount[e.key]!,
        estimated: doc.roof.attic);
    innerFace += e.value / e.key / 1e6;
  }

  // Belts and lintels: four bars and a stirrup every 250 mm.
  final beltWidth = st.beltLength <= 0
      ? outer
      : st.beltVolume / st.beltLength / ringBeamHeight;
  for (final (line, volume, length, bars) in [
    ('ringBeam', st.beltVolume, st.beltLength, st.beltLength * 1.08),
    ('lintel', st.lintelVolume, st.lintelLength, st.lintelLength),
  ]) {
    concrete('walls', volume, line: line);
    bar('walls', 12, bars * 4, line: line);
    bar(
        'walls',
        6,
        (length / 250).ceil() *
            (2 * (beltWidth - 80 + ringBeamHeight - 80) + 150),
        line: line);
  }

  // A lintel is cast in boards: under it and on both sides.
  add('formBoard', 'walls',
      st.lintelLength * (beltWidth + 2 * lintelHeight) / 1e6 / turns, 'm2',
      estimated: true, line: 'lintel');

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
    final line = stage == 'roof' ? 'roofSlab' : 'floorSlab';
    concrete(stage, mm2 * slab, part: part, line: line);
    bar(stage, 12, mm2 * slab / 1e9 * slabBarPerM3 / barKgPerM(12) * 1000,
        estimated: true, part: part, line: line);
    add('formBoard', stage, mm2 / 1e6 / turns, 'm2', part: part, line: line);
  }

  // Balconies: a slab cast with the floor, a railing round the open sides.
  // Canopies: a timber frame on two 100 × 100 posts under profiled sheet.
  final bt = balconyTakeoff(doc);
  slabOf('walls', upper, part: 'floors');
  slabOf('walls', bt.slab, part: 'balcony');
  add('railing', 'finish', bt.railing / 1000, 'm',
      part: 'balcony', line: 'railing');
  if (bt.canopy > 0) {
    add('profiledSheet', 'roof', bt.canopy / 1e6, 'm2',
        waste: 10, part: 'balcony', line: 'canopy');
    add('timber', 'roof', bt.canopy / 1e6 * 0.02 + bt.posts * 0.1 * 0.1 * 2.8,
        'm3',
        waste: 10, part: 'balcony', line: 'canopy');
    add('screw', 'roof', bt.canopy / 1e6 * 8, 'pcs',
        packSize: 250, pack: 'pack', part: 'balcony', line: 'canopy');
  }
  // Chimneys: a brick stack laid in cement mortar, or a sandwich pipe
  // with a cap; brick stoves and fireplaces with fire brick and their kit.
  final ch = chimneyTakeoff(doc);
  if (ch.brick > 0) {
    final m = ch.brick / 1000;
    add('brick', 'mep', m * chimneyBricksPerM, 'pcs',
        waste: 5, detail: '250×120×65', part: 'chimney', line: 'chimney');
    final mortar = m * chimneyMortarPerM;
    cement('mep', mortar * cementPerM3Mortar, part: 'chimney', line: 'chimney');
    add('sand', 'mep', mortar * sandPerM3Mortar, 'm3',
        waste: 10, part: 'chimney', line: 'chimney');
  }
  add('sandwichPipe', 'mep', ch.steel / 1000, 'm',
      waste: 5, part: 'chimney', line: 'chimney_steel');
  add('chimneyCap', 'mep', ch.count.toDouble(), 'pcs',
      part: 'chimney', line: ch.steel > 0 ? 'chimney_steel' : 'chimney');
  for (final stove in const [StoveKind.stove, StoveKind.fireplace]) {
    final n = stove == StoveKind.stove ? ch.stoves : ch.fireplaces;
    if (n == 0) continue;
    add('brick', 'mep', n * stoveBricks[stove]!.toDouble(), 'pcs',
        waste: 5, detail: '250×120×65', part: 'chimney', line: stove.name);
    add('fireBrick', 'mep', n * stoveFireBricks[stove]!.toDouble(), 'pcs',
        waste: 5, part: 'chimney', line: stove.name);
    add('stoveKit', 'mep', n.toDouble(), 'pcs',
        part: 'chimney', line: stove.name);
  }

  // The outside face: insulation when the build-up has it, then render.
  final net = math.max(0.0, wt.exteriorGross - wt.exteriorOpenings) / 1e6;
  final wallIns = x.wallLayers
      .where((l) => l.material == LayerMaterial.ins)
      .fold(0, (s, l) => s + l.thickness);
  if (wallIns > 0) {
    add('insulation', 'walls', net, 'm2',
        waste: 5, detail: '$wallIns mm', line: 'wallIns');
    add('adhesive', 'walls', net * 6, 'kg',
        packSize: 25, pack: 'bag', line: 'wallIns');
    add('dowel', 'walls', net * 6, 'pcs', line: 'wallIns');
    add('mesh', 'walls', net, 'm2',
        waste: 10, packSize: 50, pack: 'roll', line: 'wallIns');
  }
  final face = facadeKey(x.exterior.facade);
  // The finish over it, as chosen for the look of the house.
  switch (x.exterior.facade) {
    case FacadeFinish.render:
      add('render', 'walls', net * 3.5, 'kg',
          packSize: 25, pack: 'bag', line: face);
      add('facadePaint', 'walls', net * 0.3, 'l',
          packSize: 10, pack: 'can', line: face);
    case FacadeFinish.brickTile:
      add('facadeTile', 'walls', net, 'm2',
          waste: 10, detail: '240×71', line: face);
      add('tileGlue', 'walls', net * 5, 'kg',
          packSize: 25, pack: 'bag', line: face);
      add('groutMix', 'walls', net * 3, 'kg',
          packSize: 25, pack: 'bag', line: face);
    case FacadeFinish.stone:
      add('facadeStone', 'walls', net, 'm2', waste: 10, line: face);
      add('tileGlue', 'walls', net * 6, 'kg',
          packSize: 25, pack: 'bag', line: face);
    case FacadeFinish.wood:
      add('woodCladding', 'walls', net, 'm2', waste: 10, line: face);
      add('timber', 'walls', net * 2 * 0.025 * 0.05, 'm3',
          waste: 10, detail: '25×50', line: face);
      add('woodStain', 'walls', net * 0.25, 'l',
          packSize: 3, pack: 'can', line: face);
    case FacadeFinish.siding:
      add('siding', 'walls', net, 'm2', waste: 10, line: face);
      add('subframe', 'walls', net * 2.5, 'm',
          packSize: 3, pack: 'piece', line: face);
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
        waste: 15, packSize: 10, pack: 'roll', line: 'roofMembrane');
    // Up the inside of the parapet, as high as the estimate counts it.
    add('roofRoll', 'roof', parapetFlashing(doc, top) * 2, 'm2',
        waste: 15, packSize: 10, pack: 'roll', line: 'parapetWp');
    for (final l in x.roofLayers) {
      switch (l.material) {
        // The screed under the rolls, and the fill that gives the fall.
        case LayerMaterial.plaster:
          add('screed', 'roof', innerTop * l.thickness * 2, 'kg',
              packSize: 40, pack: 'bag', line: 'roofMembrane');
        case LayerMaterial.sand:
          add('sand', 'roof', innerTop * l.thickness / 1000, 'm3',
              waste: 10, line: 'roofMembrane');
        case LayerMaterial.film:
          add('vaporBarrier', 'roof', innerTop, 'm2',
              waste: 10,
              packSize: 75,
              pack: 'roll',
              line: roofIns > 0 ? 'roofIns' : 'roofMembrane');
        default:
      }
    }
    if (roofIns > 0) {
      add('insulation', 'roof', innerTop, 'm2',
          waste: 5, detail: '$roofIns mm', line: 'roofIns');
    }
  } else {
    // Timber is cut to a plan, so what the cutting loses is in it.
    final wood = roofTimber(doc)!;
    for (final g in wood.groups) {
      add('timber', 'roof', g.bought, 'm3',
          detail: g.section,
          estimated: g.plan.impossible.isNotEmpty || g.key == 'ceiling',
          line: g.key == 'ceiling' ? 'atticFloor' : 'roofFrame');
    }
    if (!doc.roof.attic) {
      add('timber', 'roof', innerTop * ceilingBoard / 1000, 'm3',
          waste: 10, detail: '$ceilingBoard×150', line: 'atticFloor');
    }
    add('timber', 'roof', wood.other, 'm3',
        waste: 10, estimated: true, line: 'roofFrame');
    final rafters = wood.of('rafter')!.needs.length.toDouble();
    add('timberBracket', 'roof', rafters * 2, 'pcs',
        estimated: true, line: 'roofFrame');
    add('roofNails', 'roof', rt.area * 0.15, 'kg',
        estimated: true, line: 'roofFrame');
    add('woodProtect', 'roof', rt.area * 0.4, 'l',
        packSize: 10, pack: 'can', estimated: true, line: 'roofFrame');
    // Laid in strips along the eaves, laps and all.
    add('roofMembrane', 'roof',
        underlayMetres(roofShape(doc)!) * underlayRoll.width / 1000, 'm2',
        packSize: underlayRoll.width * underlayRoll.length / 1e6,
        pack: 'roll',
        line: 'roofFrame');
    final cover = roofCoverKey(x.exterior.roof);
    final sheets = roofSheets(doc);
    void sheeting(String key) {
      final p = sheets!;
      final size = '${p.spec.total}/${p.spec.cover} mm';
      add(key, 'roof', p.priced, 'm2',
          detail: p.spec.byCover ? '$size cover' : size, line: cover);
    }

    // Trim comes in 2 m lengths, each run cut from its own.
    double runs(RoofLine kind) => (roofShape(doc)!.lines[kind] ?? const [])
        .fold(0.0, (s, l) => s + buy(l / 1000 * 1.05, pack: 2).quantity);
    void trim(String key, double m) =>
        add(key, 'roof', m, 'm', packSize: 2, pack: 'piece', line: cover);
    switch (x.exterior.roof) {
      case RoofCovering.metalTile:
        sheeting('roofSheet');
      case RoofCovering.profiled:
        sheeting('profiledSheet');
      case RoofCovering.shingle:
        // On a solid deck of OSB with an underlay.
        add('osb', 'roof', rt.area, 'm2',
            waste: 8,
            packSize: 3.125,
            pack: 'sheet',
            detail: '9 mm',
            line: cover);
        add('shingle', 'roof', rt.area, 'm2',
            waste: 10, packSize: 3, pack: 'pack', line: cover);
        add('roofNails', 'roof', rt.area * 0.08, 'kg', line: cover);
      case RoofCovering.clayTile:
        add('clayTile', 'roof', rt.area * 12, 'pcs', waste: 5, line: cover);
      case RoofCovering.seam:
        sheeting('seamSheet');
        add('seamClip', 'roof', rt.area * 4, 'pcs', line: cover);
    }
    trim('ridgeCap', runs(RoofLine.ridge) + runs(RoofLine.hip));
    trim('valley', runs(RoofLine.valley));
    trim('vergeTrim', runs(RoofLine.verge) + runs(RoofLine.eaves));
    add('flashing', 'roof', doc.extras.chimneys.length * 2.5, 'm',
        estimated: true, line: cover);
    add('gutter', 'roof', rt.eaves, 'm',
        packSize: 3, pack: 'piece', line: 'gutter');
    add('downpipe', 'roof', 4 * wt.height / 1000, 'm',
        packSize: 3, pack: 'piece', line: 'gutter');
    if (x.exterior.roof == RoofCovering.metalTile ||
        x.exterior.roof == RoofCovering.profiled) {
      add('screw', 'roof', rt.area * 8, 'pcs',
          packSize: 250, pack: 'pack', line: cover);
      add('sealTape', 'roof', rt.ridge + rt.hips + rt.eaves, 'm', line: cover);
    }
    // A lived-in attic is insulated along the slopes, behind a vapour
    // barrier and plasterboard; a cold one on the ceiling.
    final insulated = doc.roof.attic
        ? innerTop / math.cos(doc.roof.pitchDeg! * math.pi / 180)
        : innerTop;
    final attic = doc.roof.attic ? 'attic' : null;
    add('wool', 'roof', insulated * (roofIns > 0 ? roofIns : 200) / 1000, 'm3',
        waste: 5, part: attic, line: 'atticIns');
    if (attic != null) {
      add('vaporBarrier', 'roof', insulated, 'm2',
          waste: 10,
          packSize: 75,
          pack: 'roll',
          part: attic,
          line: 'atticLining');
      add('gypsumBoard', 'roof', insulated, 'm2',
          waste: 10,
          packSize: 3,
          pack: 'sheet',
          detail: '12.5 mm',
          part: attic,
          line: 'atticLining');
      add('drywallProfile', 'roof', insulated * 3, 'm',
          packSize: 3, pack: 'piece', part: attic, line: 'atticLining');
    }
  }

  // Windows and doors, one line per size.
  for (final g in derived.floors) {
    for (final p in g.openings) {
      if (p.status != 'ok') continue;
      final o = p.opening;
      final key = o.kind != OpeningKind.door ? 'window' : doorKey(doc, p);
      add(key, 'openings', 1, 'pcs',
          detail: '${o.width}×${o.height}',
          priceFactor:
              o.kind != OpeningKind.door ? o.width * o.height / 1e6 : 1,
          line: materialPriceKey(key));
      // A can of foam to ten metres round the frames.
      add('foam', 'openings', 2 * (o.width + o.height) / 1000 / 10, 'pcs',
          estimated: true, line: materialPriceKey(key));
    }
  }

  // Services: the runs already have their bends and drops in them.
  final services = houseServices(doc, derived);
  for (final l in services.lines) {
    for (final g in services.goods[l.key] ??
        [
          (key: l.key, size: '', quantity: l.quantity, estimated: l.estimated)
        ]) {
      add(g.key, 'mep', g.quantity, l.unit,
          detail: g.size,
          packSize: l.key == 'cable' ? 100 : null,
          pack: l.key == 'cable' ? 'coil' : '',
          estimated: g.estimated,
          line: l.key);
    }
  }

  // Inside: plaster and paint on the walls, screed and a floor covering.
  var clear = 0.0;
  var wet = 0.0;
  // Along the walls of the dry rooms, less their doorways.
  var skirting = 0.0;
  // Bathroom walls, tiled from floor to ceiling.
  var wetWalls = 0.0;
  final tiled = <List<PlanRect>>[];
  final boarded = <List<PlanRect>>[];
  for (var i = 0; i < doc.floors.length; i++) {
    final g = derived.floors[i].base;
    for (final r in doc.floors[i].rooms) {
      final area = (g.roomsById[r.id]?.clearArea ?? 0) / 1e6;
      clear += area;
      final cells = g.roomsById[r.id]?.cells ?? const {};
      bool beside(UnitEdge e) =>
          cells.contains(e.negative) != cells.contains(e.positive);
      final round = g.edges
          .where((e) => e.hasWall && beside(e))
          .fold(0.0, (s, e) => s + (e.end.pos - e.start.pos) / 1000);
      final holes = [
        for (final p in derived.floors[i].openings)
          if (p.status == 'ok' && (p.host?.edges.any(beside) ?? false))
            p.opening
      ];
      (usesTileFinish(r.type) ? tiled : boarded)
          .add(g.roomsById[r.id]?.clearRects ?? const []);
      if (usesTileFinish(r.type)) {
        wet += area;
        if (r.type == RoomType.bathroom) {
          wetWalls += math.max(
              0.0,
              round * doc.floors[i].height / 1000 -
                  holes.fold(0.0, (s, o) => s + o.width * o.height / 1e6));
        }
        continue;
      }
      skirting += round -
          holes
              .where((o) => o is! WindowOpening)
              .fold(0.0, (s, o) => s + o.width / 1000);
    }
  }
  int layer(List<Layer> layers, LayerMaterial m, int usual) => layers
      .lastWhere((l) => l.material == m, orElse: () => Layer('', '', usual, m))
      .thickness;
  final faces = net + 2 * innerFace;
  // The ground floor under its screed, layer by layer; a slab foundation is
  // that floor already.
  final ground = derived.floors.first.base;
  final under = f.type == FoundationType.slab
      ? 0.0
      : math.max(
          0.0,
          footprintArea(ground) / 1e6 -
              wallsOf(ground, f)
                  .where((wall) => wall.role == WallRole.exterior)
                  .fold(0.0, (s, wall) => s + wall.rect.area / 1e6));
  if (under > 0) {
    var bed = 'sand';
    for (final l in x.floorLayers) {
      switch (l.material) {
        case LayerMaterial.conc:
          concrete('finish', under * l.thickness * 1e6, line: 'groundFloor');
          // A mesh of 6 mm bar at 200 mm both ways.
          bar('finish', 6, under * 10 * 1000,
              estimated: true, line: 'groundFloor');
        case LayerMaterial.ins:
          // In sheets of 50 mm, one on another.
          add('xps', 'finish', under * (l.thickness / 50).ceil(), 'm2',
              waste: 5, packSize: 0.72, pack: 'sheet', line: 'groundFloor');
        case LayerMaterial.film:
          add('bitumenRoll', 'finish', under, 'm2',
              waste: 10, packSize: 10, pack: 'roll', line: 'groundFloor');
        case LayerMaterial.sand:
          // The upper bed is sand, one below it stone.
          add(bed, 'finish', under * l.thickness / 1000, 'm3',
              waste: 10, line: 'groundFloor');
          bed = 'crushedStone';
        default:
      }
    }
  }
  if (clear > 0) {
    // What walls and floors of dry and tiled rooms take is shared between
    // the two lines of the estimate by floor area.
    void inside(String key, double q, String unit,
        {double? packSize, String pack = ''}) {
      for (final (line, share) in [
        ('finishArea', (clear - wet) / clear),
        ('finishTileArea', wet / clear)
      ]) {
        add(key, 'finish', q * share, unit,
            packSize: packSize, pack: pack, line: line);
      }
    }

    final painted = math.max(0.0, faces - wetWalls);
    inside('plaster',
        faces * layer(x.wallLayers, LayerMaterial.plaster, 15) * 0.85, 'kg',
        packSize: 30, pack: 'bag');
    inside('primer', (faces + clear) * 0.15, 'l', packSize: 10, pack: 'can');
    inside('putty', painted * 1.2, 'kg', packSize: 20, pack: 'bag');
    // Two coats together.
    inside('paint', (painted + clear) * 0.3, 'l', packSize: 10, pack: 'can');
    inside('screed',
        clear * layer(x.floorLayers, LayerMaterial.plaster, 50) * 2, 'kg',
        packSize: 40, pack: 'bag');
    // Floors as they are laid out, walls by their face; whole boxes for the
    // house together.
    final fs = spec.details.floor;
    final tile = fs.tileWidth * fs.tileLength / 1e6;
    final board = fs.boardWidth * fs.boardLength / 1e6;
    add('tile', 'finish', layTiles(tiled, fs).tiles * tile, 'm2',
        waste: fs.spare,
        packSize: tile * fs.tileBox,
        pack: 'pack',
        detail: '${fs.tileWidth}×${fs.tileLength}',
        line: 'finishTileArea');
    add('tile', 'finish', wetWalls * 1.05, 'm2',
        waste: fs.spare,
        packSize: tile * fs.tileBox,
        pack: 'pack',
        detail: '${fs.tileWidth}×${fs.tileLength}',
        estimated: true,
        line: 'finishTileArea');
    add('tileGlue', 'finish', (wet + wetWalls) * 5, 'kg',
        packSize: 25, pack: 'bag', line: 'finishTileArea');
    add('laminate', 'finish', layBoards(boarded, fs) * board, 'm2',
        waste: fs.spare,
        packSize: board * fs.boardBox,
        pack: 'pack',
        detail: '${fs.boardLength}×${fs.boardWidth}',
        line: 'finishArea');
    add('skirting', 'finish', skirting, 'm',
        waste: 5,
        packSize: 2.5,
        pack: 'piece',
        estimated: true,
        line: 'finishArea');
  }

  final out = <MaterialLine>[];
  final wire = <String, (Map<String, double>, Map<String, double>)>{};
  for (final entry in raw.entries) {
    final (stage, key, detail) = entry.key;
    final r = entry.value;
    var need = r.net * (100 + r.waste) / 100;
    if (r.unit == 'pcs') need = ceilWhole(need).toDouble();
    final packs = r.packSize == null ? null : buy(need, pack: r.packSize).packs;
    // Whole bars are bought, so their weight is that of whole bars.
    final weight = r.weightPer == null
        ? null
        : (r.pack == 'bar' ? packs! * r.packSize! : need) * r.weightPer!;
    if (key == 'rebar') {
      // Tying wire goes where the bar goes.
      final (parts, lines) = wire.putIfAbsent(stage, () => ({}, {}));
      for (final (from, into) in [(r.parts, parts), (r.lines, lines)]) {
        for (final p in from.entries) {
          into[p.key] = (into[p.key] ?? 0) + weight! * p.value / r.net;
        }
      }
    }
    out.add(MaterialLine(
        key: key,
        stage: stage,
        quantity: need,
        unit: r.unit,
        waste: r.waste,
        detail: detail,
        packs: packs,
        packSize: r.packSize,
        pack: r.pack,
        weight: weight,
        estimated: r.estimated,
        priceFactor: r.priceFactor,
        lines: Map.unmodifiable(r.lines),
        parts: Map.unmodifiable(r.parts)));
  }
  // Tying wire: about ten kilograms to a tonne of bar.
  for (final e in wire.entries) {
    final (parts, lines) = e.value;
    final kg = parts.values.fold(0.0, (s, v) => s + v);
    out.add(MaterialLine(
        key: 'tieWire',
        stage: e.key,
        quantity: (kg * 0.01 * 10).ceil() / 10,
        unit: 'kg',
        estimated: true,
        lines: {for (final p in lines.entries) p.key: p.value * 0.01},
        parts: {for (final p in parts.entries) p.key: p.value * 0.01}));
  }
  int order(MaterialLine l) => costStages.indexOf(l.stage);
  final index = {for (final (i, l) in out.indexed) l: i};
  out.sort((a, b) => order(a) != order(b)
      ? order(a).compareTo(order(b))
      : index[a]!.compareTo(index[b]!));
  return List.unmodifiable(out);
}
