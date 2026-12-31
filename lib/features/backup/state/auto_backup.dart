import 'dart:async';
import 'dart:convert';

import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/backup/state/backup.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/document/site_records.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/storage/project_store.dart';

/// Keeps the account's copy of every design up to date by itself: each save
/// is uploaded once the hand rests, and whatever a listing finds changed
/// since the last upload follows. A house changed on another device alone is
/// taken from the account, and the one here stays as an earlier version.
/// Entries of the site book written on two devices are put together, by
/// their ids; a house changed on both is left alone, and the backup page
/// asks which to keep.
class AutoBackup {
  AutoBackup(this.store, this.backups,
      {required this.account,
      this.rest = const Duration(seconds: 10),
      this.retry = const Duration(minutes: 1),
      this.look = const Duration(minutes: 5)});

  final ProjectStore store;
  final BackupRepository backups;

  /// The signed-in account's id; null signed out, when nothing is sent.
  final String? Function() account;

  /// How long after the last save an upload starts: a stretch of autosaves
  /// goes up as one.
  final Duration rest;

  /// How long to wait after a lost connection.
  final Duration retry;

  /// How often at most a listing asks whether another device changed a
  /// design kept here.
  final Duration look;
  final _sinceLook = Stopwatch();

  /// The account last looked for.
  String? _lookedFor;

  /// Designs whose copy in the account is not the one last synced.
  final _changedThere = <String>{};

  /// Designs waiting to go up, with the account each belongs to. What is
  /// sent is read from the device then, so it is always the last save.
  final _waiting = <String, String>{};
  Timer? _timer;
  Future<void>? _running;

  void start() {
    store.onSaved = _saved;
    store.onListed = _listed;
  }

  void stop() {
    _timer?.cancel();
    _waiting.clear();
    store.onSaved = null;
    store.onListed = null;
  }

  Future<void> _saved(String id, HouseDocument doc) async {
    final me = account();
    // A design no one owns yet joins the account at the next listing.
    if (me == null || !await store.ownedBy(id, me)) return;
    _waiting[id] = me;
    _after(rest);
  }

  Future<void> _listed(List<ProjectEntry> mine) async {
    final me = account();
    if (me == null) return;
    for (final e in [...mine]) {
      final mark = await BackupMarks.read(e.id, account: me);
      if (mark == e.document.meta.updatedAt) {
        store.setBackedUp(e.id, true);
        // Left for later while it was open.
        if (!_changedThere.contains(e.id)) continue;
      }
      _waiting[e.id] = me;
      _after(rest);
    }
    await _lookThere(me, mine);
  }

  Future<void> _lookThere(String me, List<ProjectEntry> mine) async {
    final here = {for (final e in mine) e.id};
    if (here.isEmpty ||
        me == _lookedFor && _sinceLook.isRunning && _sinceLook.elapsed < look) {
      return;
    }
    _lookedFor = me;
    _sinceLook
      ..reset()
      ..start();
    try {
      for (final b in await backups.backups()) {
        if (!here.contains(b.projectId)) continue;
        final mark = await BackupMarks.read(b.projectId, account: me);
        if (mark == null || mark == b.designUpdatedAt) continue;
        _changedThere.add(b.projectId);
        _waiting[b.projectId] = me;
        _after(rest);
      }
    } on ApiFailure catch (e, s) {
      // Offline or signed out since: the next listing asks again.
      _sinceLook.stop();
      if (e.code != ApiCodes.network && e.code != ApiCodes.notSignedIn) {
        FirebaseSetup.report(e, s, where: 'auto_backup.look');
      }
    }
  }

  void _after(Duration wait) {
    _timer?.cancel();
    _timer = Timer(wait, flush);
  }

  /// Sends what waits now, as when the app goes to the background.
  Future<void> flush() async {
    _timer?.cancel();
    while (_running != null) {
      await _running;
    }
    final run = _running = _sendAll();
    try {
      await run;
    } finally {
      _running = null;
    }
  }

  Future<void> _sendAll() async {
    for (final id in [..._waiting.keys]) {
      final owner = _waiting.remove(id);
      if (owner == null) continue;
      // Signed out or changed account since: its owner's next listing
      // brings it back.
      if (account() != owner) continue;
      try {
        await _send(owner, id);
        store.setBackedUp(id, true);
      } on StorageFailure {
        // Deleted since, or unreadable: the list says so already. Saved
        // since: that save is waiting its turn.
      } on ApiFailure catch (e, s) {
        if (e.code == ApiCodes.notSignedIn) continue;
        if (e.code == ApiCodes.conflict) {
          store.setBackedUp(id, false);
          continue;
        }
        if (e.code != ApiCodes.network) {
          // Refused, not lost: asking again changes nothing. The next save
          // or listing tries once more.
          FirebaseSetup.report(e, s, where: 'auto_backup.send');
          store.setBackedUp(id, false);
          continue;
        }
        _waiting[id] = owner;
        _after(retry);
        return;
      }
    }
  }

