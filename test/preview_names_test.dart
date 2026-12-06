import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/service/settings/settings.dart';

void main() {
  test('automatic room names follow the app language, given ones stay', () {
    appLang = AppLang.en;
    addTearDown(() => appLang = AppLang.zh);
    Room room(String name) => Room(
        id: 'r', type: RoomType.bedroom, name: name, regions: const []);
    expect(roomLabel(room(roomNames[RoomType.bedroom]!)),
        roomTypeName(RoomType.bedroom));
    expect(roomLabel(room(roomNames[RoomType.bedroom]!)),
        isNot(roomNames[RoomType.bedroom]));
    expect(roomLabel(room('Aigerim')), 'Aigerim');
  });
}
