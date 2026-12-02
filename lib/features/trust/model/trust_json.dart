import 'package:yusal/features/shared/model/admin_models.dart';
import 'package:yusal/utils/json.dart';

/// Trust and safety models to and from yusal-api JSON.

Appeal appealFrom(Map<String, dynamic> j) => Appeal(
    id: j['id'] as String,
    accountId: j['account_id'] as String? ?? '',
    accountName: j['account_name'] as String? ?? '',
    target: j['target'] as String? ?? '',
    targetId: j['target_id'] as String? ?? '',
    targetTitle: j['target_title'] as String? ?? '',
    text: j['text'] as String? ?? '',
    status: jsonEnum(AppealStatus.values, j['status'], AppealStatus.open),
    createdAt: jsonTime(j['created_at']),
    handledAt: jsonTimeOrNull(j['handled_at']),
    resolution: j['resolution'] as String? ?? '');

NotificationSettings settingsFrom(Map<String, dynamic> j) =>
    NotificationSettings(
        muted: jsonStrings(j['muted']),
        quietStart: j['quiet_start'] as String? ?? '',
        quietEnd: j['quiet_end'] as String? ?? '');
