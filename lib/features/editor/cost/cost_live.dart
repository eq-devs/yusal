import 'dart:async';

import 'package:yusal/features/editor/editor_parts.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/editor/page.dart';

/// What a wall costs while it is still under the finger.
extension CostLivePart on HouseEditorState {
  /// How often the house under the finger is worked out again.
  static const _every = Duration(milliseconds: 100);

  /// How much more or less the house in the middle of a drag comes to than
  /// the one it started from; null when nothing is dragged or the money
  /// stays as it is. Nothing is written until the finger lets go, and the
  /// figure then is worked out the same way.
  String? get dragCostText {
    final doc = spatialDocument;
    if (doc == null) {
      dragCostTimer?.cancel();
      dragCostTimer = null;
      dragCostFor = null;
      return null;
    }
    if (dragCostTimer == null && !identical(dragCostFor, doc)) {
      dragCostFor = doc;
      dragCost = estimateCost(doc, deriveHouse(doc),
                  currency: languageCurrency, book: priceBook)
              .total -
          estimate.total;
      dragCostTimer = Timer(_every, () {
        dragCostTimer = null;
        // The finger went on meanwhile.
        if (mounted && !identical(dragCostFor, spatialDocument)) {
          update(() {});
        }
      });
    }
    final v = dragCost.round();
    if (v.abs() < 1) return null;
    return '${v < 0 ? '−' : '+'}${costShort(v.abs(), estimate.currency)}';
  }
}
