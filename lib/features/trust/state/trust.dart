import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/auth/repository/auth_repository.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/trust/repository/trust_repository.dart';
import 'package:yusal/features/shared/model/admin_models.dart';

/// Appeals I filed.
final myAppealsProvider = FutureProvider.autoDispose<List<Appeal>>(
    (ref) => ref.watch(moderationRepositoryProvider).myAppeals());

/// My push preferences.
final notificationSettingsProvider =
    FutureProvider.autoDispose<NotificationSettings>(
        (ref) => ref.watch(trustRepositoryProvider).notificationSettings());

/// The accounts I blocked (null where one is gone).
final blockedAccountsProvider =
    FutureProvider.autoDispose<List<Account?>>((ref) async {
  final auth = ref.watch(authRepositoryProvider);
  return Future.wait([
    for (final id in await ref.watch(moderationRepositoryProvider).blocked())
      auth.account(id)
  ]);
});
