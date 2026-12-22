import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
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

/// What the Me sheet says beside its rows: how many houses I published
/// and hearted, and when the designs were last backed up (null: never).
typedef MeCounts = ({int posts, int favourites, DateTime? backedUp});

final meCountsProvider = FutureProvider.autoDispose<MeCounts>((ref) async {
  final posts = ref.watch(postRepositoryProvider);
  final backups = await ref.watch(backupRepositoryProvider).backups();
  DateTime? last;
  for (final b in backups) {
    if (last == null || b.backedUpAt.isAfter(last)) last = b.backedUpAt;
  }
  return (
    posts: (await posts.myPosts()).length,
    favourites: (await posts.likedPosts()).length,
    backedUp: last,
  );
});
