import 'package:yusal/service/storage/design_file.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:yusal/service/storage/project_file_system.dart';
import 'package:path_provider/path_provider.dart';

const _maxDocument = 10485760;

class ProjectFiles implements ProjectFileSystem, PackedDesignStorage {
  /// The projects folder, made and swept of left-over temporary files
  /// once. Shared by every caller: two first calls at once (the list
  /// loading while a design saves) must not sweep away the other's
  /// temporary file half way through its write.
  Future<Directory>? _root;
  Future<Directory> root() async {
    try {
      return await (_root ??= _open());
    } catch (_) {
      // Rethrown: the caller handles it.
      _root = null; // Try again next time.
      rethrow;
    }
  }

  Future<Directory> _open() async {
    final dir = Directory(
        '${(await getApplicationDocumentsDirectory()).path}/uisal-projects');
    await dir.create(recursive: true);
    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File && entity.path.endsWith('.tmp')) {
        await entity.delete();
      }
    }
    return dir;
  }

  @override
  Future<List<String>> ids() async {
    final dir = await root();
    final result = <String>[];
    await for (final entity in dir.list()) {
      if (entity is Directory) {
        result.add(entity.path.split(Platform.pathSeparator).last);
      }
    }
    return result;
  }

  @override
  Future<String?> read(String id) async {
    final bytes = await readPacked(id);
    return bytes == null ? null : utf8.decode(unpackDesign(bytes));
  }

  @override
  Future<Uint8List?> readPacked(String id) async {
    final file = File('${(await root()).path}/$id/document.uisal');
    if (!file.existsSync()) return null;
    if (file.lengthSync() > _maxDocument) return null;
    final bytes = await file.readAsBytes();
    // Grown since its size was read.
    if (bytes.length > _maxDocument) {
      throw const StorageFailure('IO_ERROR', 'Project exceeds 10 MiB');
    }
    return bytes;
  }

  @override
  Future<void> write(String id, String text) async {
    final directory = Directory('${(await root()).path}/$id');
    await directory.create(recursive: true);
    final temp = File('${directory.path}/document.uisal.tmp');
    try {
      await temp.writeAsBytes(packDesign(text), flush: true);
      await temp.rename('${directory.path}/document.uisal');
    } catch (_) {
      // Cleaned up and rethrown: the caller handles it.
      if (temp.existsSync()) await temp.delete();
      rethrow;
    }
  }

  @override
  Future<List<int>?> readPreview(String id) async {
    final file = File('${(await root()).path}/$id/preview.webp');
    if (!file.existsSync() || file.lengthSync() > 1048576) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> writePreview(String id, List<int> bytes) async {
    final directory = Directory('${(await root()).path}/$id');
    final temp = File('${directory.path}/preview.webp.tmp');
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename('${directory.path}/preview.webp');
    } catch (_) {
      // Cleaned up and rethrown: the caller handles it.
      if (temp.existsSync()) await temp.delete();
      rethrow;
    }
  }

  @override
  Future<String?> readIndex() async {
    final file = File('${(await root()).path}/index.json');
    return file.existsSync() ? file.readAsString() : null;
  }

  @override
  Future<void> writeIndex(String text) async {
    final directory = await root();
    final temp = File('${directory.path}/index.json.tmp');
    try {
      await temp.writeAsString(text, flush: true);
      await temp.rename('${directory.path}/index.json');
    } catch (_) {
      // Cleaned up and rethrown: the caller handles it.
      if (temp.existsSync()) await temp.delete();
      rethrow;
    }
  }

  @override
  Future<List<int>?> readSide(String id, String name) async {
    final file = File('${(await root()).path}/$id/side/$name');
    final limit = name.startsWith('version-') ? _maxDocument : 8388608;
    if (!file.existsSync() || file.lengthSync() > limit) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> writeSide(String id, String name, List<int>? bytes) async {
    final directory = Directory('${(await root()).path}/$id/side');
    final file = File('${directory.path}/$name');
    if (bytes == null) {
      if (file.existsSync()) await file.delete();
      return;
    }
    await directory.create(recursive: true);
    final temp = File('${file.path}.tmp');
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(file.path);
    } catch (_) {
      // Cleaned up and rethrown: the caller handles it.
      if (temp.existsSync()) await temp.delete();
      rethrow;
    }
  }

  @override
  Future<void> delete(String id) async {
    final dir = Directory('${(await root()).path}/$id');
    if (dir.existsSync()) await dir.delete(recursive: true);
  }
}
