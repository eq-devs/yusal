// A signed-in person's houses are in the account without a tap.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/backup/state/auto_backup.dart';
import 'package:yusal/features/backup/state/backup.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/compare_card.dart';
import 'package:yusal/features/projects/pages/house_home.dart';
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

  /// What happens here while a copy is on its way.
  Future<void> Function()? meanwhile;

  @override
  Future<BackupRecord?> backup(String projectId) async {
    reads++;
    if (offline) throw const ApiFailure(ApiCodes.network);
    final found = kept[projectId];
    final then = meanwhile;
    meanwhile = null;
    await then?.call();
    return found;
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

/// A disk that can be stopped in the middle of putting a house down.
class _HeldFiles extends MemoryFiles {
  Completer<void>? hold;
  @override
  Future<void> write(String id, String text) async {
    await hold?.future;
    return super.write(id, text);
  }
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
    expect(store.notBackedUp.value, {id}, reason: 'and it is said');
    // Nor by a phone that has no memory of a sync.
    SharedPreferences.setMockInitialValues({});
    await store.listProjects();
    await settle();
    expect(cloud.kept[id], same(other));
  });

  test('once the account takes the design again nothing is said', () async {
    final id = await store.createProject(house());
    await settle();
    expect(store.notBackedUp.value, isEmpty);
    final there = cloud.kept[id]!;
    cloud.kept[id] = BackupRecord(
        projectId: id,
        name: 'phone two',
        houseText: '',
        backedUpAt: DateTime.now(),
        designUpdatedAt: '2030-01-01T00:00:00Z');
    await store.renameProject(id, 'phone one');
    await settle();
    expect(store.notBackedUp.value, {id});
    cloud.kept[id] = there;
    await store.listProjects();
    await settle();
    expect(store.notBackedUp.value, isEmpty);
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

  group('two devices, one book', () {
    // The marks of each phone are its own.
    final marks = <ProjectStore, Map<String, Object>>{};
    late ProjectStore other;
    late AutoBackup otherAuto;
    Future<void> on(ProjectStore phone) async {
      final prefs = await SharedPreferences.getInstance();
      final last = phone == store ? other : store;
      marks[last] = {for (final k in prefs.getKeys()) k: prefs.get(k)!};
      SharedPreferences.setMockInitialValues(marks[phone] ?? {});
    }

    Future<HouseDocument> pay(ProjectStore phone, String id, String entry) async {
      final doc = await phone.openProject(id);
      final r = executeCommand(
          extractDesignState(doc),
          DesignCommand('RecordSite', {
            'events': [
              {'id': entry, 'kind': 'pay', 'date': '2026-12-29', 'amount': 10}
            ]
          }),
          CommandContext(newId: () => 'x', now: () => 't'));
      return phone.saveProject(
          id, composeDocument(doc.meta, (r as Applied).newState));
    }

    Set<String> book(HouseDocument d) =>
        {for (final e in d.extras.cost.details.events) e.id};
    const all = {'a1', 'a2', 'a3', 'b1', 'b2', 'b3'};

    /// The same house on both, in step with the account. The other phone is
    /// the one in hand after it.
    Future<String> shared() async {
      auto.stop();
      auto = AutoBackup(store, cloud,
          account: () => me, rest: const Duration(hours: 1), look: Duration.zero)
        ..start();
      other = ProjectStore(fileSystem: MemoryFiles(), owners: MemoryOwners())
        ..currentOwner = () => me;
      otherAuto = AutoBackup(other, cloud,
          account: () => me, rest: const Duration(hours: 1), look: Duration.zero)
        ..start();
      addTearDown(otherAuto.stop);
      final id = await store.createProject(house());
      await settle();
      final there = loadHouse(utf8.encode(cloud.kept[id]!.houseText)).document!;
      await on(other);
      expect(await other.createProject(there, id: id), id);
      await BackupMarks.write(id, there.meta.updatedAt, account: me);
      await pumpEventQueue();
      await otherAuto.flush();
      return id;
    }

    test('three entries on each are six on both', () async {
      final id = await shared();
      await on(store);
      for (final e in ['a1', 'a2', 'a3']) {
        await pay(store, id, e);
      }
      await settle();
      await on(other);
      for (final e in ['b1', 'b2', 'b3']) {
        await pay(other, id, e);
      }
      await pumpEventQueue();
      await otherAuto.flush();
      expect(book(await other.openProject(id)), all);
      await on(store);
      await store.listProjects();
      await settle();
      expect(book(await store.openProject(id)), all);
      expect(
          book(loadHouse(utf8.encode(cloud.kept[id]!.houseText)).document!),
          all);
      // In step, nothing more goes back and forth.
      final uploads = cloud.uploads;
      for (final (phone, a) in [(other, otherAuto), (store, auto)]) {
        await on(phone);
        await phone.listProjects();
        await pumpEventQueue();
        await a.flush();
      }
      expect(cloud.uploads, uploads);
    });

    test('an entry brought in while the house is open is not saved over',
        () async {
      final id = await shared();
      final open = await other.openProject(id);
      await pay(other, id, 'b1');
      // The editor still holds the house as it was opened.
      final saved = await other.saveProject(id, open);
      expect(book(saved), {'b1'});
      expect(book(await other.openProject(id)), {'b1'});
    });

    /// What the account got from the other phone, looked for from this one.
    Future<void> look() async {
      await store.listProjects();
      await settle();
    }

    test('a house changed on the other phone alone arrives, the old one kept',
        () async {
      final id = await shared();
      await other.renameProject(id, 'Екі');
      await pumpEventQueue();
      await otherAuto.flush();
      final there = cloud.kept[id];
      await on(store);
      await look();
      expect((await store.openProject(id)).meta.name, 'Екі');
      final old = await store.versions(id);
      expect((await store.readVersion(id, old.first))!.meta.name, 'Үй');
      expect(cloud.kept[id], same(there), reason: 'nothing is sent back');
      expect(store.notBackedUp.value, isEmpty);
      // One step on, the next change goes up from here as from there.
      await store.renameProject(id, 'Үш');
      await settle();
      expect(cloud.kept[id]!.name, 'Үш');
    });

    test('a version kept a minute ago does not stop the old one being kept',
        () async {
      final id = await shared();
      await on(store);
      await store.renameProject(id, 'Бір');
      await settle();
      final mine = cloud.kept[id]!;
      await on(other);
      await other.listProjects();
      await pumpEventQueue();
      await otherAuto.flush();
      await other.renameProject(id, 'Екі');
      await pumpEventQueue();
      await otherAuto.flush();
      expect(cloud.kept[id], isNot(same(mine)));
      await on(store);
      await look();
      expect((await store.openProject(id)).meta.name, 'Екі');
      final old = await store.versions(id);
      expect((await store.readVersion(id, old.first))!.meta.name, 'Бір');
    });

    test('a house open in the editor is not changed under it', () async {
      final id = await shared();
      await other.renameProject(id, 'Екі');
      await pumpEventQueue();
      await otherAuto.flush();
      await on(store);
      store.opened(id);
      await look();
      expect((await store.openProject(id)).meta.name, 'Үй');
      store.closed(id);
      await look();
      expect((await store.openProject(id)).meta.name, 'Екі');
    });

    test('a house changed while the newer copy was on its way stays', () async {
      final id = await shared();
      await other.renameProject(id, 'Екі');
      await pumpEventQueue();
      await otherAuto.flush();
      final there = cloud.kept[id];
      await on(store);
      cloud.meanwhile = () => store.renameProject(id, 'Осында');
      await look();
      expect((await store.openProject(id)).meta.name, 'Осында');
      expect(cloud.kept[id], same(there), reason: 'both changed: asked about');
    });

    test('a house changed while two books are put together stays', () async {
      final id = await shared();
      await pay(other, id, 'b1');
      await pumpEventQueue();
      await otherAuto.flush();
      await on(store);
      await pay(store, id, 'a1');
      await pumpEventQueue();
      cloud.meanwhile = () => store.renameProject(id, 'Осында');
      await auto.flush();
      final now = await store.openProject(id);
      expect(now.meta.name, 'Осында');
      expect(book(now), contains('a1'));
    });

    test('a house changed too is left to the user, its entries here kept',
        () async {
      final id = await shared();
      await on(store);
      await pay(store, id, 'a1');
      await settle();
      final there = cloud.kept[id];
      await on(other);
      await pay(other, id, 'b1');
      await other.renameProject(id, 'Екі');
      await pumpEventQueue();
      await otherAuto.flush();
      expect(cloud.kept[id], same(there));
      expect(book(await other.openProject(id)), {'b1'});
    });
  });

  group('while the newer copy is put in place', () {
    late _HeldFiles files;
    late String id;

    /// The microtasks done, in a widget test too.
    Future<void> rest() async {
      for (var i = 0; i < 100; i++) {
        await Future<void>.value();
      }
    }

    String room(HouseDocument d) => d.floors.first.rooms.first.name;
    HouseDocument account() =>
        loadHouse(utf8.encode(cloud.kept[id]!.houseText)).document!;

    /// The other phone, in step, names the first room [name] and saves [at].
    Future<void> namedThere(String name, String at) async {
      final doc = account();
      final r = executeCommand(
          extractDesignState(doc),
          DesignCommand('RenameRoom',
              {'roomId': doc.floors.first.rooms.first.id, 'value': name}),
          CommandContext(newId: () => 'x', now: () => 't')) as Applied;
      final next = composeDocument(
          Meta(
              name: doc.meta.name,
              createdAt: doc.meta.createdAt,
              updatedAt: at),
          r.newState);
      cloud.kept[id] = BackupRecord(
          projectId: id,
          name: next.meta.name,
          houseText: encodeHouse(next),
          backedUpAt: DateTime.now(),
          designUpdatedAt: next.meta.updatedAt);
      await store.listProjects();
      await rest();
    }

    /// The house is in step, then the other phone names its first room. In
    /// a widget test [t] is a phone.
    Future<void> newerThere([WidgetTester? t]) async {
      t?.view.physicalSize = const Size(390, 844);
      t?.view.devicePixelRatio = 1;
      if (t != null) addTearDown(t.view.reset);
      auto.stop();
      files = _HeldFiles();
      store = ProjectStore(fileSystem: files, owners: MemoryOwners())
        ..currentOwner = () => me;
      auto = AutoBackup(store, cloud,
          account: () => me, rest: const Duration(hours: 1), look: Duration.zero)
        ..start();
      id = await store.createProject(createHouse(
          name: 'Үй',
          width: 12000,
          depth: 10000,
          columns: 1,
          rows: 1,
          initialRoom: true,
          timestamp: '2026-12-28T00:00:00Z',
          newId: () => 'id${n++}'));
      await rest();
      await auto.flush();
      await namedThere('Олардікі', '2026-12-31T00:00:00.000Z');
    }

    Future<void> end(WidgetTester t) async {
      auto.stop();
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
    }

    testWidgets('a house opened just before is not saved over it', (t) async {
      await newerThere(t);
      await t.pumpWidget(
          ProviderScope(child: MaterialApp(home: HouseHome(store: store))));
      await t.pumpAndSettle();
      final home = t.state(find.byType(HouseHome)) as DesignList;
      // Read, and its page not yet drawn.
      unawaited(home.open(home.projects.single));
      await rest();
      await auto.flush();
      await t.pumpAndSettle();
      final editor = t.state<HouseEditorState>(find.byType(HouseEditor));
      editor.runDesign('RenameRoom', {
        'roomId': editor.history.present.floors.first.rooms.first.id,
        'value': 'Менікі'
      });
      await t.pump();
      await editor.saveNow();
      await rest();
      await auto.flush();
      expect(room(account()), 'Олардікі');
      expect(store.notBackedUp.value, {id}, reason: 'both changed: asked');
      // Closed, it can be taken again.
      await t.pageBack();
      await t.pumpAndSettle();
      expect(store.isOpen(id), isFalse);
      await end(t);
    });

    testWidgets('a house opened in the middle opens as the newer one',
        (t) async {
      await newerThere(t);
      await t.pumpWidget(
          ProviderScope(child: MaterialApp(home: HouseHome(store: store))));
      await t.pumpAndSettle();
      final home = t.state(find.byType(HouseHome)) as DesignList;
      files.hold = Completer();
      final sending = auto.flush();
      await rest();
      unawaited(home.open(home.projects.single));
      await rest();
      files.hold!.complete();
      files.hold = null;
      await sending;
      await t.pumpAndSettle();
      final editor = t.state<HouseEditorState>(find.byType(HouseEditor));
      expect(room(editor.history.present), 'Олардікі');
      await end(t);
    });

    /// [change] asked for while the newer house is being written down.
    Future<void> inTheMiddle(Future<Object?> Function() change) async {
      files.hold = Completer();
      final sending = auto.flush();
      await rest();
      final done = change();
      await rest();
      files.hold!.complete();
      files.hold = null;
      await sending;
      await done;
      await rest();
      await auto.flush();
    }

    test('a name given in the middle goes to the newer one', () async {
      await newerThere();
      await inTheMiddle(() => store.renameProject(id, 'Жаңа ат'));
      final there = account();
      expect((there.meta.name, room(there)), ('Жаңа ат', 'Олардікі'));
      expect(room(await store.openProject(id)), 'Олардікі');
    });

    test('an older version put back in the middle keeps the newer one',
        () async {
      await newerThere();
      await auto.flush();
      final old = (await store.versions(id)).single;
      await namedThere('Соңғы', '2027-01-01T00:00:00.000Z');
      await store.listProjects();
      await rest();
      await inTheMiddle(() => store.restoreVersion(id, old));
      expect(room(await store.openProject(id)), isNot('Соңғы'));
      expect([
        for (final v in await store.versions(id))
          room((await store.readVersion(id, v))!)
      ], contains('Соңғы'));
    });

    test('one who signs in after another is looked for at once', () async {
      await newerThere();
      auto.stop();
      auto = attach();
      me = 'bolat';
      await store.createProject(house());
      await store.listProjects();
      await rest();
      me = 'aigerim';
      await store.listProjects();
      await rest();
      await auto.flush();
      expect(room(await store.openProject(id)), 'Олардікі');
    });

    testWidgets('the house compared with opens as it is now', (t) async {
      await newerThere(t);
      final mine = house('Екінші');
      final second = await store.createProject(mine);
      await t.pumpWidget(ProviderScope(
          child: MaterialApp(
              home: HouseEditor(
                  entry: ProjectEntry(second, mine),
                  store: store,
                  compareWithId: id))));
      await t.pumpAndSettle();
      await auto.flush();
      final editor = t.state<HouseEditorState>(find.byType(HouseEditor));
      unawaited(editor.openCompared());
      await t.pumpAndSettle();
      final now = t.state<HouseEditorState>(find.byType(HouseEditor));
      expect(now.widget.entry.id, id);
      expect(room(now.history.present), 'Олардікі');
      await end(t);
    });
  });

  test('an older version and a copy from the trash keep every entry', () async {
    HouseDocument paid(HouseDocument d, String id) => composeDocument(
        d.meta,
        (executeCommand(
                extractDesignState(d),
                DesignCommand('RecordSite', {
                  'events': [
                    {'id': id, 'kind': 'pay', 'date': '2026-12-29', 'amount': 1}
                  ]
                }),
                CommandContext(newId: () => 'x', now: () => 't')) as Applied)
            .newState);
    Set<String> book(HouseDocument d) =>
        {for (final e in d.extras.cost.details.events) e.id};
    final first = house();
    final id = await store.createProject(first);
    await store.saveProject(id, paid(first, 'e1'));
    await store.restoreVersion(id, (await store.versions(id)).first);
    expect(book(await store.openProject(id)), {'e1'});
    await store.deleteProject(id);
    expect(await store.createProject(paid(first, 'e2'), id: id), id);
    expect(book(await store.openProject(id)), {'e1', 'e2'});
  });
}
