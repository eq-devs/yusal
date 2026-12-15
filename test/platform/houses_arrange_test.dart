import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/projects/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/test_scope.dart';

Future<ProjectStore> _open(WidgetTester t, {double width = 400}) async {
  SharedPreferences.setMockInitialValues({});
  appLang = AppLang.en;
  addTearDown(() => appLang = AppLang.zh);
  t.view.physicalSize = Size(width, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final store = ProjectStore(fileSystem: MemoryFiles(), keepOrder: true);
  var id = 0;
  for (final (i, name) in ['First', 'Second', 'Third'].indexed) {
    await store.createProject(createHouse(
        name: name,
        width: 10000,
        depth: 13000,
        columns: 1,
        rows: 1,
        // The third is the last changed, so it lists first.
        timestamp: '2026-11-0${4 + i}T00:00:00Z',
        newId: () => 'test_${id++}'));
  }
  await t.pumpWidget(
      testApp(MockBackend(latency: Duration.zero), store: store));
  await t.pumpAndSettle();
  // Icons with tooltips on a phone, a labelled rail on a wide screen.
  final tab = find.byTooltip('My houses');
  await t.tap(
      tab.evaluate().isEmpty ? find.text('My houses').last : tab);
  await t.pumpAndSettle();
  return store;
}

List<String> _names(WidgetTester t) {
  final found = {
    for (final name in ['First', 'Second', 'Third'])
      // In My houses: a phone's home page behind it names them too.
      name: t
          .getTopLeft(find
              .descendant(
                  of: find.byType(ProjectsPage), matching: find.text(name))
              .first)
          .dy
  };
  return found.keys.toList()..sort((a, b) => found[a]!.compareTo(found[b]!));
}

void main() {
  testWidgets('a design is dragged by its grip to a new place, and stays',
      (t) async {
    final store = await _open(t);
    expect(_names(t), ['Third', 'Second', 'First']);
    final grips = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('design-grip-'));
    expect(grips, findsNWidgets(3));
    final from = t.getCenter(grips.first);
    final to = t.getCenter(grips.last);
    final drag = await t.startGesture(from);
    await t.pump(const Duration(milliseconds: 100));
    for (var i = 1; i <= 10; i++) {
      await drag.moveTo(Offset.lerp(from, to + const Offset(0, 60), i / 10)!);
      await t.pump(const Duration(milliseconds: 30));
    }
    await drag.up();
    await t.pumpAndSettle();
    expect(_names(t), ['Second', 'First', 'Third']);
    // Kept: the store lists them the same way the next time.
    final again = await store.listProjects();
    expect([for (final e in again) e.document.meta.name],
        ['Second', 'First', 'Third']);
    expect(t.takeException(), isNull);
  });

  testWidgets('a design is renamed where its name is', (t) async {
    final store = await _open(t);
    await t.tap(find.byTooltip('Design actions').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Rename'));
    await t.pumpAndSettle();
    final field = find.byKey(const Key('design-name-field'));
    expect(field, findsOneWidget);
    await t.enterText(field, 'Summer house');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(field, findsNothing);
    expect(find.text('Summer house'), findsWidgets);
    expect(find.text('Third'), findsNothing);
    expect([for (final e in await store.listProjects()) e.document.meta.name],
        contains('Summer house'));
    expect(t.takeException(), isNull);
  });

  testWidgets('wide screens keep the grid and have no grips', (t) async {
    await _open(t, width: 1200);
    expect(
        find.byWidgetPredicate((w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith('design-grip-')),
        findsNothing);
    expect(t.takeException(), isNull);
  });
}
