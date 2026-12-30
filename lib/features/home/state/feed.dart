import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/trust/repository/trust_repository.dart';

/// The feed's filter as a key: (region, sort, query, open for builders,
/// asking feedback, retry, tag). The retry count makes "try again" a new
/// load.
typedef FeedQuery = (String?, FeedSort, String, bool, bool, int, String?);

/// One page: its houses, which of them the caller liked, and whether the
/// server had a full page to send (so another may follow).
typedef FeedPage = (List<HousePost>, Set<String>, bool);

FeedFilter _filter(FeedQuery q, int page) {
  final (region, sort, query, openForBuilders, askingFeedback, _, tag) = q;
  return FeedFilter(
      region: region,
      sort: sort,
      query: query,
      openForBuilders: openForBuilders,
      askingFeedback: askingFeedback,
      tag: tag,
      page: page);
}

Future<FeedPage> _page(Ref ref, FeedQuery q, int page) async {
  final posts = ref.watch(postRepositoryProvider);
  final (list, liked, blocked) = await (
    posts.feed(_filter(q, page)),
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
    liked.toSet(),
    list.length >= feedPageSize
  );
}

/// The first page of houses in the feed. Houses by people the caller
/// blocked are left out.
final feedProvider = FutureProvider.autoDispose
    .family<FeedPage, FeedQuery>((ref, q) => _page(ref, q, 1));

/// The first page as the app last saw it, shown while [feedProvider] waits
/// for the server the first time; null when there is none to show. Without
/// knowing whom the caller blocked it shows nothing rather than them.
final keptFeedProvider = FutureProvider.autoDispose
    .family<FeedPage?, FeedQuery>((ref, q) async {
  final (list, blocked) = await (
    ref.watch(postRepositoryProvider).keptFeed(_filter(q, 1)),
    ref.watch(moderationRepositoryProvider).keptBlocked(),
  ).wait;
  if (list == null || blocked == null) return null;
  final shown = [
    for (final p in list)
      if (!blocked.contains(p.ownerId)) p
  ];
  // Hearts and further pages come with the server's answer.
  return shown.isEmpty ? null : (shown, const <String>{}, false);
});

/// A later page of the same feed, asked for as the list nears its end.
final feedPageProvider = FutureProvider.autoDispose
    .family<FeedPage, (FeedQuery, int)>((ref, k) => _page(ref, k.$1, k.$2));
