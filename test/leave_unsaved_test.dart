// T44: when storage refuses every save, back still has a way out.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/util/edits.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

void main() {
  testWidgets(
      'back with a save that keeps failing asks: wait, export, or leave',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final files = MemoryFiles();
    final store = ProjectStore(fileSystem: files);
    final doc = createTemplate('three', '2026-11-15T00:00:00Z', () => 'id${n++}');
    final id = await store.createProject(doc);
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(navigatorKey: nav, home: const Scaffold())));
    nav.currentState!.push(MaterialPageRoute<void>(
        builder: (_) =>
            HouseEditor(entry: ProjectEntry(id, doc), store: store)));
    await t.pumpAndSettle();
    files.failWrites = true;
    t.state<HouseEditorState>(find.byType(HouseEditor)).action('SetCost', {'contingencyPct': 12});
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('leave-unsaved')), findsOneWidget);
    await t.tap(find.byKey(const Key('leave-unsaved-wait')));
    await t.pumpAndSettle();
    expect(find.byType(HouseEditor), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('leave-unsaved-drop')));
    await t.pumpAndSettle();
    expect(find.byType(HouseEditor), findsNothing);
    expect(t.takeException(), isNull);
  });
}
