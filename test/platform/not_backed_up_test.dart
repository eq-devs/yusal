// A design the account did not take says so where the design is.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/backup/page.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/test_scope.dart';

void main() {
  late ProjectStore store;
  late String id;
  late HouseDocument doc;

  // Made in the test's own zone, or its clock never sees the store.
  Future<void> begin() async {
    SharedPreferences.setMockInitialValues({});
    appLang = AppLang.zh;
    var n = 0;
    store = ProjectStore(fileSystem: MemoryFiles());
    doc = createHouse(
        name: '河边的家',
        width: 10000,
        depth: 13000,
        columns: 1,
        rows: 1,
        timestamp: '2026-11-04T00:00:00Z',
        newId: () => 'test_${n++}');
    id = await store.createProject(doc);
  }

  void size(WidgetTester t, Size s) {
    t.view.physicalSize = s;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
  }

  testWidgets('its card says so and opens the page that settles it',
      (t) async {
    await begin();
    size(t, const Size(400, 900));
    await t.pumpWidget(
        testApp(MockBackend(latency: Duration.zero), store: store));
    await t.pumpAndSettle();
    await openMyHouses(t);
    final mark = find.byKey(Key('design-not-backed-up-$id'));
    expect(mark, findsNothing);
    store.setBackedUp(id, false);
    await t.pumpAndSettle();
    expect(find.descendant(of: mark, matching: find.text('未备份')),
        findsOneWidget);
    expect(t.getSize(mark).height, greaterThanOrEqualTo(44));
    await t.tap(mark);
    // The page then waits for the account, which is not here.
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(BackupPage), findsOneWidget);
  });

  for (final (name, s) in [
    ('phone', const Size(390, 844)),
    ('narrow phone', const Size(320, 640)),
    ('desktop', const Size(1400, 900)),
  ]) {
    testWidgets('the editor says so beside the save state: $name', (t) async {
      await begin();
      size(t, s);
      await t.pumpWidget(ProviderScope(
          child: MaterialApp(
              home: HouseEditor(entry: ProjectEntry(id, doc), store: store))));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('not-backed-up')), findsNothing);
      store.setBackedUp(id, false);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('not-backed-up')), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    });
  }
}
