import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/shared/model/models.dart';

/// Builds the frozen design extract attached to a contract demand. It only
/// reads the design core (geometry and the takeoff behind the budget); the
/// design and the .uisal format are left untouched. Pure Dart.

/// Stages a demand can be published for, in building order.
const snapshotStages = [
  'found',
  'walls',
  'roof',
  'openings',
  'mep',
  'finish',
  'site'
];

class DesignExtract {
  const DesignExtract(
      {required this.lines,
      required this.buildingArea,
      required this.width,
      required this.depth,
      required this.floors,
      this.rooms = 0,
      this.estimatedCost});

  /// Quantities of the chosen stages, measured from the design.
  final List<QtyItem> lines;

  /// m² over all floors.
  final double buildingArea;

  /// Footprint, mm.
  final int width;
  final int depth;
  final int floors;

  /// Rooms over all floors and the estimate's grand total in tenge.
  final int rooms;
  final int? estimatedCost;
}

/// Quantities for [stages] (all stages when empty). [nameOf] names a takeoff
/// line key in the interface language. Lines whose quantity is only a rule
/// of thumb are marked as manual so nobody reads them as measured. Lines the
/// user wrote in are left out: their names may hold a person or a deal.
DesignExtract extractDesign(HouseDocument doc, List<String> stages,
    {String Function(String key)? nameOf, PriceBook? book}) {
  final derived = deriveHouse(doc);
  final estimate = estimateCost(doc, derived, currency: Currency.kzt, book: book);
  final wanted = stages.isEmpty ? snapshotStages.toSet() : stages.toSet();
  final lines = [
    for (final l in estimate.lines)
      if (wanted.contains(l.stage) && !l.custom)
        QtyItem(
            name: nameOf?.call(l.key) ?? l.key,
            quantity: _round(l.quantity),
            unit: l.unit,
            source: l.estimated ? QtySource.manual : QtySource.design,
            stage: l.stage)
  ];
  return DesignExtract(
      lines: lines,
      buildingArea: estimate.buildingArea,
      width: doc.footprint.width,
      depth: doc.footprint.depth,
      floors: doc.floors.length,
      rooms: doc.floors.fold(0, (n, f) => n + f.rooms.length),
      estimatedCost: estimate.currency == Currency.kzt &&
              (doc.extras.cost.region == null ||
                  doc.extras.cost.marketSnapshot != null ||
                  (book != null && book.region == doc.extras.cost.region &&
                      book.currency == Currency.kzt))
          ? estimate.total.round()
          : null);
}

double _round(double v) => (v * 100).roundToDouble() / 100;

/// The publish-time snapshot, before the backend gives it an id.
DesignSnapshot buildSnapshot(
        {required String projectId,
        required HouseDocument doc,
        required List<String> stages,
        required List<QtyItem> lines,
        required String summary,
        List<int>? preview}) =>
    DesignSnapshot(
        id: '',
        ownerId: '',
        projectId: projectId,
        projectName: doc.meta.name,
        designUpdatedAt: doc.meta.updatedAt,
        extractedAt: DateTime.now().toUtc(),
        stages: stages,
        lines: lines,
        summary: summary,
        preview: preview,
        planJson: encodeHouse(HouseDocument(
          meta: doc.meta,
          defaults: doc.defaults,
          footprint: doc.footprint,
          axes: doc.axes,
          floors: doc.floors,
          roof: doc.roof,
          mainEntranceOpeningId: doc.mainEntranceOpeningId,
        )));
