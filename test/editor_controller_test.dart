import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/state/editor_controller.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

HouseDocument _house() {
  var sequence = 0;
  return createHouse(
      name: 'Test',
      width: 12000,
      depth: 10000,
      columns: 3,
      rows: 2,
      timestamp: '2026-09-30T00:00:00Z',
      newId: () => 'id${sequence++}');
}

void main() {
  test('run changes nothing; commitState makes one undo step', () {
    final files = MemoryFiles();
    final c = EditorController(
        document: _house(),
        store: ProjectStore(fileSystem: files),
        projectId: 'p');
    addTearDown(c.dispose);
    final before = c.document;
    final result = c.run('SetFootprintSize', {'width': 14000});
    expect(result, isA<Applied>());
    expect(identical(c.document, before), isTrue);

    expect(c.commitState((result as Applied).newState), isTrue);
    expect(c.document.footprint.width, 14000);
    expect(c.commitState(result.newState), isFalse, reason: 'same house');
    c.history.undo();
    expect(c.document.footprint.width, before.footprint.width);
  });

  test('sharing uses the saved revision even after geometry-only edits', () async {
    final store = ProjectStore(fileSystem: MemoryFiles());
    final doc = _house();
    final id = await store.createProject(doc);
    final c = EditorController(document: doc, store: store, projectId: id);
    addTearDown(c.dispose);
    final old = c.savedRevision;
    final result = c.run('SetFootprintSize', {'width': 14000}) as Applied;
    c
      ..commitState(result.newState)
      ..markChanged();
    await c.save();
    expect(c.savedRevision, isNot(old));
    expect(c.savedRevision, (await store.openProject(id)).meta.updatedAt);
    final revision = c.savedRevision;
    await c.save();
    expect(c.savedRevision, revision);
  });

  test('derive keeps the edited floor inside the house', () {
    final c = EditorController(
        document: _house(),
        store: ProjectStore(fileSystem: MemoryFiles()),
        projectId: 'p');
    addTearDown(c.dispose);
    c
      ..floorIndex = 5
      ..derive();
    expect(c.floorIndex, c.document.floors.length - 1);
    expect(identical(c.base, c.derived.floors[c.floorIndex].base), isTrue);
  });

  testWidgets('a rename saves itself shortly and ends saved', (tester) async {
    {
      final files = MemoryFiles();
      final store = ProjectStore(fileSystem: files);
      final c =
          EditorController(document: _house(), store: store, projectId: 'p');
      var heard = 0;
      c
        ..addListener(() => heard++)
        ..rename('New name');
      expect(c.document.meta.name, 'New name');
      expect(c.history.canUndo, isFalse, reason: 'a rename is not a step');
      expect(c.status, SaveStatus.unsaved);
      expect(files.writeCount, 0);
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();
      expect(files.writeCount, greaterThan(0));
      expect(c.dirty, isFalse);
      expect(c.status, isNot(SaveStatus.unsaved));
      expect(heard, greaterThan(0));
      c.dispose();
    }
  });

  testWidgets('a failing save tells once and retries every five seconds',
      (tester) async {
    {
      final files = MemoryFiles()..failWrites = true;
      var told = 0;
      final c = EditorController(
          document: _house(),
          store: ProjectStore(fileSystem: files),
          projectId: 'p',
          onFirstSaveFailure: () => told++)
        ..rename('X');
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump();
      expect(c.status, SaveStatus.failed);
      expect(told, 1);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(told, 1, reason: 'told once');
      files.failWrites = false;
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(c.status, isNot(SaveStatus.failed));
      expect(c.dirty, isFalse);
      c.dispose();
    }
  });

  testWidgets('discarding stops the pending save', (tester) async {
    {
      final files = MemoryFiles();
      final c = EditorController(
          document: _house(),
          store: ProjectStore(fileSystem: files),
          projectId: 'p')
        ..rename('Y')
        ..discardChanges();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(files.writeCount, 0);
      c.dispose();
    }
  });

  test('while a design is open the store knows it', () {
    final store = ProjectStore(fileSystem: MemoryFiles());
    final c =
        EditorController(document: _house(), store: store, projectId: 'p');
    expect(store.isOpen('p'), isTrue);
    c.dispose();
    expect(store.isOpen('p'), isFalse);
  });
}
