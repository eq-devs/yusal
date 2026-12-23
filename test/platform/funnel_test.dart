// The community and sign-in steps of the Analytics funnel: each counted
// once, after the server took it, and not when it failed.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/app.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/auth/page.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/home/pages/post.dart';
import 'package:yusal/features/home/pages/publish_post.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/routes.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/storage/project_store.dart';

import '../funnel_test.dart' show recordEvents;
import '../http_backend_test.dart' show FakeApi;
import '../storage_test.dart' show MemoryFiles;
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_seed.dart';
import '../support/test_scope.dart';

/// A backend whose next comment or publication can be refused.
class _Refusing extends MockBackend {
  _Refusing() : super(latency: Duration.zero, autoReviewDelay: Duration.zero);
  bool refuse = false;

  @override
  Future<PostComment> comment(String postId, String text,
      {int? rating, String? topic, String? room, String? parentId}) async {
    if (refuse) throw const ApiFailure(ApiCodes.rateLimited);
    return super.comment(postId, text,
        rating: rating, topic: topic, room: room, parentId: parentId);
  }

  @override
  Future<HousePost> publishPost(HousePost post) async {
    if (refuse) throw const ApiFailure(ApiCodes.network);
    return super.publishPost(post);
  }
}

void main() {
  setUp(() {
    appLang = AppLang.en;
    Routes.pages = appPage;
  });

  Future<void> pump(WidgetTester t, Object repos, Widget page,
      {ProjectStore? store}) async {
    t.view.physicalSize = const Size(1000, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(TestScope(
        repos: repos,
        store: store ?? ProjectStore(fileSystem: MemoryFiles()),
        child: MaterialApp(theme: buildTheme(Tokens.light), home: page)));
    await t.pumpAndSettle();
  }

  testWidgets('a house is published once, after the server took it', (t) async {
    final seen = recordEvents();
    final b = _Refusing()..signInAs(SeedIds.owner);
    final store = ProjectStore(fileSystem: MemoryFiles());
    var seq = 0;
    final doc = createHouse(
        name: 'Funnel',
        width: 10000,
        depth: 12000,
        columns: 1,
        rows: 1,
        timestamp: '2026-12-01T00:00:00Z',
        newId: () => 'f_${seq++}');
    final id = await store.createProject(doc);
    await pump(t, b, PublishPostPage(entry: ProjectEntry(id, doc)),
        store: store);
    await t.enterText(find.byType(TextField).first, 'My house');

    b.refuse = true;
    await t.tap(find.text('Publish').last);
    await t.pumpAndSettle();
    expect(seen, isEmpty);

    b.refuse = false;
    await t.tap(find.text('Publish').last);
    await t.pumpAndSettle();
    expect(find.byType(PostPage), findsOneWidget);
    expect(seen, ['post_published']);
  });

  testWidgets('a critique and a reply count once each, not when refused',
      (t) async {
    final seen = recordEvents();
    final b = _Refusing()..signInAs(SeedIds.owner2);
    await pump(t, b, const PostPage(postId: 'post_erlan'));

    Future<void> critique(String text) async {
      await t.tap(find.byKey(const Key('post-comment')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('critique-text')), text);
      await t.tap(find.byKey(const Key('critique-send')));
      await t.pumpAndSettle();
    }

    b.refuse = true;
    await critique('Refused');
    expect(seen, isEmpty);
    b.refuse = false;
    // The composer kept the text; sending it again goes through.
    await t.tap(find.byKey(const Key('critique-send')));
    await t.pumpAndSettle();
    expect(seen, ['comment_posted reply=0']);

    final reply = find.byWidgetPredicate((w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('critique-reply-'));
    Future<void> answer() async {
      await t.ensureVisible(reply.first);
      await t.tap(reply.first);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'Thanks');
      await t.tap(find.text('Send').last);
      await t.pumpAndSettle();
    }

    b.refuse = true;
    await answer();
    expect(seen, ['comment_posted reply=0']);
    b.refuse = false;
    await answer();
    expect(seen, ['comment_posted reply=0', 'comment_posted reply=1']);
  });

  testWidgets('an email sign-in counts once, with whether it was new',
      (t) async {
    // One test: a second one would wait on the preferences of the first.
    SharedPreferences.setMockInitialValues({});
    final seen = recordEvents();

    Future<void> submit(String password, {bool register = false}) async {
      // Each time signed out, on a client of its own.
      final http =
          TestHttp('https://api.test', client: MockClient(FakeApi().handle));
      await t.pumpWidget(const SizedBox.shrink());
      await pump(t, http, const LoginPage());
      await t.tap(find.byKey(const Key('email-open')));
      await t.pumpAndSettle();
      if (register) {
        await t.ensureVisible(find.byKey(const Key('email-toggle')));
        await t.tap(find.byKey(const Key('email-toggle')));
        await t.pumpAndSettle();
      }
      await t.enterText(
          find.byKey(const Key('email-address')), 'ana@example.com');
      await t.enterText(find.byKey(const Key('email-password')), password);
      await t.ensureVisible(find.byKey(const Key('email-submit')));
      await t.tap(find.byKey(const Key('email-submit')));
      await t.pumpAndSettle();
    }

    await submit('wrong-horse');
    expect(seen, isEmpty);
    await submit('correct-horse');
    expect(seen, ['sign_in method=email register=0']);
    await submit('correct-horse', register: true);
    expect(seen,
        ['sign_in method=email register=0', 'sign_in method=email register=1']);
  });
}
