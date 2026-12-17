import 'dart:convert';
import 'package:yusal/service/api/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/service/storage/project_file_system.dart';
export 'project_file_system.dart';
import 'package:yusal/service/storage/project_files_web.dart'
    if (dart.library.io) 'project_files_io.dart';
import 'package:yusal/service/firebase_setup.dart';

class ProjectEntry {
  const ProjectEntry(this.id, this.document, {this.preview});
  final String id;
  final HouseDocument document;
  final List<int>? preview;
}

/// Which account each local design belongs to, so one phone shared by
/// several accounts does not show one person's drafts to the next.
abstract class ProjectOwners {
  /// Null when a map is stored but cannot be read: then nothing may be
  /// written over it, so no design changes hands on a read failure.
  Future<Map<String, String>?> load();
  Future<void> save(Map<String, String> owners);
}

/// Owners kept in shared preferences.
class PrefsProjectOwners implements ProjectOwners {
  static const _key = 'project-owners';
  @override
  Future<Map<String, String>?> load() async {
    try {
      final text = (await SharedPreferences.getInstance()).getString(_key);
      // Copied, not cast: a value that is not a string fails here, not
      // later while listing.
      return text == null
          ? {}
          : Map<String, String>.from(jsonDecode(text) as Map);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_owners.load');
      return null;
    }
  }

  @override
  Future<void> save(Map<String, String> owners) async {
    try {
      await (await SharedPreferences.getInstance())
          .setString(_key, jsonEncode(owners));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_owners.save');
    }
  }
}

class ProjectStore {
  /// The app's design store: each account sees its own designs. Tests put
  /// an in-memory store here. `main` gives it the editor's
  /// [previewRenderer].
  static ProjectStore app =
      ProjectStore(owners: PrefsProjectOwners(), keepOrder: true)
    ..currentOwner = () => ApiClient.app.currentAccount?.id;

  ProjectStore(
      {ProjectFileSystem? fileSystem,
      this.previewRenderer,
      this.owners,
      this.keepOrder = false})
      : files = fileSystem ?? ProjectFiles();
  final ProjectFileSystem files;
  Future<List<int>?> Function(HouseDocument)? previewRenderer;

  /// Null keeps no owners: every design is listed (tests, tools).
  final ProjectOwners? owners;

  /// Whether an order arranged by hand is kept in the device's
  /// preferences. Off, the order lasts while this store does (tests).
  final bool keepOrder;
  List<String> _order = const [];

  /// The signed-in account, read on every listing. Null shows the designs
  /// made while signed out. A design made signed out joins the first
  /// account that signs in on this device; after that only it sees it.
  String? Function()? currentOwner;
  final Map<String, String> corruptProjects = {};
  List<ProjectEntry> _entries = [];

  /// The index is rebuildable; failure must not hide readable source files.
  String? indexWarning;

  /// Index writes run one after another. Two at once (the list loading
  /// twice as an account signs in) share one temporary file: the second
  /// rename finds it gone and the list warns for nothing.
  Future<void> _indexing = Future.value();

  Future<void> _index() => _indexing = _indexing.then((_) => _writeIndex());

  Future<void> _writeIndex() async {
    try {
      await files.writeIndex(jsonEncode([
        for (final entry in _entries)
          {
            'projectId': entry.id,
            'name': entry.document.meta.name,
            'updatedAt': entry.document.meta.updatedAt,
            'hasPreview': entry.preview != null
          },
        for (final entry in corruptProjects.entries)
          {'projectId': entry.key, 'failure': entry.value},
      ]));
      indexWarning = null;
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.write_index');
      indexWarning = 'INDEX_WRITE_FAILED';
    }
  }

  Future<HouseDocument> openProject(String id) async {
    final text = await files.read(id);
    if (text == null) {
      throw const StorageFailure('NOT_FOUND', 'Project document is missing');
    }
    final result = loadHouse(utf8.encode(text));
    if (!result.isSuccess) {
      throw const StorageFailure('IO_ERROR', 'Project document is invalid');
    }
    return result.document!;
  }

  /// One design for the list, or why it cannot be shown.
  Future<(ProjectEntry?, String?)> _readEntry(String id) async {
    try {
      final text = await files.read(id);
      if (text == null) return (null, '设计文件缺失或超过大小限制');
      final loaded = loadHouse(utf8.encode(text));
      if (!loaded.isSuccess) return (null, '文件内容有误，无法打开');
      List<int>? preview;
      try {
        preview = await files.readPreview(id);
      } catch (_) {/* Preview is optional. */}
      return (ProjectEntry(id, loaded.document!, preview: preview), null);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.read_entry');
      return (null, '无法读取设计文件');
    }
  }

