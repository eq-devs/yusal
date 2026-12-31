import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/design_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// The take-offs keep walls, blocks, slopes and timber from one edit to the
/// next. What they keep must never show: after every edit the estimate is
/// the one a house just opened from its file gets.
void main() {
  List<String> said(HouseDocument doc) {
    final e = estimateCost(doc, deriveHouse(doc));
    return [
      '${e.materials} ${e.labour} ${e.total}',
      for (final l in e.lines) '${l.key} ${l.quantity} ${l.total}',
      for (final m in e.purchases)
        '${m.line.id} ${m.line.stage} ${m.line.quantity} ${m.line.elements}'
    ];
  }

  var n = 0;
  String id() => 'k${n++}';
  HouseDocument edit(HouseDocument d, String kind, Map<String, dynamic> args) {
    final r = executeDocumentCommand(d, kind, args, id);
    expect(r.document, isNotNull, reason: '$kind ${r.error}');
    return r.document!;
  }

  Map<String, dynamic> roof(int pitch, {String type = 'gable'}) => {
        'roof': {
          'type': type,
          if (type == 'gable') 'ridgeDir': 'H',
          'pitchDeg': pitch,
          'overhang': 500
        }
      };
  HouseDocument withCost(HouseDocument d, CostSpec cost) =>
      withExtras(d, d.extras.copyWith(cost: cost));

  test('an edited house costs what the same house opened afresh does', () {
    var doc = createKazakhTemplate('2026-12-31T00:00:00Z', id);
    final floor = doc.floors.first;
    final window = floor.openings.whereType<WindowOpening>().first;
    final steps = <String, HouseDocument Function(HouseDocument)>{
      'a pitched roof': (d) => edit(d, 'SetRoof', roof(30)),
      'another pitch': (d) => edit(d, 'SetRoof', roof(40)),
      'a hip roof': (d) => edit(d, 'SetRoof', roof(30, type: 'hip')),
      'a narrower window': (d) => edit(d, 'ResizeOpening',
          {'openingId': window.id, 'width': window.width - 200}),
      'a taller floor': (d) =>
          edit(d, 'SetFloorHeight', {'floorId': floor.id, 'value': 3200}),
      'a chimney': (d) => withExtras(
          d, d.extras.copyWith(chimneys: [const Chimney(id: 'c', x: 3000, y: 3000)])),
      'the chimney moved': (d) => withExtras(
          d,
          d.extras.copyWith(
              chimneys: [d.extras.chimneys.single.copyWith(y: 1000)])),
      'brick': (d) => withCost(
          d,
          d.extras.cost.copyWith(
              outerUnit: MasonryUnit.brick, innerUnit: MasonryUnit.brick)),
      'thinner bearing walls': (d) => withExtras(d,
          d.extras.copyWith(foundation: const FoundationSpec(bearingMin: 90))),
      'no belt': (d) => withExtras(d,
          d.extras.copyWith(structure: StructureSpec(notNeeded: const ['ringBeam']))),
      'a window less': (d) =>
          edit(d, 'DeleteOpening', {'openingId': window.id}),
    };
    said(doc);
    for (final MapEntry(key: name, value: step) in steps.entries) {
      final before = said(doc);
      doc = step(doc);
      final kept = said(doc);
      expect(kept, isNot(before), reason: '$name changes the estimate');
      clearFloorBases();
      final read = loadHouse(utf8.encode(encodeHouse(doc)));
      expect(read.document, isNotNull,
          reason: '$name ${read.failure?.errors.map((e) => e.message)}');
      expect(kept, said(read.document!), reason: name);
    }
  });
}
