import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/service/settings/settings.dart';

/// T19: a name the app gave a room follows the language; one its owner
/// gave stays as written.
void main() {
  tearDown(() => appLang = AppLang.zh);
  Room room(String name) =>
      Room(id: 'r', type: RoomType.bedroom, name: name, regions: const [
        AxisRectangle(x0: '@left', x1: '@right', y0: '@bottom', y1: '@top')
      ]);

  test('names made in English read in Chinese, and back', () {
    appLang = AppLang.zh;
    expect(roomLabel(room('Bedroom 2')), '卧室 2');
    expect(roomLabel(room('Main bedroom')), '主卧');
    expect(roomLabel(room('Living room')), '客厅');
    expect(roomLabel(room('书房')), '书房');
    appLang = AppLang.en;
    expect(roomLabel(room('卧室 2')), 'Bedroom 2');
    expect(roomLabel(room('主卧')), 'Main bedroom');
    appLang = AppLang.ru;
    expect(roomLabel(room('Bedroom')), 'Спальня');
  });
}
