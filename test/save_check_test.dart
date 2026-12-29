import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

/// Nothing is written that could not be read back.
void main() {
  var n = 0;
  final good = createHouse(
      name: 'Home',
      width: 12000,
      depth: 10000,
      columns: 2,
      rows: 2,
      timestamp: '2026-09-30T00:00:00Z',
      newId: () => 'id${n++}');
  HouseDocument withItem(CostItem item) => withExtras(
      good, good.extras.copyWith(cost: CostSpec(items: [item])));

  Future<void> refused(HouseDocument doc, String path) async {
    final files = MemoryFiles();
    final store = ProjectStore(fileSystem: files);
    final id = await store.createProject(good);
    await store.listProjects();
    final before = files.documents[id];
    await expectLater(
        store.saveProject(id, doc),
        throwsA(isA<StorageFailure>()
            .having((e) => e.code, 'code', 'INVALID_DOCUMENT')
            .having((e) => e.details, 'details', contains(path))));
    expect(files.documents[id], before, reason: 'the last save stays');
    expect(await store.versions(id), isEmpty);
    expect((await store.openProject(id)).meta.name, 'Home');
    await expectLater(
        store.createProject(doc), throwsA(isA<StorageFailure>()));
    expect(files.documents.keys, [id]);
  }

  test('a value the reader refuses is not written, and is named', () =>
      refused(withItem(const _Odd({'quantity': 3000000000})),
          '/extras/cost/items/0/quantity'));

  test('a value that would come back as another is not written', () =>
      refused(withItem(const _Odd({'lost': 1})), '/extras/cost/items/0/lost'));

  test('a rule broken is named by its field', () => refused(
      withItem(const CostItem(id: 'a', name: 'x', quantity: -1)),
      '/extras/cost/items/0'));

  test('half an emoji in a name does not stop the save', () async {
    final store = ProjectStore(fileSystem: MemoryFiles());
    final id = await store.createProject(good);
    await store.listProjects();
    await store.renameProject(id, 'Home \ud83c');
    expect((await store.listProjects()).single.id, id);
  });
}

class _Odd extends CostItem {
  const _Odd(this.odd) : super(id: 'a', name: 'x');
  final Map<String, Object?> odd;
  @override
  Json toJson() => {...super.toJson(), ...odd};
}