  Future<void> _send(String owner, String id) async {
    final doc = await store.openProject(id);
    final updatedAt = doc.meta.updatedAt;
    var mark = await BackupMarks.read(id, account: owner);
    if (_changedThere.contains(id)) {
      if (mark == updatedAt && store.isOpen(id)) return;
      final cloud = await backups.backup(id);
      _changedThere.remove(id);
      if (cloud != null && cloud.designUpdatedAt != mark) {
        final sent = await BackupMarks.readSent(id, account: owner);
        // Not this device's own copy, stored without an answer.
        if (cloud.designUpdatedAt != sent) {
          return mark == updatedAt
              ? _take(owner, id, doc, cloud)
              : _join(owner, id, doc, cloud);
        }
      }
    }
    if (mark == updatedAt) return;
    if (mark == null) {
      // Never synced from here: the account may still hold a copy, which
      // is only replaced once this device has seen it.
      final cloud = await backups.backup(id);
      if (cloud != null && cloud.designUpdatedAt != updatedAt) {
        return _join(owner, id, doc, cloud);
      }
      mark = cloud?.designUpdatedAt;
    } else {
      // The last upload was never answered. If the account holds it, that
      // is this device's own copy, not a change from another one.
      final sent = await BackupMarks.readSent(id, account: owner);
      if (sent != null && sent != mark) {
        final cloud = await backups.backup(id);
        if (cloud?.designUpdatedAt == sent) mark = sent;
      }
    }
    if (mark != updatedAt) {
      try {
        if (!await _upload(owner, id, doc, mark)) return;
      } on ApiFailure catch (e) {
        if (e.code != ApiCodes.conflict) rethrow;
        final cloud = await backups.backup(id);
        if (cloud == null) rethrow;
        return _join(owner, id, doc, cloud);
      }
    }
    await BackupMarks.write(id, updatedAt, account: owner);
  }

  /// False when the account changed meanwhile and nothing was sent.
  Future<bool> _upload(
      String owner, String id, HouseDocument doc, String? previous) async {
    if (account() != owner) return false;
    await BackupMarks.writeSent(id, doc.meta.updatedAt, account: owner);
    await backups.upload(
        projectId: id,
        name: doc.meta.name,
        houseText: encodeHouse(doc, compact: true),
        designUpdatedAt: doc.meta.updatedAt,
        expectedPreviousUpdatedAt: previous,
        quiet: true);
    return true;
  }

  /// Only [cloud] changed since it and [doc] here were one.
  Future<void> _take(
      String owner, String id, HouseDocument doc, BackupRecord cloud) async {
    final theirs = loadHouse(utf8.encode(cloud.houseText)).document;
    // Of a later version of the app, or damaged: the backup page says so.
    if (theirs == null) throw const ApiFailure(ApiCodes.conflict);
    if (account() != owner) return;
    if (!await takeNewer(store, id,
        mine: doc, theirs: theirs, account: owner)) {
      // Opened or saved while it was on its way: the next listing looks.
      _changedThere.add(id);
    }
  }

  /// [doc] here and [cloud] both changed since they were one. The same
  /// house with other entries in its book becomes one with all of them, on
  /// both sides; anything else is the user's to settle.
  Future<void> _join(
      String owner, String id, HouseDocument doc, BackupRecord cloud) async {
    final theirs = loadHouse(utf8.encode(cloud.houseText)).document;
    if (theirs == null || !sameButEvents(doc, theirs)) {
      throw const ApiFailure(ApiCodes.conflict);
    }
    final whole = withEventsOf(theirs, doc);
    if (identical(whole, theirs)) {
      // The account has all there is here.
      if (!await store.takeCopy(id, theirs, over: doc.meta.updatedAt)) {
        throw const StorageFailure('CHANGED', 'Saved again meanwhile');
      }
      await BackupMarks.write(id, theirs.meta.updatedAt, account: owner);
      return;
    }
    if (account() != owner) return;
    // Saved again while the copy was on its way, it is not written over:
    // that save is sent, or asked about, in its turn.
    final saved =
        await store.saveProject(id, whole, over: doc.meta.updatedAt);
    if (!await _upload(owner, id, saved, cloud.designUpdatedAt)) return;
    await BackupMarks.write(id, saved.meta.updatedAt, account: owner);
  }
}
