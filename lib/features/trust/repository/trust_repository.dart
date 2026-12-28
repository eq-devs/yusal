import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/storage/local_cache.dart';
import 'package:yusal/features/trust/model/trust_json.dart';
import 'package:yusal/features/shared/model/admin_models.dart';
import 'package:yusal/features/shared/model/models.dart';

/// Reports, blocks and appeals, push settings and feedback.

abstract interface class ModerationRepository {
  Future<void> report(ReportTarget target, String targetId, String reason);

  /// Asks a moderator to look again at a decision about the caller's own
  /// demand, profile, house (post) or account.
  Future<Appeal> fileAppeal(String target, String targetId, String text);
  Future<List<Appeal>> myAppeals();

  /// Hides an account's houses and comments from the caller, both ways.
  Future<void> block(String accountId);
  Future<void> unblock(String accountId);

  /// The accounts the caller blocked.
  Future<Set<String>> blocked();

  /// The accounts [blocked] last named, as kept on the device; null when
  /// nothing was kept.
  Future<Set<String>?> keptBlocked();
}

/// The user's push preferences.
abstract interface class TrustRepository {
  Future<NotificationSettings> notificationSettings();
  Future<NotificationSettings> saveNotificationSettings(NotificationSettings s);
}

abstract interface class FeedbackRepository {
  /// Sends a short message to the team, signed in or not. [context] is what
  /// the app attached about itself (version, device, OS); null when the user
  /// switched it off, and then nothing else about the app goes either. A
  /// retry with the same [requestId] is stored once.
  Future<void> sendFeedback(
      {required String requestId,
      required String text,
      Map<String, String>? context});
}

final moderationRepositoryProvider = Provider<ModerationRepository>(
    (ref) => HttpModerationRepository(ApiClient.app));
final trustRepositoryProvider =
    Provider<TrustRepository>((ref) => HttpTrustRepository(ApiClient.app));
final feedbackRepositoryProvider = Provider<FeedbackRepository>(
    (ref) => HttpFeedbackRepository(ApiClient.app));

/// [ModerationRepository] over yusal-api.
final class HttpModerationRepository implements ModerationRepository {
  HttpModerationRepository(this.api);
  final ApiClient api;

  @override
  Future<void> report(
      ReportTarget target, String targetId, String reason) async {
    await api.write('POST', '/client/reports',
        body: {'target': target.name, 'target_id': targetId, 'reason': reason});
  }

  @override
  Future<Appeal> fileAppeal(
          String target, String targetId, String text) async =>
      appealFrom(await api.write('POST', '/client/appeals',
              body: {'target': target, 'target_id': targetId, 'text': text})
          as Map<String, dynamic>);

  @override
  Future<List<Appeal>> myAppeals() async =>
      [for (final j in await api.getList('/client/appeals')) appealFrom(j)];

  @override
  Future<void> block(String accountId) async {
    await api.write('POST', '/client/blocks', body: {'account_id': accountId});
    // Known at once, so the feed kept for the next start leaves them out.
    final kept = await keptBlocked();
    if (kept != null) {
      await LocalCache.write('${api.currentId}/blocked', [...kept, accountId]);
    }
  }

  @override
  Future<void> unblock(String accountId) async {
    await api.write('DELETE', '/client/blocks/$accountId');
  }

  @override
  Future<Set<String>> blocked() async {
    final me = api.currentId;
    if (me == null) return {};
    final ids = await api.request('GET', '/client/blocks') as List;
    unawaited(LocalCache.write('$me/blocked', ids));
    return {for (final id in ids) id as String};
  }

  @override
  Future<Set<String>?> keptBlocked() async {
    final me = api.currentId;
    if (me == null) return {};
    final kept = await LocalCache.read('$me/blocked');
    return kept is List ? {for (final id in kept) '$id'} : null;
  }
}

/// [TrustRepository] over yusal-api.
final class HttpTrustRepository implements TrustRepository {
  HttpTrustRepository(this.api);
  final ApiClient api;

  @override
  Future<NotificationSettings> notificationSettings() async =>
      settingsFrom(await api.request('GET', '/client/notification-settings')
          as Map<String, dynamic>);

  @override
  Future<NotificationSettings> saveNotificationSettings(
          NotificationSettings s) async =>
      settingsFrom(
          await api.write('PUT', '/client/notification-settings', body: {
        'muted': s.muted,
        'quiet_start': s.quietStart,
        'quiet_end': s.quietEnd,
      }) as Map<String, dynamic>);
}

/// [FeedbackRepository] over yusal-api.
final class HttpFeedbackRepository implements FeedbackRepository {
  HttpFeedbackRepository(this.api);
  final ApiClient api;

  /// With the context on, the id of the last answer the server failed
  /// goes along as `last_request_id`, so the team finds its log line. Not
  /// among the values the page shows; an older server ignores it.
  @override
  Future<void> sendFeedback(
      {required String requestId,
      required String text,
      Map<String, String>? context}) async {
    final fault = ApiClient.lastServerFault;
    await api.request('POST', '/client/feedback', body: {
      'request_id': requestId,
      'text': text,
      if (context != null)
        'context': {
          ...context,
          if (fault != null) 'last_request_id': fault.requestId,
        },
    });
  }
}
