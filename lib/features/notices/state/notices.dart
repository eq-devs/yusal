import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/notices/repository/notice_repository.dart';
import 'package:yusal/features/shared/model/models.dart';

/// My in-app notices.
final noticesProvider = FutureProvider.autoDispose<List<AppNotification>>(
    (ref) => ref.watch(notificationRepositoryProvider).notifications());

/// How many of the notices shown I have not read. Counted from the list,
/// not asked for, so an unread notice the list leaves out adds no badge.
final unreadProvider = FutureProvider.autoDispose<int>((ref) async =>
    (await ref.watch(noticesProvider.future)).where((n) => !n.read).length);
