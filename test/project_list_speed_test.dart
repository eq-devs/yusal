import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'perf/engine_bench.dart';
import 'storage_test.dart' show MemoryFiles;

/// Home lists every design again each time an editor closes. A design
/// whose file did not change is not parsed again, and keeps its picture
/// object, so its thumbnail is not decoded again either.
void main() {
  Future<(ProjectStore, MemoryFiles)> shelf(int count) async {
    final files = MemoryFiles();
    final store = ProjectStore(fileSystem: files);
    final large = composeDocument(benchMeta, largePlan());
    for (var i = 0; i < count; i++) {
      final id = await store.createProject(large);
      files.previews[id] = List<int>.filled(40000, i % 256);
    }
    return (store, files);
  }

  test('an unchanged design is not read again', () async {
    final (store, files) = await shelf(3);
    final first = {for (final e in await store.listProjects()) e.id: e};
    final changed = first.keys.first;
    await store.renameProject(changed, 'New name');
    final second = {for (final e in await store.listProjects()) e.id: e};
    for (final id in first.keys.skip(1)) {
      expect(second[id]!.document, same(first[id]!.document));
      expect(second[id]!.preview, same(first[id]!.preview));
    }
    expect(second[changed]!.document.meta.name, 'New name');
    expect(second[changed]!.document, isNot(same(first[changed]!.document)));
    // Edited behind the store's back (a restore, another tab): read again.
    final other = first.keys.last;
    files.documents[other] = files.documents[changed]!;
    final third = {for (final e in await store.listProjects()) e.id: e};
    expect(third[other]!.document.meta.name, 'New name');
    // A preview written since is picked up.
    final id = first.keys.elementAt(1);
    files.previews[id] = [1, 2, 3];
    expect((await store.listProjects()).firstWhere((e) => e.id == id).preview,
        [1, 2, 3]);
    // Also one of the same length that differs in its last byte alone.
    for (final last in [7, 8]) {
      files.previews[id] = Uint8List(4003)..[4002] = last;
      final now =
          (await store.listProjects()).firstWhere((e) => e.id == id).preview!;
      expect(now[4002], last);
    }
  });

  test('listing 30 large designs again, ms', () async {
    final (store, _) = await shelf(30);
    final sw = Stopwatch()..start();
    await store.listProjects();
    final cold = sw.elapsedMicroseconds / 1000;
    const runs = 10;
    sw.reset();
    for (var i = 0; i < runs; i++) {
      await store.listProjects();
    }
    final warm = sw.elapsedMicroseconds / 1000 / runs;
    // ignore: avoid_print
    print('listProjects 30 large: first ${cold.toStringAsFixed(1)} ms, '
        'again ${warm.toStringAsFixed(2)} ms');
    expect(warm, lessThan(cold));
  });
}
