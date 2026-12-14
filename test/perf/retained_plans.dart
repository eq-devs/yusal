// Run each mode in a fresh AOT process. Amplify per-plan costs by retaining
// 100 derived snapshots of the same design, sharing immutable model data.
// This measures process peak RSS under stress, not typical editor usage.
import 'dart:io';

import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

import 'engine_bench.dart' as bench;

void main(List<String> args) {
  if (args.length > 1 || (args.isNotEmpty && args.single != '--scene')) {
    throw ArgumentError('Usage: retained_plans [--scene]');
  }
  final state = bench.largePlan();
  final plans = <DerivedHouse>[];
  for (var i = 0; i < 100; i++) {
    final house = deriveHouse(composeDocument(bench.benchMeta, state));
    if (args.isNotEmpty) house.scene3d.length;
    plans.add(house);
  }
  final peak = ProcessInfo.maxRss;
  final floors = plans.fold<int>(0, (sum, house) => sum + house.floors.length);
  stdout.writeln('floors=$floors peakRssBytes=$peak');
}
