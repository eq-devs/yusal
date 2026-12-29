// Five houses whose cost, stage by stage, has to stay between bounds that
// come from outside this app: a tender, a bill of quantities, a published
// index of building costs.
//
// None is known yet. A bound is `null` (待校准, to be calibrated) until it
// has a source; it is never filled with what the app happens to answer.
// To see what it answers now:
//
//   PRINT_HOUSES=1 flutter test test/cost/benchmark_houses_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/design_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// What a stage may cost, in tenge with its share of the reserve, and the
/// document that says so.
class Bound {
  const Bound(this.min, this.max, {required this.source});
  final int min;
  final int max;
  final String source;
}

const uncalibrated = <String, Bound?>{
  'prep': null,
  'found': null,
  'walls': null,
  'roof': null,
  'openings': null,
  'mep': null,
  'finish': null,
  'site': null,
};

/// 待校准: replace a `null` by a [Bound] as its source is found.
const bounds = <String, Map<String, Bound?>>{
  '一层三间 12 × 10': {...uncalibrated},
  '一层五间 15 × 10': {...uncalibrated},
  '两层 12 × 10': {...uncalibrated},
  '乡村住宅 10 × 13，平屋顶': {...uncalibrated},
  '乡村住宅 10 × 13，双坡金属瓦': {...uncalibrated},
};

HouseDocument house(String name) {
  var n = 0;
  String id() => 'b${n++}';
  const at = '2026-12-29T00:00:00Z';
  return switch (name) {
    '一层三间 12 × 10' => createTemplate('three', at, id),
    '一层五间 15 × 10' => createTemplate('five', at, id),
    '两层 12 × 10' => createTemplate('two', at, id),
    '乡村住宅 10 × 13，平屋顶' => createKazakhTemplate(at, id),
    _ => executeDocumentCommand(
        createKazakhTemplate(at, id),
        'SetRoof',
        {
          'roof': {
            'type': 'gable',
            'ridgeDir': 'H',
            'pitchDeg': 30,
            'overhang': 500
          }
        },
        id).document!,
  };
}

/// The stages of [found] outside [allowed], each said in a line.
List<String> outside(Map<String, double> found, Map<String, Bound?> allowed) =>
    [
      for (final MapEntry(key: stage, value: b) in allowed.entries)
        if (b != null && (found[stage]! < b.min || found[stage]! > b.max))
          '$stage: ${found[stage]!.round()}, not ${b.min}–${b.max} (${b.source})'
    ];

void main() {
  Map<String, double> stages(CostEstimate e) =>
      {for (final s in buildSteps(e)) s.stage: s.amount};

  for (final MapEntry(key: name, value: allowed) in bounds.entries) {
    group(name, () {
      late CostEstimate e;
      setUp(() {
        final doc = house(name);
        e = estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);
      });

      test('every stage has its place in the table and costs something', () {
        final found = stages(e);
        expect(found.keys.toSet(), allowed.keys.toSet());
        for (final MapEntry(key: stage, value: v) in found.entries) {
          // The plots of the templates are empty.
          if (stage != 'site') expect(v, greaterThan(0), reason: stage);
        }
        expect(found.values.fold(0.0, (a, b) => a + b), closeTo(e.total, 1));
        if (Platform.environment['PRINT_HOUSES'] != null) {
          // ignore: avoid_print
          print('$name ${{for (final x in found.entries) x.key: x.value.round()}}');
        }
      });

      test('every stage stays between its bounds', () {
        for (final b in allowed.values.nonNulls) {
          expect(b.source, isNotEmpty);
          expect(b.min, lessThan(b.max));
        }
        expect(outside(stages(e), allowed), isEmpty);
        final open = [
          for (final b in allowed.entries)
            if (b.value == null) b.key
        ];
        if (open.isNotEmpty) markTestSkipped('待校准: ${open.join(', ')}');
      });
    });
  }

  test('a stage under or over its bounds is named', () {
    const b = Bound(100, 200, source: 'a made-up one, for this test');
    expect(outside({'roof': 99, 'walls': 150}, {'roof': b, 'walls': b}),
        [startsWith('roof: 99, not 100–200')]);
    expect(outside({'roof': 201}, {'roof': b}), hasLength(1));
    expect(outside({'roof': 1}, {'roof': null}), isEmpty);
  });
}
