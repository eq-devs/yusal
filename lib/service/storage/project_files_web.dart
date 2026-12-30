import 'package:yusal/service/storage/design_file.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/storage/legacy_house.dart';
import 'package:yusal/service/storage/project_file_system.dart';

class ProjectFiles implements ProjectFileSystem, PackedDesignStorage {
  Future<SharedPreferences>? _opened;
  Future<SharedPreferences> _prefs() => _opened ??= _open();

  Future<SharedPreferences> _open() async {
    final prefs = await SharedPreferences.getInstance();
    await _bringOldDesigns(prefs);
    return prefs;
  }

  /// Copies the designs of the app before `.uisal` files, once each: the
  /// ones done are listed, so one deleted since does not come back. The
  /// old keys are only read. One that fails is reported and tried again
  /// at the next start.
  static const _broughtList = 'uisal-brought';
  Future<void> _bringOldDesigns(SharedPreferences prefs) async {
    final brought = {...?prefs.getStringList(_broughtList)};
    for (final key in prefs.getKeys().where((k) => k.startsWith('house:'))) {
      final id = key.substring(6);
      if (brought.contains(id)) continue;
      final written = <String>[];
      Future<void> put(String key, List<int> bytes) async {
        if (!prefs.containsKey(key)) written.add(key);
        if (!await prefs.setString(key, base64Encode(bytes))) {
          throw const StorageFailure('IO_ERROR', 'Old design not copied');
        }
      }

      try {
        final current = _stored(prefs, 'uisal-side:$id:',
            _bytes(prefs.getString('uisal:$id')));
        final next = fromLegacy(
            _stored(prefs, 'side:$id:', utf8.encode(prefs.getString(key)!)),
            current);
        for (final MapEntry(key: name, value: bytes) in next.sides.entries) {
          await put('uisal-side:$id:$name', bytes);
        }
        final preview = _bytes(prefs.getString('preview:$id'));
        if (current.document == null && preview != null) {
          await put('uisal-preview:$id', preview);
        }
        if (next.document case final document?) {
          await put('uisal:$id', document);
        }
        brought.add(id);
        await prefs.setStringList(_broughtList, [...brought]);
      } catch (e, s) {
        FirebaseSetup.report(e, s, where: 'project_files.bring_old');
        for (final key in written) {
          await prefs.remove(key);
        }
      }
    }
  }

  static List<int>? _bytes(String? text) =>
      text == null ? null : base64Decode(text);

  static StoredDesign _stored(
          SharedPreferences prefs, String sides, List<int>? document) =>
      (
        document: document,
        sides: {
          for (final k in prefs.getKeys().where((k) => k.startsWith(sides)))
            k.substring(sides.length): base64Decode(prefs.getString(k)!)
        }
      );

  @override
  Future<List<String>> ids() async {
    final prefs = await _prefs();
    return prefs
        .getKeys()
        .where((k) => k.startsWith('uisal:'))
        .map((k) => k.substring(6))
        .toList();
  }

  @override
  Future<String?> read(String id) async {
    final bytes = await readPacked(id);
    return bytes == null ? null : utf8.decode(unpackDesign(bytes));
  }

  @override
  Future<Uint8List?> readPacked(String id) async {
    final value = (await _prefs()).getString('uisal:$id');
    return value == null ? null : base64Decode(value);
  }
  @override
  Future<void> write(String id, String text) async {
    final packed = base64Encode(packDesign(text));
    if (!await (await _prefs())
        .setString('uisal:$id', packed)) {
      throw StateError('无法保存');
    }
  }

  @override
  Future<List<int>?> readPreview(String id) async {
    final text =
        (await _prefs()).getString('uisal-preview:$id');
    return text == null ? null : base64Decode(text);
  }

  @override
  Future<void> writePreview(String id, List<int> bytes) async {
    if (!await (await _prefs())
        .setString('uisal-preview:$id', base64Encode(bytes))) {
      throw const StorageFailure('IO_ERROR', 'Preview write failed');
    }
  }

  @override
  Future<String?> readIndex() async =>
      (await _prefs()).getString('uisal-index');
  @override
  Future<void> writeIndex(String text) async {
    if (!await (await _prefs())
        .setString('uisal-index', text)) {
      throw const StorageFailure('IO_ERROR', 'Index write failed');
    }
  }

  @override
  Future<List<int>?> readSide(String id, String name) async {
    final text =
        (await _prefs()).getString('uisal-side:$id:$name');
    return text == null ? null : base64Decode(text);
  }

  @override
  Future<void> writeSide(String id, String name, List<int>? bytes) async {
    final prefs = await _prefs();
    if (bytes == null) {
      await prefs.remove('uisal-side:$id:$name');
    } else if (!await prefs.setString('uisal-side:$id:$name', base64Encode(bytes))) {
      throw const StorageFailure('IO_ERROR', 'Side file write failed');
    }
  }

  @override
  Future<void> delete(String id) async {
    final prefs = await _prefs();
    await prefs.remove('uisal:$id');
    await prefs.remove('uisal-preview:$id');
    for (final k in prefs.getKeys().where((k) => k.startsWith('uisal-side:$id:'))) {
      await prefs.remove(k);
    }
  }
}
