import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/command_catalog.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

import 'perf/engine_bench.dart';

/// Whatever number a command takes, the house it makes can be saved and
/// read again as it was.
void main() {
  const extremes = <num>[
    0, 1, -1, 100, 250000, 5000000000, 3000000000, -3000000000, //
    2147483647, 2147483648, -2147483647, -2147483648, 999999999999999, 0.4,
    1e300, -1e300,
  ];
  final house = _furnished();
  final doc = composeDocument(benchMeta, house);
  final floor = doc.floors.first;
  final wall = deriveFloorBase(doc, floor.id).wallSegments.first.ref.anchor;

  final ids = {
    'floor': floor.id,
    'room': floor.rooms.first.id,
    'opening': floor.openings.first.id,
    'stair': floor.stairs.first.id,
    'axis': floor.rooms.first.regions.first.x1,
    'drawn wall': floor.wallOverrides.firstOrNull?.id ?? 'none',
    'furniture': 'x-sofa',
    'piece of furniture': 'x-sofa',
  };
  final byArgument = <String, Object?>{
    'furnitureId': 'x-sofa',
    'furnitureIds': ['x-sofa'],
    'itemId': house.extras.cost.items.single.id,
    'utilityId': house.extras.utilities.first.id,
    'sleeveId': house.extras.sleeves.single.id,
    'issueId': house.extras.issues.single.id,
    'balconyId': house.extras.balconies.single.id,
    'chimneyId': house.extras.chimneys.single.id,
    'siteItemId': house.extras.site!.items.first.id,
    'stageKey': 'walls',
    'paidStage': 'walls',
    'selfStage': 'walls',
    'priceKey': 'brick',
    'labourKey': 'brick',
    'ownedKey': 'cement',
  };

  Object? plain(String name, Map<String, Object?> schema) {
    if (byArgument.containsKey(name)) return byArgument[name];
    final said = '${schema['description'] ?? ''}';
    for (final e in ids.entries) {
      if (RegExp('id of an? ${e.key}').hasMatch(said)) return e.value;
    }
    if (schema['enum'] case final List<Object?> values) return values.first;
    final properties = schema['properties'] as Map<String, Object?>?;
    if (properties != null && properties.containsKey('axisId')) {
      return {
        'axisId': wall.axisId,
        'startAxisId': wall.startAxisId,
        'endAxisId': wall.endAxisId
      };
    }
    return switch (schema['type']) {
      'integer' || 'number' => 1000,
      'boolean' => true,
      'array' => [plain(name, (schema['items']! as Map).cast())],
      'object' => {
          for (final e in (properties ?? const {}).entries)
            e.key: plain(e.key, (e.value! as Map).cast())
        },
      _ => 'x',
    };
  }

  /// Runs [kind]; when it is accepted, the house must come back the same.
  bool survives(String kind, Map<String, Object?> args) {
    final result = executeJsonCommand(house, kind, args, benchContext);
    if (result is! Applied) return false;
    final next = composeDocument(benchMeta, result.newState);
    final why = '$kind ${jsonEncode(args)}';
    late final String text;
    expect(() => text = encodeHouse(next, compact: true), returnsNormally,
        reason: why);
    final read = loadHouse(utf8.encode(text));
    expect(read.failure?.errors.map((e) => '${e.code} ${e.path}'), isNull,
        reason: why);
    expect(encodeHouse(read.document!, compact: true), text, reason: why);
    return true;
  }

  test('every numeric argument of every command', () {
    var accepted = 0;
    var tried = 0;
    final silent = <String>[];
    for (final c in commandCatalog) {
      final numeric = [
        for (final a in c.arguments)
          if (const {'integer', 'number'}.contains(a.type.schema['type'])) a
      ];
      for (final a in numeric) {
        // The arguments a number belongs to, as a price to its key.
        final companions = [
          for (final b in c.arguments)
            if (b.required || byArgument.containsKey(b.name)) b
        ];
        var any = false;
        for (final v in extremes) {
          tried++;
          for (final others in [
            companions,
            [for (final b in companions) if (b.required) b]
          ]) {
            if (survives(c.kind, {
              for (final b in others) b.name: plain(b.name, b.type.schema),
              a.name: a.type.schema['type'] == 'integer' && v is double
                  ? v.isFinite && v.abs() < 1e15 ? v.round() : 0
                  : v,
            })) {
              accepted++;
              any = true;
            }
          }
        }
        if (!any) silent.add('${c.kind}.${a.name}');
      }
    }
    // ignore: avoid_print
    print('$tried tried, $accepted accepted, never accepted: $silent');
    expect(accepted, greaterThan(200));
    // Money and amounts are what people type: each must really be tried.
    expect(
        silent.where((s) => s.contains('Cost') || s.contains('Stage')), isEmpty);
  });

  test('money and amounts written as records', () {
    for (final v in extremes) {
      for (final kind in ['pay', 'contract', 'receive', 'order']) {
        survives('RecordSite', {
          'events': [
            {
              'id': 'e',
              'kind': kind,
              'date': '2026-12-01',
              'amount': v,
              'quantity': v,
              'item': 'cement',
              'unit': 'kg',
              'stage': 'walls'
            }
          ]
        });
      }
      survives('SetCostDetails', {
        'details': {
          'contracts': {'walls': v},
          'limits': {'walls': v}
        }
      });
    }
  });

  test('a sum over the limit is refused with a reason', () {
    for (final (kind, args) in [
      ('SetCost', {'target': 3000000000}),
      ('SetCost', {'funds': 3000000000}),
      ('SetCost', {'paidStage': 'walls', 'paid': 3000000000}),
      ('AddCostItem', {'name': 'x', 'quantity': 3000000000}),
    ]) {
      final r = executeJsonCommand(house, kind, args, benchContext);
      expect(r, isA<Rejected>(), reason: '$kind $args');
      expect((r as Rejected).message, contains('数字太大'));
    }
  });
}

/// The typical plan with one of everything a command can change.
UndoableDesignState _furnished() {
  var state = typicalPlan();
  void run(String kind, Map<String, Object?> args) {
    final r = executeJsonCommand(state, kind, args, benchContext);
    if (r is! Applied) throw StateError('$kind: ${(r as Rejected).message}');
    state = r.newState;
  }

  final floor = state.floors.first.id;
  run('AddUtility', {'floorId': floor, 'kind': 'socket', 'x': 3000, 'y': 3000});
  run('AddSleeve', {'x': 1000, 'y': 1000});
  run('AddIssue', {'title': 'x'});
  run('AddCostItem', {'name': 'x', 'price': 5});
  run('AddBalcony', {'kind': 'canopy'});
  run('AddChimney', {'x': 5000, 'y': 5000});
  for (var x = 500; x < 11000; x += 250) {
    final r = executeJsonCommand(
        state,
        'AddFurniture',
        {'floorId': floor, 'kind': 'sofa', 'id': 'x-sofa', 'x': x, 'y': 1000},
        benchContext);
    if (r is Applied) {
      state = r.newState;
      break;
    }
  }
  run('SetSite', {'width': 30000, 'depth': 40000});
  run('AddSiteItem', {'kind': 'shed'});
  return state;
}
