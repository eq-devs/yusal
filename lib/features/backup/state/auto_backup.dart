import 'dart:async';

import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/backup/state/backup.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/storage/project_store.dart';

/// Keeps the account's copy of every design up to date by itself: each save
/// is uploaded once the hand rests, and whatever a listing finds changed
/// since the last upload follows. A design that also changed on another
/// device is left alone; the backup page asks which one to keep.
class AutoBackup {
  AutoBackup(this.store, this.backups,
      {required this.account,
      this.rest = const Duration(seconds: 10),
      this.retry = const Duration(minutes: 1)});

  final ProjectStore store;
  final BackupRepository backups;

  /// The signed-in account's id; null signed out, when nothing is sent.
  final String? Function() account;

  /// How long after the last save an upload starts: a stretch of autosaves
  /// goes up as one.
  final Duration rest;

  /// How long to wait after a lost connection.
  final Duration retry;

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
      if (mark == e.document.meta.updatedAt) continue;
      _waiting[e.id] = me;
      _after(rest);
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
      } on StorageFailure {
        // Deleted since, or unreadable: the list says so already.
      } on ApiFailure catch (e, s) {
        if (e.code == ApiCodes.conflict || e.code == ApiCodes.notSignedIn) {
          continue;
        }
        if (e.code != ApiCodes.network) {
          // Refused, not lost: asking again changes nothing. The next save
          // or listing tries once more.
          FirebaseSetup.report(e, s, where: 'auto_backup.send');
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
    if (mark == updatedAt) return;
    if (mark == null) {
      // Never synced from here: the account may still hold a copy, which
      // is only replaced once this device has seen it.
      final cloud = await backups.backup(id);
      if (cloud != null && cloud.designUpdatedAt != updatedAt) return;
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
      if (account() != owner) return;
      await BackupMarks.writeSent(id, updatedAt, account: owner);
      await backups.upload(
          projectId: id,
          name: doc.meta.name,
          houseText: encodeHouse(doc, compact: true),
          designUpdatedAt: updatedAt,
          expectedPreviousUpdatedAt: mark,
          quiet: true);
    }
    await BackupMarks.write(id, updatedAt, account: owner);
  }
}