  Future<List<ProjectEntry>> listProjects() async {
    corruptProjects.clear();
    // Every design is read at once: on a phone each read waits on storage,
    // so one after another the wait grows with the number of designs.
    final ids = await files.ids();
    final read = await Future.wait(ids.map(_readEntry));
    final list = <ProjectEntry>[];
    for (var i = 0; i < ids.length; i++) {
      final (entry, problem) = read[i];
      if (entry != null) list.add(entry);
      if (problem != null) corruptProjects[ids[i]] = problem;
    }
    final owners = this.owners;
    if (owners != null) {
      final me = currentOwner?.call();
      final stored = await owners.load();
      final owned = stored ?? {};
      var claimed = false;
      list.removeWhere((e) {
        if (owned[e.id] == null && me != null) {
          owned[e.id] = me;
          claimed = true;
        }
        return owned[e.id] != me;
      });
      corruptProjects
          .removeWhere((id, _) => owned[id] != null && owned[id] != me);
      // Unreadable: nothing is written over it (the claims above last
      // this listing only), so a read failure hands no design to anyone.
      if (claimed && stored != null) await owners.save(owned);
    }
    list.sort((a, b) => DateTime.parse(b.document.meta.updatedAt)
        .compareTo(DateTime.parse(a.document.meta.updatedAt)));
    // An order arranged by hand wins over "last changed first"; designs
    // made since it was arranged come first, newest on top.
    final order = await _loadOrder();
    if (order.isNotEmpty) {
      final place = {for (final (i, id) in order.indexed) id: i};
      final arranged = [for (final e in list) if (place[e.id] != null) e]
        ..sort((a, b) => place[a.id]!.compareTo(place[b.id]!));
      list
        ..removeWhere((e) => place[e.id] != null)
        ..addAll(arranged);
    }
    _entries = list;
    await _index();
    return list;
  }

  /// [id] keeps a design's identity when it comes back from its backup,
  /// so the copy in the account stays tied to it; taken only when free.
  Future<String> createProject(HouseDocument doc, {String? id}) async {
    final projectId =
        id == null || _entries.any((e) => e.id == id) ? const Uuid().v4() : id;
    await files.write(projectId, encodeHouse(doc, compact: true));
    final me = currentOwner?.call();
    final owners = this.owners;
    if (me != null && owners != null) {
      // Unreadable: left as it is rather than replaced by this one entry.
      // The design stays unowned and joins [me] at the next listing that
      // can read the map.
      final owned = await owners.load();
      if (owned != null) await owners.save({...owned, projectId: me});
    }
    final preview = await _preview(projectId, doc);
    _entries.add(ProjectEntry(projectId, doc, preview: preview));
    await _index();
    return projectId;
  }

  static const _orderKey = 'project-order';

  Future<List<String>> _loadOrder() async {
    if (!keepOrder) return _order;
    try {
      return (await SharedPreferences.getInstance()).getStringList(_orderKey) ??
          const [];
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.load_order');
      return const [];
    }
  }

  /// Keeps the order the designs were dragged into, as their ids from
  /// first to last. Kept on this device; a failure leaves the old order.
  Future<void> saveOrder(List<String> ids) async {
    _order = ids;
    if (!keepOrder) return;
    try {
      await (await SharedPreferences.getInstance())
          .setStringList(_orderKey, ids);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.save_order');
    }
  }

  /// Gives design [id] a new name; nothing else of it changes.
  Future<void> renameProject(String id, String name) async {
    final entry = _entries.where((e) => e.id == id).firstOrNull;
    if (entry == null) return;
    final doc = entry.document;
    await saveProject(
        id,
        composeDocument(
            Meta(
                name: name,
                createdAt: doc.meta.createdAt,
                updatedAt: doc.meta.updatedAt),
            extractDesignState(doc)));
  }

  /// Whether design [id] was never saved since it was made: its stored
  /// copy still has the time it was made as its last change.
  bool neverSaved(String id) {
    final meta = _entries.where((e) => e.id == id).firstOrNull?.document.meta;
    return meta != null && meta.updatedAt == meta.createdAt;
  }

  Future<HouseDocument> saveProject(String id, HouseDocument doc) async {
    final timestamp = DateTime.now().toUtc().toIso8601String();
    final saved = composeDocument(
        Meta(
            name: doc.meta.name,
            createdAt: doc.meta.createdAt,
            updatedAt: timestamp),
        extractDesignState(doc));
    await files.write(id, encodeHouse(saved, compact: true));
    final before = _entries.where((e) => e.id == id).firstOrNull;
    _entries.removeWhere((e) => e.id == id);
    // The preview is the ground floor's plan: drawing and compressing it
    // again on every save is the slow part of saving, so keep it while
    // that plan is unchanged.
    final preview = before?.preview != null &&
            _samePreview(before!.document, saved)
        ? before.preview
        : await _preview(id, saved);
    _entries.add(ProjectEntry(id, saved, preview: preview));
    await _index();
    return saved;
  }

  static bool _samePreview(HouseDocument a, HouseDocument b) =>
      a.floors.first.id == b.floors.first.id &&
      sameFloorInputs(a, b, b.floors.first.id);

  Future<List<int>?> _preview(String id, HouseDocument doc) async {
    try {
      final bytes = await previewRenderer?.call(doc);
      if (bytes != null) await files.writePreview(id, bytes);
      return bytes;
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.preview');
      return null;
    }
  }

  /// A file kept beside design [id] (see [ProjectFileSystem.readSide]);
  /// null when there is none or it cannot be read.
  Future<List<int>?> readSide(String id, String name) async {
    try {
      return await files.readSide(id, name);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.read_side');
      return null;
    }
  }

  /// Writes it, or removes it when [bytes] is null; false when that failed.
  Future<bool> writeSide(String id, String name, List<int>? bytes) async {
    try {
      await files.writeSide(id, name, bytes);
      return true;
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.write_side');
      return false;
    }
  }

  Future<void> deleteProject(String id) async {
    await files.delete(id);
    _entries.removeWhere((e) => e.id == id);
    corruptProjects.remove(id);
    await _index();
  }
}
