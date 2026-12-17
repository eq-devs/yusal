// A house's comments come a page at a time: the in-memory server pages
// as yusal-api does, the state follows the cursor, and the house page
// loads older pages as the reader nears the end, or down to the comment a
// notice names.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/home/repository/post_repository.dart';
import 'package:yusal/features/home/state/post.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_clock.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';

/// Records the cursor of every page asked for.
class _Counting extends MockBackend {
  _Counting()
      : super(
            clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
            latency: Duration.zero,
            autoReviewDelay: Duration.zero);
  final asked = <String?>[];
  @override
  Future<CommentPage> commentPage(String postId,
      {String? before, int limit = commentPageSize}) {
    asked.add(before);
    return super.commentPage(postId, before: before, limit: limit);
  }
}

const _house = 'post_erlan';

/// [n] critiques on [_house], "Critique 0" the newest, by turns from
/// three people (or [by]), all newer than the seeded ones; with [replies]
/// every fifth has one. The house's count follows.
void _critiques(MockBackend b, int n,
    {List<String>? by, bool replies = true}) {
  final authors = by ?? [SeedIds.mason, SeedIds.team, SeedIds.roofTeam];
  for (var i = 0; i < n; i++) {
    final at = b.now.subtract(Duration(minutes: 10 * (i + 1)));
    b.commentsById['crit_$i'] = PostComment(
        id: 'crit_$i',
        postId: _house,
        authorId: authors[i % authors.length],
        text: 'Critique $i',
        createdAt: at);
    if (replies && i % 5 == 0) {
      b.commentsById['reply_$i'] = PostComment(
          id: 'reply_$i',
          postId: _house,
          authorId: SeedIds.electrician,
          text: 'Reply to $i',
          parentId: 'crit_$i',
          createdAt: at.add(const Duration(minutes: 1)));
    }
  }
  final p = b.posts[_house]!;
  b.posts[_house] = p.copyWith(
      commentCount:
          b.commentsById.values.where((c) => c.postId == _house).length);
}

