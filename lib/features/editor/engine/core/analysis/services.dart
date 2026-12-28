import 'dart:math' as math;
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/utility_plan.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';

/// What the services of a house take: wiring, water, drains and heating,
/// each counted by how far it is drawn. A service still being drawn keeps
/// the usual allowance under it, so three sockets do not make a cheaper
/// house; one its owner calls done is counted as drawn, however little that
/// is; one that is not needed is nothing. The runs drawn already have their
/// bends and drops in them, so nothing is added to them again. Pure Dart.

/// One quantity of a service. [estimated] when it is an allowance.
typedef ServiceLine = ({
  String key,
  double quantity,
  String unit,
  bool estimated
});

/// One product of a line, [size] when the line has several of the kind.
typedef ServiceGood = ({
  String key,
  String size,
  double quantity,
  bool estimated
});

/// Wire for lights and switches, and for sockets, mm²; the share of an
/// allowance that is for lights.
const lightWire = '3×1.5';
const powerWire = '3×2.5';
const lightShare = 0.4;

/// Points and cable a floor area usually takes.
({double points, double cable}) electricAllowance(double area) {
  final points = (area * 0.5).roundToDouble();
  return (points: points, cable: points * 8);
}

/// What counts of a service: the drawing when it is done, or has grown past
/// the [allowance]; else the allowance.
({double quantity, bool estimated}) servicePart(
    ServiceState state, double drawn, double allowance) {
  switch (state) {
    case ServiceState.none:
      return (quantity: 0, estimated: false);
    case ServiceState.done:
      return (quantity: drawn, estimated: false);
    case ServiceState.open:
      return drawn > 0 && drawn >= allowance
          ? (quantity: drawn, estimated: false)
          : (quantity: allowance, estimated: true);
  }
}

/// Pipe under a warm floor: runs 150 mm apart, loops of at most 80 m with
/// what brings each to the manifold.
const floorPipeStep = 0.15;
const floorLoop = 80.0;
const floorLead = 10.0;

({int loops, double pipe}) floorHeating(double area) {
  if (area <= 0) return (loops: 0, pipe: 0);
  final run = area / floorPipeStep;
  final loops = (run / (floorLoop - floorLead) - 1e-9).ceil();
  return (loops: loops, pipe: run + loops * floorLead);
}

class HouseServices {
  const HouseServices(
      {required this.lines,
      required this.goods,
      required this.changed,
      required this.loops});

  /// Lines of the estimate and the shopping list, chimneys apart.
  final List<ServiceLine> lines;

  /// What is bought for each line, by its key: lights and sockets take a
  /// wire of their own, and water, drains and radiators a pipe of theirs.
  final Map<String, List<ServiceGood>> goods;

  /// Services called done whose drawing has changed since.
  final Set<ServiceKind> changed;
  final int loops;
}

/// What the drawing of [kind] is now: kept when it is called done, so that
/// a change can be told.
String serviceMark(HouseDocument doc, ServiceKind kind) {
  final u = utilityTakeoff(doc);
  final n = switch (kind) {
    ServiceKind.electric => u.electrical,
    ServiceKind.water => u.count(UtilityKind.water),
    ServiceKind.drain => u.count(UtilityKind.drain),
    ServiceKind.heating => u.count(UtilityKind.radiator),
  };
  final run = switch (kind) {
    ServiceKind.electric => u.lightCable + u.powerCable,
    ServiceKind.water => u.waterPipe,
    ServiceKind.drain => u.drainPipe,
    ServiceKind.heating => u.heatingPipe,
  };
  return '$n/${run.toStringAsFixed(1)}';
}

