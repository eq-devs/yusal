import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/document/site_records.dart';
import 'package:yusal/features/editor/engine/core/history/design_history.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';

void main() {
  var n = 0;
  final ctx = CommandContext(
      newId: () => 'r${n++}', now: () => '2026-12-29T00:00:00Z');
  late DesignHistory h;
  void edit(String kind, Map<String, dynamic> args) {
    final r = executeCommand(
        extractDesignState(h.present), DesignCommand(kind, args), ctx);
    h.commit(composeDocument(h.present.meta, (r as Applied).newState));
  }

  setUp(() => h = DesignHistory(createKazakhTemplate(ctx.now(), ctx.newId)));
  CostSpec cost() => h.present.extras.cost;
  void rename(String name) => edit(
      'RenameFloor', {'floorId': h.present.floors.first.id, 'value': name});
  String name() => h.present.floors.first.name;

  test('undo takes back the drawing and leaves what is paid', () {
    final was = name();
    rename('A');
    edit('SetCost', {'paidStage': 'found', 'paid': 500000});
    edit('SetCost', {'ownedKey': 'brick', 'owned': true});
    edit('SetStage', {'stageKey': 'found', 'status': StageStatus.done});
    final schedule = h.present.extras.schedule;
    expect(h.undoDepth, 1, reason: 'records are no steps');
    h.undo();
    expect(name(), was);
    expect(cost().paid, {'found': 500000});
    expect(cost().owned, ['brick']);
    expect(h.present.extras.schedule, schedule);
    h.redo();
    expect(name(), 'A');
    expect(cost().paid, {'found': 500000});
  });

  test('paid after an undo: redo is still there and keeps it', () {
    rename('A');
    h.undo();
    edit('SetCost', {'paidStage': 'found', 'paid': 7});
    expect(h.canRedo, isTrue);
    h.redo();
    expect((name(), cost().paid['found']), ('A', 7));
  });

  test('undo and an older version keep the same records', () {
    final old = h.present;
    rename('A');
    edit('SetCost', {'paidStage': 'walls', 'paid': 9});
    final now = h.present;
    h.undo();
    expect(extractDesignState(h.present),
        extractDesignState(withSiteRecords(old, now)));
  });

  test('a change of currency is undone while no sum is written down', () {
    edit('SetCost', {'currency': Currency.cny});
    h.undo();
    expect(cost().currency, isNot(Currency.cny));
    edit('SetCost', {'currency': Currency.kzt});
    edit('SetCost', {'paidStage': 'found', 'paid': 7});
    h.undo();
    // 7 tenge stay tenge.
    expect((cost().currency, cost().paid['found']), (Currency.kzt, 7));
  });
}
