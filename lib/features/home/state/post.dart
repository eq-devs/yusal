import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/auth/repository/auth_repository.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/shared/model/models.dart';

/// Everything the house page shows: the post (null when it is gone),
/// whether the caller liked it, its comments and the design.
typedef PostPageData = (
  HousePost?,
  bool,
  List<PostComment>,
  DesignSnapshot?,
);

final postPageProvider = FutureProvider.autoDispose
    .family<PostPageData, String>((ref, postId) async {
  final posts = ref.watch(postRepositoryProvider);
  final p = await posts.post(postId);
  if (p == null) return (null, false, const <PostComment>[], null);
  // Independent of each other: asked together, not one by one.
  final (liked, comments, snap) = await (
    posts.liked(postId),
    posts.comments(postId),
    ref.watch(snapshotRepositoryProvider).snapshot(p.snapshotId, postId: p.id),
  ).wait;
  return (p, liked, comments, snap);
});

/// An account by id, for bylines and comments that name a person.
final accountProvider = FutureProvider.autoDispose.family<Account?, String>(
    (ref, id) => ref.watch(authRepositoryProvider).account(id));
