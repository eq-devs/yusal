// T40: the cost says what it counts, and drawing more never makes it cheaper.
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_breakdown.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

void main() {
  var n = 0;
  String next() => 'ch${n++}';
  final ctx = CommandContext(newId: next, now: () => '2026-12-25T00:00:00Z');

  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> a) {
    final r = executeCommand(extractDesignState(doc), DesignCommand(kind, a), ctx);
    expect(r, isA<Applied>(), reason: '$kind: ${r is Rejected ? r.message : r}');
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  CostEstimate cost(HouseDocument doc) =>
      estimateCost(doc, deriveHouse(doc), currency: Currency.kzt);

  test('a stair is priced, and putting one in never lowers the total', () {
    var doc = createHouse(
        name: '两层',
        width: 10000,
        depth: 12000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: ctx.now(),
        newId: next);
    doc = run(doc, 'AddFloor', {'floorId': doc.floors.first.id});
    final before = cost(doc);
    doc = run(doc, 'PlaceStair', {
      'floorId': doc.floors.first.id,
      'left': 0,
      'bottom': 0,
      'right': 2400,
      'top': 3600
    });
    final after = cost(doc);
    expect(after.lines.where((l) => l.key == 'stair').single.quantity, 1);
    expect(after.total, greaterThan(before.total));
  });

  test('three sockets drawn do not make the services cheaper than the guess',
      () {
    var doc = createTemplate('three', ctx.now(), next);
    final guessed = cost(doc);
    final floor = doc.floors.first.id;
    for (final x in [1000, 2000, 3000]) {
      doc = run(doc, 'AddUtility',
          {'floorId': floor, 'kind': UtilityKind.socket, 'x': x, 'y': 2000});
    }
    final drawn = cost(doc);
    expect(drawn.stageTotal('mep'),
        greaterThanOrEqualTo(guessed.stageTotal('mep')));
    expect(drawn.total, greaterThanOrEqualTo(guessed.total));
  });

  test('the parts and the contingency add up to the total', () {
    final doc = createTemplate('three', ctx.now(), next);
    final derived = deriveHouse(doc);
    final split = costBreakdown(doc, derived, currency: Currency.kzt);
    final e = split.estimate;
    final parts = split.parts.fold(0.0, (s, p) => s + p.budget);
    expect(parts + e.contingency, closeTo(e.total, 1));
  });
}
