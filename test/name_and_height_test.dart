import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

/// T27: a name that would leave no label, or bury the plan in words, and a
/// floor height out of range in any unit are refused with the reason.
void main() {
  var n = 0;
  final doc = createKazakhTemplate('2026-12-25T00:00:00Z', () => 'nh${n++}');
  final state = extractDesignState(doc);
  final context = CommandContext(
      newId: () => 'nx${n++}', now: () => '2026-12-25T00:00:00Z');
  CommandResult run(String kind, Map<String, dynamic> args) =>
      executeCommand(state, DesignCommand(kind, args), context);
  String refused(String kind, Map<String, dynamic> args) {
    final r = run(kind, args);
    expect(r, isA<Rejected>(), reason: '$kind $args');
    return (r as Rejected).message;
  }

  final room = doc.floors.first.rooms.first.id;
  final floor = doc.floors.first.id;

  test('a room or floor name is neither empty nor a paragraph', () {
    expect(refused('RenameRoom', {'roomId': room, 'value': '  '}), '请填写名称');
    expect(refused('RenameFloor', {'floorId': floor, 'value': ''}), '请填写楼层名称');
    expect(refused('RenameRoom', {'roomId': room, 'value': '字' * 31}),
        '名字最多 30 个字');
    expect(refused('RenameFloor', {'floorId': floor, 'value': 'x' * 200}),
        '楼层名称最多 30 个字');
    final ok = run('RenameRoom', {'roomId': room, 'value': ' 书房 '});
    expect(ok, isA<Applied>());
    final named = (ok as Applied)
        .newState
        .floors
        .first
        .rooms
        .firstWhere((r) => r.id == room)
        .name;
    expect(named, '书房');
  });

  test('a floor height out of range says the range, in metres too', () {
    for (final v in [500, 20000, 0.5, 20.0]) {
      expect(refused('SetFloorHeight', {'floorId': floor, 'value': v}),
          contains('2400 到 6000'),
          reason: '$v');
    }
  });
}
