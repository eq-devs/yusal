import 'dart:convert';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/features/backup/model/backup_json.dart';
import 'package:yusal/features/shared/model/models.dart';

/// Frozen design extracts (snapshots) and cloud backups of designs.

abstract interface class SnapshotRepository {
  Future<DesignSnapshot> saveSnapshot(DesignSnapshot snapshot);
  Future<DesignSnapshot?> snapshot(String id, {String? postId});
}

/// Result of comparing a local design with its cloud backup.
enum BackupState { none, inSync, localNewer, cloudNewer, diverged }

abstract interface class BackupRepository {
  /// My backups without their houses ([BackupRecord.houseText] is empty):
  /// a list shows names and dates, and [backup] brings one house to restore.
  Future<List<BackupRecord>> backups();

  /// When any of my designs was last backed up; null when none was.
  /// Reads the list without the houses in it.
  Future<DateTime?> lastBackedUp();
  Future<BackupRecord?> backup(String projectId);

  /// [quiet] leaves the open pages as they are: an upload no one asked for
  /// must not make them all read again.
  Future<BackupRecord> upload(
      {required String projectId,
      required String name,
      required String houseText,
      required String designUpdatedAt,
      String? expectedPreviousUpdatedAt,
      bool quiet = false});
}

final snapshotRepositoryProvider = Provider<SnapshotRepository>(
    (ref) => HttpSnapshotRepository(ApiClient.app));
final backupRepositoryProvider =
    Provider<BackupRepository>((ref) => HttpBackupRepository(ApiClient.app));

/// [SnapshotRepository] over yusal-api.
final class HttpSnapshotRepository implements SnapshotRepository {
  HttpSnapshotRepository(this.api) {
    // Who may see a snapshot depends on who is signed in.
    api.onForget.add(_recent.clear);
  }
  final ApiClient api;

  /// The last few snapshots asked for, answered or on their way. A snapshot
  /// never changes once saved, so the house page's read finds the one its
  /// tap started ([prefetchHouse]) and the cover's, instead of downloading
  /// the design again. Whether it may still be seen is the post's to say.
  final _recent = <String, Future<DesignSnapshot?>>{};
  static const _kept = 8;

  @override
  Future<DesignSnapshot> saveSnapshot(DesignSnapshot s) async {
    final data = await api.request('POST', '/client/snapshots', body: {
      'project_id': s.projectId,
      'project_name': s.projectName,
      'design_updated_at': s.designUpdatedAt,
      'stages': s.stages,
      'lines': [for (final l in s.lines) snapshotQtyJson(l)],
      'summary': s.summary,
      if (s.preview != null) 'preview': base64Encode(s.preview!),
      if (s.planJson != null) 'plan_json': s.planJson,
    });
    final saved = snapshotFrom(data as Map<String, dynamic>);
    api.notify();
    return saved;
  }

  @override
  Future<DesignSnapshot?> snapshot(String id, {String? postId}) {
    final kept = _recent.remove(id);
    if (kept != null) return _recent[id] = kept;
    final load = _load(id);
    _recent[id] = load;
    if (_recent.length > _kept) _recent.remove(_recent.keys.first);
    // A failed or empty read is not kept: the next one asks again.
    void drop() {
      if (identical(_recent[id], load)) _recent.remove(id);
    }

    load.then((s) {
      if (s == null) drop();
    }, onError: (Object _) => drop());
    return load;
  }

  Future<DesignSnapshot?> _load(String id) async {
    try {
      return snapshotFrom(await api.request('GET', '/client/snapshots/$id')
          as Map<String, dynamic>);
    } on ApiFailure catch (e) {
      if (e.code == ApiCodes.notFound) return null;
      rethrow;
    }
  }
}

/// [BackupRepository] over yusal-api.
final class HttpBackupRepository implements BackupRepository {
  HttpBackupRepository(this.api);
  final ApiClient api;

  static BackupRecord _backup(Map<String, dynamic> j) => BackupRecord(
      projectId: j['project_id'] as String,
      name: j['name'] as String? ?? '',
      houseText: j['house_text'] as String? ?? '',
      backedUpAt: DateTime.parse(j['backed_up_at'] as String),
      designUpdatedAt: j['design_updated_at'] as String);

  @override
  Future<List<BackupRecord>> backups() async => [
        // Without summary every house came too, up to a hundred of them,
        // each time the backup page opened.
        for (final b in await api.request('GET', '/client/backups',
            query: {'summary': 'true'}) as List)
          _backup({...b as Map<String, dynamic>, 'house_text': ''})
      ];

  @override
  Future<DateTime?> lastBackedUp() async {
    // An older server ignores summary and sends the houses too; only the
    // dates are read either way.
    final list = await api
        .request('GET', '/client/backups', query: {'summary': 'true'}) as List;
    DateTime? last;
    for (final b in list) {
      final at = DateTime.parse((b as Map)['backed_up_at'] as String);
      if (last == null || at.isAfter(last)) last = at;
    }
    return last;
  }

  @override
  Future<BackupRecord?> backup(String projectId) async {
    try {
      return _backup(await api.request(
              'GET', '/client/backups/${Uri.encodeComponent(projectId)}')
          as Map<String, dynamic>);
    } on ApiFailure catch (e) {
      if (e.code == ApiCodes.notFound) return null;
      rethrow;
    }
  }

  @override
  Future<BackupRecord> upload(
      {required String projectId,
      required String name,
      required String houseText,
      required String designUpdatedAt,
      String? expectedPreviousUpdatedAt,
      bool quiet = false}) async {
    final data = await api.request(
        'PUT', '/client/backups/${Uri.encodeComponent(projectId)}',
        body: {
          'name': name,
          'house_text': houseText,
          'design_updated_at': designUpdatedAt,
          if (expectedPreviousUpdatedAt != null)
            'expected_previous_updated_at': expectedPreviousUpdatedAt,
        });
    if (!quiet) api.notify();
    return _backup(data as Map<String, dynamic>);
  }
}
