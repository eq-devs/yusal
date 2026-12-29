import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/storage/project_files_io.dart' as io;
import 'package:yusal/service/storage/project_files_web.dart' as web;
import 'package:yusal/service/storage/project_store.dart';

/// Designs saved before `.uisal` files: plain JSON in `projects/<id>/`
/// (`house:<id>` on the web). They come along once, the old copy untouched.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final flat = File('test/fixtures/minimal_flat.house').readAsStringSync();
  final gable =
      File('test/fixtures/full_two_floor_gable.house').readAsStringSync();
  final versions = jsonEncode([
    {
      'file': 'version-1.house',
      'savedAt': '2026-12-01T00:00:00.000Z',
      'keptAt': '2026-12-02T00:00:00.000Z',
    }
  ]);
  final photo = [1, 2, 3, 4];
  final binned = DateTime.now().toUtc().subtract(const Duration(days: 2));

  Future<void> expectMoved(ProjectStore store) async {
    final list = await store.listProjects();
    expect(list.map((e) => e.id), ['home']);
    expect(list.single.document, loadHouse(utf8.encode(gable)).document);
    expect(list.single.preview, [9]);
    final kept = await store.versions('home');
    expect(kept.single.keptAt, DateTime.utc(2026, 12, 2));
    expect(await store.readVersion('home', kept.single),
        loadHouse(utf8.encode(flat)).document);
    expect(await store.readSide('home', 'trace-f1.jpg'), photo);
    expect(store.trash.single.entry.id, 'binned');
    expect(store.trash.single.deletedAt, binned);
    expect(store.corruptProjects, {'broken': 'INVALID'});
  }

  group('on the device', () {
    late Directory documents;
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    void put(String path, List<int> bytes) =>
        File('${documents.path}/$path')
          ..createSync(recursive: true)
          ..writeAsBytesSync(bytes);

    Map<String, List<int>> contents(String folder) => {
          for (final f in Directory('${documents.path}/$folder')
              .listSync(recursive: true)
              .whereType<File>())
            f.path.substring(documents.path.length): f.readAsBytesSync()
        };

    setUp(() {
      documents = Directory.systemTemp.createTempSync('uisal_migration');
      messenger.setMockMethodCallHandler(
          channel, (call) async => documents.path);
      put('projects/home/document.house', utf8.encode(gable));
      put('projects/home/preview.webp', [9]);
      put('projects/home/side/versions.json', utf8.encode(versions));
      put('projects/home/side/version-1.house', utf8.encode(flat));
      put('projects/home/side/trace-f1.jpg', photo);
      put('projects/binned/document.house', utf8.encode(flat));
      put('projects/binned/side/trashed',
          utf8.encode(binned.toIso8601String()));
      put('projects/broken/document.house', [0xff, 0x7b]);
      put('projects/index.json', utf8.encode('[]'));
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      documents.deleteSync(recursive: true);
    });

    ProjectStore start() => ProjectStore(fileSystem: io.ProjectFiles());

    test('old designs come along with versions, trash and photos', () async {
      final before = contents('projects');
      await expectMoved(start());
      expect(contents('projects'), before, reason: 'the old copy is as it was');
    });

    test('starting again changes nothing', () async {
      await start().listProjects();
      final first = contents('uisal-projects');
      await expectMoved(start());
      expect(contents('uisal-projects'), first);
    });

    test('what was done since is not undone by the next start', () async {
      final store = start();
      await store.listProjects();
      await store.renameProject('home', 'Renamed');
      await store.purgeProject('binned');
      final again = start();
      final list = await again.listProjects();
      expect(list.single.document.meta.name, 'Renamed');
      expect(again.trash, isEmpty);
    });

    test('a start cut off half way is finished by the next', () async {
      put('uisal-projects/home/side/versions.json', utf8.encode('[{'));
      await expectMoved(start());
    });

    test('a damaged list of what came along does not close the app', () async {
      await start().listProjects();
      put('uisal-projects/brought.json', utf8.encode('["ho'));
      await expectMoved(start());
    });

    test('a design already here stays; the old one is an earlier version',
        () async {
      await io.ProjectFiles().writeIndex('[]');
      Directory('${documents.path}/uisal-projects')
          .deleteSync(recursive: true);
      final projects = Directory('${documents.path}/projects');
      final aside = projects.renameSync('${documents.path}/aside');
      await io.ProjectFiles().write('home', flat);
      aside.renameSync('${documents.path}/projects');

      final store = start();
      final list = await store.listProjects();
      expect(list.single.document, loadHouse(utf8.encode(flat)).document);
      final old = <Object?>[
        for (final v in await store.versions('home'))
          await store.readVersion('home', v)
      ];
      expect(old, contains(loadHouse(utf8.encode(gable)).document));
      expect(old, hasLength(2));
      expect(await store.readSide('home', 'trace-f1.jpg'), photo);
    });
  });

  test('on the web, the old keys come along once and stay', () async {
    final old = {
      'house:home': gable,
      'preview:home': base64Encode([9]),
      'side:home:versions.json': base64Encode(utf8.encode(versions)),
      'side:home:version-1.house': base64Encode(utf8.encode(flat)),
      'side:home:trace-f1.jpg': base64Encode(photo),
      'house:binned': flat,
      'side:binned:trashed':
          base64Encode(utf8.encode(binned.toIso8601String())),
      'house:broken': '{',
    };
    SharedPreferences.setMockInitialValues(old);
    ProjectStore start() => ProjectStore(fileSystem: web.ProjectFiles());
    await expectMoved(start());
    final prefs = await SharedPreferences.getInstance();
    Map<String, Object?> all() => {for (final k in prefs.getKeys()) k: prefs.get(k)};
    final first = all();
    for (final MapEntry(:key, :value) in old.entries) {
      expect(first[key], value);
    }
    await expectMoved(start());
    expect(all(), first);
    await start().purgeProject('binned');
    final again = start();
    await again.listProjects();
    expect(again.trash, isEmpty);
  });
}
