import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/vision/repository/vision_repository.dart';

/// The counts and my votes on the Vision page.
final visionVotesProvider = FutureProvider.autoDispose<VisionVotes>(
    (ref) => ref.watch(visionRepositoryProvider).votes());
