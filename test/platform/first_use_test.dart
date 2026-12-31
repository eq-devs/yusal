// The first use: a house and what it costs before anyone is asked who they
// are, and the houses of the account found again on a new phone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/auth/page.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles, MemoryOwners;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart' show SeedIds;
import '../support/test_scope.dart';
import '../tabs.dart';
import 'explore_test.dart' show showing;
import 'ux_round_test.dart' show phone;

/// The app on a phone where each design belongs to an account, as it does
/// outside the tests.
Future<(MockBackend, ProjectStore, MemoryOwners)> _start(WidgetTester t,
    {String? as}) async {
  SharedPreferences.setMockInitialValues({});
  appLang = AppLang.zh;
  t.view.physicalSize = phone;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final b = MockBackend(latency: Duration.zero);
  if (as != null) b.signInAs(as);
  final owners = MemoryOwners();
  final store = ProjectStore(fileSystem: MemoryFiles(), owners: owners)
    ..currentOwner = () => b.currentAccount?.id;
  await t.pumpWidget(testApp(b, store: store));
  await t.pumpAndSettle();
  return (b, store, owners);
}

/// From the main button of home to the house open in the design tool.
Future<void> _raise(WidgetTester t) async {
  await t.tap(find.byKey(const Key('home-new')));
  await t.pumpAndSettle();
  await t.ensureVisible(find.byKey(const Key('wizard-go')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const Key('wizard-go')));
  await t.pumpAndSettle();
  if (find.byKey(const Key('plan-0')).evaluate().isNotEmpty) {
    await t.tap(find.byKey(const Key('plan-0')));
    await t.pumpAndSettle();
  }
}

void main() {
  testWidgets(
      'offline and signed out, the main button leads to a house and its cost',
      (t) async {
    final (b, store, _) = await _start(t);
    b.simulateOffline = true;
    await _raise(t);
    expect(showing<LoginPage>(t), isFalse);
    expect(showing<HouseEditor>(t), isTrue);
    expect(await store.listProjects(), hasLength(1));
    await openTab(t, 'cost');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('cost-total')), findsWidgets);
    expect(showing<LoginPage>(t), isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('a house made signed out is there once after signing in',
      (t) async {
    final (b, store, owners) = await _start(t);
    await _raise(t);
    final id = (await store.listProjects()).single.id;
    // Signed in from the open house, as when it is sent to a builder.
    b.signInAs(SeedIds.owner);
    await t.pumpAndSettle();
    final mine = await store.listProjects();
    expect([for (final p in mine) p.id], [id]);
    expect(await owners.load(), {id: SeedIds.owner});
    expect(showing<HouseEditor>(t), isTrue);
    expect(t.takeException(), isNull);
  });

  test('a save while the account is still taking the house is not refused',
      () async {
    String? me;
    final owners = MemoryOwners();
    final store = ProjectStore(fileSystem: MemoryFiles(), owners: owners)
      ..currentOwner = () => me;
    var n = 0;
    final id = await store.createProject(createHouse(
        name: 'Үй',
        width: 10000,
        depth: 8000,
        columns: 1,
        rows: 1,
        timestamp: '2026-12-31T00:00:00Z',
        newId: () => 's${n++}'));
    // Signed in, saved before the list was read again.
    me = 'aigerim';
    final doc = await store.openProject(id);
    await store.saveProject(id, doc);
    expect([for (final p in await store.listProjects()) p.id], [id]);
    expect(await owners.load(), {id: 'aigerim'});
    // Another account still can't touch it.
    me = 'bolat';
    await expectLater(
        store.openProject(id), throwsA(isA<StorageFailure>()));
    expect(await store.listProjects(), isEmpty);
  });
}
