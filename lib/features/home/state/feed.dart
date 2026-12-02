import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/trust/repository/trust_repository.dart';

/// The feed's filter as a key: (region, sort, query, open for builders,
/// asking feedback, retry). The retry count makes "try again" a new load.
typedef FeedQuery = (String?, FeedSort, String, bool, bool, int);

/// The houses in the feed and which of them the caller liked. Houses by
/// people the caller blocked are left out.
final feedProvider = FutureProvider.autoDispose
    .family<(List<HousePost>, Set<String>), FeedQuery>((ref, q) async {
  final (region, sort, query, openForBuilders, askingFeedback, _) = q;
  final posts = ref.watch(postRepositoryProvider);
  final (list, liked, blocked) = await (
    posts.feed(FeedFilter(
        region: region,
        sort: sort,
        query: query,
        openForBuilders: openForBuilders,
        askingFeedback: askingFeedback)),
    posts.likedPosts(),
    ref
        .watch(moderationRepositoryProvider)
        .blocked()
        .catchError((Object _) => <String>{}),
  ).wait;
  return (
    [
      for (final p in list)
        if (!blocked.contains(p.ownerId)) p
    ],
    liked.toSet()
  );
});
