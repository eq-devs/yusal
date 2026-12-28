// Which account each local design belongs to (project-owners in the
// preferences). A map that cannot be read must not hand every design on
// the phone to whoever signs in next, nor be overwritten by a partial one.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// Owners whose stored map cannot be read until [readable] is set.
class UnreadableOwners implements ProjectOwners {
  bool readable = false;
  Map<String, String> map = {};
  int saves = 0;
  @override
  Future<Map<String, String>?> load() async => readable ? {...map} : null;
  @override
  Future<void> save(Map<String, String> owners) async {
    saves++;
    map = {...owners};
  }
}

void main() {
  var sequence = 0;
  final doc = createHouse(
      name: '归属测试',
      width: 12000,
      depth: 10000,
      columns: 1,
      rows: 1,
      timestamp: '2026-12-01T00:00:00Z',
      newId: () => 'o${sequence++}');
  final reported = <String>[];
  setUp(() {
    reported.clear();
    FirebaseSetup.onReport = (_, __, where) => reported.add(where);
  });
  tearDown(() => FirebaseSetup.onReport = null);

  group('the stored map', () {
    test('none stored reads as empty, without a report', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await PrefsProjectOwners().load(), <String, String>{});
      expect(reported, isEmpty);
    });

    test('a readable one reads back', () async {
      SharedPreferences.setMockInitialValues({});
      await PrefsProjectOwners().save({'a': 'u1'});
      expect(await PrefsProjectOwners().load(), {'a': 'u1'});
    });

    for (final (what, text) in [
      ('not JSON', '{"a": "u1"'),
      ('not a map', '["a"]'),
      ('a map of other things', '{"a": 1}'),
    ]) {
      test('$what is unreadable (null), reported, and left as it is', () async {
        SharedPreferences.setMockInitialValues({'project-owners': text});
        expect(await PrefsProjectOwners().load(), isNull);
        expect(reported, ['project_owners.load']);
        expect(
            (await SharedPreferences.getInstance()).getString('project-owners'),
            text);
      });
    }
  });

  group('while it cannot be read', () {
    test('signing in claims nothing and writes nothing', () async {
      final owners = UnreadableOwners()
        ..map = {'other': 'bolat'}; // what is really stored
      String? me = 'aigerim';
      final files = MemoryFiles();
      // Two designs already on the phone, one of them another account's.
      await ProjectStore(fileSystem: files).createProject(doc);
      await ProjectStore(fileSystem: files).createProject(doc);
      final store = ProjectStore(fileSystem: files, owners: owners)
        ..currentOwner = () => me;

      await expectLater(store.listProjects(), throwsA(isA<StorageFailure>()));
      me = 'bolat';
      await expectLater(store.listProjects(), throwsA(isA<StorageFailure>()));
      await expectLater(store.openProject(files.documents.keys.first),
          throwsA(isA<StorageFailure>()));
      expect(owners.saves, 0, reason: 'no design was handed to anyone');
      expect(owners.map, {'other': 'bolat'});
    });

    test('a new design does not overwrite it with a partial map', () async {
      final owners = UnreadableOwners()..map = {'a': 'bolat', 'b': 'bolat'};
      final store = ProjectStore(fileSystem: MemoryFiles(), owners: owners)
        ..currentOwner = () => 'aigerim';
      await expectLater(store.createProject(doc), throwsA(isA<StorageFailure>()));
      expect(owners.saves, 0);
      expect(owners.map, {'a': 'bolat', 'b': 'bolat'});

      owners.readable = true;
      final id = await store.createProject(doc);
      expect([for (final e in await store.listProjects()) e.id], [id]);
      expect(owners.map, {'a': 'bolat', 'b': 'bolat', id: 'aigerim'});
    });
  });
}
