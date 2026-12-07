import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/app.dart';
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
    expect(
        find.descendant(
            of: find.byKey(const Key('notice-group-comments')),
            matching: find.text('$mason: The stairs are too steep')),
        findsOneWidget);
    expect(find.byKey(const Key('notice-group-interactions')), findsOneWidget);
    expect(find.byKey(const Key('notice-group-system')), findsOneWidget);

    await t.tap(find.byKey(const Key('notice-group-comments')));
    await t.pumpAndSettle();
    expect(find.byType(NoticeGroupPage), findsOneWidget);
    // A row says what happened first, then what was said.
    expect(find.text('$mason commented on your house'), findsOneWidget);
    expect(find.text('The stairs are too steep'), findsOneWidget);
    await t.tap(find.text('$mason commented on your house'));
    await t.pumpAndSettle();
    expect(find.byType(NoticeDetailPage), findsOneWidget);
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
}
