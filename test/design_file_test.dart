import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/service/storage/project_files_web.dart' as web;
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/features/shared/model/design_snapshot.dart';
import 'package:yusal/service/storage/design_file.dart';
import 'package:yusal/service/storage/house_import.dart';
import 'package:yusal/service/storage/project_files_io.dart';

void main() {
  for (final name in ['minimal_flat', 'full_two_floor_gable']) {
    test('packed $name preserves the design and rejects raw JSON', () async {
      final bytes = await File('test/fixtures/$name.house').readAsBytes();
      expect(loadDesignFile(bytes).isSuccess, isFalse);
      final doc = loadHouse(bytes).document!;
      final json = encodeHouse(doc, compact: true);
      final packed = packDesign(json);
      expect(packed.length, lessThan(utf8.encode(json).length));
      expect(utf8.decode(gzip.decode(packed)), json);
      final result = await loadHouseStream(Stream.fromIterable([
        packed.sublist(0, 1), packed.sublist(1),
      ]));
      expect(result.document, doc);
      expect(extractDesign(result.document!, const []).estimatedCost,
          extractDesign(doc, const []).estimatedCost);
      expect(loadDesignFile(packed.sublist(0, packed.length - 1)).isSuccess, isFalse);
      final bad = [...packed];
      bad[bad.length - 8] ^= 1;
      expect(loadDesignFile(bad).isSuccess, isFalse);
      final oversized = [...packed];
      oversized[oversized.length - 1] = 1;
      expect(loadDesignFile(oversized).isSuccess, isFalse);
    });
  }

  test('an old file beside it is left alone and failed writes keep the last save', () async {
    final root = await Directory.systemTemp.createTemp('uisal_test');
    addTearDown(() => root.delete(recursive: true));
    final files = _Files(root);
    final original = await File('test/fixtures/full_two_floor_gable.house').readAsString();
    final old = File('${root.path}/p/document.house');
    final file = File('${root.path}/p/document.uisal');
    await old.create(recursive: true);
    await old.writeAsString(original);
    expect(await files.read('p'), isNull);
    expect(file.existsSync(), isFalse);
    await files.write('p', original);
    expect(await old.readAsString(), original);
    expect((await file.readAsBytes()).take(2), [31, 139]);
    expect(await files.read('p'), original);
    await expectLater(files.write('p', 'x' * (maxHouseBytes + 1)),
        throwsA(isA<FormatException>()));
    expect(await files.read('p'), original);
  });

  test('web stores only packed bytes and leaves old keys alone', () async {
    SharedPreferences.setMockInitialValues({'house:p': '{}', 'preview:p': 'AQ=='});
    final files = web.ProjectFiles();
    expect(await files.ids(), ['p']);
    expect(await files.read('p'), '{}');
    expect(await files.readPreview('p'), [1]);
    await files.write('p', '{"a":1}');
    expect(await files.read('p'), '{"a":1}');
    expect(gzip.decode((await files.readPacked('p'))!), utf8.encode('{"a":1}'));
    await files.delete('p');
    expect(await web.ProjectFiles().ids(), isEmpty);
    expect((await SharedPreferences.getInstance()).getString('house:p'), '{}');
  });
}

class _Files extends ProjectFiles {
  _Files(this.directory);
  final Directory directory;
  @override
  Future<Directory> root() async => directory;
}
