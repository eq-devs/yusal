import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/util/undo_note.dart';

/// T20: an undo says what it took back, and where.
void main() {
  var n = 0;
  final ctx = CommandContext(newId: () => 'u${n++}', now: () => 't');
  HouseDocument run(HouseDocument doc, String kind, Map<String, dynamic> a) {
    final r =
        executeCommand(extractDesignState(doc), DesignCommand(kind, a), ctx);
    expect(r, isA<Applied>(), reason: r is Rejected ? r.message : kind);
    return composeDocument(doc.meta, (r as Applied).newState);
  }

  test('an undone add, an undone delete, an undone change', () {
    final empty = createHouse(
        name: 'U',
        width: 10000,
        depth: 8000,
        columns: 1,
        rows: 1,
        initialRoom: true,
        timestamp: 't',
        newId: ctx.newId);
    final floor = empty.floors.first.id;
    final bed = run(empty, 'AddFurniture', {
      'id': 'bed',
      'floorId': floor,
      'kind': FurnitureKind.bed,
      'x': 3000,
      'y': 1500,
    });
    final added = stepNote(bed, empty)!;
    expect(added.text, '撤掉了刚加的家具');
    expect(added.floorId, floor);
    expect(added.area!.left, 3000);
    expect(stepNote(empty, bed)!.text, '刚删的家具回来了');
    final moved =
        run(bed, 'UpdateFurniture', {'furnitureId': 'bed', 'x': 4000});
    expect(stepNote(moved, bed)!.text, '家具改回去了');
    final wider = run(empty, 'SetFootprintSize', {'width': 12000});
    expect(stepNote(wider, empty)!.text, '房屋长宽改回去了');
    expect(stepNote(empty, empty), isNull);
    // Known, the command names it: a room deleted with its bed is a room.
    expect(stepNote(empty, bed, kind: 'DeleteRoom')!.text, '刚删的房间回来了');
    expect(
        stepNote(empty, bed, kind: 'AddFurniture', redo: true)!.text, '又加上了家具');
  });
}
