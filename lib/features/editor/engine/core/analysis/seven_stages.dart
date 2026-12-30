import 'package:yusal/features/editor/engine/core/document/house_document.dart';

/// Which of the seven stages of the building a line of the estimate is paid
/// in. A design whose payments, contracts, limits or orders were written
/// down by the older grouping stays with it: the money stays where the
/// family put it. Pure Dart.

/// Lines that are not in the stage they were first counted in.
const _movedLines = {
  'excavation': 'general',
  'groundFloor': 'found',
  'floorSlab': 'roof',
  'stair': 'roof',
  'wallIns': 'openings',
  'doorsInt': 'finish',
};

/// The stage of [line], first counted in [was].
String costStageOf(String line, String was, {required bool seven}) => !seven
    ? was
    : line.startsWith('facade')
        ? 'openings'
        : _movedLines[line] ?? was;

/// Whether anything of [x] is written down by stage.
bool keptByStage(HouseExtras x) {
  final d = x.cost.details;
  return d.contracts.isNotEmpty ||
      d.limits.isNotEmpty ||
      d.events.isNotEmpty ||
      x.cost.selfBuild.isNotEmpty ||
      x.cost.toJson()['marketSnapshot'] != null ||
      x.schedule.any((s) => s.spent != 0);
}

/// Whether [x] goes by the seven stages.
bool bySevenStages(HouseExtras x) =>
    x.cost.details.sevenStages || !keptByStage(x);

/// [next] after a change of [was]: the first record made by the seven
/// stages says so, for good.
HouseExtras markStages(HouseExtras was, HouseExtras next) =>
    bySevenStages(was) && !bySevenStages(next)
        ? next.copyWith(
            cost: next.cost.copyWith(
                details: next.cost.details.copyWith(sevenStages: true)))
        : next;

/// The stage a line of [bearingLines] or a member was first counted in.
String bearingStage(String line) => switch (line) {
      'concrete' || 'rebar' => 'found',
      'roofSlab' || 'roofFrame' => 'roof',
      _ => 'walls',
    };
