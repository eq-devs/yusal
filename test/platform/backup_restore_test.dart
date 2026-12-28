import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/backup/page.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';

/// Lists one copy; reading it finds no network.
class _Offline implements BackupRepository {
  @override
  Future<List<BackupRecord>> backups() async => [
        BackupRecord(
            projectId: 'p',
            name: 'Cloud house',
            houseText: '',
            backedUpAt: DateTime.utc(2026, 12),
            designUpdatedAt: '2026-12-01T00:00:00Z')
      ];
  @override
  Future<BackupRecord?> backup(String id) async =>
      throw const ApiFailure(ApiCodes.network);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  testWidgets('a backup that cannot be fetched says why', (t) async {
    SharedPreferences.setMockInitialValues({});
    final before = ProjectStore.app;
    addTearDown(() => ProjectStore.app = before);
    ProjectStore.app = ProjectStore(fileSystem: MemoryFiles());
    await t.pumpWidget(TestScope(
        repos: MockBackend(latency: Duration.zero)..signInAs(SeedIds.owner2),
        store: ProjectStore.app,
        extra: [backupRepositoryProvider.overrideWithValue(_Offline())],
        child: const MaterialApp(home: BackupPage())));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.byType(OutlinedButton).last);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text(failureText(const ApiFailure(ApiCodes.network))),
        findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpAndSettle(const Duration(seconds: 5));
  });
}
