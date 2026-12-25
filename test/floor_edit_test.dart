// T48: a floor's height and name are checked when they are changed.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_layout.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

HouseDocument twoFloors() {
  var n = 0;
  return housePlans(
          const HouseBrief(width: 8000, depth: 6000, floors: 2, bedrooms: 2),
          name: '',
          timestamp: '2026-12-25T00:00:00Z',
          newId: () => 'f${n++}')
      .first
      .document;
}

void main() {
  CommandResult run(HouseDocument doc, String kind, Map<String, dynamic> a) =>
      executeCommand(extractDesignState(doc), DesignCommand(kind, a),
          CommandContext(newId: () => 'x', now: () => '2026-12-25T00:00:00Z'));

  test('a floor needs a name, and not a whole paragraph', () {
    final doc = twoFloors();
    final id = doc.floors.first.id;
    expect(run(doc, 'RenameFloor', {'floorId': id, 'value': '  '}),
        isA<Rejected>());
    expect(run(doc, 'RenameFloor', {'floorId': id, 'value': '层' * 200}),
        isA<Rejected>());
    final ok = run(doc, 'RenameFloor', {'floorId': id, 'value': ' 一楼 '});
    expect(ok, isA<Applied>());
    expect(composeDocument(doc.meta, (ok as Applied).newState).floors.first.name,
        '一楼');
  });

  testWidgets('a height the stairs no longer fit says so at once', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final doc = twoFloors();
    final withStairs =
        doc.floors.firstWhere((f) => f.stairs.isNotEmpty).id;
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    final dynamic editor = t.state(find.byType(HouseEditor));
    // ignore: avoid_dynamic_calls
    editor.setFloorHeight(withStairs, 6000);
    await t.pump();
    expect(find.textContaining('楼梯放不下'), findsOneWidget);
    // Lower again, nothing new to say.
    await t.pumpAndSettle(const Duration(seconds: 6));
    // ignore: avoid_dynamic_calls
    editor.setFloorHeight(withStairs, 3000);
    await t.pump();
    expect(find.textContaining('楼梯放不下'), findsNothing);
  });
}
