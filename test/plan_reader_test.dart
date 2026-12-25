// T47: a screen reader finds each room on the plan by name and area, and
// a double tap selects it.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

void main() {
  testWidgets('each room on the plan is read by name and area, and selected',
      (t) async {
    final handle = t.ensureSemantics();
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc =
        createTemplate('three', '2026-11-15T00:00:00Z', () => 'id${n++}');
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    final room = doc.floors.first.rooms.first;
    final reader = find.byKey(ValueKey('room-reader-${room.id}'));
    expect(reader, findsOneWidget);
    final node = t.getSemantics(reader);
    expect(node.label, contains(room.name));
    expect(node.label, contains('㎡'));
    t.binding.renderViews.first.owner!.semanticsOwner!
        .performAction(node.id, SemanticsAction.tap);
    await t.pumpAndSettle();
    final dynamic editor = t.state(find.byType(HouseEditor));
    // ignore: avoid_dynamic_calls
    expect(editor.selectedRoomId, room.id);
    handle.dispose();
  });

  testWidgets('the professional pages switch says whether it is on',
      (t) async {
    final handle = t.ensureSemantics();
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final doc =
        createTemplate('three', '2026-11-15T00:00:00Z', () => 'id${n++}');
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(doc);
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
    await t.pumpAndSettle();
    await t.tap(find.text('造价与施工'));
    await t.pumpAndSettle();
    final pro = find.byKey(const ValueKey('pro-pages'));
    expect(pro, findsOneWidget);
    expect(
        t.getSemantics(pro),
        isSemantics(hasToggledState: true, isToggled: false, isButton: true));
    handle.dispose();
  });
}
