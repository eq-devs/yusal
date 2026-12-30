import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/features/auth/repository/auth_repository.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/service/api/api_failure.dart';

/// Everything the house page shows: the post (null when it is gone),
/// whether the caller liked it, the first page of its comments and the
/// design.
typedef PostPageData = (
  HousePost?,
  bool,
  CommentPage,
  DesignSnapshot?,
);

final postPageProvider = FutureProvider.autoDispose
    .family<PostPageData, String>((ref, postId) async {
  final posts = ref.watch(postRepositoryProvider);
  final snapshots = ref.watch(snapshotRepositoryProvider);
  // The comments need nothing from the post: asked with it, not after it,
  // so opening a house costs one trip to the server instead of two.
  // Left unawaited when the post fails or is gone, so its own failure is
  // not reported a second time: ignore() only drops the error then.
  final comments = posts.commentPage(postId)..ignore();
  final p = await posts.post(postId);
  if (p == null) {
    return (null, false, (items: const <PostComment>[], next: null), null);
  }
  // The design was most likely asked for already ([prefetchHouse]) with
  // the snapshot id the feed had; this joins that request.
  final (liked, page, snap) = await (
    posts.liked(postId),
    comments,
    snapshots.snapshot(p.snapshotId, postId: p.id),
  ).wait;
  return (p, liked, page, snap);
});

/// Starts what the house page will ask for as soon as a house is tapped,
/// from the post the list already has: its design and its author. They
/// would otherwise wait for the post itself to come back first. The page's
/// own reads join these requests (or find their answers kept), and report
/// any failure.
void prefetchHouse(WidgetRef ref, HousePost post) {
  if (post.snapshotId.isNotEmpty) {
    ref
        .read(snapshotRepositoryProvider)
        .snapshot(post.snapshotId, postId: post.id)
        .ignore();
  }
  ref.read(authRepositoryProvider).account(post.ownerId).ignore();
}

/// The comments of a house loaded so far: the first page, as
/// [postPageProvider] has it, and the older pages fetched after it.
final commentPagesProvider = ChangeNotifierProvider.autoDispose
    .family<CommentPages, String>((ref, postId) {
  final pages = CommentPages(ref.watch(postRepositoryProvider), postId);
  ref.listen<AsyncValue<PostPageData>>(postPageProvider(postId), (_, next) {
    if (next.valueOrNull case final data?) pages.first(data.$3);
  }, fireImmediately: true);
  return pages;
});

/// Pages of a house's comments after the first. Each load follows the
/// server's cursor; one that brings nothing (every author left out) goes
/// on, a bounded number of pages per call, and a cursor that does not move
/// ends the list.
class CommentPages extends ChangeNotifier {
  CommentPages(this._posts, this.postId);
  final PostRepository _posts;
  final String postId;

  /// Pages one [loadMore] follows at most looking for a comment.
  static const pagesPerLoad = 5;

  /// Pages [seek] and a reload of the older pages follow at most.
  static const pagesPerSeek = 10;

  CommentPage? _first;
  List<PostComment> _older = const [];
  int _pages = 0;
  String? _next;
  bool _loading = false;
  bool _disposed = false;

  /// Bumped by a new first page: answers for the old one are dropped.
  int _generation = 0;

  /// Comments deleted on this phone that the server still has: off the
  /// list from the tap, while their "Undo" is up and until the server has
  /// answered. Replies go with their comment.
  final _going = <String>{};

  /// Takes the comment [id] off the list.
  void take(String id) {
    if (_going.add(id)) _notify();
  }

  /// Puts back a comment taken off: undone, or the server refused.
  void putBack(String id) {
    if (_going.remove(id)) _notify();
  }

  bool _taken(PostComment c) =>
      _going.contains(c.id) || _going.contains(c.parentId);

  /// [post] counted as the list now stands: without the comments taken
  /// off, which the house's own count still includes.
  HousePost counted(HousePost post) {
    final going = _loaded(_first?.items ?? const []).where(_taken).length;
    return going == 0
        ? post
        : post.copyWith(commentCount: math.max(0, post.commentCount - going));
  }

