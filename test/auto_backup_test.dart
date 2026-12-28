// A signed-in person's houses are in the account without a tap.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/backup/state/auto_backup.dart';
import 'package:yusal/features/backup/state/backup.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles, MemoryOwners;

/// The server's rules for one account at a time, and what it was asked.
class _Cloud implements BackupRepository {
  final kept = <String, BackupRecord>{};
  int uploads = 0;
  int reads = 0;
  bool offline = false;

  /// The next upload is stored, but its answer is lost.
  bool loseAnswer = false;

  @override
  Future<BackupRecord?> backup(String projectId) async {
    reads++;
    if (offline) throw const ApiFailure(ApiCodes.network);
    return kept[projectId];
  }

  @override
  Future<BackupRecord> upload(
      {required String projectId,
      required String name,
      required String houseText,
      required String designUpdatedAt,
      String? expectedPreviousUpdatedAt,
      bool quiet = false}) async {
    expect(quiet, isTrue, reason: 'open pages are not made to reload');
    if (offline) throw const ApiFailure(ApiCodes.network);
    final old = kept[projectId];
    if (old != null && old.designUpdatedAt != expectedPreviousUpdatedAt) {
      throw const ApiFailure(ApiCodes.conflict);
    }
    uploads++;
    final record = kept[projectId] = BackupRecord(
        projectId: projectId,
        name: name,
        houseText: houseText,
        backedUpAt: DateTime.now(),
        designUpdatedAt: designUpdatedAt);
    if (loseAnswer) {
      loseAnswer = false;
      throw const ApiFailure(ApiCodes.network);
    }
    return record;
  }

  @override
  Future<List<BackupRecord>> backups() async => [...kept.values];
  @override
  Future<DateTime?> lastBackedUp() async => null;
}

void main() {
  late _Cloud cloud;
  late ProjectStore store;
  late AutoBackup auto;
  String? me;
  var n = 0;

  HouseDocument house([String name = 'Үй']) => createHouse(
      name: name,
      width: 12000,
      depth: 10000,
      columns: 2,
      rows: 2,
      timestamp: '2026-12-28T00:00:00Z',
      newId: () => 'id${n++}');

  AutoBackup attach({Duration rest = const Duration(hours: 1)}) =>
      AutoBackup(store, cloud,
          account: () => me, rest: rest, retry: const Duration(milliseconds: 20))
        ..start();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    cloud = _Cloud();
    me = 'aigerim';
    store = ProjectStore(fileSystem: MemoryFiles(), owners: MemoryOwners())
      ..currentOwner = () => me;
    auto = attach();
  });
  tearDown(() => auto.stop());

  /// Lets the store's callbacks finish, then sends.
  Future<void> settle() async {
    await pumpEventQueue();
    await auto.flush();
  }

  test('a new house and its last save reach the account', () async {
    final id = await store.createProject(house());
    await settle();
    expect(cloud.kept[id]!.name, 'Үй');
    await store.renameProject(id, 'Бір');
    await store.renameProject(id, 'Екі');
    await settle();
    expect(cloud.kept[id]!.name, 'Екі');
    expect(cloud.uploads, 2, reason: 'two saves in a row go up as one');
  });

  test('an upload starts by itself once the hand rests', () async {
    auto.stop();
    auto = attach(rest: const Duration(milliseconds: 20));
    final id = await store.createProject(house());
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(cloud.kept, contains(id));
  });

  test('signed out nothing is sent; signing in sends what was made', () async {
    me = null;
    final id = await store.createProject(house());
    await settle();
    expect(cloud.kept, isEmpty);
    me = 'aigerim';
    await store.listProjects();
    await settle();
    expect(cloud.kept, contains(id));
  });

  test('a house already in the account asks the server nothing', () async {
    await store.createProject(house());
    await settle();
    final reads = cloud.reads;
    await store.listProjects();
    await settle();
    expect((cloud.uploads, cloud.reads), (1, reads));
  });

  test('a copy changed on another device is never written over', () async {
    final id = await store.createProject(house());
    await settle();
    final other = BackupRecord(
        projectId: id,
        name: 'phone two',
        houseText: '',
        backedUpAt: DateTime.now(),
        designUpdatedAt: '2030-01-01T00:00:00Z');
    cloud.kept[id] = other;
    await store.renameProject(id, 'phone one');
    await settle();
    expect(cloud.kept[id], same(other));
    // Nor by a phone that has no memory of a sync.
    SharedPreferences.setMockInitialValues({});
    await store.listProjects();
    await settle();
    expect(cloud.kept[id], same(other));
  });

  test('a lost connection tries again by itself', () async {
    cloud.offline = true;
    final id = await store.createProject(house());
    await settle();
    expect(cloud.kept, isEmpty);
    cloud.offline = false;
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(cloud.kept, contains(id));
  });

  test("an upload whose answer was lost is not taken for another device's",
      () async {
    final id = await store.createProject(house());
    await settle();
    await store.renameProject(id, 'Бір');
    await pumpEventQueue();
    cloud.loseAnswer = true;
    await auto.flush();
    // The app was closed before it tried again; the next run saves anew.
    auto.stop();
    auto = attach();
    await store.renameProject(id, 'Екі');
    await settle();
    expect(cloud.kept[id]!.name, 'Екі');
  });

  test("another account is not sent, nor takes over, the first one's house",
      () async {
    final id = await store.createProject(house());
    await pumpEventQueue();
    me = 'bolat';
    await store.listProjects();
    await settle();
    expect(cloud.kept, isEmpty);
    // Handed back by a deleted account, it joins the next one, which has
    // no copy of it yet.
    me = 'aigerim';
    await store.listProjects();
    await settle();
    cloud.kept.clear();
    await store.releaseOwner('aigerim');
    me = 'bolat';
    await store.listProjects();
    await settle();
    expect(cloud.kept, contains(id));
    expect(await BackupMarks.read(id, account: 'bolat'), isNotNull);
  });
}
