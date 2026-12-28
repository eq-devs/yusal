import 'package:yusal/service/storage/design_file.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yusal/service/storage/project_file_system.dart';

class ProjectFiles implements ProjectFileSystem, PackedDesignStorage {
  @override
  Future<List<String>> ids() async {
    final prefs = await SharedPreferences.getInstance();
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
    final value = (await SharedPreferences.getInstance()).getString('uisal:$id');
    return value == null ? null : base64Decode(value);
  }
  @override
  Future<void> write(String id, String text) async {
    final packed = base64Encode(packDesign(text));
    if (!await (await SharedPreferences.getInstance())
        .setString('uisal:$id', packed)) {
      throw StateError('无法保存');
    }
  }

  @override
  Future<List<int>?> readPreview(String id) async {
    final text =
        (await SharedPreferences.getInstance()).getString('uisal-preview:$id');
    return text == null ? null : base64Decode(text);
  }

  @override
  Future<void> writePreview(String id, List<int> bytes) async {
    if (!await (await SharedPreferences.getInstance())
        .setString('uisal-preview:$id', base64Encode(bytes))) {
      throw const StorageFailure('IO_ERROR', 'Preview write failed');
    }
  }

  @override
  Future<String?> readIndex() async =>
      (await SharedPreferences.getInstance()).getString('uisal-index');
  @override
  Future<void> writeIndex(String text) async {
    if (!await (await SharedPreferences.getInstance())
        .setString('uisal-index', text)) {
      throw const StorageFailure('IO_ERROR', 'Index write failed');
    }
  }

  @override
  Future<List<int>?> readSide(String id, String name) async {
    final text =
        (await SharedPreferences.getInstance()).getString('uisal-side:$id:$name');
    return text == null ? null : base64Decode(text);
  }

  @override
  Future<void> writeSide(String id, String name, List<int>? bytes) async {
    final prefs = await SharedPreferences.getInstance();
    if (bytes == null) {
      await prefs.remove('uisal-side:$id:$name');
    } else if (!await prefs.setString('uisal-side:$id:$name', base64Encode(bytes))) {
      throw const StorageFailure('IO_ERROR', 'Side file write failed');
    }
  }

  @override
  Future<void> delete(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('uisal:$id');
    await prefs.remove('uisal-preview:$id');
    for (final k in prefs.getKeys().where((k) => k.startsWith('uisal-side:$id:'))) {
      await prefs.remove(k);
    }
  }
}