  /// Every comment loaded, newest first: the first page, then the older
  /// pages (a comment on both shows once).
  List<PostComment> get items =>
      withOlder(_first?.items ?? const <PostComment>[]);

  /// [first] followed by the older pages loaded (a comment on both shows
  /// once), without the comments taken off.
  List<PostComment> withOlder(List<PostComment> first) {
    final all = _loaded(first);
    return _going.isEmpty
        ? all
        : [
            for (final c in all)
              if (!_taken(c)) c
          ];
  }

  List<PostComment> _loaded(List<PostComment> first) {
    if (_older.isEmpty) return first;
    final ids = {for (final c in first) c.id};
    return [...first, ..._older.where((c) => !ids.contains(c.id))];
  }

  /// Older comments remain on the server.
  bool get hasMore => _next != null;

  /// A page is on its way.
  bool get loading => _loading;

  /// The first page has changed (a write, a reload). The older pages that
  /// were loaded are fetched again from it, so a comment deleted or marked
  /// down the list shows as it now is, and the list keeps its length.
  /// Until they are in, the ones loaded before stay.
  void first(CommentPage page) {
    if (identical(page, _first)) return;
    _first = page;
    final generation = ++_generation;
    final reload = math.min(_pages, pagesPerSeek);
    _loading = false;
    if (reload == 0 || page.next == null) {
      _older = const [];
      _pages = 0;
      _next = page.next;
      _notify();
      return;
    }
    unawaited(_reload(generation, page.next!, reload));
  }

  Future<void> _reload(int generation, String from, int pages) async {
    _loading = true;
    _notify();
    try {
      final r = await _follow(from, pages, (_) => false);
      if (generation != _generation) return;
      _older = r.items;
      _pages = r.pages;
      _next = r.next;
    } on ApiFailure {
      // Offline or refused: the older pages already shown stay, as a
      // reload that fails keeps the page being read.
    } finally {
      if (generation == _generation) {
        _loading = false;
        _notify();
      }
    }
  }

  /// Fetches the next older page (or more, past empty ones); true when it
  /// brought any comment. A failure keeps what is shown and answers false.
  Future<bool> loadMore() => _load(pagesPerLoad, (got) => got.isNotEmpty);

  /// Loads older pages until the comment [id] is among them, at most
  /// [pagesPerSeek]; true when it is loaded.
  Future<bool> seek(String id) async {
    bool has(Iterable<PostComment> list) => list.any((c) => c.id == id);
    if (has(items)) return true;
    await _load(pagesPerSeek, has);
    return has(items);
  }

  Future<bool> _load(int pages, bool Function(List<PostComment>) enough) async {
    final from = _next;
    if (from == null || _loading) return false;
    final generation = _generation;
    _loading = true;
    _notify();
    try {
      final r = await _follow(from, pages, enough);
      if (generation != _generation) return false;
      _older = [..._older, ...r.items];
      _pages += r.pages;
      _next = r.next;
      return r.items.isNotEmpty;
    } on ApiFailure {
      // Offline or refused: what is shown stays; the list asks again when
      // the reader scrolls again.
      return false;
    } finally {
      if (generation == _generation) {
        _loading = false;
        _notify();
      }
    }
  }

  /// Follows the cursor from [from] for up to [pages] pages, stopping
  /// early once a page is [enough].
  Future<({List<PostComment> items, String? next, int pages})> _follow(
      String from, int pages, bool Function(List<PostComment>) enough) async {
    final items = <PostComment>[];
    String? at = from;
    var n = 0;
    while (at != null && n < pages) {
      final page = await _posts.commentPage(postId, before: at);
      n++;
      items.addAll(page.items);
      // A cursor that does not move would ask for the same page forever.
      at = page.next == at ? null : page.next;
      if (enough(page.items)) break;
    }
    return (items: items, next: at, pages: n);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// An account by id, for bylines and comments that name a person.
final accountProvider = FutureProvider.autoDispose.family<Account?, String>(
    (ref, id) => ref.watch(authRepositoryProvider).account(id));
