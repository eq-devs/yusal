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

/// One per account, by its id, so another account never sees mine.
final meCountsProvider =
    FutureProvider.autoDispose.family<MeCounts, String>((ref, account) async {
  // Kept after the sheet closes, so it opens on the last figures at once;
  // the sheet asks for fresh ones as it opens.
  ref.keepAlive();
  final posts = ref.watch(postRepositoryProvider);
  final backups = ref.watch(backupRepositoryProvider);
  // Asked together: one after another they took three round trips.
  final (mine, liked, last) =
      await (posts.myPosts(), posts.likedPosts(), backups.lastBackedUp()).wait;
  return (posts: mine.length, favourites: liked.length, backedUp: last);
});
