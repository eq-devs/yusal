import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/floor_base.dart';
import 'package:yusal/features/editor/engine/core/geometry/opening_constraints.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// T32: a floor copied upstairs has no doors opening onto the air, and is
/// named by its place in the house.
void main() {
  var n = 0;
  String next() => 'cf${n++}';
  final ctx = CommandContext(newId: next, now: () => 't');
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> a) {
    final r =
        executeCommand(extractDesignState(doc), DesignCommand(kind, a), ctx);
    expect(r, isA<Applied>(), reason: r is Rejected ? r.message : kind);
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  test('outside doors come up as windows, inside doors stay doors', () {
    var doc = createHouse(
        name: 'C',
        width: 10000,
        depth: 8000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: 't',
        newId: next);
    final floor = doc.floors.first.id;
    doc = run(doc, 'AddDrawnWall',
        {'floorId': floor, 'x0': 5000, 'y0': 0, 'x1': 5000, 'y1': 8000});
    final base = deriveFloorBase(doc, floor);
    final front = base.wallSegments
        .firstWhere((w) => w.axis.id == '@bottom' && w.end.pos <= 5000);
    final split =
        base.wallSegments.firstWhere((w) => w.axis.kind != 'boundary');
    for (final (wall, tap) in [(front, 2500), (split, 4000)]) {
      doc = run(doc, 'AddOpening', {
        'floorId': floor,
        'anchor': wall.ref.anchor,
        'kind': OpeningKind.door,
        'tapT': tap,
        'centerAtTap': true,
      });
    }
    doc = run(doc, 'SetMainEntrance',
        {'openingId': doc.floors.first.openings.first.id});
    final up = run(doc, 'CopyFloor', {'floorId': floor});
    final copy = up.floors[1];
    expect(copy.name, '二楼');
    final placed = documentOpenings(up, floorId: copy.id);
    expect(
        placed
            .where((p) => p.host?.kind == 'exterior')
            .every((p) => p.opening is WindowOpening),
        isTrue);
    expect(
        placed
            .where((p) => p.host?.kind != 'exterior')
            .map((p) => p.opening.runtimeType),
        [DoorOpening]);
    expect(up.mainEntranceOpeningId, doc.mainEntranceOpeningId);
    expect(placed.every((p) => p.status == 'ok'), isTrue);
  });
}
