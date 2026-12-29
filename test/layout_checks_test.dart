import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/checks/check_engine.dart';
import 'package:yusal/features/editor/engine/core/commands/house_spec.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

Map<String, dynamic> spec(
        {required String bathDoorTo, bool kitchenWindow = true}) =>
    {
      'name': 'checks',
      'width_mm': 9000,
      'depth_mm': 6000,
      'floors': [
        {
          'rooms': [
            {
              'id': 'hall',
              'name': 'Hall',
              'type': 'custom',
              'x_mm': 0,
              'y_mm': 0,
              'w_mm': 3000,
              'd_mm': 6000
            },
            {
              'id': 'kit',
              'name': 'Kitchen',
              'type': 'kitchen',
              'x_mm': 3000,
              'y_mm': 0,
              'w_mm': 3000,
              'd_mm': 6000
            },
            {
              'id': 'bath',
              'name': 'Bath',
              'type': 'bathroom',
              'x_mm': 6000,
              'y_mm': 0,
              'w_mm': 3000,
              'd_mm': 3000
            },
            {
              'id': 'cor',
              'name': 'Corridor',
              'type': 'custom',
              'x_mm': 6000,
              'y_mm': 3000,
              'w_mm': 3000,
              'd_mm': 3000
            },
          ],
          'doors': [
            {'room': 'hall', 'side': 'south', 'main': true},
            {'room': 'hall', 'to': 'kit'},
            {'room': 'kit', 'to': 'cor'},
            {'room': 'bath', 'to': bathDoorTo},
          ],
          'windows': [
            if (kitchenWindow) {'room': 'kit', 'side': 'south'},
          ],
        }
      ],
    };

List<String> rules(Map<String, dynamic> s) {
  var n = 0;
  final r = buildHouseFromSpec(s, '2026-11-15T00:00:00Z', () => 'id${n++}');
  expect(r.errors, isEmpty);
  final doc = r.document!;
  return runChecks(doc, deriveHouse(doc)).map((c) => c.ruleId).toList();
}

void main() {
  test('a bathroom door into the kitchen is pointed out', () {
    expect(rules(spec(bathDoorTo: 'kit')), contains('R11'));
    expect(rules(spec(bathDoorTo: 'cor')), isNot(contains('R11')));
  });

  test('a kitchen without a window is pointed out', () {
    expect(
        rules(spec(bathDoorTo: 'cor', kitchenWindow: false)), contains('R12'));
    expect(rules(spec(bathDoorTo: 'cor')), isNot(contains('R12')));
  });

  test('a narrow door is pointed out', () {
    var n = 0;
    final doc = buildHouseFromSpec(
            spec(bathDoorTo: 'cor'), '2026-11-15T00:00:00Z', () => 'id${n++}')
        .document!;
    expect(runChecks(doc, deriveHouse(doc)).map((c) => c.ruleId),
        isNot(contains('R13')));
    final door = doc.floors.single.openings
        .firstWhere((o) => o.id != doc.mainEntranceOpeningId);
    final result = executeCommand(
        extractDesignState(doc),
        DesignCommand('ResizeOpening', {'openingId': door.id, 'width': 600}),
        CommandContext(newId: () => 'id${n++}', now: () => 'unused'));
    final narrow = composeDocument(doc.meta, (result as Applied).newState);
    expect(runChecks(narrow, deriveHouse(narrow)).map((c) => c.ruleId),
        contains('R13'));
  });

  test('the built-in templates pass both', () {
    for (final kind in houseTemplates.keys) {
      var n = 0;
      final doc =
          createTemplate(kind, '2026-11-15T00:00:00Z', () => 'id${n++}');
      final found = runChecks(doc, deriveHouse(doc)).map((c) => c.ruleId);
      expect(found, isNot(contains('R11')), reason: kind);
      expect(found, isNot(contains('R12')), reason: kind);
      expect(found, isNot(contains('R13')), reason: kind);
    }
  });

  test('a door upstairs needs a balcony behind the whole of it', () {
    var n = 0;
    HouseDocument run(HouseDocument d, String kind, Map<String, dynamic> a) =>
        composeDocument(
            d.meta,
            (executeCommand(
                    extractDesignState(d),
                    DesignCommand(kind, a),
                    CommandContext(newId: () => 'b${n++}', now: () => 'unused'))
                as Applied)
                .newState);
    Iterable<CheckResult> found(HouseDocument d) =>
        runChecks(d, deriveHouse(d)).where((c) => c.ruleId == 'R16');
    final two = createTemplate('two', '2026-12-29T00:00:00Z', () => 'b${n++}');
    expect(found(two), isEmpty);
    // The window at the front upstairs, 4.8 to 7.2 m, made a door.
    final f = deriveHouse(two).floors[1];
    final window = f.openings
        .firstWhere((p) => p.axis.id == '@bottom')
        .opening
        .id;
    final door = run(two, 'SetOpeningKind',
        {'openingId': window, 'kind': OpeningKind.door});
    expect(found(door).single.level, 'important');
    expect(found(door).single.objectIds, [window]);
    final at = deriveHouse(door)
        .floors[1]
        .openings
        .firstWhere((p) => p.opening.id == window);
    final balcony = run(door, 'AddBalcony', {
      'kind': BalconyKind.balcony,
      'floorId': two.floors[1].id,
      'side': HouseSide.front
    });
    HouseDocument span(int from, int to) => run(balcony, 'UpdateBalcony', {
          'balconyId': balcony.extras.balconies.single.id,
          'offset': from,
          'length': to - from
        });
    expect(found(span(at.start.floor() - 300, at.end.ceil() + 300)), isEmpty);
    // Half of it opens onto nothing.
    expect(found(span(at.start.floor() - 1500, at.end.ceil() - 200)),
        hasLength(1));
  });

  test('a room entered only from outside is pointed out', () {
    Map<String, dynamic> shut(String type) {
      final s = spec(bathDoorTo: 'cor');
      final floor = (s['floors'] as List).single as Map<String, dynamic>;
      ((floor['rooms'] as List)[1] as Map)['type'] = type;
      floor['doors'] = [
        {'room': 'hall', 'side': 'south', 'main': true},
        {'room': 'kit', 'side': 'north'},
        {'room': 'bath', 'to': 'cor'},
        {'room': 'hall', 'to': 'kit'},
        {'room': 'cor', 'side': 'north'},
      ];
      return s;
    }

    // The corridor and the bath are joined to each other; close the hall.
    expect(rules(shut('kitchen')), isNot(contains('R17')));
    Map<String, dynamic> closed(String type) {
      final s = shut(type);
      final floor = (s['floors'] as List).single as Map<String, dynamic>;
      (floor['doors'] as List).removeWhere((d) => (d as Map)['to'] == 'kit');
      return s;
    }

    // The hall and the kitchen both have a door to the street only.
    expect(rules(closed('kitchen')).where((r) => r == 'R17'), hasLength(2));
    expect(rules(closed('boiler')).where((r) => r == 'R17'), hasLength(1));
  });
}