HouseServices houseServices(HouseDocument doc, DerivedHouse derived) {
  final details = doc.extras.cost.details;
  final warm = details.warmFloors.toSet();
  var rooms = 0;
  var wet = 0;
  var windows = 0;
  var clear = 0.0;
  var warmArea = 0.0;
  for (var i = 0; i < doc.floors.length; i++) {
    final g = derived.floors[i];
    for (final r in doc.floors[i].rooms) {
      rooms++;
      if (usesTileFinish(r.type)) wet++;
      if (warm.contains(r.id)) {
        warmArea += (g.base.roomsById[r.id]?.clearArea ?? 0) / 1e6;
      }
    }
    clear += g.base.roomGeometry.fold(0.0, (s, r) => s + r.clearArea) / 1e6;
    windows += g.openings
        .where((p) =>
            p.status == 'ok' &&
            p.opening.kind != OpeningKind.door &&
            p.host?.kind == 'exterior' &&
            !p.host!.edges.any((e) => [e.negative, e.positive].any((c) =>
                c != null &&
                warm.any(
                    (id) => g.base.roomsById[id]?.cells.contains(c) ?? false))))
        .length;
  }
  final u = utilityTakeoff(doc);
  final fixtures =
      doc.extras.furniture.where((f) => wetFurniture.contains(f.kind)).length;
  final out = <ServiceLine>[];
  void add(String key, String unit, double quantity, bool estimated) {
    if (quantity > 0) {
      out.add((key: key, quantity: quantity, unit: unit, estimated: estimated));
    }
  }

  final usual = electricAllowance(clear);
  final electric = details.service(ServiceKind.electric);
  final points = servicePart(electric, u.electrical.toDouble(), usual.points);
  add('elecPoint', 'pcs', points.quantity, points.estimated);
  // Eight metres to each point there is, or is going to be.
  final cable =
      servicePart(electric, u.lightCable + u.powerCable, points.quantity * 8);
  add('cable', 'm', cable.quantity, cable.estimated);
  // What is drawn is what it is; the rest of an allowance is shared out.
  final short = math.max(0.0, cable.quantity - u.lightCable - u.powerCable);
  final light = cable.quantity == 0 ? 0.0 : u.lightCable + short * lightShare;

  final heating = details.service(ServiceKind.heating);
  final water =
      servicePart(details.service(ServiceKind.water), u.waterPipe, wet * 8.0);
  final drain =
      servicePart(details.service(ServiceKind.drain), u.drainPipe, wet * 7.0);
  final warmPipe = servicePart(heating, u.heatingPipe, windows * 8.0);
  add('pipe', 'm', water.quantity + drain.quantity + warmPipe.quantity,
      water.estimated || drain.estimated || warmPipe.estimated);
  final radiators = servicePart(
      heating, u.count(UtilityKind.radiator).toDouble(), windows.toDouble());
  add('radiator', 'pcs', radiators.quantity, radiators.estimated);
  final floor =
      heating == ServiceState.none ? floorHeating(0) : floorHeating(warmArea);
  add('floorPipe', 'm', floor.pipe, true);
  add('manifold', 'pcs', floor.loops.toDouble(), true);
  final boilers =
      doc.extras.furniture.where((f) => f.kind == FurnitureKind.boiler).length;
  add(
      'boiler',
      'pcs',
      heating == ServiceState.none || rooms == 0
          ? 0
          : math.max(1.0, boilers.toDouble()),
      boilers == 0);
  if (details.service(ServiceKind.water) != ServiceState.none) {
    add('sanitary', 'pcs', fixtures > 0 ? fixtures.toDouble() : wet * 2.0,
        fixtures == 0);
  }
  return HouseServices(
      lines: List.unmodifiable(out),
      goods: {
        'cable': [
          (
            key: 'cable',
            size: lightWire,
            quantity: light,
            estimated: cable.estimated
          ),
          (
            key: 'cable',
            size: powerWire,
            quantity: cable.quantity - light,
            estimated: cable.estimated
          ),
        ],
        'pipe': [
          for (final (key, p) in [
            ('waterPipe', water),
            ('drainPipe', drain),
            ('heatPipe', warmPipe)
          ])
            (key: key, size: '', quantity: p.quantity, estimated: p.estimated),
        ],
      },
      loops: floor.loops,
      changed: {
        for (final e in details.services.entries)
          if (e.value.state == ServiceState.done &&
              e.value.mark.isNotEmpty &&
              e.value.mark != serviceMark(doc, e.key))
            e.key
      });
}
