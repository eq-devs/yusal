import 'package:yusal/features/editor/engine/core/analysis/cost_choices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';

final _estimates =
    DerivedCache<(PriceBook?, Currency, String), CostEstimate>(8);

/// What [doc] costs, worked out once for one design, price list and
/// currency: the only way a page asks, so that no two of them can show
/// different sums for one house. [book] has to be said, null when the
/// design has no region or its list has not come; [currency] is used when
/// the design has none of its own.
CostEstimate houseEstimate(HouseDocument doc,
    {required PriceBook? book, required Currency currency}) {
  final day = marketDay();
  return _estimates.get(
      doc,
      (book, currency, day),
      () => estimateCost(doc, deriveHouse(doc),
          currency: currency, book: book, today: day));
}

/// What [doc], which comes to [now], costs built with [choice] instead: the
/// quotes [now] stands on are kept, as in what the choice is said to save.
CostEstimate choiceEstimate(
        HouseDocument doc, CostEstimate now, CostChoice choice,
        {required PriceBook? book}) =>
    estimateCost(withChoice(doc, choice.group, choice.value), deriveHouse(doc),
        currency: now.currency,
        book: book,
        keepQuotes: now.quotesInUse,
        today: marketDay());
