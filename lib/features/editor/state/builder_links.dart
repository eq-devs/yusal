import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/editor/repository/share_repository.dart';

/// The links one design was sent to builders with, and their answers.
final builderLinksProvider = FutureProvider.autoDispose
    .family<List<BuilderLink>, String>(
        (ref, projectId) => ref.watch(shareRepositoryProvider).links(projectId));
