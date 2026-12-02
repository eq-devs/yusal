import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/shared/model/models.dart';

/// Houses I published.
final myPostsProvider = FutureProvider.autoDispose<List<HousePost>>(
    (ref) => ref.watch(postRepositoryProvider).myPosts());

/// The houses I hearted.
final favouritesProvider =
    FutureProvider.autoDispose<List<HousePost>>((ref) async {
  final posts = ref.watch(postRepositoryProvider);
  return [
    for (final id in await posts.likedPosts())
      if (await posts.post(id) case final p?) p
  ];
});
