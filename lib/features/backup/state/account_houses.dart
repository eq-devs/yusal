import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/backup/state/backup.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/service/storage/house_import.dart';
import 'package:yusal/service/storage/project_store.dart';

/// Houses kept in [account] that have never been on this device, as on a
/// new phone. One removed here on purpose has its mark, and is not offered
/// again: the backup page still has it.
final accountHousesProvider = FutureProvider.autoDispose
    .family<List<BackupRecord>, String>((ref, account) async {
  final all = await ref.watch(backupRepositoryProvider).backups();
  return [
    for (final b in all)
      if (await BackupMarks.read(b.projectId, account: account) == null) b
  ];
});

/// Puts [houses] of [account] on this device, each as the same design it is
/// in the account. Those already brought stay when a later one fails with
/// an [ApiFailure]. Returns why one could not be opened, as a code
/// [corruptReason] puts in words, or null.
Future<String?> bringHouses(
    BackupRepository backups, ProjectStore store, List<BackupRecord> houses,
    {required String account}) async {
  String? problem;
  for (final h in houses) {
    final kept = await backups.backup(h.projectId);
    // Signed out or changed account meanwhile: not theirs to receive.
    if (store.currentOwner != null && store.currentOwner!() != account) break;
    if (kept == null) continue;
    final read = loadHouse(utf8.encode(kept.houseText));
    final doc = read.document;
    if (doc == null) {
      problem = needsNewerApp(read) ? newerFile : 'INVALID';
      continue;
    }
    final id = await store.createProject(doc, id: h.projectId);
    Funnel.designCreated(DesignSource.restore);
    if (id == h.projectId) {
      await BackupMarks.write(id, doc.meta.updatedAt, account: account);
    }
  }
  return problem;
}
