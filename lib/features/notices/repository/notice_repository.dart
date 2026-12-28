import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/utils/json.dart';

/// In-app notices: likes, comments, replies, and moderation decisions.
abstract interface class NotificationRepository {
  Future<List<AppNotification>> notifications();

  /// One of my notices (a tapped push names it).
  Future<AppNotification> notification(String id);
  Future<int> unreadNotifications();
  Future<void> markRead(String id);
  Future<void> markAllRead();
}

final notificationRepositoryProvider = Provider<NotificationRepository>(
    (ref) => HttpNotificationRepository(ApiClient.app));

/// The notices the app has a place for; the retired ones, still kept on
/// the server, are left out of the list.
const shownNotices = {
  NoticeKind.postLiked,
  NoticeKind.postCommented,
  NoticeKind.commentReplied,
  NoticeKind.commentHelpful,
  NoticeKind.postReused,
  NoticeKind.contentRemoved,
  NoticeKind.reportResolved,
  NoticeKind.accountRestricted,
  NoticeKind.accountRestored,
  NoticeKind.appealAnswered,
};

/// What the server called the notices about requests, quotes and cooperation.
const _retiredKinds = {
  'newApplication',
  'confirmRequest',
  'cooperationConfirmed',
  'cooperationDeclined',
  'agreementChange',
  'endRequest',
  'reviewReceived',
  'demandExpiring',
  'demandExpired',
  'outcomeFollowUp',
  'reviewApproved',
  'reviewRejected',
  'demandChanged',
  'applicationNotSelected',
  'milestoneRequested',
  'milestoneAnswered',
  'workLogged',
  'verificationApproved',
  'verificationRejected',
  'newDemandMatch',
  'ended',
};

AppNotification noticeFrom(Map<String, dynamic> j) => AppNotification(
    id: j['id'] as String,
    accountId: j['account_id'] as String,
    kind: _retiredKinds.contains(j['kind'])
        ? NoticeKind.retired
        : jsonEnum(NoticeKind.values, j['kind'], NoticeKind.unknown),
    refType: jsonEnum(RefType.values, j['ref_type'], RefType.demand),
    refId: j['ref_id'] as String? ?? '',
    title: j['title'] as String? ?? '',
    actorId: j['actor_id'] as String? ?? '',
    actorName: j['actor_name'] as String? ?? '',
    commentId: j['comment_id'] as String? ?? '',
    text: j['text'] as String? ?? '',
    read: j['read'] == true,
    createdAt: jsonTime(j['created_at']));

/// [NotificationRepository] over yusal-api.
final class HttpNotificationRepository implements NotificationRepository {
  HttpNotificationRepository(this.api);
  final ApiClient api;

  @override
  Future<List<AppNotification>> notifications() async {
    if (api.currentId == null) throw const ApiFailure(ApiCodes.notSignedIn);
    return [
      for (final j in await api.getList('/client/notifications'))
        if (noticeFrom(j) case final n when shownNotices.contains(n.kind)) n
    ];
  }

  @override
  Future<AppNotification> notification(String id) async {
    if (api.currentId == null) throw const ApiFailure(ApiCodes.notSignedIn);
    final n = noticeFrom(await api.request('GET', '/client/notifications/$id')
        as Map<String, dynamic>);
    if (n.kind == NoticeKind.retired) {
      throw const ApiFailure(ApiCodes.notFound);
    }
    return n;
  }

  @override
  Future<int> unreadNotifications() async {
    if (api.currentId == null) return 0;
    final j = await api.request('GET', '/client/notifications/unread-count')
        as Map<String, dynamic>;
    return (j['count'] as num).toInt();
  }

  @override
  Future<void> markRead(String id) async {
    await api.write('POST', '/client/notifications/$id/read');
  }

  @override
  Future<void> markAllRead() async {
    await api.write('POST', '/client/notifications/read-all');
  }
}
