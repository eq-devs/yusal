import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// T28: a wall, a split or a stair that runs through furniture is caught,
/// listed among the checks, and the pieces can be moved back into a room.
void main() {
  var n = 0;
  String next() => 'fp_${n++}';
  final ctx = CommandContext(newId: next, now: () => '2026-12-25T00:00:00Z');
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> a) {
    final r =
        executeCommand(extractDesignState(doc), DesignCommand(kind, a), ctx);
    expect(r, isA<Applied>(), reason: r is Rejected ? r.message : kind);
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  HouseDocument withBed() {
    var doc = createHouse(
        name: 'P',
        width: 10000,
        depth: 8000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: ctx.now(),
        newId: next);
    return run(doc, 'AddFurniture', {
      'id': 'bed',
      'floorId': doc.floors.first.id,
      'kind': FurnitureKind.bed,
      'x': 4000,
      'y': 3000
    });
  }

  test('a wall drawn through a bed is caught and checked', () {
    var doc = withBed();
    final floor = doc.floors.first.id;
    expect(furniturePressed(doc, floor), isEmpty);
    doc = run(doc, 'AddDrawnWall',
        {'floorId': floor, 'x0': 5000, 'y0': 0, 'x1': 5000, 'y1': 8000});
    expect(furniturePressed(doc, floor).map((f) => f.id), ['bed']);
    final checks = runChecks(doc, deriveHouse(doc));
    expect(checks.where((c) => c.ruleId == 'R15').single.objectIds, ['bed']);

    doc = run(doc, 'MoveFurnitureIn', {'floorId': floor});
    expect(furniturePressed(doc, floor), isEmpty);
    final bed = doc.extras.furniture.single;
    expect(furniturePlaceProblem(doc, bed), isNull);
    // Moved the least way: it stays near where it was.
    expect((bed.x - 4000).abs() + (bed.y - 3000).abs(), lessThan(2500));
    expect(runChecks(doc, deriveHouse(doc)).where((c) => c.ruleId == 'R15'),
        isEmpty);
  });

  test('nothing to move in is said so', () {
    final doc = withBed();
    final r = executeCommand(
        extractDesignState(doc),
        DesignCommand('MoveFurnitureIn', {'floorId': doc.floors.first.id}),
        ctx);
    expect(r, isA<Rejected>());
  });
}
