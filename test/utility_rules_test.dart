import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// T37 (E8): an electrical or water point stays inside the house, by the
/// chimney's rule, however it is added or moved.
void main() {
  var n = 0;
  final doc = createHouse(
      name: 'U',
      width: 10000,
      depth: 8000,
      columns: 1,
      rows: 1,
      initialRoom: true,
      timestamp: '2026-12-25T00:00:00Z',
      newId: () => 'u${n++}');
  final state = extractDesignState(doc);
  final context = CommandContext(
      newId: () => 'ux${n++}', now: () => '2026-12-25T00:00:00Z');
  final floor = doc.floors.first.id;
  CommandResult run(
          UndoableDesignState s, String kind, Map<String, dynamic> a) =>
      executeCommand(s, DesignCommand(kind, a), context);

  test('a point outside the house is refused, inside it goes', () {
    for (final (x, y) in [
      (13000, 4000),
      (60000, 4000),
      (5000, -1),
      (-200, 300)
    ]) {
      final r = run(state, 'AddUtility',
          {'floorId': floor, 'kind': UtilityKind.socket, 'x': x, 'y': y});
      expect(r, isA<Rejected>(), reason: '$x,$y');
      expect((r as Rejected).message, '水电点要在房子里面');
    }
    final many = run(state, 'AddUtilities', {
      'floorId': floor,
      'points': [
        {'kind': UtilityKind.socket, 'x': 1000, 'y': 1000},
        {'kind': UtilityKind.socket, 'x': 11000, 'y': 1000},
      ]
    });
    expect(many, isA<Rejected>());
    final added = run(state, 'AddUtility', {
      'id': 'p',
      'floorId': floor,
      'kind': UtilityKind.socket,
      'x': 1000,
      'y': 1000
    });
    expect(added, isA<Applied>());
    final moved = run((added as Applied).newState, 'UpdateUtility',
        {'utilityId': 'p', 'x': 10500, 'y': 1000});
    expect((moved as Rejected).message, '水电点要在房子里面');
  });
}
