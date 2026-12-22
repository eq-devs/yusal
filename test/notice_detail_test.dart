import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/app.dart';
import 'package:yusal/features/editor/widgets/plan_viewer.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/links.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'support/mock/mock_clock.dart';
import 'support/mock/mock_seed.dart';
import 'support/test_scope.dart';
import 'support/mock/mock_backend.dart';
import 'storage_test.dart' show MemoryFiles;

/// Every post carries a 1 × 1 PNG as its plan.
class _Drawn extends MockBackend {
  _Drawn()
      : super(
            clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
            latency: Duration.zero,
            autoReviewDelay: Duration.zero);
  @override
  FutureOr<List<int>?> postPreview(String postId) => base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');
}

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
  });

  test('app links name their pages, with or without the host', () {
    expect(linkDestination('yusal://app/h/abc'), isA<ToPost>());
    expect((linkDestination('yusal://h/abc')! as ToPost).postId, 'abc');
    expect((linkDestination('/h/abc')! as ToPost).postId, 'abc');
    // yusal://h/<id> once the system dropped the host.
    expect((linkDestination('/0123456789abcdef01234567')! as ToPost).postId,
        '0123456789abcdef01234567');
    expect(linkDestination('yusal://app/notices'), isA<ToNotices>());
    expect(linkDestination('/notices'), isA<ToNotices>());
    expect(linkDestination('yusal://app/vision'), isA<ToVision>());
    expect(linkDestination('/appeals'), isA<ToAppeals>());
    expect(linkDestination('/'), isNull);
    expect(linkDestination('/nope'), isNull);
    expect(linkDestination('/h/../x'), isNull);
  });

  testWidgets('the message center groups notices; a group lists them',
      (t) async {
    final b = MockBackend(
        clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
        latency: Duration.zero,
        autoReviewDelay: Duration.zero)
      ..signInAs(SeedIds.mason);
    await b.comment('post_erlan', 'The stairs are too steep');
    await b.toggleLike('post_erlan');
    b.signInAs(b.posts['post_erlan']!.ownerId);

    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: NoticesPage())));
    await t.pumpAndSettle();
    final mason = b.accounts[SeedIds.mason]!.displayName;
    expect(find.byKey(const Key('notice-group-interactions')), findsOneWidget);
    expect(find.byKey(const Key('notice-group-system')), findsOneWidget);

    await t.tap(find.byKey(const Key('notice-group-comments')));
    await t.pumpAndSettle();
    expect(find.byType(NoticesPage), findsOneWidget);
    // A row says what happened first, then what was said.
    expect(find.text('$mason commented on your house'), findsOneWidget);
    expect(find.text('The stairs are too steep'), findsOneWidget);
    await t.tap(find.text('$mason commented on your house'));
    await t.pumpAndSettle();
    expect(find.byType(NoticeSheet), findsOneWidget);
  });

  testWidgets(
      'a comment notice shows who said what, and opens the house at it',
      (t) async {
    final b = MockBackend(
        clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
        latency: Duration.zero,
        autoReviewDelay: Duration.zero)
      ..signInAs(SeedIds.mason);
    await b.comment('post_erlan', 'The stairs are too steep');
    final owner = b.posts['post_erlan']!.ownerId;
    b.signInAs(owner);
    final n = (await b.notifications())
        .firstWhere((n) => n.kind == NoticeKind.postCommented);
    expect(n.read, isFalse);

    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(home: NoticeDetailPage(noticeId: n.id))));
    await t.pumpAndSettle();

    expect(find.byKey(const Key('notice-detail-quote')), findsOneWidget);
    expect(find.text('The stairs are too steep'), findsOneWidget);
    // The headline names who commented.
    expect(
        find.text('${b.accounts[SeedIds.mason]!.displayName} commented on your house'),
        findsOneWidget);
    expect(b.notices[n.id]!.read, isTrue, reason: 'opening it reads it');

    await t.tap(find.byKey(const Key('notice-detail-open')));
    await t.pumpAndSettle();
    final page = t.widget<PostPage>(find.byType(PostPage));
    expect(page.postId, 'post_erlan');
    expect(page.comments, isTrue);
  });

  testWidgets('the kinds of notice are pages: a swipe goes to the next',
      (t) async {
    final b = MockBackend(
        clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
        latency: Duration.zero,
        autoReviewDelay: Duration.zero)
      ..signInAs(SeedIds.mason);
    await b.comment('post_erlan', 'The stairs are too steep');
    await b.toggleLike('post_erlan');
    b.signInAs(b.posts['post_erlan']!.ownerId);
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: NoticesPage())));
    await t.pumpAndSettle();
    final mason = b.accounts[SeedIds.mason]!.displayName;
    bool on(String group) => t
        .getSemantics(find.byKey(Key('notice-group-$group')))
        .flagsCollection
        .isSelected
        .toBoolOrNull()!;
    expect(on('all'), isTrue);
    expect(find.text('$mason commented on your house'), findsOneWidget);
    expect(find.text('$mason liked your house'), findsOneWidget);
    // All → comments: the like is not on this page, and the pill follows.
    await t.fling(find.byKey(const Key('notice-pages')), const Offset(-250, 0), 900);
    await t.pumpAndSettle();
    expect(on('comments'), isTrue);
    expect(on('all'), isFalse);
    expect(find.text('$mason commented on your house'), findsOneWidget);
    expect(find.text('$mason liked your house'), findsNothing);
    await t.fling(find.byKey(const Key('notice-pages')), const Offset(-250, 0), 900);
    await t.pumpAndSettle();
    expect(on('interactions'), isTrue);
    expect(find.text('$mason liked your house'), findsOneWidget);
    // A pill goes to its page too.
    await t.tap(find.byKey(const Key('notice-group-all')));
    await t.pumpAndSettle();
    expect(on('all'), isTrue);
    expect(find.text('$mason commented on your house'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a comment comes up whole, and is answered where it is read',
      (t) async {
    final b = MockBackend(
        clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
        latency: Duration.zero,
        autoReviewDelay: Duration.zero)
      ..signInAs(SeedIds.mason);
    // Longer than the 140 characters a notice carries.
    final long = 'The stairs are too steep. ${'Count the risers again. ' * 9}End.';
    final said = await b.comment('post_erlan', long);
    b.signInAs(b.posts['post_erlan']!.ownerId);
    // As the server sends it: the first 140 characters.
    final whole = b.notices.values.singleWhere((n) => n.commentId == said.id);
    final n = AppNotification(
        id: whole.id,
        accountId: whole.accountId,
        kind: whole.kind,
        refType: whole.refType,
        refId: whole.refId,
        createdAt: whole.createdAt,
        title: whole.title,
        actorId: whole.actorId,
        actorName: whole.actorName,
        commentId: whole.commentId,
        text: long.substring(0, 140));
    b.notices[n.id] = n;
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: NoticesPage())));
    await t.pumpAndSettle();
    await t.tap(find.byKey(Key('notice-${n.id}')));
    await t.pumpAndSettle();
    // One sheet over the list, not a page and then another.
    expect(find.byType(NoticeSheet), findsOneWidget);
    expect(find.byType(NoticeDetailPage), findsNothing);
    expect(find.text(long), findsOneWidget);
    expect(b.notices[n.id]!.read, isTrue);
    // Useful, without leaving.
    await t.tap(find.byKey(const Key('notice-detail-helpful')));
    await t.pumpAndSettle();
    expect((await b.comments('post_erlan')).singleWhere((c) => c.id == said.id).helpful,
        isTrue);
    // A reply goes under their comment.
    await t.enterText(find.byKey(const Key('notice-detail-reply')), 'Thanks, 17 now');
    await t.pump();
    await t.tap(find.byKey(const Key('notice-detail-send')));
    await t.pumpAndSettle();
    final reply = (await b.comments('post_erlan'))
        .singleWhere((c) => c.text == 'Thanks, 17 now');
    expect(reply.parentId, said.id);
    expect(t.takeException(), isNull);
  });

  testWidgets('a notice about a house shows its drawing, in the row and '
      'when open', (t) async {
    final b = _Drawn()..signInAs(SeedIds.mason);
    await b.comment('post_erlan', 'The stairs are too steep');
    b.signInAs(b.posts['post_erlan']!.ownerId);
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: NoticesPage())));
    await t.pumpAndSettle();
    final n = b.notices.values.single;
    final row = find.byKey(Key('notice-${n.id}'));
    final small = find.descendant(of: row, matching: find.byType(Image));
    expect(small, findsOneWidget);
    expect(t.getSize(small), const Size(52, 52));
    // Beside the words, not over them.
    expect(t.getRect(small).left,
        greaterThan(t.getRect(find.text('The stairs are too steep')).right - 1));
    await t.tap(row);
    await t.pumpAndSettle();
    final large = find.descendant(
        of: find.byType(NoticeSheet), matching: find.byType(Image));
    expect(large, findsOneWidget);
    expect(t.getSize(large).height, 168);
    expect(t.takeException(), isNull);
  });

  testWidgets('a comment can point at a room, and the notice marks it on '
      'the plan', (t) async {
    final b = MockBackend(
        clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
        latency: Duration.zero,
        autoReviewDelay: Duration.zero)
      ..signInAs(SeedIds.mason);
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: PostPage(postId: 'post_erlan'))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('post-comment')));
    await t.pumpAndSettle();
    // The plan's rooms, one tap each; none is picked to begin with.
    final rooms = planRooms(b.snapshots['snap_erlan']);
    expect(rooms, isNotEmpty);
    final room = rooms[1];
    final chip = find.byKey(Key('critique-room-${room.id}'));
    await t.ensureVisible(chip);
    await t.tap(chip);
    await t.pump();
    await t.enterText(find.byKey(const Key('critique-text')), 'Too narrow here');
    await t.tap(find.byKey(const Key('critique-send')));
    await t.pumpAndSettle();
    final said = (await b.comments('post_erlan'))
        .singleWhere((c) => c.text == 'Too narrow here');
    expect(said.room, room.id);
    // Without a tap a comment is about the whole house, as before.
    final plain = await b.comment('post_erlan', 'Nice house');
    expect(plain.room, isNull);

    // The owner opens the notice: that floor, that room, by name.
    b.signInAs(b.posts['post_erlan']!.ownerId);
    await t.pumpWidget(TestScope(
        key: const ValueKey('owner'),
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: const MaterialApp(home: NoticesPage())));
    await t.pumpAndSettle();
    final n = b.notices.values.singleWhere((n) => n.commentId == said.id);
    await t.tap(find.byKey(Key('notice-${n.id}')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('notice-detail-room')), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(NoticeSheet), matching: find.text(room.name)),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
