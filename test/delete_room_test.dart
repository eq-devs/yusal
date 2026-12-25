import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/furniture_rules.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/session/engine_session.dart';

import 'perf/engine_bench.dart';

/// T3: a room is deleted with what stands in it, and nothing is left
/// standing in the hole.
void main() {
  test('a deleted room takes its furniture, and only its own', () {
    final s = EngineSession(
        createKazakhTemplate('2026-01-01T00:00:00Z', benchContext.newId));
    final floor = s.document.floors.first;
    final bedroom = floor.rooms.firstWhere((r) => r.type == RoomType.bedroom);
    final inside = furnitureInRoom(s.document, floor.id, bedroom.id);
    expect(inside, isNotEmpty);
    final total = s.document.extras.furniture.length;
    final r =
        s.apply('DeleteRoom', {'floorId': floor.id, 'roomId': bedroom.id});
    expect(r.ok, isTrue, reason: r.message);
    expect(s.document.floors.first.rooms.map((x) => x.id),
        isNot(contains(bedroom.id)));
    expect(s.document.extras.furniture, hasLength(total - inside.length));
    expect(r.removed, containsAll(inside.map((f) => f.id)));
    // One step back brings the room and its furniture.
    expect(s.undo(), isTrue);
    expect(s.document.extras.furniture, hasLength(total));
  });

  test('the assistant sees deleting a room as a removal', () {
    final spec =
        EngineSession.commands().firstWhere((c) => c['name'] == 'DeleteRoom');
    expect(spec['risk'], 'remove');
  });
}
