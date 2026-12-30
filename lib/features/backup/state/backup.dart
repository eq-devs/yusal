import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/firebase_setup.dart';

/// What this device last synced per design, so a cloud copy changed on
/// another device is recognised instead of overwritten. Kept per account:
/// a design can pass to another account, which has no copy of it yet.
abstract final class BackupMarks {
  static String _key(String id, String? account) =>
      'backup-synced-$account-$id';
  static Future<String?> read(String id, {required String? account}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_key(id, account)) ??
          // Marks written before they were kept per account.
          prefs.getString('backup-synced-$id');
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'backup_marks.read');
      return null;
    }
  }

  static Future<void> write(String id, String updatedAt,
      {required String? account}) async {
    try {
      await (await SharedPreferences.getInstance())
          .setString(_key(id, account), updatedAt);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'backup_marks.write');
    }
  }

  /// The last upload begun, whose answer may never have come: the app was
  /// closed or the connection lost after the server had stored it.
  static Future<String?> readSent(String id, {required String account}) =>
      read('$id-sent', account: account);
  static Future<void> writeSent(String id, String updatedAt,
          {required String account}) =>
      write('$id-sent', updatedAt, account: account);
}

/// One design on the backup page: on this device, in the cloud, or both,
/// with what this device last synced.
class BackupRow {
  BackupRow(this.entry, this.cloud, this.mark);
  final ProjectEntry? entry;
  final BackupRecord? cloud;
  final String? mark;
}

/// Local designs side by side with their cloud backups. A restore writes
/// to this device only, which the backend does not report: the page
/// reloads it by hand.
final backupRowsProvider =
    FutureProvider.autoDispose<List<BackupRow>>((ref) async {
  final store = ProjectStore.app;
  final repo = ref.watch(backupRepositoryProvider);
  final me = store.currentOwner?.call();
  final local = await store.listProjects();
  final cloud = {for (final b in await repo.backups()) b.projectId: b};
  return [
    for (final e in local)
      BackupRow(
          e, cloud.remove(e.id), await BackupMarks.read(e.id, account: me)),
    for (final b in cloud.values) BackupRow(null, b, null),
  ];
});
