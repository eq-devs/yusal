import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/checks/rule_catalog.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/util/next_step.dart';

HouseDocument _house() {
  var n = 0;
  return createKazakhTemplate('2026-11-04T00:00:00Z', () => 'k${n++}');
}

HouseDocument _do(HouseDocument doc, String type, Map<String, dynamic> args) {
  var n = 0;
  final done = executeCommand(extractDesignState(doc),
      DesignCommand(type, args),
      CommandContext(newId: () => 'new${n++}', now: () => 'unused'));
  return composeDocument(doc.meta, (done as Applied).newState);
}

List<Finding> _found(HouseDocument doc) => findingsOf(doc, deriveHouse(doc));
NextStep? _next(HouseDocument doc) => nextStep(doc, _found(doc));

/// The one thing My home says to do next.
void main() {
  test('a foundation nobody filled in comes first, then the prices', () {
    var doc = _house();
    expect(_next(doc)!.id, 'foundation');
    expect(_next(doc)!.title, '填地基');
    expect(_next(doc)!.reason, '地基还没填，造价先按示例算');
    expect(_next(doc)!.tab, 'det');
    doc = _do(doc, 'SetFoundation', {'field': 'height', 'value': 1200});
    expect(_next(doc)!.id, 'prices');
    expect(_next(doc)!.tab, 'cost');
    // Then what could be better, from the checks.
    doc = _do(doc, 'SetCost', {'region': 'almaty'});
    expect(_next(doc)!.id, _found(doc).first.step.id);
  });

  test('what is wrong goes before everything', () {
    final doc = _do(_house(), 'SetFoundation', {'partitions': false});
    final next = _next(doc)!;
    expect(next.title, '隔墙下面没有基础');
    expect(next.foundation, isTrue);
    expect(next.areas, isNotEmpty);
  });

  test('a plan not yet divided into rooms goes before its foundation', () {
    var n = 0;
    final doc = createHouse(
        name: 'a',
        width: 12000,
        depth: 10000,
        columns: 2,
        rows: 2,
        timestamp: '2026-11-04T00:00:00Z',
        newId: () => 'h${n++}');
    expect(_next(doc)!.id, startsWith('R09'));
  });

  test('nothing to do is no step', () {
    var doc = _do(_house(), 'SetFoundation', {'field': 'height', 'value': 1200});
    doc = _do(doc, 'SetCost', {'region': 'almaty'});
    expect(nextStep(doc, const []), isNull);
  });

  test('the reason is one sentence, and every layout rule has its action', () {
    for (final kind in houseTemplates.keys) {
      var n = 0;
      final doc = createTemplate(kind, '2026-11-04T00:00:00Z', () => 't${n++}');
      for (final f in _found(doc)) {
        expect(f.step.reason, isNot(contains('。')), reason: f.code);
        expect(f.step.reason, isNotEmpty, reason: f.code);
      }
    }
    for (final r in ruleCatalog) {
      expect(actionFor(r.id), isNotEmpty, reason: r.id);
    }
  });
}
