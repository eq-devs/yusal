import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/voice/actions/tips.dart';
import 'package:yusal/service/settings/settings.dart';

void main() {
  tearDown(() => appLang = AppLang.zh);

  List<String> tipsOf(HouseDocument doc) {
    final floor = doc.floors.first;
    return designTips(doc, floor.id, deriveHouse(doc).floors.first.base);
  }

  test('the tips name the rooms of the house on screen', () {
    var id = 0;
    final doc = createKazakhTemplate('2026-12-25T00:00:00Z', () => 'k${id++}');
    appLang = AppLang.zh;
    final zh = tipsOf(doc);
    expect(zh, hasLength(3));
    expect(zh[0], startsWith('把'));
    // The template's bedrooms are 卧室 1 and 卧室 2 (T37).
    expect(zh[1], '给卧室 1加一扇窗');
    expect(zh[2], '再加一层');
    expect(zh, isNot(contains('把主卧往东加宽到四米')));
    appLang = AppLang.kk;
    expect(tipsOf(doc)[1], 'Жатын бөлме 1-ге терезе қос');
    appLang = AppLang.ky;
    expect(tipsOf(doc)[1], 'Уктоочу бөлмө 1-ге терезе кош');
    appLang = AppLang.ru;
    expect(tipsOf(doc)[1], 'Добавь окно в «Спальня 1»');
    appLang = AppLang.en;
    expect(tipsOf(doc)[1], 'Add a window to Bedroom 1');
  });

  test('a house with no bedroom suggests none', () {
    var id = 0;
    final doc = createHouse(
        name: 'h',
        width: 10000,
        depth: 8000,
        columns: 1,
        rows: 1,
        timestamp: '2026-12-25T00:00:00Z',
        newId: () => 'h${id++}');
    appLang = AppLang.zh;
    for (final tip in tipsOf(doc)) {
      expect(tip, isNot(contains('卧室')), reason: tip);
    }
  });
}