/// A repository whose every page is empty and points at itself.
class _Stuck implements PostRepository {
  int asked = 0;
  @override
  Future<CommentPage> commentPage(String postId,
      {String? before, int limit = commentPageSize}) async {
    asked++;
    return (items: const <PostComment>[], next: 'same');
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
  });

  group('the in-memory server pages comments', () {
    test('newest critiques first, each with its replies, then a cursor',
        () async {
      final b = _Counting()..signInAs(SeedIds.owner2);
      _critiques(b, 70);
      final first = await b.commentPage(_house);
      final top = [for (final c in first.items) if (c.parentId == null) c.id];
      expect(top, [for (var i = 0; i < 30; i++) 'crit_$i']);
      expect(first.items.where((c) => c.parentId != null).map((c) => c.id),
          containsAll(['reply_0', 'reply_25']));
      expect(first.next, isNotNull);

      final second = await b.commentPage(_house, before: first.next);
      expect(second.items.first.id, 'reply_30');
      expect(second.items.where((c) => c.parentId == null).first.id, 'crit_30');
      // The seeded two (days old) come after the 70 new ones: 72 in all.
      final third = await b.commentPage(_house, before: second.next);
      expect(third.items.where((c) => c.parentId == null).length, 12);
      expect(third.next, isNull, reason: 'the last page has no cursor');
      final every = {
        for (final p in [first, second, third])
          for (final c in p.items) c.id
      };
      expect(every, (await b.comments(_house)).map((c) => c.id).toSet());
    });

    test('limit is 50 below 1 and 100 above it; a bad cursor is refused',
        () async {
      final b = _Counting();
      _critiques(b, 120);
      int critiques(CommentPage p) =>
          p.items.where((c) => c.parentId == null).length;
      expect(critiques(await b.commentPage(_house, limit: 0)), 50);
      expect(critiques(await b.commentPage(_house, limit: 500)), 100);
      expect(critiques(await b.commentPage(_house, limit: 7)), 7);
      expect((await b.commentPage(_house, before: '')).items, isNotEmpty);
      await expectLater(
          b.commentPage(_house, before: 'nonsense'),
          throwsA(isA<ApiFailure>()
              .having((e) => e.code, 'code', ApiCodes.invalidInput)));
    });

    test('a page whose authors are all left out is empty with a cursor',
        () async {
      final b = _Counting()..signInAs(SeedIds.owner2);
      _critiques(b, 35, by: [SeedIds.mason], replies: false);
      await b.block(SeedIds.mason);
      final first = await b.commentPage(_house);
      expect(first.items, isEmpty);
      expect(first.next, isNotNull);
    });

    test('a house that is gone has no comments', () async {
      final b = _Counting();
      final page = await b.commentPage('post_nobody');
      expect(page.items, isEmpty);
      expect(page.next, isNull);
    });
  });

  group('CommentPages', () {
    test('goes past empty pages, a bounded number per load', () async {
      final b = _Counting()..signInAs(SeedIds.owner2);
      // 35 by mason (blocked) and then the seeded two: the second page
      // has mason's last five and the seeded ones, one of them not his.
      _critiques(b, 35, by: [SeedIds.mason], replies: false);
      await b.block(SeedIds.mason);
      final pages = CommentPages(b, _house)..first(await b.commentPage(_house));
      expect(pages.items, isEmpty);
      expect(await pages.loadMore(), isTrue);
      expect(pages.items.map((c) => c.id), contains('cmt5'));
      expect(pages.hasMore, isFalse);
    });

    test('a cursor that does not move ends the list', () async {
      final repo = _Stuck();
      final pages = CommentPages(repo, _house)
        ..first((items: const <PostComment>[], next: 'same'));
      expect(await pages.loadMore(), isFalse);
      expect(repo.asked, 1);
      expect(pages.hasMore, isFalse);
    });

    test('an endless run of empty pages stops after a few', () async {
      var n = 0;
      final repo = _Endless(() => 'c${++n}');
      final pages = CommentPages(repo, _house)
        ..first((items: const <PostComment>[], next: 'c0'));
      expect(await pages.loadMore(), isFalse);
      expect(repo.asked, CommentPages.pagesPerLoad);
      expect(pages.hasMore, isTrue, reason: 'the next scroll goes on');
    });

    test('a new first page fetches the older pages shown again', () async {
      final b = _Counting();
      _critiques(b, 70);
      final pages = CommentPages(b, _house)..first(await b.commentPage(_house));
      await pages.loadMore();
      expect(pages.items.map((c) => c.id), contains('crit_59'));
      b.commentsById.remove('crit_40');
      b.asked.clear();
      pages.first(await b.commentPage(_house));
      // The old pages stay meanwhile.
      expect(pages.items.map((c) => c.id), contains('crit_40'));
      await pumpEventQueue();
      expect(pages.items.map((c) => c.id), isNot(contains('crit_40')));
      expect(pages.items.map((c) => c.id), contains('crit_60'),
          reason: 'one critique fewer: the second page reaches one further');
      expect(b.asked.length, 2);
    });
  });

  group('the house page', () {
    Future<void> pump(WidgetTester t, MockBackend b, Widget page) async {
      await t.pumpWidget(TestScope(
          repos: b,
          store: ProjectStore(fileSystem: MemoryFiles()),
          child: MaterialApp(theme: buildTheme(Tokens.light), home: page)));
      await t.pumpAndSettle();
    }

    ScrollPosition position(WidgetTester t) => t
        .state<ScrollableState>(find
            .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable))
            .first)
        .position;

    testWidgets(
        'shows the first page, loads the next once near the end, counts '
        "from the house, and shows the reader's new comment", (t) async {
      final b = _Counting()..signInAs(SeedIds.owner2);
      _critiques(b, 70);
      final count = b.posts[_house]!.commentCount;
      await pump(t, b, const PostPage(postId: _house));
      expect(b.asked, [null]);
      expect(find.text('Comments · $count'), findsOneWidget,
          reason: "the house's count, not the comments loaded");
      expect(find.text('Critique 29'), findsOneWidget);
      expect(find.text('Critique 30'), findsNothing);

      // Twice before the page is in: asked for once.
      final p = position(t);
      p.jumpTo(p.maxScrollExtent);
      p.jumpTo(p.maxScrollExtent - 1);
      await t.pumpAndSettle();
      expect(b.asked.length, 2);
      expect(find.text('Critique 59'), findsOneWidget);
      expect(find.text('Critique 60'), findsNothing);
      expect(find.byKey(const Key('critique-more')), findsNothing);

      // Written from the composer: on screen once sent, the pages read
      // so far still there.
      await t.tap(find.byKey(const Key('post-comment')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('critique-text')), 'Mine, new');
      await t.tap(find.byKey(const Key('critique-send')));
      await t.pumpAndSettle();
      expect(find.text('Mine, new'), findsOneWidget);
      expect(find.text('Comments · ${count + 1}'), findsOneWidget);
      // As many pages as before, one comment newer: the second ends a
      // critique earlier.
      expect(find.text('Critique 58'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a notice about a comment on the third page scrolls to it',
        (t) async {
      final b = _Counting()..signInAs(SeedIds.owner2);
      _critiques(b, 70);
      await pump(
          t,
          b,
          const PostPage(
              postId: _house, comments: true, commentId: 'crit_65'));
      expect(b.asked.length, 3);
      final c = find.text('Critique 65');
      expect(c, findsOneWidget);
      final y = t.getTopLeft(c).dy;
      expect(y, inInclusiveRange(0, t.view.physicalSize.height /
          t.view.devicePixelRatio));
      expect(t.takeException(), isNull);
    });

    testWidgets('a notice about a comment no page has: the section',
        (t) async {
      final b = _Counting()..signInAs(SeedIds.owner2);
      _critiques(b, 70);
      await pump(
          t,
          b,
          const PostPage(
              postId: _house, comments: true, commentId: 'crit_gone'));
      expect(b.asked.length, 3, reason: 'every page, then it stops');
      final title = find.textContaining('Comments ·');
      expect(t.getTopLeft(title).dy, inInclusiveRange(0, 600));
    });
  });
}

/// Every page empty, each with a new cursor.
class _Endless implements PostRepository {
  _Endless(this.cursor);
  final String Function() cursor;
  int asked = 0;
  @override
  Future<CommentPage> commentPage(String postId,
      {String? before, int limit = commentPageSize}) async {
    asked++;
    return (items: const <PostComment>[], next: cursor());
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
