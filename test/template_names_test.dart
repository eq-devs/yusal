import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/service/settings/settings.dart';

/// T37 (E17): every room of a template has a name of its own, so the walk
/// buttons and the assistant can tell them apart, in every language.
void main() {
  var n = 0;
  String id() => 't${n++}';

  test('the Kazakh house: no two rooms share a name, none is plain 房间', () {
    final doc = createKazakhTemplate('2026-12-25T00:00:00Z', id);
    final names = doc.floors.first.rooms.map((r) => r.name).toList();
    expect(names.toSet(), hasLength(names.length), reason: '$names');
    expect(names, isNot(contains('房间')));
  });

  test('the other templates name their rooms apart on each floor', () {
    for (final kind in houseTemplates.keys) {
      final doc = createTemplate(kind, '2026-12-25T00:00:00Z', id);
      for (final f in doc.floors) {
        final names = f.rooms.map((r) => r.name).toList();
        expect(names.toSet(), hasLength(names.length), reason: '$kind $names');
      }
    }
  });

  test('the names read in the language of the app', () {
    final doc = createKazakhTemplate('2026-12-25T00:00:00Z', id);
    appLang = AppLang.ru;
    addTearDown(() => appLang = AppLang.zh);
    final shown = doc.floors.first.rooms.map(roomLabel).toSet();
    expect(
        shown, containsAll(['Коридор', 'Прихожая', 'Котельная', 'Спальня 1']));
  });
}
