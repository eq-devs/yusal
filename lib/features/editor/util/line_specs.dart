import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/analysis/materials.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/util/safety_notes.dart';
import 'package:yusal/service/settings/settings.dart';

String _layers(List<Layer> layers, [LayerMaterial? only]) => [
      for (final l in layers)
        if ((only == null || l.material == only) && l.thickness > 0)
          '${tr(l.name, l.nameKk)} ${l.thickness} $unitMm'
    ].join(', ');

/// What a builder is asked to price in line [l], from what the house has:
/// a thickness, a size, a power. Empty when nobody has decided it.
String lineSpec(HouseDocument doc, HeatLoss loss, CostLine l) {
  final x = doc.extras;
  final f = x.foundation;
  final strip = f.type == FoundationType.strip;
  // The products the line is made of, with their sizes.
  final sizes = <String, Set<String>>{};
  for (final part in l.kit) {
    final p = part.product.line;
    if (p.detail.isNotEmpty) {
      (sizes[buyName(p.key)] ??= {}).add(p.detail);
    }
  }
  final made = [
    for (final e in sizes.entries) '${e.key} ${e.value.join(', ')}'
  ].join('; ');
  return switch (l.key) {
    'cushion' => '${f.cushion} $unitMm',
    'concrete' => [
        f.concrete,
        if (strip) '${f.width} × ${f.height}',
        if (strip && f.partitions) '${f.partitionWidth} × ${f.partitionHeight}',
        assumedNote
      ].join(', '),
    'rebar' => [if (made.isNotEmpty) made, assumedNote].join(', '),
    'wallIns' => _layers(x.wallLayers, LayerMaterial.ins),
    'roofIns' => _layers(x.roofLayers, LayerMaterial.ins),
    'groundFloor' => _layers(x.floorLayers),
    'roofSlab' ||
    'floorSlab' =>
      ['${doc.defaults.slabThickness} $unitMm', assumedNote].join(', '),
    'boiler' => '${loss.boilerKw} kW, ${fuelName(x.heat.fuel)}',
    _ => made,
  };
}

/// What tells one state of the house from another for whoever priced it:
/// what is built and from what, and nothing of prices, payments, names or
/// furniture.
String houseFingerprint(HouseDocument doc, DerivedHouse derived) {
  final x = doc.extras;
  final said = [
    doc.footprint.width,
    doc.footprint.depth,
    doc.floors.length,
    x.foundation.width,
    x.foundation.height,
    x.foundation.partitionWidth,
    x.foundation.partitionHeight,
    x.foundation.concrete,
    for (final layers in [x.wallLayers, x.roofLayers, x.floorLayers])
      for (final l in layers) '${l.material.name}${l.thickness}',
    heatLoss(doc, derived).boilerKw,
    x.heat.fuel.name,
    for (final m in materialList(doc, derived))
      '${m.stage}:${m.id}:${m.quantity.toStringAsFixed(2)}',
  ].join('|');
  // FNV-1a in two halves of 32 bits: the web has no whole 64-bit numbers.
  var a = 0x811c9dc5;
  var b = 0x1000193;
  for (final c in said.codeUnits) {
    a = _mix(a ^ c);
    b = _mix(b ^ c ^ 0x5a);
  }
  return a.toRadixString(16).padLeft(8, '0') +
      b.toRadixString(16).padLeft(8, '0');
}

/// [h] × 16777619 within 32 bits, exact where numbers are doubles.
int _mix(int h) => ((h & 0xffff) * 16777619 +
        ((((h >> 16) & 0xffff) * 16777619) & 0xffff) * 65536) &
    0xffffffff;
