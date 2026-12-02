import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/admin/repository/admin_repository.dart';
import 'package:yusal/features/auth/repository/auth_repository.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/notices/repository/notice_repository.dart';
import 'package:yusal/features/trust/repository/trust_repository.dart';
import 'package:yusal/features/shared/state/session.dart';
import 'package:yusal/features/voice/model/action.dart';
import 'package:yusal/features/voice/repository/voice_repository.dart';

/// Every repository in one object: what the in-memory fake serves.
abstract interface class Backend
    implements
        Session,
        AuthRepository,
        NotificationRepository,
        SnapshotRepository,
        BackupRepository,
        PostRepository,
        ModerationRepository,
        FeedbackRepository,
        TrustRepository,
        AdminRepository {}

/// Points the session and every repository provider at [b], and the
/// assistant too when [b] also scripts it.
List<Override> mockOverrides(Backend b) => [
      if (b case final VoiceBackend voice)
        voiceRepositoryProvider.overrideWithValue(voice),
      sessionProvider.overrideWithValue(b),
      authRepositoryProvider.overrideWithValue(b),
      notificationRepositoryProvider.overrideWithValue(b),
      snapshotRepositoryProvider.overrideWithValue(b),
      backupRepositoryProvider.overrideWithValue(b),
      postRepositoryProvider.overrideWithValue(b),
      moderationRepositoryProvider.overrideWithValue(b),
      feedbackRepositoryProvider.overrideWithValue(b),
      trustRepositoryProvider.overrideWithValue(b),
      adminRepositoryProvider.overrideWithValue(b),
    ];

/// The repositories the assistant reaches, served by [b].
VoiceRepositories voiceRepos(Backend b) => VoiceRepositories(session: b);
