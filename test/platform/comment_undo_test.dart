// Deleting a comment does not ask first: it leaves at once with "Undo",
// and is deleted for good once the chance to take it back has passed.
// What was typed and not sent is still there when the composer opens
// again.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/features/shared/ui/toast.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_clock.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';

class _Backend extends MockBackend {
  _Backend()
      : super(
            clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
            latency: Duration.zero,
            autoReviewDelay: Duration.zero);
  final deleted = <String>[];
  bool refuse = false;
  @override
  Future<void> deleteComment(String id) {
    deleted.add(id);
    if (refuse) return Future.error(const ApiFailure(ApiCodes.network));
    return super.deleteComment(id);
  }
}

const _house = 'post_erlan';

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
  });
  tearDown(() => appLang = AppLang.zh);

  /// Three comments by the reader on [_house], "Mine 0" the newest; the
  /// first has a reply from someone else.
  _Backend backend() {
    final b = _Backend()..signInAs(SeedIds.owner2);
    for (var i = 0; i < 3; i++) {
      final at = b.now.subtract(Duration(minutes: 10 * (i + 1)));
      b.commentsById['mine_$i'] = PostComment(
          id: 'mine_$i',
          postId: _house,
          authorId: SeedIds.owner2,
          text: 'Mine $i',
          createdAt: at);
    }
    b.commentsById['answer'] = PostComment(
        id: 'answer',
        postId: _house,
        authorId: SeedIds.mason,
        text: 'An answer',
        parentId: 'mine_0',
        createdAt: b.now.subtract(const Duration(minutes: 5)));
    final p = b.posts[_house]!;
    b.posts[_house] = p.copyWith(
        commentCount:
            b.commentsById.values.where((c) => c.postId == _house).length);
    return b;
  }

  Future<void> open(WidgetTester t, MockBackend b) async {
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            theme: buildTheme(Tokens.light),
            home: const PostPage(postId: _house, comments: true))));
    await t.pumpAndSettle();
  }

  Future<void> delete(WidgetTester t, String id) async {
    final button = find.byKey(Key('critique-delete-$id'));
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  final undo = find.byKey(const Key('toast-action'));

  testWidgets('a deleted comment leaves at once, with Undo, and nothing asks',
      (t) async {
    final b = backend();
    final count = b.posts[_house]!.commentCount;
    await open(t, b);
    expect(find.text('Comments · $count'), findsOneWidget);
    await delete(t, 'mine_1');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Mine 1'), findsNothing);
    expect(find.text('Mine 0'), findsOneWidget);
    expect(find.text('Comment deleted'), findsOneWidget);
    expect(undo, findsOneWidget);
    // The page counts what it shows.
    expect(find.text('Comments · ${count - 1}'), findsOneWidget);
    // Not yet for good: there is still time to take it back.
    expect(b.deleted, isEmpty);
    await t.pump(toastActionTime);
    await t.pumpAndSettle();
    expect(b.deleted, ['mine_1']);
    expect(b.commentsById.containsKey('mine_1'), isFalse);
    expect(find.text('Mine 1'), findsNothing);
    // The page hears of it like any other change.
    await t.pump(const Duration(milliseconds: 100));
    await t.pumpAndSettle();
    expect(find.text('Mine 1'), findsNothing);
    expect(find.text('Comments · ${count - 1}'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Undo puts it back where it was, its replies with it',
      (t) async {
    final b = backend();
    final count = b.posts[_house]!.commentCount;
    await open(t, b);
    await t.ensureVisible(find.byKey(const Key('critique-delete-mine_0')));
    await t.pumpAndSettle();
    final at = t.getTopLeft(find.text('Mine 0'));
    await delete(t, 'mine_0');
    expect(find.text('Mine 0'), findsNothing);
    expect(find.text('An answer'), findsNothing);
    expect(find.text('Comments · ${count - 2}'), findsOneWidget);
    await t.tap(undo);
    await t.pumpAndSettle();
    expect(find.text('Mine 0'), findsOneWidget);
    expect(find.text('An answer'), findsOneWidget);
    expect(t.getTopLeft(find.text('Mine 0')), at);
    expect(find.text('Comments · $count'), findsOneWidget);
    await t.pump(toastActionTime * 2);
    await t.pumpAndSettle();
    expect(b.deleted, isEmpty);
    expect(b.commentsById.keys, containsAll(['mine_0', 'answer']));
    expect(t.takeException(), isNull);
  });

  testWidgets('a second delete does not wait: the first is already for good',
      (t) async {
    final b = backend();
    await open(t, b);
    await delete(t, 'mine_1');
    await delete(t, 'mine_2');
    expect(b.deleted, ['mine_1']);
    expect(find.text('Mine 2'), findsNothing);
    // The one Undo on screen is for the last one.
    await t.tap(undo);
    await t.pumpAndSettle();
    expect(find.text('Mine 2'), findsOneWidget);
    expect(find.text('Mine 1'), findsNothing);
    expect(b.deleted, ['mine_1']);
    expect(t.takeException(), isNull);
  });

  testWidgets('leaving the app, or closing it, deletes what was waiting',
      (t) async {
    final b = backend();
    await open(t, b);
    await delete(t, 'mine_1');
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pump();
    expect(b.deleted, ['mine_1']);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    await delete(t, 'mine_2');
    expect(b.deleted, ['mine_1']);
    await t.pumpWidget(const SizedBox());
    await t.pump();
    expect(b.deleted, ['mine_1', 'mine_2']);
    await t.pump(toastActionTime);
    expect(b.deleted, ['mine_1', 'mine_2']);
    expect(t.takeException(), isNull);
  });

  testWidgets('back on the house page before the time is up: Undo still works',
      (t) async {
    final b = backend();
    await t.pumpWidget(TestScope(
        repos: b,
        store: ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(
            theme: buildTheme(Tokens.light),
            home: Builder(
                builder: (context) => Scaffold(
                    body: Center(
                        child: TextButton(
                            onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) => const PostPage(
                                        postId: _house, comments: true))),
                            child: const Text('open'))))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await delete(t, 'mine_1');
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    // The message is still up over the page before, and still takes it back.
    expect(b.deleted, isEmpty);
    await t.tap(undo);
    await t.pumpAndSettle();
    await t.pump(toastActionTime);
    expect(b.deleted, isEmpty);
    expect(b.commentsById.containsKey('mine_1'), isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('a delete that fails puts the comment back and says so',
      (t) async {
    final b = backend()..refuse = true;
    await open(t, b);
    await delete(t, 'mine_1');
    expect(find.text('Mine 1'), findsNothing);
    await t.pump(toastActionTime);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(b.deleted, ['mine_1']);
    expect(find.text('Mine 1'), findsOneWidget);
    expect(find.text('Comment deleted'), findsNothing);
    expect(find.byType(ToastPill), findsOneWidget);
    await t.pump(toastActionTime);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('what was typed and not sent is there when the composer opens again',
      (t) async {
    final b = backend();
    await open(t, b);
    final entry = find.byKey(const Key('critique-open'));
    await t.ensureVisible(entry);
    await t.pumpAndSettle();
    await t.tap(entry);
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('critique-text')), 'Half a thought');
    // Closed by a tap beside it, as a slip does.
    await t.tapAt(const Offset(20, 20));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('critique-text')), findsNothing);
    await t.tap(entry);
    await t.pumpAndSettle();
    expect(
        t.widget<TextField>(find.byKey(const Key('critique-text'))).controller!
            .text,
        'Half a thought');
    // Sent, it is not kept: the next comment starts empty.
    await t.tap(find.byKey(const Key('critique-send')));
    await t.pumpAndSettle();
    expect(find.text('Half a thought'), findsOneWidget);
    await t.ensureVisible(entry);
    await t.pumpAndSettle();
    await t.tap(entry);
    await t.pumpAndSettle();
    expect(
        t.widget<TextField>(find.byKey(const Key('critique-text'))).controller!
            .text,
        isEmpty);
    // Someone else on the same phone does not find it either.
    await t.enterText(find.byKey(const Key('critique-text')), 'Not for others');
    await t.tapAt(const Offset(20, 20));
    await t.pumpAndSettle();
    b.signInAs(SeedIds.mason);
    await t.pumpAndSettle();
    await t.ensureVisible(entry);
    await t.pumpAndSettle();
    await t.tap(entry);
    await t.pumpAndSettle();
    expect(
        t.widget<TextField>(find.byKey(const Key('critique-text'))).controller!
            .text,
        isEmpty);
    expect(t.takeException(), isNull);
  });
}
