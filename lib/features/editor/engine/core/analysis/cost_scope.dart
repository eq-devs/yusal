import 'package:yusal/features/editor/engine/core/document/cost_details.dart';

/// What each scope of the estimate leaves out. Pure Dart.

/// The stages a house under its roof still waits for.
const _afterShell = {'openings', 'mep', 'finish', 'site'};

/// Lines of the earlier stages it waits for too.
const _afterShellLines = {'wallIns', 'atticIns', 'connection'};

/// What is done last: the inside, and the yard.
const _lastLines = {
  'doorsInt',
  'sanitary',
  'finishArea',
  'finishTileArea',
  'atticLining',
  'fence',
  'gate',
  'outbuilding',
  'paving',
};

/// Whether an estimate of [scope] counts [line] of [stage].
bool inScope(CostScope scope, String stage, String line) => switch (scope) {
      CostScope.simple => true,
      CostScope.rough => !_lastLines.contains(line),
      CostScope.shell => !_lastLines.contains(line) &&
          !_afterShellLines.contains(line) &&
          !line.startsWith('facade') &&
          !_afterShell.contains(stage),
    };

/// Whether a sum agreed for the whole of [stage] is counted: half a finish
/// is not what was agreed.
bool stageInScope(CostScope scope, String stage) => switch (scope) {
      CostScope.simple => true,
      CostScope.rough => stage != 'finish',
      CostScope.shell => !_afterShell.contains(stage),
    };
