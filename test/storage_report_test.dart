import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// Files whose reads of one design and whose side files fail.
class FailingFiles extends MemoryFiles {
  String? unreadable;
  bool failSides = false;
  @override
  Future<String?> read(String id) async {
    if (id == unreadable) {
      throw const StorageFailure('PERMISSION_DENIED', 'Injected failure');
    }
    return super.read(id);
  }

  @override
  Future<List<int>?> readSide(String id, String name) async {
    if (failSides) throw const StorageFailure('IO_ERROR', 'Injected failure');
    return super.readSide(id, name);
  }

  @override
  Future<void> writeSide(String id, String name, List<int>? bytes) async {
    if (failSides) throw const StorageFailure('NO_SPACE', 'Injected failure');
    return super.writeSide(id, name, bytes);
  }
}

/// A failing read or write of a design is reported, and the store answers
/// as it always did.
void main() {
  var sequence = 0;
  final doc = createHouse(
      name: '报告测试',
      width: 12000,
      depth: 10000,
      columns: 2,
      rows: 2,
      timestamp: '2026-09-30T00:00:00Z',
      newId: () => 'r${sequence++}');
  final reported = <String>[];
  setUp(() {
    reported.clear();
    FirebaseSetup.onReport = (_, __, where) => reported.add(where);
  });
  tearDown(() => FirebaseSetup.onReport = null);

  test('an unreadable design is reported and still listed as broken', () async {
    final files = FailingFiles();
    final store = ProjectStore(fileSystem: files);
    final good = await store.createProject(doc);
    final bad = await store.createProject(doc);
    files.unreadable = bad;
    expect((await store.listProjects()).single.id, good);
    expect(store.corruptProjects, {bad: 'UNREADABLE'});
    expect(corruptReason(store.corruptProjects[bad]!), '读不出这个文件');
    expect(reported, ['project_store.read_entry']);
  });

  test('an index that cannot be written is reported and warns', () async {
    final files = MemoryFiles()..failIndex = true;
    final store = ProjectStore(fileSystem: files);
    final id = await store.createProject(doc);
    expect(store.indexWarning, 'INDEX_WRITE_FAILED');
    expect((await store.openProject(id)).meta.name, doc.meta.name);
    expect(reported, ['project_store.write_index']);
  });

  test('a preview that cannot be drawn is reported; the design saves',
      () async {
    final store = ProjectStore(
        fileSystem: MemoryFiles(),
        previewRenderer: (_) async => throw StateError('codec unavailable'));
    final id = await store.createProject(doc);
    expect((await store.listProjects()).single.preview, isNull);
    expect((await store.openProject(id)).meta.name, doc.meta.name);
    expect(reported, ['project_store.preview']);
  });

  test('side files that fail are reported and answer as before', () async {
    final files = FailingFiles()..failSides = true;
    final store = ProjectStore(fileSystem: files);
    final id = await store.createProject(doc);
    expect(await store.writeSide(id, 'trace.jpg', [1, 2]), isFalse);
    expect(await store.readSide(id, 'trace.jpg'), isNull);
    expect(reported, ['project_store.write_side', 'project_store.read_side']);
  });
}
