import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// What each door (M) and window (C) of the house is called, by the
/// opening's id: the same on the plan and in the schedule.
Map<String, String> openingMarks(DerivedHouse house) {
  var doors = 0;
  var windows = 0;
  return {
    for (final f in house.floors)
      for (final p in f.openings)
        p.opening.id: p.opening.kind == OpeningKind.window
            ? 'C${++windows}'
            : 'M${++doors}',
  };
}
