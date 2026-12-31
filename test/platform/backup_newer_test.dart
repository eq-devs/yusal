// The other phone saved a newer house: this one takes it, and never offers
// its own older one in its place.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/backup/page.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/backup/state/backup.dart' show takeNewer;
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';

class _Cloud implements BackupRepository {
  _Cloud(this.kept);
  BackupRecord kept;
  int uploads = 0;

  @override
  Future<List<BackupRecord>> backups() async => [kept];
  @override
  Future<BackupRecord?> backup(String id) async => kept;
  @override
  Future<BackupRecord> upload(
      {required String projectId,
      required String name,
      required String houseText,
      required String designUpdatedAt,
      String? expectedPreviousUpdatedAt,
      bool quiet = false}) async {
    uploads++;
    return kept;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late ProjectStore store;
  late String id;
  late _Cloud cloud;

  HouseDocument named(HouseDocument d, String name, String at) =>
      composeDocument(
          Meta(name: name, createdAt: d.meta.createdAt, updatedAt: at),
          extractDesignState(d));

  /// The two phones were one at [synced]; the other has saved since.
  Future<void> begin(WidgetTester t, {bool changedHere = false}) async {
    appLang = AppLang.zh;
    t.view.physicalSize = const Size(390, 600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var n = 0;
    final before = ProjectStore.app;
    addTearDown(() => ProjectStore.app = before);
    store = ProjectStore(fileSystem: MemoryFiles());
    final doc = createHouse(
        name: '河边的家',
        width: 10000,
        depth: 13000,
        columns: 1,
        rows: 1,
        timestamp: '2026-12-01T00:00:00Z',
        newId: () => 'n${n++}');
    SharedPreferences.setMockInitialValues({});
    id = await store.createProject(doc);
    await store.listProjects();
    await BackupMarks.write(id,
        changedHere ? '2026-11-01T00:00:00Z' : doc.meta.updatedAt,
        account: null);
    final newer = named(doc, '河边的新家', '2026-12-20T00:00:00Z');
    cloud = _Cloud(BackupRecord(
        projectId: id,
        name: newer.meta.name,
        houseText: encodeHouse(newer),
        backedUpAt: DateTime.utc(2026, 12, 20),
        designUpdatedAt: newer.meta.updatedAt));
    await t.pumpWidget(TestScope(
        repos: MockBackend(latency: Duration.zero)..signInAs(SeedIds.owner2),
        store: store,
        extra: [backupRepositoryProvider.overrideWithValue(cloud)],
        child: const MaterialApp(home: BackupPage())));
    await t.pumpAndSettle();
  }

  Finder action() => find.byType(OutlinedButton);

  testWidgets('one tap takes the newer house and keeps the old one',
      (t) async {
    await begin(t);
    expect(find.text('云端较新'), findsOneWidget);
    await t.tap(action());
    await t.pumpAndSettle();
    expect(find.text('本地和云端都改过'), findsNothing);
    expect(cloud.uploads, 0, reason: 'nothing goes over the newer copy');
    expect((await store.openProject(id)).meta.name, '河边的新家');
    final old = (await store.versions(id)).first;
    expect((await store.readVersion(id, old))!.meta.name, '河边的家');
    expect(find.text('云端较新'), findsNothing, reason: 'the row is in step');
    await t.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('taken by itself while the page was open, it does not say no',
      (t) async {
    await begin(t);
    expect(
        await takeNewer(store, id,
            mine: await store.openProject(id),
            theirs: loadHouse(utf8.encode(cloud.kept.houseText)).document!,
            account: null),
        isTrue);
    await t.tap(action());
    await t.pumpAndSettle();
    expect(find.text('本地设计未受影响'), findsNothing);
    expect(find.text('已更新，原来的在“以前的版本”里'), findsOneWidget);
    expect((await store.openProject(id)).meta.name, '河边的新家');
    await t.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a house open in the editor is not changed under it', (t) async {
    await begin(t);
    store.opened(id);
    await t.tap(action());
    await t.pumpAndSettle();
    expect((await store.openProject(id)).meta.name, '河边的家');
    expect(cloud.uploads, 0);
    expect(find.text('先关掉这个设计'), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a copy of a later version of the app changes nothing',
      (t) async {
    await begin(t);
    final text = jsonDecode(cloud.kept.houseText) as Map;
    text['schemaVersion'] = currentSchemaVersion + 1;
    cloud.kept = BackupRecord(
        projectId: id,
        name: cloud.kept.name,
        houseText: jsonEncode(text),
        backedUpAt: cloud.kept.backedUpAt,
        designUpdatedAt: cloud.kept.designUpdatedAt);
    await t.tap(action());
    await t.pumpAndSettle();
    expect(find.text('需要更新应用'), findsOneWidget);
    expect((await store.openProject(id)).meta.name, '河边的家');
    await t.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('changed on both, writing over the account comes last',
      (t) async {
    await begin(t, changedHere: true);
    await t.tap(action());
    await t.pumpAndSettle();
    expect(find.text('本地和云端都改过'), findsOneWidget);
    final tiles = t.widgetList<ListTile>(find.byType(ListTile)).toList();
    expect((tiles.first.title! as Text).data, startsWith('把云端版本恢复为副本'));
    expect((tiles.last.title! as Text).data, startsWith('用本机版本覆盖云端'));
  });
}
