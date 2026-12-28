// T38, T39: a house never disappears without a way back.
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles, MemoryOwners;
import 'support/test_scope.dart';
import 'platform/explore_test.dart' show backend;

void main() {
  var sequence = 0;
  HouseDocument house([String name = '房子']) => createHouse(
      name: name,
      width: 12000,
      depth: 10000,
      columns: 2,
      rows: 2,
      timestamp: '2026-09-30T00:00:00Z',
      newId: () => 'id${sequence++}');

  test('signed out, the houses of an account are counted, not lost',
      () async {
    String? me;
    final store =
        ProjectStore(fileSystem: MemoryFiles(), owners: MemoryOwners())
          ..currentOwner = () => me;
    await store.createProject(house());
    await store.createProject(house());
    me = 'aigerim';
    expect((await store.listProjects()).length, 2);
    me = null;
    expect(await store.listProjects(), isEmpty);
    expect(store.hiddenForAccount, 2);
    me = 'aigerim';
    expect((await store.listProjects()).length, 2);
    expect(store.hiddenForAccount, 0);
  });

  test('a deleted account gives its houses back to being signed out',
      () async {
    String? me = 'aigerim';
    final store =
        ProjectStore(fileSystem: MemoryFiles(), owners: MemoryOwners())
          ..currentOwner = () => me;
    await store.createProject(house());
    await store.createProject(house());
    await store.releaseOwner('aigerim');
    me = null;
    expect((await store.listProjects()).length, 2);
    expect(store.hiddenForAccount, 0);
  });

  test('a backup restored over newer work in the trash keeps that work',
      () async {
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(house('a'));
    // An earlier version was put aside a moment ago: it takes no other's
    // place.
    final newer = await store.saveProject(id, house('newer'));
    await store.listProjects();
    await store.deleteProject(id);
    await store.listProjects();
    expect(await store.createProject(house('backup'), id: id), id);
    expect((await store.listProjects()).single.document.meta.name, 'backup');
    expect(store.trash, isEmpty);
    final kept = await store.versions(id);
    expect((await store.readVersion(id, kept.first))!.meta.name,
        newer.meta.name);
  });

  test('work in the trash that cannot be kept is not replaced', () async {
    final files = _NoVersions();
    final store = ProjectStore(fileSystem: files);
    final id = await store.createProject(house('newer'));
    await store.listProjects();
    await store.deleteProject(id);
    await store.listProjects();
    final copy = await store.createProject(house('backup'), id: id);
    expect(copy, isNot(id));
    expect((await store.listProjects()).single.id, copy);
    expect(store.trash.single.entry.document.meta.name, 'newer');
  });

  test('a deleted house waits in the trash with its photo, and comes back',
      () async {
    final files = MemoryFiles();
    final store = ProjectStore(fileSystem: files);
    final id = await store.createProject(house('留着'));
    await store.writeSide(id, 'trace-0', [1, 2, 3]);
    await store.listProjects();
    await store.deleteProject(id);
    expect(await store.listProjects(), isEmpty);
    expect(store.trash.single.entry.id, id);
    expect(store.trash.single.daysLeft, ProjectStore.trashDays);
    await store.restoreProject(id);
    expect((await store.listProjects()).single.id, id);
    expect(store.trash, isEmpty);
    expect(await store.readSide(id, 'trace-0'), [1, 2, 3]);
  });

  test('the trash empties itself after 30 days, and can be emptied by hand',
      () async {
    final files = MemoryFiles();
    final store = ProjectStore(fileSystem: files);
    final old = await store.createProject(house());
    final fresh = await store.createProject(house());
    await store.deleteProject(old);
    await store.deleteProject(fresh);
    files.sides['$old/trashed'] = utf8.encode(DateTime.now()
        .toUtc()
        .subtract(const Duration(days: 31))
        .toIso8601String());
    await store.listProjects();
    expect(files.documents.containsKey(old), isFalse);
    expect([for (final t in store.trash) t.entry.id], [fresh]);
    await store.purgeProject(fresh);
    expect(files.documents, isEmpty);
    expect(store.trash, isEmpty);
  });

  test('a house restored from its backup over the trash is in the list again',
      () async {
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(house());
    await store.listProjects();
    await store.deleteProject(id);
    await store.listProjects();
    await store.createProject(house(), id: id);
    expect((await store.listProjects()).single.id, id);
  });

  test('a house keeps earlier versions, a stretch of work apart', () async {
    final files = MemoryFiles();
    final store = ProjectStore(fileSystem: files);
    final first = house('第一版');
    final id = await store.createProject(first);
    await store.listProjects();
    // Saved over the copy made at creation (2026-09-30): kept.
    await store.saveProject(id, house('第二版'));
    // Saved again a moment later: the same stretch of work, not kept.
    await store.saveProject(id, house('第三版'));
    final versions = await store.versions(id);
    expect(versions.length, 1);
    expect((await store.readVersion(id, versions.single))!.meta.name, '第一版');
    expect(await store.restoreVersion(id, versions.single), isTrue);
    expect((await store.openProject(id)).meta.name, '第一版');
  });

  test('going back keeps what is there now, however recent', () async {
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(house('第一版'));
    await store.listProjects();
    await store.saveProject(id, house('第二版'));
    // Not half an hour since a version was kept.
    await store.saveProject(id, house('第三版'));
    final first = (await store.versions(id)).single;
    expect(await store.restoreVersion(id, first), isTrue);
    final kept = await store.versions(id);
    expect((await store.readVersion(id, kept.first))!.meta.name, '第三版');
    // And from there, forward again.
    expect(await store.restoreVersion(id, kept.first), isTrue);
    expect((await store.openProject(id)).meta.name, '第三版');
  });

  test('going back does not undo what was paid and received', () async {
    final store = ProjectStore(fileSystem: MemoryFiles());
    HouseDocument with_(HouseDocument doc, CostSpec cost) => HouseDocument(
        meta: doc.meta,
        defaults: doc.defaults,
        footprint: doc.footprint,
        axes: doc.axes,
        floors: doc.floors,
        roof: doc.roof,
        extras: doc.extras.copyWith(cost: cost));
    final then = with_(house('第一版'), CostSpec(prices: const {'brick': 60}));
    final id = await store.createProject(then);
    await store.listProjects();
    final events = [
      const SiteEvent(
          id: 'e1',
          kind: SiteEventKind.receive,
          date: '2026-12-01',
          item: 'cement',
          quantity: 500)
    ];
    await store.saveProject(
        id,
        with_(
            house('第二版'),
            CostSpec(
                prices: const {'brick': 99},
                paid: const {'walls': 250000},
                details: CostDetails(events: events))));
    final version = (await store.versions(id)).single;
    expect(await store.restoreVersion(id, version), isTrue);
    final cost = (await store.openProject(id)).extras.cost;
    expect(cost.prices, {'brick': 60});
    expect(cost.paid, {'walls': 250000});
    expect(cost.details.events.map((e) => e.id), ['e1']);
  });

  test('versions are capped and the oldest go first', () async {
    final files = MemoryFiles();
    final store = ProjectStore(fileSystem: files);
    final id = await store.createProject(house());
    await store.listProjects();
    for (var i = 0; i < ProjectStore.versionsKept + 3; i++) {
      // Each stretch of work starts after the last version has aged.
      final list = await store.versions(id);
      if (list.isNotEmpty) {
        final old = list.first;
        list[0] = ProjectVersion(old.file, old.savedAt,
            old.keptAt.subtract(ProjectStore.versionGap));
      }
      await store.saveProject(id, house('v$i'));
    }
    final versions = await store.versions(id);
    expect(versions.length, ProjectStore.versionsKept);
    final kept =
        files.sides.keys.where((k) => k.startsWith('$id/version-')).length;
    expect(kept, ProjectStore.versionsKept);
  });

  test('a damaged file can go back to its last version', () async {
    final files = MemoryFiles();
    final store = ProjectStore(fileSystem: files);
    final id = await store.createProject(house('好的'));
    await store.listProjects();
    await store.saveProject(id, house('改过'));
    files.documents[id] = '{broken';
    await store.listProjects();
    expect(store.corruptProjects[id], 'INVALID');
    final versions = await store.versions(id);
    expect(await store.restoreVersion(id, versions.first), isTrue);
    expect((await store.listProjects()).single.document.meta.name, '好的');
  });

  test('why a file is damaged is said in the app language, never a code',
      () {
    for (final code in ['MISSING', 'INVALID', 'UNREADABLE']) {
      expect(corruptReason(code), isNot(code));
      expect(corruptReason(code), isNotEmpty);
    }
  });

  testWidgets(
      'signed out, My houses says the houses are kept for the account '
      'and offers to sign in', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final owners = MemoryOwners();
    final store = ProjectStore(fileSystem: MemoryFiles(), owners: owners)
      ..currentOwner = () => null;
    final id = await store.createProject(house());
    owners.map = {id: 'aigerim'};
    await t.pumpWidget(testApp(backend(), store: store));
    await t.pumpAndSettle();
    await openMyHouses(t);
    expect(find.byKey(const Key('designs-hidden')), findsOneWidget);
    expect(find.textContaining('1'), findsWidgets);
    expect(find.byKey(const Key('designs-hidden-sign-in')), findsOneWidget);
  });
}

/// A disk that takes no earlier versions.
class _NoVersions extends MemoryFiles {
  @override
  Future<void> writeSide(String id, String name, List<int>? bytes) =>
      name.startsWith('version')
          ? throw StateError('disk full')
          : super.writeSide(id, name, bytes);
}
