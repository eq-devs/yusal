import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:yusal/service/storage/design_file.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:yusal/service/api/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/document/site_records.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/service/storage/house_import.dart' show needsNewerApp;
import 'package:yusal/service/storage/project_file_system.dart';
export 'project_file_system.dart';
import 'package:yusal/service/storage/project_files_web.dart'
    if (dart.library.io) 'project_files_io.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/settings/settings.dart' show tr3;

/// The code of a file a later version of the app wrote. It is whole: here
/// it can only be kept.
const newerFile = 'NEWER';

/// A design whose last save is on this device only.
String get notBackedUpText => tr3(
    '未备份', 'Сақтық көшірмесі жоқ', 'Нет копии', 'Not backed up',
    ky: 'Резервдик көчүрмө жок', uz: 'Zaxira nusxa yoʻq');

/// Why a design file could not be read, in the app's language.
String corruptReason(String code) => switch (code) {
      'MISSING' => tr3('文件缺失或太大', 'Файл жоқ немесе тым үлкен',
          'Файл пропал или слишком большой', 'The file is missing or too big',
          ky: 'Файл жок же өтө чоң', uz: 'Fayl yoʻq yoki juda katta'),
      newerFile => tr3('需要更新应用', 'Қолданбаны жаңарту керек',
          'Нужно обновить приложение', 'Update the app to open it',
          ky: 'Колдонмону жаңыртуу керек', uz: 'Ilovani yangilash kerak'),
      'INVALID' => tr3('文件坏了，打不开', 'Файл бүлінген, ашылмайды',
          'Файл повреждён и не открывается', "The file is damaged and won't open",
          ky: 'Файл бузулган, ачылбайт', uz: 'Fayl buzilgan, ochilmaydi'),
      _ => tr3('读不出这个文件', 'Файлды оқу мүмкін емес',
          'Файл не читается', "The file can't be read",
          ky: 'Файлды окуу мүмкүн эмес', uz: 'Faylni oʻqib boʻlmaydi'),
    };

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
      if (!await (await SharedPreferences.getInstance())
          .setString(_key, jsonEncode(owners))) {
        throw const StorageFailure('IO_ERROR', 'Cannot persist ownership');
      }
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_owners.save');
      rethrow;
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
  /// Files that could not be read: id → why, as a code [corruptReason]
  /// puts in words.
  final Map<String, String> corruptProjects = {};
  List<ProjectEntry> _entries = [];

  /// Told after a design was made or saved, and after each listing, with
  /// what the list shows. The automatic backup listens; a store without
  /// one tells no one.
  void Function(String id, HouseDocument saved)? onSaved;
  void Function(List<ProjectEntry> mine)? onListed;

  /// Designs whose last save the account did not take: it holds another
  /// device's version, or refused this one. The automatic backup says so,
  /// and the design's card and the editor show it.
  ValueListenable<Set<String>> get notBackedUp => _notBackedUp;
  final _notBackedUp = ValueNotifier<Set<String>>(const {});
  void setBackedUp(String id, bool done) {
    if (_notBackedUp.value.contains(id) != done) return;
    _notBackedUp.value = done
        ? {for (final x in _notBackedUp.value) if (x != id) x}
        : {..._notBackedUp.value, id};
  }

  /// Designs open in an editor. It holds a whole house of its own and saves
  /// that over what is here, so no other house is put in place meanwhile.
  final _open = <String>[];
  void opened(String id) => _open.add(id);
  void closed(String id) => _open.remove(id);
  bool isOpen(String id) => _open.contains(id);

  /// Whether design [id] belongs to [account].
  Future<bool> ownedBy(String id, String account) async =>
      owners == null || (await owners!.load())?[id] == account;

  /// Designs on this device kept for an account that is not the one
  /// signed in now, counted at the last listing. They come back when it
  /// signs in again; a list that is empty only because of them says so.
  int hiddenForAccount = 0;

  /// Designs deleted in the last [trashDays] days, newest first, as of
  /// the last listing; each comes back with [restoreProject].
  List<TrashedProject> trash = const [];
  static const trashDays = 30;

  /// The side file that marks a design as deleted, holding when.
  static const _trashMark = 'trashed';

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

  /// A design no one owns yet is open to whoever is signed in: the next
  /// listing makes it theirs, and a save in between must not be refused.
  Future<void> _checkOwner(String id) async {
    final registry = owners;
    if (registry == null) return;
    final map = await registry.load();
    if (map == null ||
        map[id] != null && map[id] != currentOwner?.call()) {
      throw const StorageFailure('NOT_FOUND', 'Design unavailable');
    }
  }

  // Cache the actual source, including packed designs, so an unchanged
  // listing avoids both decompression and parsing.
  final Map<String, (Object, ProjectEntry)> _parsed = {};

  Future<Object?> _readSource(String id) async {
    if (files case PackedDesignStorage storage) {
      return storage.readPacked(id);
    }
    return files.read(id);
  }

  LoadResult _decode(String id, Object source) {
    final known = _parsed[id];
    if (known != null) {
      final old = known.$1;
      if (old == source ||
          (old is Uint8List && source is Uint8List && _sameBytes(old, source))) {
        return LoadResult.success(known.$2.document);
      }
    }
    return source is Uint8List
        ? loadDesignFile(source)
        : loadHouse(utf8.encode(source as String));
  }

  Future<Uint8List?> recoveryBytes(String id) async {
    await _checkOwner(id);
    if (files case PackedDesignStorage storage) {
      final bytes = await storage.readPacked(id);
      await _checkOwner(id);
      return bytes;
    }
    return null;
  }

  Future<HouseDocument> openProject(String id) async {
    await _checkOwner(id);
    final source = await _readSource(id);
    await _checkOwner(id);
    if (source == null) {
      throw const StorageFailure('NOT_FOUND', 'Project document is missing');
    }
    final document = _decode(id, source).document;
    if (document == null) {
      throw const StorageFailure('IO_ERROR', 'Project document is invalid');
    }
    return document;
  }

  Future<(ProjectEntry?, String?)> _readEntry(String id) async {
    try {
      final source = await _readSource(id);
      if (source == null) return (null, 'MISSING');
      final read = _decode(id, source);
      final document = read.document;
      if (document == null) {
        return (null, needsNewerApp(read) ? newerFile : 'INVALID');
      }
      final known = _parsed[id];
      List<int>? preview;
      try {
        preview = await files.readPreview(id);
      } catch (_) {/* Preview is optional. */}
      final before = known?.$2.preview;
      if (before != null && preview != null && _sameBytes(before, preview)) {
        preview = before;
      }
      final entry = ProjectEntry(id, document, preview: preview);
      _parsed[id] = (source, entry);
      return (entry, null);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.read_entry');
      return (null, 'UNREADABLE');
    }
  }

  static bool _sameBytes(List<int> a, List<int> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    var i = 0;
    if (a is Uint8List &&
        b is Uint8List &&
        a.offsetInBytes % 4 == 0 &&
        b.offsetInBytes % 4 == 0) {
      // Four bytes at a time: the list compares a picture for every design.
      final x = a.buffer.asUint32List(a.offsetInBytes, a.length ~/ 4);
      final y = b.buffer.asUint32List(b.offsetInBytes, b.length ~/ 4);
      for (var k = 0; k < x.length; k++) {
        if (x[k] != y[k]) return false;
      }
      i = x.length * 4;
    }
    for (; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // Serialise read-modify-write operations on the device-wide owner map.
  Future<void> _registryQueue = Future.value();

  Future<T> _serial<T>(Future<T> Function() task) {
    final account = currentOwner?.call();
    final next = _registryQueue.then<T>((_) {
      if (currentOwner?.call() != account) {
        throw const StorageFailure('IO_ERROR', 'Account changed');
      }
      return task();
    });
    _registryQueue = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<List<ProjectEntry>> listProjects() => _serial(_listProjects);

  Future<List<ProjectEntry>> _listProjects() async {
    corruptProjects.clear();
    // Resolve ownership before opening documents or their previews.
    final registry = owners;
    final me = currentOwner?.call();
    final stored = await registry?.load();
    trash = const [];
    hiddenForAccount = 0;
    if (registry != null && stored == null) {
      _entries = [];
      _parsed.clear();
      throw const StorageFailure('IO_ERROR', 'Cannot verify design ownership');
    }
    final all = await files.ids();
    final ids = all.where((id) => stored?[id] == null || stored?[id] == me).toList();
    hiddenForAccount = all.length - ids.length;
    final present = ids.toSet();
    _parsed.removeWhere((id, _) => !present.contains(id));
    final marks = await Future.wait(ids.map(_trashedAt));
    final now = DateTime.now().toUtc();
    final live = <String>[];
    final trashed = <String, DateTime>{};
    for (var i = 0; i < ids.length; i++) {
      final at = marks[i];
      if (at == null) {
        live.add(ids[i]);
      } else if (now.difference(at).inDays >= trashDays) {
        // Kept long enough: gone for good.
        try {
          await _erase(ids[i]);
        } catch (e, s) {
          FirebaseSetup.report(e, s, where: 'project_store.empty_trash');
        }
      } else {
        trashed[ids[i]] = at;
      }
    }
    // Bound concurrent file reads and transient decoded buffers.
    final read = <(ProjectEntry?, String?)>[];
    for (var i = 0; i < live.length; i += 8) {
      read.addAll(await Future.wait(live.skip(i).take(8).map(_readEntry)));
    }
    final list = <ProjectEntry>[];
    for (var i = 0; i < live.length; i++) {
      final (entry, problem) = read[i];
      if (entry != null) list.add(entry);
      if (problem != null) corruptProjects[live[i]] = problem;
    }
    final binned = <TrashedProject>[];
    for (final MapEntry(key: id, value: at) in trashed.entries) {
      final (entry, problem) = await _readEntry(id);
      binned.add(TrashedProject(id, entry, at, problem: problem));
    }
    if (registry != null && stored != null) {
      if (me != currentOwner?.call()) {
        throw const StorageFailure('IO_ERROR', 'Account changed');
      }
      final owned = stored;
      var claimed = false;
      list.removeWhere((e) {
        if (owned[e.id] == null && me != null) {
          owned[e.id] = me;
          claimed = true;
        }
        final other = owned[e.id] != me;
        if (other) hiddenForAccount++;
        return other;
      });
      corruptProjects
          .removeWhere((id, _) => owned[id] != null && owned[id] != me);
      binned.removeWhere((t) => owned[t.id] != me);
      if (claimed) await registry.save(owned);
    }
    binned.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
    trash = binned;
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
    if (me != currentOwner?.call()) {
      throw const StorageFailure('IO_ERROR', 'Account changed');
    }
    _entries = list;
    await _index();
    if (me != currentOwner?.call()) {
      _entries = [];
      trash = const [];
      throw const StorageFailure('IO_ERROR', 'Account changed');
    }
    onListed?.call(list);
    return list;
  }

  /// [id] keeps a design's identity when it comes back from its backup,
  /// so the copy in the account stays tied to it; taken only when free.
  Future<String> createProject(HouseDocument doc, {String? id}) =>
      _serial(() => _createProject(doc, id));

  Future<String> _createProject(HouseDocument made, String? id) async {
    var doc = made;
    _checked(doc);
    final me = currentOwner?.call();
    final registry = owners;
    final owned = await registry?.load();
    if (registry != null && owned == null) {
      throw const StorageFailure('IO_ERROR', 'Cannot verify design ownership');
    }
    // Never over a design in the list. One in the trash gives its place
    // back to its backup once what it held is kept as a version.
    var projectId = const Uuid().v4();
    var fromTrash = false;
    if (id != null &&
        RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id) &&
        (owned?[id] == null || owned?[id] == me)) {
      final taken = (await files.ids()).contains(id);
      if (taken && await _trashedAt(id) != null) {
        final (old, _) = await _readEntry(id);
        if (old != null && await _keepReplaced(id, old.document, doc)) {
          fromTrash = true;
          final whole = withEventsOf(doc, old.document);
          // With more in it than the copy it came from, it is newer.
          if (!identical(whole, doc)) {
            doc = composeDocument(
                Meta(
                    name: doc.meta.name,
                    createdAt: doc.meta.createdAt,
                    updatedAt: DateTime.now().toUtc().toIso8601String()),
                extractDesignState(whole));
          }
        }
      }
      if (!taken || fromTrash) projectId = id;
    }
    if (me != currentOwner?.call()) {
      throw const StorageFailure('IO_ERROR', 'Account changed');
    }
    if (me != null && registry != null && owned != null) {
      await registry.save({...owned, projectId: me});
    }
    await files.write(projectId, _checked(doc));
    if (fromTrash) {
      await files.writeSide(projectId, _trashMark, null);
      trash = [for (final t in trash) if (t.id != projectId) t];
    }
    final preview = await _preview(projectId, doc);
    _entries.add(ProjectEntry(projectId, doc, preview: preview));
    await _index();
    onSaved?.call(projectId, doc);
    return projectId;
  }

  /// Keeps [old], what design [id] holds in the trash, as an earlier
  /// version of [next], about to replace it. False when it could not be kept, so it
  /// must not be replaced.
  Future<bool> _keepReplaced(
          String id, HouseDocument old, HouseDocument next) async =>
      old == next || await _keepVersion(id, old, always: true);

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
  Future<void> renameProject(String id, String name) => _inTurn(() async {
        if (!_entries.any((e) => e.id == id)) return;
        // Read in its turn: a newer house may just have been put in place.
        final doc = await openProject(id);
        await _save(
            id,
            composeDocument(
                Meta(
                    name: name,
                    createdAt: doc.meta.createdAt,
                    updatedAt: doc.meta.updatedAt),
                extractDesignState(doc)));
      });

  /// Whether design [id] was never saved since it was made: its stored
  /// copy still has the time it was made as its last change.
  bool neverSaved(String id) {
    final meta = _entries.where((e) => e.id == id).firstOrNull?.document.meta;
    return meta != null && meta.updatedAt == meta.createdAt;
  }

  /// [doc] as it is written, once it is sure to open again. Nothing has
  /// been touched when it is not: the last save stays.
  static String _checked(HouseDocument doc) {
    final (:text, :at) = encodeChecked(doc);
    if (text == null) throw StorageFailure('INVALID_DOCUMENT', at);
    return text;
  }

  /// Saves wait for each other: what one looks at is still there when it
  /// writes.
  Future<void> _saves = Future.value();

  Future<T> _inTurn<T>(Future<T> Function() save) {
    final next = _saves.then((_) => save());
    _saves = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  /// Design [id] for an editor. It counts as open from before it is read,
  /// and what is being written is written first: no other house comes
  /// between the reading and the editor. The caller says [closed] once the
  /// editor is gone.
  Future<HouseDocument> openToEdit(String id) async {
    opened(id);
    var read = false;
    try {
      final document = await _inTurn(() => openProject(id));
      read = true;
      return document;
    } finally {
      if (!read) closed(id);
    }
  }

  /// Whether the design on disk is no longer the one saved at [over].
  Future<bool> _savedSince(String id, String over) async =>
      (await openProject(id)).meta.updatedAt != over;

  /// [doc] in place of design [id], with the entries of its book that
  /// [doc] lacks (another device's, brought in meanwhile). With [over],
  /// only while the design here is still the one saved then.
  Future<HouseDocument> saveProject(String id, HouseDocument doc,
          {String? over}) =>
      _inTurn(() async {
        await _checkOwner(id);
        if (over != null && await _savedSince(id, over)) {
          throw const StorageFailure('CHANGED', 'Saved again meanwhile');
        }
        return _save(id, doc);
      });

  /// [saveProject] for one whose turn it is.
  Future<HouseDocument> _save(String id, HouseDocument doc) {
    final before = _entries.where((e) => e.id == id).firstOrNull;
    final whole = before == null ? doc : withEventsOf(doc, before.document);
    return _write(
        id,
        composeDocument(
            Meta(
                name: doc.meta.name,
                createdAt: doc.meta.createdAt,
                updatedAt: DateTime.now().toUtc().toIso8601String()),
            extractDesignState(whole)));
  }

  /// Takes the account's copy [doc] of design [id] as it is, its time
  /// included. False, changing nothing, when the design here was saved
  /// since [over]. [otherHouse] says it is not the same house: then it is
  /// not put under an open editor, and the one here is first kept as an
  /// earlier version, however recent the last one is.
  Future<bool> takeCopy(String id, HouseDocument doc,
          {required String over, bool otherHouse = false}) =>
      _inTurn(() async {
        await _checkOwner(id);
        final now = await openProject(id);
        if (now.meta.updatedAt != over) return false;
        if (otherHouse) {
          if (!await _keepVersion(id, now, always: true)) {
            throw const StorageFailure('IO_ERROR', 'The old one was not kept');
          }
          if (isOpen(id)) return false;
        }
        await _write(id, doc);
        return true;
      });

  Future<HouseDocument> _write(String id, HouseDocument saved) async {
    final text = _checked(saved);
    final before = _entries.where((e) => e.id == id).firstOrNull;
    if (before != null) await _keepVersion(id, before.document);
    await files.write(id, text);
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
    onSaved?.call(id, saved);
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

  /// How many earlier versions each design keeps, and how far apart: a
  /// version is the design as it was before a stretch of work, not every
  /// autosave.
  static const versionsKept = 5;
  static const versionGap = Duration(minutes: 30);
  static const _versionsIndex = 'versions.json';
  final Map<String, List<ProjectVersion>> _versions = {};

  /// The earlier versions of design [id] kept on this device, newest
  /// first.
  Future<List<ProjectVersion>> versions(String id) async {
    await _checkOwner(id);
    final known = _versions[id];
    if (known != null) return known;
    var list = const <ProjectVersion>[];
    try {
      final bytes = await files.readSide(id, _versionsIndex);
      if (bytes != null) {
        list = [
          for (final v in jsonDecode(utf8.decode(bytes)) as List)
            ProjectVersion(
                (v as Map)['file'] as String,
                DateTime.parse(v['savedAt'] as String),
                DateTime.tryParse(v['keptAt'] as String? ?? '') ??
                    DateTime.parse(v['savedAt'] as String))
        ];
      }
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.versions');
    }
    return _versions[id] = list;
  }

  /// Keeps [previous], the copy about to be saved over, unless a version
  /// was kept less than [versionGap] ago and not [always]. A failure here never stops the
  /// save; it returns false.
  Future<bool> _keepVersion(String id, HouseDocument previous,
      {bool always = false}) async {
    try {
      final list = await versions(id);
      final now = DateTime.now().toUtc();
      if (!always &&
          list.isNotEmpty &&
          now.difference(list.first.keptAt) < versionGap) {
        return true;
      }
      final at = DateTime.tryParse(previous.meta.updatedAt)?.toUtc() ?? now;
      final file = 'version-${now.microsecondsSinceEpoch}.uisal';
      await files.writeSide(
          id, file, packDesign(encodeHouse(previous, compact: true)));
      final next = [ProjectVersion(file, at, now), ...list];
      for (final old in next.skip(versionsKept)) {
        await files.writeSide(id, old.file, null);
      }
      final kept = next.take(versionsKept).toList();
      await files.writeSide(
          id,
          _versionsIndex,
          utf8.encode(jsonEncode([
            for (final v in kept)
              {
                'file': v.file,
                'savedAt': v.savedAt.toIso8601String(),
                'keptAt': v.keptAt.toIso8601String(),
              }
          ])));
      _versions[id] = kept;
      return true;
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.keep_version');
      return false;
    }
  }

  /// An earlier version of design [id], or null when it cannot be read.
  Future<HouseDocument?> readVersion(String id, ProjectVersion version) async {
    await _checkOwner(id);
    final bytes = await readSide(id, version.file);
    if (bytes == null) return null;
    final loaded = loadDesignFile(bytes);
    return loaded.isSuccess ? loaded.document : null;
  }

  /// Puts design [id] back as it was in [version], with what was paid and
  /// received since; what it is now is kept as a version in turn, or
  /// nothing changes. Works on a file that no longer opens, too.
  Future<bool> restoreVersion(String id, ProjectVersion version) async {
    _notNewer(id);
    final doc = await readVersion(id, version);
    if (doc == null) return false;
    return _inTurn(() async {
      await _checkOwner(id);
      // Looked up in its turn: a newer house may just have been put in place.
      final now = _entries.where((e) => e.id == id).firstOrNull?.document;
      if (now != null && !await _keepVersion(id, now, always: true)) {
        throw StateError('The current design was not kept');
      }
      await _save(
          id,
          now == null
              ? doc
              : withEventsOf(withSiteRecords(doc, now), doc));
      corruptProjects.remove(id);
      return true;
    });
  }

  /// When design [id] was deleted, or null when it was not.
  Future<DateTime?> _trashedAt(String id) async {
    try {
      final bytes = await files.readSide(id, _trashMark);
      return bytes == null
          ? null
          : DateTime.tryParse(utf8.decode(bytes)) ?? DateTime.now().toUtc();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'project_store.trash_mark');
      return null;
    }
  }

  /// A file of a later version of the app is whole: nothing here takes it
  /// away or writes over it.
  void _notNewer(String id) {
    if (corruptProjects[id] == newerFile) {
      throw const StorageFailure(newerFile, 'Written by a later version');
    }
  }

  /// Moves design [id] to the trash: it leaves the list, keeps its id,
  /// its photos and its versions, and is removed for good after
  /// [trashDays] days. So does a file that cannot be read.
  Future<void> deleteProject(String id) async {
    await _checkOwner(id);
    _notNewer(id);
    await files.writeSide(id, _trashMark,
        utf8.encode(DateTime.now().toUtc().toIso8601String()));
    _entries.removeWhere((e) => e.id == id);
    corruptProjects.remove(id);
    await _index();
  }

  /// Takes design [id] out of the trash, as it was when it was deleted.
  Future<void> restoreProject(String id) async {
    await _checkOwner(id);
    await files.writeSide(id, _trashMark, null);
    trash = [for (final t in trash) if (t.id != id) t];
  }

  /// Removes a design in the trash for good.
  Future<void> purgeProject(String id) async {
    await _checkOwner(id);
    await _erase(id);
    trash = [for (final t in trash) if (t.id != id) t];
  }

  /// Its versions are forgotten with its files: the same id can come back
  /// from a backup.
  Future<void> _erase(String id) async {
    await files.delete(id);
    _versions.remove(id);
  }

  /// Hands the designs of [account] back to being signed out, for an
  /// account that no longer exists: they stay on this device and in view.
  Future<void> releaseOwner(String account) =>
      _serial(() => _releaseOwner(account));

  Future<void> _releaseOwner(String account) async {
    final owners = this.owners;
    if (owners == null) return;
    final owned = await owners.load();
    if (owned == null) return;
    owned.removeWhere((_, owner) => owner == account);
    await owners.save(owned);
  }
}

/// An earlier version of a design, kept beside it on this device.
class ProjectVersion {
  const ProjectVersion(this.file, this.savedAt, this.keptAt);
  final String file;

  /// When the design was last changed in this version.
  final DateTime savedAt;

  /// When this version was put aside.
  final DateTime keptAt;
}

/// A design in the trash and when it went there.
class TrashedProject {
  const TrashedProject(this.id, this.entry, this.deletedAt, {this.problem});
  final String id;

  /// Null when the file does not open; [problem] says why, as a code of
  /// [corruptReason].
  final ProjectEntry? entry;
  final String? problem;
  final DateTime deletedAt;

  /// Days left before it is removed for good.
  int get daysLeft => (ProjectStore.trashDays -
          DateTime.now().toUtc().difference(deletedAt).inDays)
      .clamp(0, ProjectStore.trashDays);
}
